import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../../data/history/history_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../editor/hosts_span_builder.dart';
import '../shell/status_bar.dart';
import '../state/switch_hosts_controller.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

const List<int> kHistoryLimitChoices = <int>[10, 20, 50, 100, 200, 500, 0];

typedef _HistoryHeaderSlice = ({SwitchHostsI18n i18n, int historyLimit});

Future<void> showHistoryDrawerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) => const HistoryDrawerDialog(),
  );
}

String _resolveHistoryTitle(SwitchHostsI18n i18n) {
  final primary = i18n.trans('hosts_history');
  if (primary.isNotEmpty) return primary;
  final fallback = i18n.trans('system_hosts_history');
  return fallback.isNotEmpty ? fallback : 'History';
}

String _formatTimestamp(int addedAtMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(addedAtMs);
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm:$ss';
}

int _countLines(String content) =>
    content.isEmpty ? 1 : content.split('\n').length;

final class HistoryDrawerDialog extends StatefulWidget {
  const HistoryDrawerDialog({super.key});

  @override
  State<HistoryDrawerDialog> createState() => _HistoryDrawerDialogState();
}

final class _HistoryDrawerDialogState extends State<HistoryDrawerDialog> {
  final CodeLineEditingController _previewController =
      CodeLineEditingController(
        codeLines: CodeLines.fromText(''),
        spanBuilder: hostsCodeLineSpanBuilder,
      );

  bool _initialized = false;
  bool _loading = true;
  bool _busy = false;
  SwitchHostsController? _controller;
  List<HostsHistoryEntry> _entries = const <HostsHistoryEntry>[];
  HistoryId? _selectedId;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = SwitchHostsScope.read(context);
    _controller = controller;
    if (!_initialized) {
      _initialized = true;
      unawaited(_loadHistory(controller));
    }
  }

  @override
  void dispose() {
    _previewController.dispose();
    super.dispose();
  }

  HostsHistoryEntry? get _selectedEntry {
    final selectedId = _selectedId;
    if (selectedId == null) return null;
    for (final entry in _entries) {
      if (entry.id == selectedId) return entry;
    }
    return null;
  }

  void _syncPreview(HostsHistoryEntry? entry) {
    final nextText = entry?.content ?? '';
    if (_previewController.text != nextText) {
      _previewController.text = nextText;
    }
  }

  Future<void> _loadHistory(
    SwitchHostsController controller, {
    HistoryId? preferId,
  }) async {
    final result = await controller.historyService.getHistoryList();
    if (!mounted) return;

    switch (result) {
      case Err<List<HostsHistoryEntry>, StorageError>(:final error):
        setState(() {
          _loading = false;
          _errorMessage = error.message;
        });
      case Ok<List<HostsHistoryEntry>, StorageError>(:final value):
        HostsHistoryEntry? nextSelected;
        final targetId = preferId ?? _selectedId;
        if (targetId != null) {
          for (final entry in value) {
            if (entry.id == targetId) {
              nextSelected = entry;
              break;
            }
          }
        }
        nextSelected ??= value.isEmpty ? null : value.first;
        setState(() {
          _loading = false;
          _errorMessage = null;
          _entries = value;
          _selectedId = nextSelected?.id;
        });
        _syncPreview(nextSelected);
    }
  }

  void _handleSelectEntry(HostsHistoryEntry entry) {
    if (_selectedId == entry.id) return;
    setState(() {
      _selectedId = entry.id;
    });
    _syncPreview(entry);
  }

  Future<void> _handleDeleteEntry(HistoryId id) async {
    final controller = _controller;
    if (controller == null || _busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    final deleteResult = await controller.historyService.deleteHistory(id);
    if (!mounted) return;
    switch (deleteResult) {
      case Err<void, StorageError>(:final error):
        setState(() {
          _busy = false;
          _errorMessage = error.message;
        });
      case Ok<void, StorageError>():
        final nextPreferId = _selectedId == id ? null : _selectedId;
        await _loadHistory(controller, preferId: nextPreferId);
        if (!mounted) return;
        setState(() {
          _busy = false;
        });
    }
  }

  Future<void> _handleClearHistory() async {
    final controller = _controller;
    if (controller == null || _busy || _entries.isEmpty) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    final clearResult = await controller.historyService.clearHistory();
    if (!mounted) return;
    switch (clearResult) {
      case Err<void, StorageError>(:final error):
        setState(() {
          _busy = false;
          _errorMessage = error.message;
        });
      case Ok<void, StorageError>():
        setState(() {
          _busy = false;
          _entries = const <HostsHistoryEntry>[];
          _selectedId = null;
        });
        _syncPreview(null);
    }
  }

  Future<void> _handleRestoreSelected() async {
    final controller = _controller;
    final selected = _selectedEntry;
    if (controller == null || selected == null || _busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    final ok = await controller.applyHistorySnapshot(selected);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _errorMessage = controller.state.errorMessage;
    });
  }

  void _handleClose() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final selected = _selectedEntry;
    final errorMessage = _errorMessage;

    return Dialog(
      key: const Key('history_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      backgroundColor: colors.mainBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.border1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 560,
          maxWidth: 760,
          maxHeight: 520,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _HistoryHeader(onClose: _handleClose),
            if (errorMessage != null && errorMessage.isNotEmpty)
              _HistoryErrorBanner(message: errorMessage),
            Expanded(
              child: _loading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _entries.isEmpty
                  ? const _HistoryEmptyNotice()
                  : _HistoryContentPane(
                      previewController: _previewController,
                      entries: _entries,
                      selectedId: _selectedId,
                      busy: _busy,
                      onSelect: _handleSelectEntry,
                      onDelete: (HistoryId id) =>
                          unawaited(_handleDeleteEntry(id)),
                    ),
            ),
            _HistoryFooter(
              canClear: _entries.isNotEmpty && !_busy,
              canRestore: selected != null && !_busy,
              onClear: () => unawaited(_handleClearHistory()),
              onRestore: () => unawaited(_handleRestoreSelected()),
            ),
          ],
        ),
      ),
    );
  }
}

final class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<_HistoryHeaderSlice>(
      selector: (SwitchHostsState state) => (
        i18n: state.i18n,
        historyLimit: state.configs.historyLimit,
      ),
      builder: (
        BuildContext context,
        _HistoryHeaderSlice slice,
        Widget? child,
      ) {
        final i18n = slice.i18n;
        final title = _resolveHistoryTitle(i18n);
        final closeLabel = i18n.trans('close');
        final dropdownValue =
            kHistoryLimitChoices.contains(slice.historyLimit)
            ? slice.historyLimit
            : kDefaultHostsHistoryLimit;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.topBarBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            border: Border(bottom: BorderSide(color: colors.border1)),
          ),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, right: 10),
              child: Row(
                children: <Widget>[
                  Icon(Icons.history, size: 18, color: colors.fontColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.fontColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.mainBg,
                      border: Border.all(color: colors.border0),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const Key('history_limit_dropdown'),
                          value: dropdownValue,
                          isDense: true,
                          dropdownColor: colors.mainBg,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.fontColor,
                          ),
                          items: <DropdownMenuItem<int>>[
                            for (final choice in kHistoryLimitChoices)
                              DropdownMenuItem<int>(
                                value: choice,
                                child: Text(
                                  choice == 0 ? 'Unlimited' : '$choice',
                                ),
                              ),
                          ],
                          onChanged: (int? value) {
                            if (value == null) return;
                            unawaited(
                              SwitchHostsScope.read(context).updateConfigs(
                                (AppConfigs c) =>
                                    c.copyWith(historyLimit: value),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: closeLabel.isEmpty ? 'Close' : closeLabel,
                    child: IconButton(
                      key: const Key('history_close_button'),
                      onPressed: onClose,
                      icon: const Icon(Icons.close),
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      color: colors.fontWeak,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

final class _HistoryErrorBanner extends StatelessWidget {
  const _HistoryErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.editorError.withValues(alpha: 0.1),
        border: Border(bottom: BorderSide(color: colors.border1)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: colors.editorError),
        ),
      ),
    );
  }
}

final class _HistoryEmptyNotice extends StatelessWidget {
  const _HistoryEmptyNotice();

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<String>(
      selector: (SwitchHostsState state) => state.i18n.trans('no_record'),
      builder: (BuildContext context, String label, Widget? child) {
        return Center(
          child: Text(
            label.isEmpty ? 'No record' : label,
            key: const Key('history_empty_notice'),
            style: TextStyle(fontSize: 13, color: colors.fontWeak),
          ),
        );
      },
    );
  }
}

final class _HistoryContentPane extends StatelessWidget {
  const _HistoryContentPane({
    required this.previewController,
    required this.entries,
    required this.selectedId,
    required this.busy,
    required this.onSelect,
    required this.onDelete,
  });

  final CodeLineEditingController previewController;
  final List<HostsHistoryEntry> entries;
  final HistoryId? selectedId;
  final bool busy;
  final ValueChanged<HostsHistoryEntry> onSelect;
  final ValueChanged<HistoryId> onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: ColoredBox(
            color: colors.editorReadOnlyBg,
            child: CodeEditor(
              key: const Key('history_preview_editor'),
              controller: previewController,
              readOnly: true,
              showCursorWhenReadOnly: false,
              wordWrap: false,
              style: CodeEditorStyle(
                fontSize: 13,
                fontFamily: 'monospace',
                fontHeight: 1.45,
                textColor: colors.editorText,
                backgroundColor: colors.editorReadOnlyBg,
                selectionColor: colors.selectedBg,
                cursorColor: colors.primary,
              ),
              indicatorBuilder: (
                BuildContext context,
                CodeLineEditingController editingController,
                CodeChunkController chunkController,
                CodeIndicatorValueNotifier notifier,
              ) {
                return _HistoryLineNumberGutter(
                  controller: editingController,
                  notifier: notifier,
                );
              },
              leadingDivider: VerticalDivider(
                width: 1,
                thickness: 1,
                color: colors.border1,
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.leftPanelBg,
            border: Border(left: BorderSide(color: colors.border1)),
          ),
          child: SizedBox(
            width: 240,
            child: ListView.builder(
              key: const Key('history_list'),
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: entries.length,
              itemBuilder: (BuildContext context, int index) {
                final entry = entries[index];
                return _HistoryEntryTile(
                  key: ValueKey<String>(entry.id.value),
                  entry: entry,
                  selected: entry.id == selectedId,
                  busy: busy,
                  onTap: () => onSelect(entry),
                  onDelete: () => onDelete(entry.id),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

final class _HistoryLineNumberGutter extends StatelessWidget {
  const _HistoryLineNumberGutter({
    required this.controller,
    required this.notifier,
  });

  final CodeLineEditingController controller;
  final CodeIndicatorValueNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return ColoredBox(
      color: colors.editorGutterBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: <Widget>[
            DefaultCodeLineNumber(
              controller: controller,
              notifier: notifier,
              textStyle: TextStyle(
                color: colors.editorLineNumber,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
              focusedTextStyle: TextStyle(
                color: colors.fontColor,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _HistoryEntryTile extends StatelessWidget {
  const _HistoryEntryTile({
    required this.entry,
    required this.selected,
    required this.busy,
    required this.onTap,
    required this.onDelete,
    super.key,
  });

  final HostsHistoryEntry entry;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final idValue = entry.id.value;
    final lineCount = _countLines(entry.content);
    final sizeText = formatByteSize(utf8.encode(entry.content).length);

    return SwitchHostsSelector<SwitchHostsI18n>(
      selector: (SwitchHostsState state) => state.i18n,
      builder: (BuildContext context, SwitchHostsI18n i18n, Widget? child) {
        final rawLineWord = lineCount > 1
            ? i18n.trans('lines')
            : i18n.trans('line');
        final lineWord = rawLineWord.isEmpty
            ? (lineCount > 1 ? 'lines' : 'line')
            : rawLineWord;
        final rawDeleteTooltip = i18n.trans('delete');
        final deleteTooltip = rawDeleteTooltip.isEmpty
            ? 'Delete'
            : rawDeleteTooltip;

        return Material(
          color: selected ? colors.selectedBg : Colors.transparent,
          child: InkWell(
            key: Key('history_entry_$idValue'),
            hoverColor: colors.hoverBg,
            onTap: onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.border1)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _formatTimestamp(entry.addedAtMs),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: colors.fontColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$lineCount $lineWord · $sizeText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.fontWeak,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: deleteTooltip,
                      child: IconButton(
                        key: Key('history_delete_$idValue'),
                        onPressed: busy ? null : onDelete,
                        icon: const Icon(Icons.delete_outline),
                        iconSize: 16,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 26,
                          height: 26,
                        ),
                        color: colors.editorError,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

final class _HistoryFooter extends StatelessWidget {
  const _HistoryFooter({
    required this.canClear,
    required this.canRestore,
    required this.onClear,
    required this.onRestore,
  });

  final bool canClear;
  final bool canRestore;
  final VoidCallback onClear;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<SwitchHostsI18n>(
      selector: (SwitchHostsState state) => state.i18n,
      builder: (BuildContext context, SwitchHostsI18n i18n, Widget? child) {
        final rawClear = i18n.trans('clear_history');
        final clearLabel = rawClear.isEmpty ? 'Clear history' : rawClear;
        final rawRestore = i18n.trans('trashcan_restore');
        final restoreLabel = rawRestore.isEmpty ? 'Restore' : rawRestore;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.topBarBg,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(10),
            ),
            border: Border(top: BorderSide(color: colors.border1)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                TextButton.icon(
                  key: const Key('history_clear_button'),
                  onPressed: canClear ? onClear : null,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: Text(clearLabel),
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('history_restore_button'),
                  onPressed: canRestore ? onRestore : null,
                  icon: const Icon(Icons.restore_outlined, size: 16),
                  label: Text(restoreLabel),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
