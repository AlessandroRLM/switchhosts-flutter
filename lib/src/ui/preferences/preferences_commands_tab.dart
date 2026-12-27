import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/host_item.dart';
import '../theme/switch_hosts_theme.dart';
import 'preferences_widgets.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _formatCommandTimestamp(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${dt.year}-${_twoDigits(dt.month)}-${_twoDigits(dt.day)} '
      '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}:${_twoDigits(dt.second)}';
}

final class PreferencesCommandsTab extends StatelessWidget {
  const PreferencesCommandsTab({
    required this.i18n,
    required this.cmdController,
    required this.isSaving,
    required this.statusMessage,
    required this.statusIsError,
    required this.historyVisible,
    required this.historyLoading,
    required this.historyEntries,
    required this.historyError,
    required this.onSaveCommand,
    required this.onToggleHistory,
    required this.onClearHistory,
    super.key,
  });

  final SwitchHostsI18n i18n;
  final TextEditingController cmdController;
  final bool isSaving;
  final String? statusMessage;
  final bool statusIsError;
  final bool historyVisible;
  final bool historyLoading;
  final List<CommandRunResult> historyEntries;
  final String? historyError;
  final VoidCallback onSaveCommand;
  final VoidCallback onToggleHistory;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PrefSectionLabel(text: i18n.trans('commands_title')),
          const SizedBox(height: 4),
          PrefHelpText(text: i18n.trans('commands_help')),
          const SizedBox(height: 10),
          TextField(
            key: const Key('pref_cmd_after_apply_field'),
            controller: cmdController,
            minLines: 4,
            maxLines: 6,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: colors.fontColor,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: colors.editorBg,
              contentPadding: const EdgeInsets.all(10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: colors.border0),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: colors.primary),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              FilledButton(
                key: const Key('pref_cmd_save_button'),
                onPressed: isSaving ? null : onSaveCommand,
                child: Text(i18n.trans('btn_ok')),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('pref_cmd_history_toggle'),
                onPressed: onToggleHistory,
                child: Text(
                  historyVisible
                      ? i18n.trans('hide_history')
                      : i18n.trans('show_history'),
                ),
              ),
              if (historyVisible) ...<Widget>[
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('pref_cmd_history_clear'),
                  onPressed: historyLoading ? null : onClearHistory,
                  child: Text(i18n.trans('clear_history')),
                ),
              ],
            ],
          ),
          if (statusMessage case final message?) ...<Widget>[
            const SizedBox(height: 10),
            PrefStatusBanner(
              bannerKey: const Key('pref_cmd_status'),
              message: message,
              isError: statusIsError,
            ),
          ],
          if (historyVisible) ...<Widget>[
            const SizedBox(height: 14),
            _CommandHistoryPanel(
              i18n: i18n,
              loading: historyLoading,
              entries: historyEntries,
              errorMessage: historyError,
            ),
          ],
        ],
      ),
    );
  }
}

final class _CommandHistoryPanel extends StatelessWidget {
  const _CommandHistoryPanel({
    required this.i18n,
    required this.loading,
    required this.entries,
    required this.errorMessage,
  });

  final SwitchHostsI18n i18n;
  final bool loading;
  final List<CommandRunResult> entries;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.leftPanelBg,
        border: Border.all(color: colors.border1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SizedBox(
        height: 160,
        child: loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : errorMessage != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    errorMessage ?? '',
                    style: TextStyle(fontSize: 12, color: colors.editorError),
                  ),
                ),
              )
            : entries.isEmpty
            ? Center(
                child: Text(
                  i18n.trans('no_record'),
                  style: TextStyle(fontSize: 12, color: colors.fontWeak),
                ),
              )
            : ListView.builder(
                key: const Key('pref_cmd_history_list'),
                primary: false,
                padding: const EdgeInsets.all(8),
                itemCount: entries.length,
                itemBuilder: (BuildContext context, int index) {
                  final entry = entries[entries.length - 1 - index];
                  return _CommandHistoryItem(entry: entry, i18n: i18n);
                },
              ),
      ),
    );
  }
}

final class _CommandHistoryItem extends StatelessWidget {
  const _CommandHistoryItem({required this.entry, required this.i18n});

  final CommandRunResult entry;
  final SwitchHostsI18n i18n;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final badgeColor = entry.success ? colors.switchOn : colors.editorError;
    final badgeText = entry.success
        ? i18n.trans('success')
        : i18n.trans('fail');
    final stdoutText = entry.stdout.trimRight();
    final stderrText = entry.stderr.trimRight();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.mainBg,
          border: Border.all(color: colors.border1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _formatCommandTimestamp(entry.addedAtMs),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: colors.fontWeak),
                    ),
                  ),
                ],
              ),
              if (stdoutText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                SelectableText(
                  stdoutText,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: colors.fontColor,
                  ),
                ),
              ],
              if (stderrText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                SelectableText(
                  stderrText,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: colors.editorError,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
