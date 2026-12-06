import "../../../toxen/platform/folder_access.dart";
import "../../../toxen/platform/media_tools.dart";
import "waveform_source.dart";

/// The editor's waveform source on the web, which has no decoder: none, so
/// the timeline hides the waveform track.
WaveformSource createWaveformSource({
  required MediaTools mediaTools,
  required FolderAccess appData,
}) => const NoWaveformSource();
