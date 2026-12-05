//! Decodes media soloud can't open into a WAV file, for the mobile apps,
//! which have no ffmpeg.
//!
//! The functions exist on every target so the generated bridge compiles to
//! WebAssembly too; where `toxen_decode` isn't built (the web, whose browser
//! decodes media itself), a decode fails with "not available".

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use flutter_rust_bridge::frb;

use crate::frb_generated::StreamSink;

/// Stops the [`decode_to_wav`] it was passed to.
#[frb(opaque)]
pub struct DecodeCancel {
    flag: Arc<AtomicBool>,
}

impl DecodeCancel {
    /// A handle that hasn't been cancelled.
    #[frb(sync)]
    pub fn new() -> Self {
        Self {
            flag: Arc::new(AtomicBool::new(false)),
        }
    }

    /// Stops the decode, which then ends with [`DecodeStatus::Cancelled`].
    /// Calling it again does nothing.
    #[frb(sync)]
    pub fn cancel(&self) {
        self.flag.store(true, Ordering::Relaxed);
    }
}

impl Default for DecodeCancel {
    fn default() -> Self {
        Self::new()
    }
}

/// How far a [`decode_to_wav`] got.
pub enum DecodeStatus {
    /// Still decoding; [`DecodeEvent::fraction`] says how far.
    Running,
    /// The WAV is complete.
    Done,
    /// The decode failed; [`DecodeEvent::message`] says why.
    Failed,
    /// [`DecodeCancel::cancel`] stopped the decode.
    Cancelled,
}

/// What a running [`decode_to_wav`] reports. The stream ends after the first
/// event that isn't [`DecodeStatus::Running`]; after a failure or a cancel
/// the partial WAV is deleted.
pub struct DecodeEvent {
    pub status: DecodeStatus,
    /// The fraction of the input read, from 0 to 1.
    pub fraction: f64,
    /// Samples per second of each channel, once done.
    pub sample_rate: u32,
    /// Channels in the WAV, once done.
    pub channels: u16,
    /// Samples per channel in the WAV, once done.
    pub frames: u64,
    /// Why the decode failed or stopped.
    pub message: Option<String>,
}

impl DecodeEvent {
    fn progress(fraction: f64) -> Self {
        Self {
            status: DecodeStatus::Running,
            fraction,
            sample_rate: 0,
            channels: 0,
            frames: 0,
            message: None,
        }
    }

    fn failed(status: DecodeStatus, message: String) -> Self {
        Self {
            status,
            message: Some(message),
            ..Self::progress(0.0)
        }
    }
}

/// Decodes the first audio track of the file at `input_path` into a 16-bit
/// PCM WAV at `output_path`, replacing an existing file, and reports its
/// progress on `sink`.
pub fn decode_to_wav(
    input_path: String,
    output_path: String,
    cancel: &DecodeCancel,
    sink: StreamSink<DecodeEvent>,
) {
    let event = run(input_path, output_path, &cancel.flag, &sink);
    // A closed stream means Dart stopped listening; nothing is left to tell.
    let _ = sink.add(event);
}

#[cfg(not(target_family = "wasm"))]
fn run(
    input_path: String,
    output_path: String,
    cancel: &AtomicBool,
    sink: &StreamSink<DecodeEvent>,
) -> DecodeEvent {
    let result = toxen_decode::decode_to_wav(
        std::path::Path::new(&input_path),
        std::path::Path::new(&output_path),
        cancel,
        &mut |fraction| {
            let _ = sink.add(DecodeEvent::progress(fraction));
        },
    );
    match result {
        Ok(info) => DecodeEvent {
            status: DecodeStatus::Done,
            fraction: 1.0,
            sample_rate: info.sample_rate,
            channels: info.channels,
            frames: info.frames,
            message: None,
        },
        Err(toxen_decode::Error::Cancelled) => {
            DecodeEvent::failed(DecodeStatus::Cancelled, "Cancelled.".to_string())
        }
        Err(error) => DecodeEvent::failed(DecodeStatus::Failed, error.to_string()),
    }
}

#[cfg(target_family = "wasm")]
fn run(
    input_path: String,
    output_path: String,
    cancel: &AtomicBool,
    sink: &StreamSink<DecodeEvent>,
) -> DecodeEvent {
    let _ = (input_path, output_path, cancel, sink);
    DecodeEvent::failed(
        DecodeStatus::Failed,
        "Decoding isn't available in the web app.".to_string(),
    )
}
