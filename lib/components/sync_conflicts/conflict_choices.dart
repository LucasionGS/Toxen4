import "../../toxen/sync/merge_types.dart";

/// The user's choice for every conflicting item and field of one record, by
/// [choiceKey].
typedef ChoiceMap = Map<String, ConflictChoice>;

/// Key of [choice] inside a [ChoiceMap]: one per info field and one per file.
String choiceKey(ConflictChoice choice) => switch (choice) {
  InfoChoice(:final field) => "info:$field",
  FileChoice(:final path) => "file:$path",
};

/// The outcome the engine already applied: keep the winner of every field
/// and file of [record].
ChoiceMap defaultChoices(ConflictRecord record) {
  final choices = <String, ConflictChoice>{};
  for (final item in record.items) {
    switch (item) {
      case InfoConflict(:final fields):
        for (final field in fields) {
          final choice = InfoChoice(field.field, field.winner);
          choices[choiceKey(choice)] = choice;
        }
      case FileConflict(:final path, :final winner):
        final choice = FileChoice(path, FileKeep.values.byName(winner.json));
        choices[choiceKey(choice)] = choice;
    }
  }
  return choices;
}

/// Whether [a] and [b] pick the same thing for the same field or file.
bool sameChoice(ConflictChoice a, ConflictChoice? b) => switch ((a, b)) {
  (InfoChoice a, InfoChoice b) => a.field == b.field && a.keep == b.keep,
  (FileChoice a, FileChoice b) => a.path == b.path && a.keep == b.keep,
  _ => false,
};

/// Whether [choices] differ from what the engine applied for [record]
/// (the primary button then reads "Apply my choices" instead of "Looks
/// good").
bool choicesChanged(ConflictRecord record, ChoiceMap choices) {
  final defaults = defaultChoices(record);
  for (final entry in choices.entries) {
    if (!sameChoice(entry.value, defaults[entry.key])) return true;
  }
  return false;
}
