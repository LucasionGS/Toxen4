import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_alert.dart";
import "../../../theme/kit/toxen_badge.dart";
import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_text_styles.dart";
import "../../../toxen/integrations/providers/provider.dart";
import "../../../toxen/integrations/providers/provider_manager.dart";
import "../../../toxen/toxen_exception.dart";
import "../../notifications/notify.dart";
import "../settings_page.dart";

/// Settings > Integrations (`PRV-06`; Toxen3 `ProviderIntegrations.tsx`):
/// one box per provider with an enable switch, its configuration fields, a
/// search box and the results with an "Add" button each.
///
/// Reads the providers from [manager], [ProviderManager.instance] by
/// default.
class IntegrationsTab extends StatelessWidget {
  /// Creates the tab.
  const IntegrationsTab({super.key, this.manager});

  /// The providers to show, or `null` for the app's.
  final ProviderManager? manager;

  @override
  Widget build(BuildContext context) {
    final providers = (manager ?? ProviderManager.instance).all;
    return SettingsPage(
      title: "Integrations",
      children: [
        if (providers.isEmpty)
          Text("No providers available.", style: context.toxenText.body),
        for (final provider in providers)
          _ProviderBox(
            key: ValueKey(provider.id),
            provider: provider,
            manager: manager ?? ProviderManager.instance,
          ),
      ],
    );
  }
}

class _ProviderBox extends StatefulWidget {
  const _ProviderBox({
    super.key,
    required this.provider,
    required this.manager,
  });

  final Provider provider;
  final ProviderManager manager;

  @override
  State<_ProviderBox> createState() => _ProviderBoxState();
}

class _ProviderBoxState extends State<_ProviderBox> {
  final _query = TextEditingController();
  final _fields = <String, TextEditingController>{};
  final _focus = <String, FocusNode>{};
  var _busy = false;
  var _searching = false;
  String? _error;
  var _results = <ProviderSearchResult>[];

  Provider get _provider => widget.provider;

  @override
  void initState() {
    super.initState();
    for (final field in _provider.getConfigurationFields()) {
      _fields[field.key] = TextEditingController(
        text: _provider.getOption(field.key),
      );
      _focus[field.key] = FocusNode()
        ..addListener(() {
          if (!_focus[field.key]!.hasFocus) unawaited(_saveConfiguration());
        });
    }
  }

  @override
  void dispose() {
    _query.dispose();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// Runs [action] with the busy flag set, showing a [ToxenException]'s
  /// message in the box.
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ToxenException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = "$error");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setEnabled(bool value) =>
      _run(() => _provider.setEnabled(value));

  Future<void> _saveConfiguration() async {
    if (!mounted) return;
    for (final field in _provider.getConfigurationFields()) {
      final text = _fields[field.key]?.text.trim() ?? "";
      if (text == _provider.getOption(field.key)) continue;
      await _run(() => _provider.setOption(field.key, text));
    }
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await _provider.search(query);
      if (mounted) setState(() => _results = results);
    } on ToxenException catch (error) {
      if (mounted) {
        setState(() {
          _results = [];
          _error = error.message;
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _add(ProviderSearchResult result) => _run(() async {
    final song = await widget.manager.addSongFromSearchResult(
      _provider.id,
      result,
    );
    Notify.notify(
      title: "Song added",
      message: song.displayName,
      expiresIn: const Duration(seconds: 3),
    );
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final enabled = _provider.isEnabled();
    final description = _provider.description;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.borderPrimary),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _provider.displayName,
                      style: text.body.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (description != null)
                      Text(description, style: text.help),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Wrap(
                spacing: 6,
                children: [
                  ToxenBadge("Experimental", color: colors.warningColor),
                  ToxenBadge(
                    enabled ? "Enabled" : "Disabled",
                    color: enabled ? colors.successColor : colors.textMuted,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ToxenCheckbox(
            value: enabled,
            enabled: !_busy,
            onChanged: (value) => unawaited(_setEnabled(value)),
            label: "Enabled",
          ),
          if (_provider.requiresAuthentication) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                ToxenBadge(
                  _provider.isAuthenticated()
                      ? "Authenticated"
                      : "Authentication required",
                  color: _provider.isAuthenticated()
                      ? colors.successColor
                      : colors.warningColor,
                ),
                const SizedBox(width: 8),
                ToxenButton(
                  label: "Authenticate",
                  compact: true,
                  onPressed: _busy
                      ? null
                      : () => unawaited(_run(_provider.authenticate)),
                ),
              ],
            ),
          ],
          for (final field in _provider.getConfigurationFields()) ...[
            const SizedBox(height: 12),
            ToxenTextInput(
              controller: _fields[field.key],
              focusNode: _focus[field.key],
              label: field.label,
              hint: field.placeholder,
              description: field.description,
              obscure: field.isPassword,
              onSubmitted: (_) => unawaited(_saveConfiguration()),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            ToxenAlert(kind: ToxenAlertKind.error, message: _error),
          ],
          if (enabled && _provider.canSearch()) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ToxenTextInput(
                    controller: _query,
                    label: "Search",
                    onSubmitted: (_) => unawaited(_search()),
                  ),
                ),
                const SizedBox(width: 8),
                ToxenButton(
                  label: _searching ? "Searching..." : "Search",
                  onPressed: _searching ? null : () => unawaited(_search()),
                ),
              ],
            ),
          ],
          for (final result in _results) ...[
            const SizedBox(height: 8),
            _ResultRow(
              result: result,
              fallbackArtist: _provider.displayName,
              onAdd: _busy ? null : () => unawaited(_add(result)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.result,
    required this.fallbackArtist,
    required this.onAdd,
  });

  final ProviderSearchResult result;
  final String fallbackArtist;
  final VoidCallback? onAdd;

  static const _artworkSize = 44.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final artwork = result.artworkUrl;
    final placeholder = Container(
      width: _artworkSize,
      height: _artworkSize,
      color: colors.surfaceBgActive,
    );
    return Container(
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.borderSecondary)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: artwork == null
                ? placeholder
                : Image.network(
                    artwork,
                    width: _artworkSize,
                    height: _artworkSize,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => placeholder,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.body.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  result.artist ?? fallbackArtist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.help,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ToxenButton(label: "Add", compact: true, onPressed: onAdd),
        ],
      ),
    );
  }
}
