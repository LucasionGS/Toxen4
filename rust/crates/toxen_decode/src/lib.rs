//! Decodes the audio of media files that soloud can't open (Matroska, WebM,
//! MP4, AIFF, CAF) into a 16-bit PCM WAV file, for the mobile apps, which
//! have no ffmpeg. Pure Rust: Symphonia demuxes and decodes, and
//! `symphonia-opus` adds Opus.
//!
//! The WAV is written to disk as it is decoded, so a long track never sits
//! in memory. A partial file is deleted when decoding fails or is cancelled.

use std::fs::File;
use std::io::{BufWriter, Read, Seek, SeekFrom, Write};
use std::path::Path;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, OnceLock};

use symphonia::core::codecs::audio::well_known::{
    CODEC_ID_AC3, CODEC_ID_ATRAC1, CODEC_ID_ATRAC3, CODEC_ID_ATRAC3PLUS, CODEC_ID_ATRAC9,
    CODEC_ID_COOK, CODEC_ID_DCA, CODEC_ID_EAC3, CODEC_ID_MONKEYS_AUDIO, CODEC_ID_MUSEPACK,
    CODEC_ID_RA10, CODEC_ID_RA20, CODEC_ID_SIPR, CODEC_ID_SPEEX, CODEC_ID_TRUEHD, CODEC_ID_TTA,
    CODEC_ID_WAVPACK, CODEC_ID_WMA,
};
use symphonia::core::codecs::audio::{AudioCodecId, AudioDecoderOptions};
use symphonia::core::codecs::registry::CodecRegistry;
use symphonia::core::common::Tier;
use symphonia::core::errors::Error as SymphoniaError;
use symphonia::core::formats::probe::Hint;
use symphonia::core::formats::{FormatOptions, FormatReader, TrackType};
use symphonia::core::io::{MediaSource, MediaSourceStream, MediaSourceStreamOptions};
use symphonia::core::meta::MetadataOptions;

#[cfg(test)]
mod tests;

/// Size of the canonical WAV header that [`WavWriter`] writes.
const WAV_HEADER_LEN: u32 = 44;

/// soloud reads at most this many channels.
const MAX_CHANNELS: usize = 8;

/// Progress is reported each time it grows by at least this fraction.
const PROGRESS_STEP: f64 = 0.01;

/// Why a file couldn't be decoded. Every message says what to do about it.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("Could not open the file: {0}. Check that it still exists.")]
    Open(#[source] std::io::Error),
    #[error(
        "The file's container isn't one Toxen can read on this device (it reads Matroska, WebM, \
         MP4, Ogg, AIFF, CAF, WAV, FLAC and MP3). Convert it to MP3, FLAC, OGG or WAV to play it."
    )]
    UnknownContainer,
    #[error("The file has no audio track Toxen can read. Check that it has sound.")]
    NoAudioTrack,
    #[error(
        "The file's audio is in a codec Toxen can't decode on this device ({0}). Convert it to \
         MP3, FLAC, OGG or WAV to play it."
    )]
    UnsupportedCodec(String),
    #[error("The file's audio is damaged and couldn't be decoded ({0}).")]
    Damaged(String),
    #[error(
        "The file's audio has {0} channels; Toxen plays at most 8. Convert it to stereo to play it."
    )]
    TooManyChannels(usize),
    #[error(
        "The file's audio changes its sample rate or channels part way through. Convert it to \
         MP3, FLAC, OGG or WAV to play it."
    )]
    FormatChanged,
    #[error("The file is too long to decode to WAV (over 4 GB of audio).")]
    TooLong,
    #[error("Could not write the decoded audio: {0}. Check that the device has free space.")]
    Write(#[source] std::io::Error),
    #[error("Cancelled.")]
    Cancelled,
}

/// What [`decode_to_wav`] wrote.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WavInfo {
    /// Samples per second of each channel.
    pub sample_rate: u32,
    /// Channels, interleaved in the WAV.
    pub channels: u16,
    /// Samples per channel.
    pub frames: u64,
}

/// Decodes the first audio track of `input` into a 16-bit PCM WAV at `output`,
/// replacing an existing file.
///
/// `progress` gets the fraction of the input read, from 0 to 1, each time it
/// grows by a percent. Setting `cancel` stops the decode with
/// [`Error::Cancelled`]. On any error the partial `output` is deleted.
pub fn decode_to_wav(
    input: &Path,
    output: &Path,
    cancel: &AtomicBool,
    progress: &mut dyn FnMut(f64),
) -> Result<WavInfo, Error> {
    let result = decode(input, output, cancel, progress);
    if result.is_err() {
        // The partial file may not exist yet; nothing else can be done here.
        let _ = std::fs::remove_file(output);
    }
    result
}

fn decode(
    input: &Path,
    output: &Path,
    cancel: &AtomicBool,
    progress: &mut dyn FnMut(f64),
) -> Result<WavInfo, Error> {
    let source = ProgressSource::open(input)?;
    let position = Arc::clone(&source.position);
    let length = source.length;
    let mut format = open_format(input, source)?;
    let track = format
        .default_track(TrackType::Audio)
        .filter(|track| {
            track
                .codec_params
                .as_ref()
                .and_then(|p| p.audio())
                .is_some()
        })
        .or_else(|| {
            format.tracks().iter().find(|track| {
                track
                    .codec_params
                    .as_ref()
                    .and_then(|p| p.audio())
                    .is_some()
            })
        })
        .ok_or(Error::NoAudioTrack)?;
    let track_id = track.id;
    let params = track
        .codec_params
        .as_ref()
        .and_then(|params| params.audio())
        .ok_or(Error::NoAudioTrack)?;
    let mut decoder = codecs()
        .make_audio_decoder(params, &AudioDecoderOptions::default())
        .map_err(|error| match error {
            SymphoniaError::Unsupported(_) => Error::UnsupportedCodec(codec_name(params.codec)),
            other => Error::Damaged(other.to_string()),
        })?;

    let mut writer: Option<WavWriter> = None;
    let mut samples: Vec<i16> = Vec::new();
    let mut reported = 0.0;
    progress(0.0);
    loop {
        if cancel.load(Ordering::Relaxed) {
            return Err(Error::Cancelled);
        }
        let packet = match format.next_packet() {
            Ok(Some(packet)) => packet,
            Ok(None) => break,
            Err(SymphoniaError::IoError(error))
                if error.kind() == std::io::ErrorKind::UnexpectedEof =>
            {
                break;
            }
            Err(error) => return Err(Error::Damaged(error.to_string())),
        };
        if packet.track_id != track_id {
            continue;
        }
        let buffer = match decoder.decode(&packet) {
            Ok(buffer) => buffer,
            // A damaged packet is skipped, as players do.
            Err(SymphoniaError::DecodeError(_)) => continue,
            Err(SymphoniaError::Unsupported(feature)) => {
                return Err(Error::UnsupportedCodec(feature.to_string()));
            }
            Err(error) => return Err(Error::Damaged(error.to_string())),
        };
        if buffer.frames() == 0 {
            continue;
        }
        let rate = buffer.spec().rate();
        let channels = buffer.spec().channels().count();
        let wav = match writer.as_mut() {
            Some(wav) => {
                if wav.sample_rate != rate || usize::from(wav.channels) != channels {
                    return Err(Error::FormatChanged);
                }
                wav
            }
            None => writer.insert(WavWriter::create(output, rate, channels)?),
        };
        buffer.copy_to_vec_interleaved(&mut samples);
        wav.write_samples(&samples)?;

        if length > 0 {
            let fraction = (position.load(Ordering::Relaxed) as f64 / length as f64).min(1.0);
            if fraction - reported >= PROGRESS_STEP {
                reported = fraction;
                progress(fraction);
            }
        }
    }
    let writer = writer.ok_or(Error::NoAudioTrack)?;
    let info = writer.finish()?;
    progress(1.0);
    Ok(info)
}

/// A readable name for the codecs a media file may hold that Symphonia
/// doesn't decode, else the codec's ID.
fn codec_name(codec: AudioCodecId) -> String {
    let name = match codec {
        CODEC_ID_AC3 => "AC-3",
        CODEC_ID_EAC3 => "E-AC-3",
        CODEC_ID_DCA => "DTS",
        CODEC_ID_TRUEHD => "TrueHD",
        CODEC_ID_WMA => "WMA",
        CODEC_ID_MONKEYS_AUDIO => "Monkey's Audio",
        CODEC_ID_WAVPACK => "WavPack",
        CODEC_ID_MUSEPACK => "Musepack",
        CODEC_ID_TTA => "TTA",
        CODEC_ID_SPEEX => "Speex",
        CODEC_ID_COOK | CODEC_ID_RA10 | CODEC_ID_RA20 | CODEC_ID_SIPR => "RealAudio",
        CODEC_ID_ATRAC1 | CODEC_ID_ATRAC3 | CODEC_ID_ATRAC3PLUS | CODEC_ID_ATRAC9 => "ATRAC",
        _ => return format!("codec {codec}"),
    };
    name.to_string()
}

/// Probes `input` for its container, using its extension as a hint.
fn open_format(input: &Path, source: ProgressSource) -> Result<Box<dyn FormatReader>, Error> {
    let stream = MediaSourceStream::new(Box::new(source), MediaSourceStreamOptions::default());
    let mut hint = Hint::new();
    if let Some(extension) = input.extension().and_then(|ext| ext.to_str()) {
        hint.with_extension(extension);
    }
    symphonia::default::get_probe()
        .probe(
            &hint,
            stream,
            FormatOptions::default(),
            MetadataOptions::default(),
        )
        .map_err(|error| match error {
            SymphoniaError::Unsupported(_) => Error::UnknownContainer,
            SymphoniaError::IoError(error) if error.kind() != std::io::ErrorKind::UnexpectedEof => {
                Error::Open(error)
            }
            _ => Error::UnknownContainer,
        })
}

/// Symphonia's enabled codecs plus the pure-Rust Opus decoder, which
/// Symphonia doesn't ship yet. Registered as a fallback so a first-party Opus
/// decoder would take over.
fn codecs() -> &'static CodecRegistry {
    static REGISTRY: OnceLock<CodecRegistry> = OnceLock::new();
    REGISTRY.get_or_init(|| {
        let mut registry = CodecRegistry::new();
        symphonia::default::register_enabled_codecs(&mut registry);
        registry.register_audio_decoder_at_tier::<symphonia_opus::OpusDecoder>(Tier::Fallback);
        registry
    })
}

/// The input file, sharing how far it has been read for progress reports.
struct ProgressSource {
    file: File,
    position: Arc<AtomicU64>,
    length: u64,
}

impl ProgressSource {
    fn open(path: &Path) -> Result<Self, Error> {
        let file = File::open(path).map_err(Error::Open)?;
        let length = file.metadata().map_err(Error::Open)?.len();
        Ok(Self {
            file,
            position: Arc::new(AtomicU64::new(0)),
            length,
        })
    }
}

impl Read for ProgressSource {
    fn read(&mut self, buf: &mut [u8]) -> std::io::Result<usize> {
        let read = self.file.read(buf)?;
        self.position.fetch_add(read as u64, Ordering::Relaxed);
        Ok(read)
    }
}

impl Seek for ProgressSource {
    fn seek(&mut self, pos: SeekFrom) -> std::io::Result<u64> {
        let position = self.file.seek(pos)?;
        self.position.store(position, Ordering::Relaxed);
        Ok(position)
    }
}

impl MediaSource for ProgressSource {
    fn is_seekable(&self) -> bool {
        true
    }

    fn byte_len(&self) -> Option<u64> {
        Some(self.length)
    }
}

/// Streams interleaved 16-bit samples into a canonical WAV file, then fills
/// in the header's sizes.
struct WavWriter {
    out: BufWriter<File>,
    sample_rate: u32,
    channels: u16,
    data_len: u64,
    bytes: Vec<u8>,
}

impl WavWriter {
    fn create(path: &Path, sample_rate: u32, channels: usize) -> Result<Self, Error> {
        if channels > MAX_CHANNELS {
            return Err(Error::TooManyChannels(channels));
        }
        let channels = u16::try_from(channels).map_err(|_| Error::TooManyChannels(channels))?;
        if channels == 0 || sample_rate == 0 {
            return Err(Error::Damaged("no channels or sample rate".to_string()));
        }
        let file = File::create(path).map_err(Error::Write)?;
        let mut writer = Self {
            out: BufWriter::with_capacity(256 * 1024, file),
            sample_rate,
            channels,
            data_len: 0,
            bytes: Vec::new(),
        };
        writer.write_header(0)?;
        Ok(writer)
    }

    fn write_header(&mut self, data_len: u32) -> Result<(), Error> {
        let block_align = self.channels * 2;
        let byte_rate = self.sample_rate * u32::from(block_align);
        let mut header = Vec::with_capacity(WAV_HEADER_LEN as usize);
        header.extend_from_slice(b"RIFF");
        header.extend_from_slice(&(WAV_HEADER_LEN - 8 + data_len).to_le_bytes());
        header.extend_from_slice(b"WAVEfmt ");
        header.extend_from_slice(&16u32.to_le_bytes());
        header.extend_from_slice(&1u16.to_le_bytes()); // PCM
        header.extend_from_slice(&self.channels.to_le_bytes());
        header.extend_from_slice(&self.sample_rate.to_le_bytes());
        header.extend_from_slice(&byte_rate.to_le_bytes());
        header.extend_from_slice(&block_align.to_le_bytes());
        header.extend_from_slice(&16u16.to_le_bytes()); // Bits per sample
        header.extend_from_slice(b"data");
        header.extend_from_slice(&data_len.to_le_bytes());
        self.out.write_all(&header).map_err(Error::Write)
    }

    fn write_samples(&mut self, samples: &[i16]) -> Result<(), Error> {
        self.bytes.clear();
        self.bytes.reserve(samples.len() * 2);
        for sample in samples {
            self.bytes.extend_from_slice(&sample.to_le_bytes());
        }
        self.data_len += self.bytes.len() as u64;
        if self.data_len > u64::from(u32::MAX - WAV_HEADER_LEN) {
            return Err(Error::TooLong);
        }
        self.out.write_all(&self.bytes).map_err(Error::Write)
    }

    fn finish(mut self) -> Result<WavInfo, Error> {
        let data_len = u32::try_from(self.data_len).map_err(|_| Error::TooLong)?;
        self.out.seek(SeekFrom::Start(0)).map_err(Error::Write)?;
        self.write_header(data_len)?;
        let file = self
            .out
            .into_inner()
            .map_err(|error| Error::Write(error.into_error()))?;
        file.sync_all().map_err(Error::Write)?;
        Ok(WavInfo {
            sample_rate: self.sample_rate,
            channels: self.channels,
            frames: self.data_len / (u64::from(self.channels) * 2),
        })
    }
}
