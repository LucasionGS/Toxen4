import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/toxen_colors.dart";
import "../model/editor_commands.dart";
import "../storyboard_editor_session.dart";

/// The tap-tempo box. It replaces `BpmFinder`, and keeps its amber look
/// (Toxen3 `BPMFinder`, design §4.29; `SB-30`). It shows the tapped tempo
/// in big digits and the tap count, with Tap and Clear buttons. Once there
/// is a tempo it adds "Apply BPM", and "Apply offset" when
/// `TapTempo.firstTapTime` is set. Each Apply runs `SetTempo`. T taps too,
/// through the editor's key handler.
class TapBox extends StatelessWidget {
  /// Creates the box for [session]'s `tempo`.
  const TapBox({super.key, required this.session, this.isTouch = false});

  final StoryboardEditorSession session;
  final bool isTouch;

  // `#ffc107` and its tints (`BPMFinder.scss`)
  static const _amber = Color(0xFFFFC107);
  static const _monoFallback = ["Consolas", "monospace"];

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final tempo = session.tempo;
    return ListenableBuilder(
      listenable: tempo,
      builder: (context, _) {
        final count = tempo.tapper.taps.length;
        final bpm = tempo.bpm;
        final first = tempo.firstTapTime;
        final offset = first == null
            ? ""
            : " | Offset: ${(first.inMicroseconds / 1e6).toStringAsFixed(3)}s";
        final dimmed = TextStyle(fontSize: 12, color: colors.textMuted);
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                _amber.withValues(alpha: 0.08),
                _amber.withValues(alpha: 0.03),
              ],
            ),
            border: Border.all(color: _amber.withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 6,
                children: [
                  Text(
                    bpm == null ? "--" : "$bpm",
                    style: const TextStyle(
                      fontFamily: "JetBrains Mono",
                      fontFamilyFallback: _monoFallback,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: _amber,
                    ),
                  ),
                  Text(
                    "BPM",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1,
                      color: _amber.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "$count tap${count == 1 ? "" : "s"}$offset",
                    style: dimmed,
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: "Press "),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: _Kbd(colors: colors),
                        ),
                        TextSpan(text: isTouch ? " or tap below" : " or click"),
                      ],
                    ),
                    style: dimmed,
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  ToxenButton(
                    label: "Tap",
                    variant: ToxenButtonVariant.filled,
                    onPressed: tempo.tap,
                  ),
                  ToxenButton(
                    label: "Clear",
                    variant: ToxenButtonVariant.light,
                    onPressed: tempo.clear,
                  ),
                ],
              ),
              if (bpm != null)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ToxenButton(
                      label: "Apply BPM ($bpm)",
                      txStyle: ToxenTxStyle.action,
                      compact: true,
                      onPressed: () =>
                          session.state.execute(SetTempo(bpm: bpm.toDouble())),
                    ),
                    if (first != null)
                      ToxenButton(
                        label:
                            "Apply offset (${(first.inMicroseconds / 1e6).toStringAsFixed(3)}s)",
                        variant: ToxenButtonVariant.filled,
                        compact: true,
                        onPressed: () =>
                            session.state.execute(SetTempo(bpmOffset: first)),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The `kbd` chip around "T".
class _Kbd extends StatelessWidget {
  const _Kbd({required this.colors});

  final ToxenColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        "T",
        style: TextStyle(
          fontFamily: "JetBrains Mono",
          fontFamilyFallback: TapBox._monoFallback,
          fontSize: 10,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}
