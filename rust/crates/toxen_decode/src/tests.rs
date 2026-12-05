//! Decodes the fixtures in `tests/fixtures`: one second of a 440 Hz tone in
//! each container, made with ffmpeg from its `sine` source.

use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

use super::*;

fn fixture(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests")
        .join("fixtures")
        .join(name)
}

/// A WAV path in the system temp folder, unique to this test.
fn output(name: &str) -> PathBuf {
    std::env::temp_dir().join(format!("toxen_decode-{}-{name}.wav", std::process::id()))
}

/// The header fields and the samples of a 16-bit PCM WAV.
struct ParsedWav {
    channels: u16,
    sample_rate: u32,
    samples: Vec<i16>,
}

fn read_wav(path: &Path) -> ParsedWav {
    let bytes = std::fs::read(path).expect("the WAV exists");
    assert_eq!(&bytes[0..4], b"RIFF");
    assert_eq!(&bytes[8..16], b"WAVEfmt ");
    let u32_at =
        |at: usize| u32::from_le_bytes([bytes[at], bytes[at + 1], bytes[at + 2], bytes[at + 3]]);
    let u16_at = |at: usize| u16::from_le_bytes([bytes[at], bytes[at + 1]]);
    assert_eq!(u32_at(4) as usize, bytes.len() - 8, "RIFF size");
    assert_eq!(u16_at(20), 1, "PCM format");
    assert_eq!(u16_at(34), 16, "bits per sample");
    assert_eq!(&bytes[36..40], b"data");
    assert_eq!(u32_at(40) as usize, bytes.len() - 44, "data size");
    let samples = bytes[44..]
        .as_chunks::<2>()
        .0
        .iter()
        .map(|pair| i16::from_le_bytes(*pair))
        .collect();
    ParsedWav {
        channels: u16_at(22),
        sample_rate: u32_at(24),
        samples,
    }
}

/// Decodes `name` and checks the rate, the length (1 s within `tolerance`
/// frames) and that the first channel holds the 440 Hz tone.
fn check_tone(name: &str, rate: u32, channels: u16, tolerance: u64) {
    let out = output(name);
    let mut fractions = Vec::new();
    let info = decode_to_wav(
        &fixture(name),
        &out,
        &AtomicBool::new(false),
        &mut |fraction| fractions.push(fraction),
    )
    .unwrap_or_else(|error| panic!("{name} decodes: {error}"));

    assert_eq!(info.sample_rate, rate, "{name} rate");
    assert_eq!(info.channels, channels, "{name} channels");
    assert!(
        info.frames.abs_diff(u64::from(rate)) <= tolerance,
        "{name}: {} frames, expected {rate} ± {tolerance}",
        info.frames
    );
    assert_eq!(fractions.first(), Some(&0.0), "{name} starts at 0");
    assert_eq!(fractions.last(), Some(&1.0), "{name} ends at 1");
    assert!(
        fractions.windows(2).all(|pair| pair[0] <= pair[1]),
        "{name} progress grows"
    );

    let wav = read_wav(&out);
    assert_eq!(wav.sample_rate, rate);
    assert_eq!(wav.channels, channels);
    assert_eq!(wav.samples.len() as u64, info.frames * u64::from(channels));
    let first: Vec<i16> = wav
        .samples
        .iter()
        .step_by(usize::from(channels))
        .copied()
        .collect();
    let rising = first
        .windows(2)
        .filter(|pair| pair[0] < 0 && pair[1] >= 0)
        .count() as f64;
    let hertz = rising * f64::from(rate) / first.len() as f64;
    assert!(
        (hertz - 440.0).abs() < 15.0,
        "{name}: tone at {hertz:.1} Hz"
    );
    let peak = first
        .iter()
        .map(|sample| sample.unsigned_abs())
        .max()
        .unwrap_or(0);
    assert!(peak > 1000, "{name}: peak {peak} is too quiet");
    std::fs::remove_file(&out).expect("the WAV is removed");
}

#[test]
fn decodes_vorbis_in_matroska() {
    // Symphonia's Matroska reader doesn't trim Vorbis's last block the way
    // ffmpeg does, so the decode is about 500 frames (11 ms) longer.
    check_tone("vorbis.mka", 44100, 2, 1024);
}

#[test]
fn decodes_opus_in_matroska() {
    check_tone("opus.mka", 48000, 2, 960);
}

#[test]
fn decodes_flac_in_matroska() {
    check_tone("flac.mka", 44100, 1, 0);
}

#[test]
fn decodes_opus_in_webm() {
    check_tone("opus.webm", 48000, 2, 960);
}

#[test]
fn decodes_aac_in_quicktime() {
    check_tone("aac.mov", 44100, 2, 2048);
}

#[test]
fn decodes_aac_next_to_a_video_track() {
    check_tone("aac_with_video.mkv", 44100, 2, 2048);
}

#[test]
fn decodes_aiff() {
    check_tone("pcm.aiff", 22050, 1, 0);
}

#[test]
fn rejects_avi_without_leaving_a_file() {
    let out = output("pcm.avi");
    let error = decode_to_wav(
        &fixture("pcm.avi"),
        &out,
        &AtomicBool::new(false),
        &mut |_| {},
    )
    .expect_err("Symphonia has no AVI demuxer");
    assert!(matches!(error, Error::UnknownContainer), "{error}");
    assert!(!out.exists());
}

#[test]
fn cancels_and_removes_the_partial_file() {
    let out = output("cancelled");
    std::fs::write(&out, b"a stale output").expect("writes the stale output");
    let cancel = AtomicBool::new(false);
    let error = decode_to_wav(&fixture("flac.mka"), &out, &cancel, &mut |_| {
        cancel.store(true, Ordering::Relaxed);
    })
    .expect_err("the decode is cancelled");
    assert!(matches!(error, Error::Cancelled), "{error}");
    assert!(!out.exists());
}

#[test]
fn reports_a_missing_file() {
    let out = output("missing");
    let error = decode_to_wav(
        &fixture("missing.mka"),
        &out,
        &AtomicBool::new(false),
        &mut |_| {},
    )
    .expect_err("the file doesn't exist");
    assert!(matches!(error, Error::Open(_)), "{error}");
    assert!(!out.exists());
}

#[test]
fn rejects_a_file_that_isnt_media() {
    let input = output("not-media");
    std::fs::write(&input, b"this is not a media file at all").expect("writes the input");
    let out = output("not-media-out");
    let error = decode_to_wav(&input, &out, &AtomicBool::new(false), &mut |_| {})
        .expect_err("text isn't media");
    std::fs::remove_file(&input).expect("removes the input");
    assert!(matches!(error, Error::UnknownContainer), "{error}");
}
