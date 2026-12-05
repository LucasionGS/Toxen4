import "package:toxen/toxen/platform/web/opfs_tree.dart";

import "opfs_song_storage_suite.dart";

/// The web storage logic on the in-memory tree, which also is the fallback
/// where the browser has no OPFS. Runs on the VM and in the browser.
void main() {
  opfsStorageSuite("memory tree", OpfsMemoryTree.new);
}
