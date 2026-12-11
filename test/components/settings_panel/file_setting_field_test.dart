import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/settings_panel/file_setting_field.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";

/// A phone whose app data is in memory under `/data/toxen`.
class _Phone implements ToxenPlatform {
  final _appData = MemoryFolderAccess(path: "/data/toxen");

  @override
  FolderAccess get appData => _appData;

  @override
  bool get isMobile => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  test("a picked image is copied into the app data", () async {
    final phone = _Phone();
    final kept = await keepPickedImage(
      phone,
      MemoryPickedFile("Cat.PNG", bytes),
      prefix: "sidepanelBackground",
    );
    expect(kept, startsWith("/data/toxen/images/sidepanelBackground-"));
    expect(kept, endsWith(".png"));
    final relPath = kept.substring("/data/toxen/".length);
    expect(await phone.appData.readBytes(relPath), bytes);
  });

  test("only copies Toxen made are deleted", () async {
    final phone = _Phone();
    final kept = await keepPickedImage(
      phone,
      MemoryPickedFile("cat.jpg", bytes),
      prefix: "background",
    );
    await phone.appData.writeBytes("settings.json", bytes);

    await forgetKeptImage(phone, "/data/toxen/settings.json");
    await forgetKeptImage(phone, "/sdcard/Pictures/cat.jpg");
    await forgetKeptImage(phone, null);
    expect(await phone.appData.exists("settings.json"), isTrue);

    await forgetKeptImage(phone, kept);
    expect(
      await phone.appData.exists(kept.substring("/data/toxen/".length)),
      isFalse,
    );
  });
}
