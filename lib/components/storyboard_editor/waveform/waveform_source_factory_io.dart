import "../../../toxen/platform/folder_access.dart";
import "../../../toxen/platform/media_tools.dart";
import "../../../toxen/platform/rust_pcm_decoder.dart";
import "decoded_waveform_source.dart";
import "io_waveform_decoder.dart";
import "waveform_cache.dart";
import "waveform_source.dart";

/// The editor's waveform source: ffmpeg from [mediaTools] where it is
/// installed, the Rust decoder otherwise, with the peaks cached in
/// [appData].
WaveformSource createWaveformSource({
  required MediaTools mediaTools,
  required FolderAccess appData,
}) => DecodedWaveformSource(
  decoder: IoWaveformDecoder(
    mediaTools: mediaTools,
    pcmDecoder: const RustPcmDecoder(),
  ),
  cache: WaveformCache(appData),
);
