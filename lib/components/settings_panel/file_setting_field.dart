import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_button_group.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/settings.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "setting_actions.dart";

/// An image-path setting: a read-only field showing the path, a button that
/// opens the file picker and a button that clears the setting (Toxen3's
/// disabled `TextInput` + "Change" and "Reset" buttons).
class FileSettingField extends StatelessWidget {
  /// Creates a field bound to [settingKey].
  const FileSettingField({
    super.key,
    required this.settingKey,
    required this.label,
    required this.description,
    required this.chooseLabel,
    required this.resetLabel,
    this.hint,
  });

  /// The `String?` setting holding the absolute path; null = none.
  final SettingKey<String?> settingKey;

  /// Label above the field.
  final String label;

  /// Help line under the field.
  final String description;

  /// Text of the button that opens the picker.
  final String chooseLabel;

  /// Text of the button that clears the path.
  final String resetLabel;

  /// Placeholder while no file is set.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) {
        final path = Settings.get(settingKey) ?? "";
        final canChoose = !platform.isWeb;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToxenTextInput(
              key: ValueKey(path),
              initialValue: path,
              label: label,
              description: description,
              hint: hint,
              readOnly: true,
              onTap: canChoose ? () => _choose(platform) : null,
            ),
            const SizedBox(height: 8),
            ToxenButtonGroup(
              children: [
                ToxenButton(
                  icon: "folder",
                  label: chooseLabel,
                  onPressed: canChoose ? () => _choose(platform) : null,
                ),
                ToxenButton(
                  icon: "refresh",
                  label: resetLabel,
                  onPressed: path.isEmpty ? null : () => _reset(platform),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _choose(ToxenPlatform platform) async {
    try {
      if (platform.isMobile) {
        final files = await platform.pickFileData(
          kind: PickFileKind.images,
          title: label,
        );
        if (files.isEmpty) return;
        final kept = await keepPickedImage(
          platform,
          files.first,
          prefix: settingKey.name,
        );
        unawaited(forgetKeptImage(platform, Settings.get(settingKey)));
        applySetting<String?>(settingKey, kept);
        return;
      }
      final paths = await platform.pickFiles(
        kind: PickFileKind.images,
        title: label,
      );
      if (paths.isEmpty) return;
      applySetting<String?>(settingKey, paths.first);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  void _reset(ToxenPlatform platform) {
    unawaited(forgetKeptImage(platform, Settings.get(settingKey)));
    applySetting<String?>(settingKey, null);
  }
}

/// Folder in the app data that keeps the images picked on a phone.
const keptImageFolder = "images";

/// Copies [file] into the app data under [keptImageFolder] and returns its
/// absolute path. A phone's picker hands over a copy in the app cache, which
/// the system may clear at any time, so a setting must not point there.
Future<String> keepPickedImage(
  ToxenPlatform platform,
  PickedFile file, {
  required String prefix,
}) async {
  final bytes = await file.readBytes();
  final extension = p.extension(file.name).toLowerCase();
  final name = "$prefix-${DateTime.now().millisecondsSinceEpoch}$extension";
  final relPath = p.join(keptImageFolder, name);
  await platform.appData.writeBytes(relPath, bytes);
  return p.join(platform.appData.path, relPath);
}

/// Deletes [path] when it is a copy [keepPickedImage] made, so replaced
/// images don't pile up. Anything else is left alone.
Future<void> forgetKeptImage(ToxenPlatform platform, String? path) async {
  if (path == null || path.isEmpty) return;
  final root = platform.appData.path;
  if (!p.isWithin(p.join(root, keptImageFolder), path)) return;
  try {
    await platform.appData.delete(p.relative(path, from: root));
  } catch (error) {
    debugPrint("[Settings] Can't delete $path: $error");
  }
}
