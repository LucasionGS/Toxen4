import "package:material_ui/material_ui.dart";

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
                  onPressed: path.isEmpty
                      ? null
                      : () => applySetting<String?>(settingKey, null),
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
}
