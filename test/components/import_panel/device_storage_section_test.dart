import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/import_panel/device_storage_section.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";

void main() {
  Future<void> pumpSection(WidgetTester tester, DeviceStorageInfo info) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeviceStorageSection(
            platform: _StoragePlatform(info),
            songCount: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("warns that nothing is kept when storage is memory only", (
    tester,
  ) async {
    await pumpSection(
      tester,
      const DeviceStorageInfo(
        usedBytes: null,
        quotaBytes: null,
        isPersistent: false,
        isMemoryOnly: true,
      ),
    );
    expect(find.text(DeviceStorageInfo.memoryOnlyWarning), findsOneWidget);
    expect(find.textContaining("kept on this device"), findsNothing);
    expect(find.text("Keep my songs"), findsNothing);
  });

  testWidgets("says songs are kept when the browser stores them", (
    tester,
  ) async {
    await pumpSection(
      tester,
      const DeviceStorageInfo(
        usedBytes: 1024,
        quotaBytes: 4096,
        isPersistent: false,
      ),
    );
    expect(find.text(DeviceStorageInfo.memoryOnlyWarning), findsNothing);
    expect(find.textContaining("2 songs are kept on this device"), findsOne);
    expect(find.text("Keep my songs"), findsOneWidget);
  });
}

/// A platform that only answers [deviceStorageInfo].
final class _StoragePlatform implements ToxenPlatform {
  _StoragePlatform(this._info);

  final DeviceStorageInfo _info;

  @override
  Future<DeviceStorageInfo?> deviceStorageInfo() async => _info;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
