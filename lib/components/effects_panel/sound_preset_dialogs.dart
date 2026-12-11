import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/audio/sound_presets.dart";
import "../notifications/notify.dart";
import "../settings_panel/setting_actions.dart";

/// Asks for a name, then saves the current effect levels as a user preset
/// and makes it the active one. A name that is taken asks before replacing.
Future<void> showSaveSoundPresetDialog(BuildContext context) {
  return _showNameDialog(
    context,
    title: "Save sound preset",
    confirmLabel: "Save",
    form: _NameForm(initialName: "", isSaving: true),
  );
}

/// Asks for a new name for the user preset [name].
Future<void> showRenameSoundPresetDialog(BuildContext context, String name) {
  return _showNameDialog(
    context,
    title: "Rename sound preset",
    confirmLabel: "Rename",
    form: _NameForm(initialName: name, isSaving: false),
  );
}

/// Asks to delete the user preset [name], and deletes it when confirmed.
Future<void> confirmDeleteSoundPreset(BuildContext context, String name) async {
  final isConfirmed = await confirmToxen(
    context,
    title: "Delete sound preset",
    message: "Delete the preset \"$name\"? The sliders stay where they are.",
    confirmLabel: "Delete",
    danger: true,
  );
  if (!isConfirmed) return;
  try {
    deleteSoundPreset(name);
    unawaited(commitSettings());
  } on SoundPresetException catch (exception) {
    Notify.error(exception.message);
  }
}

Future<void> _showNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required _NameForm form,
}) {
  return showToxenModal<void>(
    context,
    title: title,
    size: ToxenModalSize.sm,
    builder: (context) => _NameFormBody(form: form),
    footerBuilder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Cancel",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        ToxenButton(
          label: confirmLabel,
          variant: ToxenButtonVariant.filled,
          onPressed: () => form.submit(context),
        ),
      ],
    ),
  );
}

/// The name field's state, shared by the modal body and its footer.
/// [_NameFormBody] disposes it with the modal.
class _NameForm extends ChangeNotifier {
  _NameForm({required this.initialName, required this.isSaving})
    : name = TextEditingController(text: initialName);

  final String initialName;

  /// Whether the form saves the current levels (true) or renames
  /// [initialName] (false).
  final bool isSaving;
  final TextEditingController name;
  bool includeVolume = false;
  String? error;

  void setIncludeVolume(bool value) {
    includeVolume = value;
    notifyListeners();
  }

  Future<void> submit(BuildContext context) async {
    final navigator = Navigator.of(context);
    final trimmed = name.text.trim();
    final problem = validateSoundPresetName(trimmed);
    if (problem != null) return _fail(problem);
    var overwrite = false;
    if (trimmed != initialName && soundPresetExists(trimmed)) {
      final isConfirmed = await confirmToxen(
        context,
        title: "Replace sound preset",
        message: "A preset called \"$trimmed\" already exists. Replace it?",
        confirmLabel: "Replace",
        danger: true,
      );
      if (!isConfirmed) return;
      overwrite = true;
    }
    try {
      if (isSaving) {
        saveCurrentSoundPreset(
          trimmed,
          includeVolume: includeVolume,
          overwrite: overwrite,
        );
        Notify.log(
          "Saved the preset \"$trimmed\".",
          expiresIn: const Duration(seconds: 3),
        );
      } else {
        if (overwrite) deleteSoundPreset(trimmed);
        renameSoundPreset(initialName, trimmed);
      }
      unawaited(commitSettings());
      navigator.pop();
    } on SoundPresetException catch (exception) {
      _fail(exception.message);
    }
  }

  void _fail(String message) {
    error = message;
    notifyListeners();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }
}

class _NameFormBody extends StatefulWidget {
  const _NameFormBody({required this.form});

  final _NameForm form;

  @override
  State<_NameFormBody> createState() => _NameFormBodyState();
}

class _NameFormBodyState extends State<_NameFormBody> {
  @override
  void dispose() {
    widget.form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ToxenTextInput(
            controller: form.name,
            label: "Preset name",
            error: form.error,
            autofocus: true,
            onSubmitted: (_) => form.submit(context),
          ),
          if (form.isSaving) ...[
            const SizedBox(height: 12),
            ToxenCheckbox(
              label: "Include volume",
              help: "Applying the preset also sets the volume.",
              value: form.includeVolume,
              onChanged: form.setIncludeVolume,
            ),
          ],
        ],
      ),
    );
  }
}
