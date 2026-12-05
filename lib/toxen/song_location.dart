/// Where a song exists (`SYNC-01`). Runtime only, never in `info.json`:
/// [SongLibrary] sets it when it joins the local listing with the cloud
/// manifests in `SyncState`, and `SyncEngine` song events update it.
final class SongLocation {
  /// Creates a location.
  const SongLocation({required this.local, required this.cloud});

  /// Only on this device (signed out, or never uploaded).
  static const localOnly = SongLocation(local: true, cloud: false);

  /// Only in the cloud.
  static const cloudOnly = SongLocation(local: false, cloud: true);

  /// On this device and in the cloud.
  static const both = SongLocation(local: true, cloud: true);

  /// Whether a copy is on this device (library folder or web device
  /// storage).
  final bool local;

  /// Whether the cloud has a live track.
  final bool cloud;

  @override
  bool operator ==(Object other) =>
      other is SongLocation && other.local == local && other.cloud == cloud;

  @override
  int get hashCode => Object.hash(local, cloud);
}
