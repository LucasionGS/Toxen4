import "../toxen_platform.dart";

/// File and folder picking plus window drag-and-drop for the web build
/// (`WEB-02`).
///
/// Phase 6 contract. Implemented by the web import parcel.
final class WebFileInput {
  /// Creates the input. Nothing listens until [attach].
  WebFileInput();

  /// Starts listening for files dropped onto the page.
  void attach() => throw UnimplementedError();

  /// One event per drop, with folders expanded recursively and each file's
  /// [PickedFile.relativePath] keeping its folders.
  Stream<List<PickedFile>> get drops => throw UnimplementedError();

  /// Opens the browser's file dialog filtered to [kind].
  Future<List<PickedFile>> pickFiles({
    required PickFileKind kind,
    bool allowMultiple = false,
  }) => throw UnimplementedError();

  /// Whether the browser can pick a folder (`showDirectoryPicker` or an
  /// `<input webkitdirectory>`).
  bool get canPickFolder => throw UnimplementedError();

  /// Lets the user choose a folder and returns the files in it matching
  /// [kind], recursively.
  Future<List<PickedFile>> pickFolder({required PickFileKind kind}) =>
      throw UnimplementedError();
}
