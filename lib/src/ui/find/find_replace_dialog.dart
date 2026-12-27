import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/storage/storage_error.dart';
import '../../domain/find/find_positions.dart';
import '../../domain/models/result.dart';
import '../../services/find/find.dart';
import '../state/switch_hosts_controller.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

typedef _FindDialogLabels = ({
  String title,
  String findHint,
  String replaceHint,
  String search,
  String replace,
  String replaceAll,
  String regexp,
  String ignoreCase,
  String findHistory,
  String replaceHistory,
  String clearHistory,
  String noRecord,
  String close,
  String readOnly,
  String loading,
  String untitled,
  String local,
  String remote,
});

sealed class _FindListRow {
  const _FindListRow();
}

final class _HostHeaderRow extends _FindListRow {
  const _HostHeaderRow(this.host);

  final FindHostMatch host;
}

final class _MatchItemRow extends _FindListRow {
  const _MatchItemRow({
    required this.host,
    required this.matchIndex,
    required this.position,
  });

  final FindHostMatch host;
  final int matchIndex;
  final FindPosition position;
}

sealed class _FindHistoryAction {
  const _FindHistoryAction();
}

final class _SelectFindHistory extends _FindHistoryAction {
  const _SelectFindHistory(this.entry);

  final FindHistoryEntry entry;
}

final class _ClearFindHistory extends _FindHistoryAction {
  const _ClearFindHistory();
}

sealed class _ReplaceHistoryAction {
  const _ReplaceHistoryAction();
}

final class _SelectReplaceHistory extends _ReplaceHistoryAction {
  const _SelectReplaceHistory(this.entry);

  final ReplaceHistoryEntry entry;
}

final class _ClearReplaceHistory extends _ReplaceHistoryAction {
  const _ClearReplaceHistory();
}

String _label(String value, String fallback) =>
    value.isEmpty ? fallback : value;

List<_FindListRow> _flattenMatches(List<FindHostMatch> matches) {
  final rows = <_FindListRow>[];
  for (final host in matches) {
    rows.add(_HostHeaderRow(host));
    for (var i = 0; i < host.positions.length; i += 1) {
      rows.add(
        _MatchItemRow(
          host: host,
          matchIndex: i,
          position: host.positions[i],
        ),
      );
    }
  }
  return rows;
}

Future<void> showFindReplaceDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => const FindReplaceDialog(),
  );
}

final class FindReplaceDialog extends StatefulWidget {
  const FindReplaceDialog({super.key = const Key('find_replace_dialog')});

  @override
  State<FindReplaceDialog> createState() => _FindReplaceDialogState();
}

final class _FindReplaceDialogState extends State<FindReplaceDialog> {
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();
  final FocusNode _replaceFocusNode = FocusNode();

  SwitchHostsController? _controller;
  FindReplaceService? _service;

  bool _isRegExp = false;
  bool _isIgnoreCase = true;
  bool _isSearching = false;
  bool _isReplacing = false;
  bool _hasSearched = false;
  String? _errorMessage;
  int _searchGeneration = 0;

  List<FindHostMatch> _matches = const <FindHostMatch>[];
  List<FindHistoryEntry> _findHistory = const <FindHistoryEntry>[];
  List<ReplaceHistoryEntry> _replaceHistory = const <ReplaceHistoryEntry>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      final controller = SwitchHostsScope.read(context);
      _controller = controller;
      _service = FindReplaceService(
        paths: controller.storagePaths,
        hostsDataService: controller.hostsDataService,
      );
      unawaited(_loadHistory());
    }
  }

  Future<void> _loadHistory() async {
    final service = _service;
    if (service == null) return;
    final findHistory = await service.getFindHistory();
    final replaceHistory = await service.getReplaceHistory();
    if (!mounted) return;
    setState(() {
      _findHistory = findHistory;
      _replaceHistory = replaceHistory;
    });
  }

  Future<void> _performSearch({bool recordHistory = true}) async {
    final service = _service;
    if (service == null) return;

    final keyword = _findController.text;
    final options = FindOptions(
      isRegExp: _isRegExp,
      isIgnoreCase: _isIgnoreCase,
    );
    final generation = ++_searchGeneration;

    if (keyword.isEmpty) {
      setState(() {
        _isSearching = false;
        _hasSearched = false;
        _errorMessage = null;
        _matches = const <FindHostMatch>[];
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _errorMessage = null;
    });

    final result = await service.findBy(keyword, options);
    if (!mounted || generation != _searchGeneration) return;

    switch (result) {
      case Err<List<FindHostMatch>, String>(:final error):
        setState(() {
          _isSearching = false;
          _hasSearched = true;
          _errorMessage = error;
          _matches = const <FindHostMatch>[];
        });
      case Ok<List<FindHostMatch>, String>(:final value):
        setState(() {
          _isSearching = false;
          _hasSearched = true;
          _errorMessage = null;
          _matches = value;
        });
        if (recordHistory) {
          final updatedHistory = await service.addFindHistory(
            FindHistoryEntry(value: keyword, options: options),
          );
          if (!mounted) return;
          setState(() {
            _findHistory = updatedHistory;
          });
        }
    }
  }

  Future<void> _replaceOne(FindHostMatch host, FindPosition position) async {
    if (!host.isEditable || _isReplacing || _isSearching) return;
    final controller = _controller;
    final service = _service;
    if (controller == null || service == null) return;

    setState(() {
      _isReplacing = true;
      _errorMessage = null;
    });

    final contentRes = await controller.hostsDataService.getContent(
      host.itemId,
    );
    if (!mounted) return;
    final String currentContent;
    switch (contentRes) {
      case Err<String, StorageError>(:final error):
        setState(() {
          _isReplacing = false;
          _errorMessage = error.message;
        });
        return;
      case Ok<String, StorageError>(:final value):
        currentContent = value;
    }

    final replacement = _replaceController.text;
    final updated = replaceMatchAt(currentContent, position, replacement);
    final saved = await controller.updateHostContent(host.itemId, updated);
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _isReplacing = false;
        _errorMessage =
            controller.state.errorMessage ?? 'Failed to update host content.';
      });
      return;
    }

    final updatedReplaceHistory = await service.addReplaceHistory(replacement);
    if (!mounted) return;
    setState(() {
      _isReplacing = false;
      _replaceHistory = updatedReplaceHistory;
    });
    await _performSearch(recordHistory: false);
  }

  Future<void> _replaceAll() async {
    if (_isReplacing || _isSearching) return;
    final controller = _controller;
    final service = _service;
    if (controller == null || service == null) return;

    final editableHosts = <FindHostMatch>[
      for (final host in _matches)
        if (host.isEditable && host.positions.isNotEmpty) host,
    ];
    if (editableHosts.isEmpty) return;

    setState(() {
      _isReplacing = true;
      _errorMessage = null;
    });

    final replacement = _replaceController.text;
    for (final host in editableHosts) {
      final contentRes = await controller.hostsDataService.getContent(
        host.itemId,
      );
      if (!mounted) return;
      final String currentContent;
      switch (contentRes) {
        case Err<String, StorageError>(:final error):
          setState(() {
            _isReplacing = false;
            _errorMessage = error.message;
          });
          return;
        case Ok<String, StorageError>(:final value):
          currentContent = value;
      }

      final updated = replaceAllMatches(
        currentContent,
        host.positions,
        replacement,
      );
      final saved = await controller.updateHostContent(host.itemId, updated);
      if (!mounted) return;
      if (!saved) {
        setState(() {
          _isReplacing = false;
          _errorMessage =
              controller.state.errorMessage ?? 'Failed to update host content.';
        });
        return;
      }
    }

    final updatedReplaceHistory = await service.addReplaceHistory(replacement);
    if (!mounted) return;
    setState(() {
      _isReplacing = false;
      _replaceHistory = updatedReplaceHistory;
    });
    await _performSearch(recordHistory: false);
  }

  Future<void> _selectMatch(FindHostMatch host) async {
    final controller = _controller;
    if (controller == null) return;
    await controller.selectHost(host.itemId);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _toggleRegExp() {
    setState(() {
      _isRegExp = !_isRegExp;
    });
  }

  void _toggleIgnoreCase() {
    setState(() {
      _isIgnoreCase = !_isIgnoreCase;
    });
  }

  Future<void> _handleFindHistoryAction(_FindHistoryAction action) async {
    final service = _service;
    if (service == null) return;
    switch (action) {
      case _SelectFindHistory(:final entry):
        _findController.text = entry.value;
        _findController.selection = TextSelection.collapsed(
          offset: entry.value.length,
        );
        setState(() {
          _isRegExp = entry.options.isRegExp;
          _isIgnoreCase = entry.options.isIgnoreCase;
        });
        await _performSearch(recordHistory: false);
      case _ClearFindHistory():
        await service.clearFindHistory();
        if (!mounted) return;
        setState(() {
          _findHistory = const <FindHistoryEntry>[];
        });
    }
  }

  Future<void> _handleReplaceHistoryAction(_ReplaceHistoryAction action) async {
    final service = _service;
    if (service == null) return;
    switch (action) {
      case _SelectReplaceHistory(:final entry):
        _replaceController.text = entry.value;
        _replaceController.selection = TextSelection.collapsed(
          offset: entry.value.length,
        );
      case _ClearReplaceHistory():
        await service.clearReplaceHistory();
        if (!mounted) return;
        setState(() {
          _replaceHistory = const <ReplaceHistoryEntry>[];
        });
    }
  }

  String _formatSummary(_FindDialogLabels labels) {
    final error = _errorMessage;
    if (error != null) return error;
    if (_isSearching) return labels.loading;
    if (!_hasSearched) return '';
    var totalMatches = 0;
    for (final host in _matches) {
      totalMatches += host.positions.length;
    }
    final hostCount = _matches.length;
    final matchWord = totalMatches == 1 ? 'match' : 'matches';
    final hostWord = hostCount == 1 ? 'host' : 'hosts';
    return '$totalMatches $matchWord in $hostCount $hostWord';
  }

  @override
  void dispose() {
    _findController.dispose();
    _replaceController.dispose();
    _findFocusNode.dispose();
    _replaceFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final hasEditableMatches = _matches.any(
      (FindHostMatch host) => host.isEditable && host.positions.isNotEmpty,
    );
    final rows = _flattenMatches(_matches);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      backgroundColor: colors.mainBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.border0),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 560),
        child: SwitchHostsSelector<_FindDialogLabels>(
          selector: (SwitchHostsState s) => (
            title: _label(
              s.i18n.trans('find_and_replace'),
              'Find and replace',
            ),
            findHint: _label(s.i18n.trans('find'), 'Find'),
            replaceHint: _label(s.i18n.trans('replace'), 'Replace'),
            search: _label(s.i18n.trans('search'), 'Search'),
            replace: _label(s.i18n.trans('replace'), 'Replace'),
            replaceAll: _label(s.i18n.trans('replace_all'), 'Replace all'),
            regexp: _label(s.i18n.trans('regexp'), 'Regular expression'),
            ignoreCase: _label(s.i18n.trans('ignore_case'), 'Ignore case'),
            findHistory: _label(s.i18n.trans('find_history'), 'Find history'),
            replaceHistory: _label(
              s.i18n.trans('replace_history'),
              'Replace history',
            ),
            clearHistory: _label(
              s.i18n.trans('clear_history'),
              'Clear history',
            ),
            noRecord: _label(s.i18n.trans('no_record'), 'No record'),
            close: _label(s.i18n.trans('close'), 'Close'),
            readOnly: _label(s.i18n.trans('read_only'), 'Read only'),
            loading: _label(s.i18n.trans('loading'), 'Loading...'),
            untitled: _label(s.i18n.trans('untitled'), 'Untitled'),
            local: _label(s.i18n.trans('local'), 'Local'),
            remote: _label(s.i18n.trans('remote'), 'Remote'),
          ),
          builder: (
            BuildContext context,
            _FindDialogLabels labels,
            Widget? child,
          ) {
            final summaryText = _formatSummary(labels);
            return Column(
              children: <Widget>[
                _DialogHeaderBar(
                  title: labels.title,
                  closeTooltip: labels.close,
                  onClose: () => Navigator.of(context).pop(),
                ),
                Divider(height: 1, thickness: 1, color: colors.border1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _FindInputRow(
                        controller: _findController,
                        focusNode: _findFocusNode,
                        hintText: labels.findHint,
                        searchLabel: labels.search,
                        historyTooltip: labels.findHistory,
                        clearHistoryLabel: labels.clearHistory,
                        noRecordLabel: labels.noRecord,
                        history: _findHistory,
                        isBusy: _isSearching || _isReplacing,
                        onSubmit: () => unawaited(_performSearch()),
                        onHistoryAction: (_FindHistoryAction action) =>
                            unawaited(_handleFindHistoryAction(action)),
                      ),
                      const SizedBox(height: 8),
                      _ReplaceInputRow(
                        controller: _replaceController,
                        focusNode: _replaceFocusNode,
                        hintText: labels.replaceHint,
                        replaceAllLabel: labels.replaceAll,
                        historyTooltip: labels.replaceHistory,
                        clearHistoryLabel: labels.clearHistory,
                        noRecordLabel: labels.noRecord,
                        history: _replaceHistory,
                        canReplaceAll:
                            hasEditableMatches && !_isSearching && !_isReplacing,
                        onReplaceAll: () => unawaited(_replaceAll()),
                        onHistoryAction: (_ReplaceHistoryAction action) =>
                            unawaited(_handleReplaceHistoryAction(action)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          _OptionToggleChip(
                            key: const Key('find_regexp_toggle'),
                            label: labels.regexp,
                            badge: '.*',
                            selected: _isRegExp,
                            onTap: _toggleRegExp,
                          ),
                          const SizedBox(width: 8),
                          _OptionToggleChip(
                            key: const Key('find_ignore_case_toggle'),
                            label: labels.ignoreCase,
                            badge: 'Aa',
                            selected: _isIgnoreCase,
                            onTap: _toggleIgnoreCase,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              summaryText,
                              key: const Key('find_summary_text'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 12,
                                color: _errorMessage != null
                                    ? colors.editorError
                                    : colors.fontWeak,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: colors.border1),
                Expanded(
                  child: _ResultsListView(
                    rows: rows,
                    isSearching: _isSearching,
                    isReplacing: _isReplacing,
                    hasSearched: _hasSearched,
                    replaceLabel: labels.replace,
                    readOnlyLabel: labels.readOnly,
                    untitledLabel: labels.untitled,
                    localLabel: labels.local,
                    remoteLabel: labels.remote,
                    noRecordLabel: labels.noRecord,
                    onSelectMatch: (FindHostMatch host) =>
                        unawaited(_selectMatch(host)),
                    onReplaceMatch: (
                      FindHostMatch host,
                      FindPosition position,
                    ) =>
                        unawaited(_replaceOne(host, position)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

final class _DialogHeaderBar extends StatelessWidget {
  const _DialogHeaderBar({
    required this.title,
    required this.closeTooltip,
    required this.onClose,
  });

  final String title;
  final String closeTooltip;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.topBarBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Icon(Icons.find_replace, size: 18, color: colors.fontColor),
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
            IconButton(
              key: const Key('find_close_button'),
              tooltip: closeTooltip,
              onPressed: onClose,
              icon: Icon(Icons.close, size: 18, color: colors.fontColor),
            ),
          ],
        ),
      ),
    );
  }
}

final class _FindInputRow extends StatelessWidget {
  const _FindInputRow({
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.searchLabel,
    required this.historyTooltip,
    required this.clearHistoryLabel,
    required this.noRecordLabel,
    required this.history,
    required this.isBusy,
    required this.onSubmit,
    required this.onHistoryAction,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final String searchLabel;
  final String historyTooltip;
  final String clearHistoryLabel;
  final String noRecordLabel;
  final List<FindHistoryEntry> history;
  final bool isBusy;
  final VoidCallback onSubmit;
  final void Function(_FindHistoryAction action) onHistoryAction;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: TextField(
            key: const Key('find_keyword_field'),
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
            style: TextStyle(fontSize: 13, color: colors.fontColor),
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18, color: colors.fontWeak),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: colors.border0),
              ),
            ),
            onSubmitted: (String _) => onSubmit(),
          ),
        ),
        const SizedBox(width: 6),
        PopupMenuButton<_FindHistoryAction>(
          key: const Key('find_history_button'),
          tooltip: historyTooltip,
          icon: Icon(Icons.history, size: 18, color: colors.fontColor),
          onSelected: onHistoryAction,
          itemBuilder: (BuildContext context) {
            if (history.isEmpty) {
              return <PopupMenuEntry<_FindHistoryAction>>[
                PopupMenuItem<_FindHistoryAction>(
                  enabled: false,
                  child: Text(noRecordLabel),
                ),
              ];
            }
            return <PopupMenuEntry<_FindHistoryAction>>[
              for (final entry in history.reversed)
                PopupMenuItem<_FindHistoryAction>(
                  value: _SelectFindHistory(entry),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          entry.value.isEmpty ? '(empty)' : entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (entry.options.isRegExp) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          '.*',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (!entry.options.isIgnoreCase) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          'Aa',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              const PopupMenuDivider(),
              PopupMenuItem<_FindHistoryAction>(
                value: const _ClearFindHistory(),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.delete_outline, size: 16),
                    const SizedBox(width: 8),
                    Text(clearHistoryLabel),
                  ],
                ),
              ),
            ];
          },
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 112,
          child: FilledButton(
            key: const Key('find_submit_button'),
            onPressed: isBusy ? null : onSubmit,
            child: Text(searchLabel, maxLines: 1, overflow: TextOverflow.clip),
          ),
        ),
      ],
    );
  }
}

final class _ReplaceInputRow extends StatelessWidget {
  const _ReplaceInputRow({
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.replaceAllLabel,
    required this.historyTooltip,
    required this.clearHistoryLabel,
    required this.noRecordLabel,
    required this.history,
    required this.canReplaceAll,
    required this.onReplaceAll,
    required this.onHistoryAction,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final String replaceAllLabel;
  final String historyTooltip;
  final String clearHistoryLabel;
  final String noRecordLabel;
  final List<ReplaceHistoryEntry> history;
  final bool canReplaceAll;
  final VoidCallback onReplaceAll;
  final void Function(_ReplaceHistoryAction action) onHistoryAction;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: TextField(
            key: const Key('find_replace_field'),
            controller: controller,
            focusNode: focusNode,
            style: TextStyle(fontSize: 13, color: colors.fontColor),
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              prefixIcon: Icon(
                Icons.swap_horiz,
                size: 18,
                color: colors.fontWeak,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: colors.border0),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        PopupMenuButton<_ReplaceHistoryAction>(
          key: const Key('replace_history_button'),
          tooltip: historyTooltip,
          icon: Icon(Icons.history, size: 18, color: colors.fontColor),
          onSelected: onHistoryAction,
          itemBuilder: (BuildContext context) {
            if (history.isEmpty) {
              return <PopupMenuEntry<_ReplaceHistoryAction>>[
                PopupMenuItem<_ReplaceHistoryAction>(
                  enabled: false,
                  child: Text(noRecordLabel),
                ),
              ];
            }
            return <PopupMenuEntry<_ReplaceHistoryAction>>[
              for (final entry in history.reversed)
                PopupMenuItem<_ReplaceHistoryAction>(
                  value: _SelectReplaceHistory(entry),
                  child: Text(
                    entry.value.isEmpty ? '(empty)' : entry.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const PopupMenuDivider(),
              PopupMenuItem<_ReplaceHistoryAction>(
                value: const _ClearReplaceHistory(),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.delete_outline, size: 16),
                    const SizedBox(width: 8),
                    Text(clearHistoryLabel),
                  ],
                ),
              ),
            ];
          },
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 112,
          child: OutlinedButton(
            key: const Key('find_replace_all_button'),
            onPressed: canReplaceAll ? onReplaceAll : null,
            child: Text(
              replaceAllLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

final class _OptionToggleChip extends StatelessWidget {
  const _OptionToggleChip({
    required this.label,
    required this.badge,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final String badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final bgColor = selected
        ? colors.primary.withValues(alpha: 0.14)
        : Colors.transparent;
    final borderColor = selected ? colors.primary : colors.border0;
    final textColor = selected ? colors.primary : colors.fontColor;

    return Tooltip(
      message: label,
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    badge,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, color: textColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _ResultsListView extends StatelessWidget {
  const _ResultsListView({
    required this.rows,
    required this.isSearching,
    required this.isReplacing,
    required this.hasSearched,
    required this.replaceLabel,
    required this.readOnlyLabel,
    required this.untitledLabel,
    required this.localLabel,
    required this.remoteLabel,
    required this.noRecordLabel,
    required this.onSelectMatch,
    required this.onReplaceMatch,
  });

  final List<_FindListRow> rows;
  final bool isSearching;
  final bool isReplacing;
  final bool hasSearched;
  final String replaceLabel;
  final String readOnlyLabel;
  final String untitledLabel;
  final String localLabel;
  final String remoteLabel;
  final String noRecordLabel;
  final void Function(FindHostMatch host) onSelectMatch;
  final void Function(FindHostMatch host, FindPosition position) onReplaceMatch;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    if (isSearching && rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (rows.isEmpty) {
      return Center(
        child: Text(
          hasSearched ? noRecordLabel : '',
          style: TextStyle(fontSize: 13, color: colors.fontWeak),
        ),
      );
    }

    return CustomScrollView(
      slivers: <Widget>[
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (BuildContext context, int index) {
            final row = rows[index];
            return switch (row) {
              final _HostHeaderRow header => _HostHeaderTile(
                host: header.host,
                readOnlyLabel: readOnlyLabel,
                untitledLabel: untitledLabel,
                localLabel: localLabel,
                remoteLabel: remoteLabel,
              ),
              final _MatchItemRow item => _MatchRowTile(
                key: Key(
                  'find_match_${item.host.itemId.value}_${item.matchIndex}',
                ),
                host: item.host,
                matchIndex: item.matchIndex,
                position: item.position,
                replaceLabel: replaceLabel,
                isReplacing: isReplacing,
                onSelect: () => onSelectMatch(item.host),
                onReplace: item.host.isEditable
                    ? () => onReplaceMatch(item.host, item.position)
                    : null,
              ),
            };
          },
        ),
      ],
    );
  }
}

final class _HostHeaderTile extends StatelessWidget {
  const _HostHeaderTile({
    required this.host,
    required this.readOnlyLabel,
    required this.untitledLabel,
    required this.localLabel,
    required this.remoteLabel,
  });

  final FindHostMatch host;
  final String readOnlyLabel;
  final String untitledLabel;
  final String localLabel;
  final String remoteLabel;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final title = host.itemTitle.isEmpty ? untitledLabel : host.itemTitle;
    final typeLabel = host.isEditable ? localLabel : remoteLabel;
    final iconData =
        host.isEditable ? Icons.description_outlined : Icons.public;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.leftPanelBg,
        border: Border(
          top: BorderSide(color: colors.border1),
          bottom: BorderSide(color: colors.border1),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: <Widget>[
            Icon(iconData, size: 15, color: colors.fontColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.fontColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              host.isEditable ? typeLabel : '$typeLabel · $readOnlyLabel',
              style: TextStyle(fontSize: 11, color: colors.fontWeak),
            ),
            const SizedBox(width: 8),
            Text(
              '${host.positions.length}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.fontWeak,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _MatchRowTile extends StatelessWidget {
  const _MatchRowTile({
    required this.host,
    required this.matchIndex,
    required this.position,
    required this.replaceLabel,
    required this.isReplacing,
    required this.onSelect,
    required this.onReplace,
    super.key,
  });

  final FindHostMatch host;
  final int matchIndex;
  final FindPosition position;
  final String replaceLabel;
  final bool isReplacing;
  final VoidCallback onSelect;
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final replaceAction = onReplace;
    return Material(
      color: colors.mainBg,
      child: InkWell(
        onTap: onSelect,
        hoverColor: colors.hoverBg,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border1)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 44,
                  child: Text(
                    '${position.line}',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: colors.editorLineNumber,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        color: colors.editorText,
                      ),
                      children: <InlineSpan>[
                        TextSpan(text: position.before),
                        TextSpan(
                          text: position.match,
                          style: TextStyle(
                            backgroundColor: colors.primary.withValues(
                              alpha: 0.24,
                            ),
                            color: colors.fontColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(text: position.after),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (replaceAction != null) ...<Widget>[
                  const SizedBox(width: 8),
                  TextButton(
                    key: Key(
                      'find_replace_one_${host.itemId.value}_$matchIndex',
                    ),
                    onPressed: isReplacing ? null : replaceAction,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                    ),
                    child: Text(replaceLabel),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
