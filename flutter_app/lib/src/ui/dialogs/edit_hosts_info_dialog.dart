import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/host_item.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'hosts_transfer_selector.dart';

Future<bool?> showEditHostsInfoDialog(
  BuildContext context, {
  HostItem? editingItem,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) {
      return EditHostsInfoDialog(editingItem: editingItem);
    },
  );
}

enum _HostTypeOption {
  local('local'),
  remote('remote'),
  group('group'),
  folder('folder');

  const _HostTypeOption(this.idPrefix);

  final String idPrefix;

  static _HostTypeOption fromItem(HostItem item) => switch (item) {
    LocalHostItem() => _HostTypeOption.local,
    RemoteHostItem() => _HostTypeOption.remote,
    GroupHostItem() => _HostTypeOption.group,
    FolderHostItem() => _HostTypeOption.folder,
  };

  Key get buttonKey => switch (this) {
    _HostTypeOption.local => const Key('host_type_local'),
    _HostTypeOption.remote => const Key('host_type_remote'),
    _HostTypeOption.group => const Key('host_type_group'),
    _HostTypeOption.folder => const Key('host_type_folder'),
  };

  IconData get iconData => switch (this) {
    _HostTypeOption.local => Icons.description_outlined,
    _HostTypeOption.remote => Icons.cloud_outlined,
    _HostTypeOption.group => Icons.layers_outlined,
    _HostTypeOption.folder => Icons.folder_outlined,
  };

  String label(SwitchHostsI18n i18n) => switch (this) {
    _HostTypeOption.local => i18n.trans('local'),
    _HostTypeOption.remote => i18n.trans('remote'),
    _HostTypeOption.group => i18n.trans('group'),
    _HostTypeOption.folder => i18n.trans('folder'),
  };
}

const List<int> _kRefreshIntervalSeconds = <int>[
  0,
  60,
  300,
  900,
  3600,
  86400,
  604800,
];

String _refreshIntervalLabel(SwitchHostsI18n i18n, int seconds) =>
    switch (seconds) {
      0 => i18n.trans('never'),
      60 => '1 ${i18n.trans('minute')}',
      300 => '5 ${i18n.trans('minutes')}',
      900 => '15 ${i18n.trans('minutes')}',
      3600 => '1 ${i18n.trans('hour')}',
      86400 => '24 ${i18n.trans('hours')}',
      604800 => '7 ${i18n.trans('days')}',
      _ => '$seconds s',
    };

Key _folderModeKey(FolderMode mode) => switch (mode) {
  FolderMode.inherit => const Key('folder_mode_default'),
  FolderMode.single => const Key('folder_mode_single'),
  FolderMode.multiple => const Key('folder_mode_multiple'),
};

String _folderModeLabel(SwitchHostsI18n i18n, FolderMode mode) =>
    switch (mode) {
      FolderMode.inherit => i18n.trans('choice_mode_default'),
      FolderMode.single => i18n.trans('choice_mode_single'),
      FolderMode.multiple => i18n.trans('choice_mode_multiple'),
    };

final class EditHostsInfoDialog extends StatefulWidget {
  const EditHostsInfoDialog({this.editingItem, super.key});

  final HostItem? editingItem;

  @override
  State<EditHostsInfoDialog> createState() => _EditHostsInfoDialogState();
}

final class _EditHostsInfoDialogState extends State<EditHostsInfoDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();

  _HostTypeOption _selectedType = _HostTypeOption.local;
  int _refreshInterval = 0;
  String? _lastRefresh;
  int? _lastRefreshMs;
  List<HostId> _selectedInclude = const <HostId>[];
  FolderMode _folderMode = FolderMode.inherit;
  bool _isRefreshing = false;
  bool _isSaving = false;
  String? _urlError;

  bool get _isEdit => widget.editingItem != null;

  @override
  void initState() {
    super.initState();
    final item = widget.editingItem;
    if (item != null) {
      _titleController.text = item.title ?? '';
      _selectedType = _HostTypeOption.fromItem(item);
      switch (item) {
        case LocalHostItem():
          break;
        case RemoteHostItem(
          :final url,
          :final refreshInterval,
          :final lastRefresh,
          :final lastRefreshMs,
        ):
          _urlController.text = url ?? '';
          final interval = refreshInterval ?? 0;
          _refreshInterval = _kRefreshIntervalSeconds.contains(interval)
              ? interval
              : 0;
          _lastRefresh = lastRefresh;
          _lastRefreshMs = lastRefreshMs;
        case GroupHostItem(:final include):
          _selectedInclude = List<HostId>.unmodifiable(include);
        case FolderHostItem(:final folderMode):
          _folderMode = folderMode ?? FolderMode.inherit;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _selectType(_HostTypeOption option) {
    if (_isEdit || _selectedType == option) return;
    setState(() {
      _selectedType = option;
      _urlError = null;
    });
  }

  void _onUrlChanged(String _) {
    if (_urlError != null) {
      setState(() {
        _urlError = null;
      });
    }
  }

  Future<void> _handleRefreshNow() async {
    final item = widget.editingItem;
    if (item is! RemoteHostItem || _isRefreshing) return;
    final controller = SwitchHostsScope.read(context);
    setState(() {
      _isRefreshing = true;
    });
    try {
      await controller.refreshRemoteHost(item.id);
      if (!mounted) return;
      final refreshed = findItemById(controller.state.hostsList, item.id);
      if (refreshed is RemoteHostItem) {
        setState(() {
          _lastRefresh = refreshed.lastRefresh;
          _lastRefreshMs = refreshed.lastRefreshMs;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _handleDelete() async {
    final item = widget.editingItem;
    if (item == null || _isSaving) return;
    final controller = SwitchHostsScope.read(context);
    setState(() {
      _isSaving = true;
    });
    try {
      await controller.moveToTrashcan(item.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final trimmedTitle = _titleController.text.trim();
    final trimmedUrl = _urlController.text.trim();

    if (_selectedType == _HostTypeOption.remote && trimmedUrl.isEmpty) {
      setState(() {
        _urlError = 'URL is required.';
      });
      return;
    }

    final controller = SwitchHostsScope.read(context);
    setState(() {
      _isSaving = true;
      _urlError = null;
    });

    try {
      final existing = widget.editingItem;
      if (existing == null) {
        final newId = controller.generateHostId(_selectedType.idPrefix);
        final HostItem newItem = switch (_selectedType) {
          _HostTypeOption.local => LocalHostItem(
            id: newId,
            title: trimmedTitle,
            on: false,
          ),
          _HostTypeOption.remote => RemoteHostItem(
            id: newId,
            title: trimmedTitle,
            on: false,
            url: trimmedUrl,
            refreshInterval: _refreshInterval,
          ),
          _HostTypeOption.group => GroupHostItem(
            id: newId,
            title: trimmedTitle,
            on: false,
            include: _selectedInclude,
          ),
          _HostTypeOption.folder => FolderHostItem(
            id: newId,
            title: trimmedTitle,
            on: false,
            folderMode: _folderMode,
            folderOpen: true,
          ),
        };
        final created = await controller.createHostItem(newItem);
        if (!mounted) return;
        if (created != null) {
          Navigator.of(context).pop(true);
        }
      } else {
        final HostItem updatedItem = switch (existing) {
          final LocalHostItem local => local.copyWith(title: trimmedTitle),
          final RemoteHostItem remote => remote.copyWith(
            title: trimmedTitle,
            url: trimmedUrl,
            refreshInterval: _refreshInterval,
            lastRefresh: _lastRefresh,
            lastRefreshMs: _lastRefreshMs,
          ),
          final GroupHostItem group => group.copyWith(
            title: trimmedTitle,
            include: _selectedInclude,
          ),
          final FolderHostItem folder => folder.copyWith(
            title: trimmedTitle,
            folderMode: _folderMode,
          ),
        };
        final saved = await controller.updateHostItem(updatedItem);
        if (!mounted) return;
        if (saved) {
          Navigator.of(context).pop(true);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _handleCancel() {
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<SwitchHostsI18n>(
      selector: (SwitchHostsState state) => state.i18n,
      builder: (BuildContext context, SwitchHostsI18n i18n, Widget? _) {
        final dialogTitle = _isEdit
            ? i18n.trans('hosts_edit')
            : i18n.trans('hosts_add');

        return Dialog(
          key: const Key('edit_hosts_info_dialog'),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 16,
          ),
          backgroundColor: colors.mainBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.border1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 460,
              maxWidth: 620,
              maxHeight: 680,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _DialogHeader(
                  title: dialogTitle,
                  icon: _isEdit ? Icons.edit_outlined : Icons.add_box_outlined,
                  onClose: _handleCancel,
                ),
                Flexible(
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _SectionLabel(text: i18n.trans('hosts_type')),
                        const SizedBox(height: 6),
                        _HostTypeSelectorRow(
                          selectedType: _selectedType,
                          locked: _isEdit,
                          i18n: i18n,
                          onSelect: _selectType,
                        ),
                        const SizedBox(height: 12),
                        _SectionLabel(text: i18n.trans('hosts_title')),
                        const SizedBox(height: 6),
                        TextField(
                          key: const Key('edit_host_title_field'),
                          controller: _titleController,
                          autofocus: true,
                          maxLength: 50,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => unawaited(_handleSave()),
                          decoration: InputDecoration(
                            counterText: '',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(color: colors.border0),
                            ),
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
                        if (_selectedType == _HostTypeOption.remote) ...<Widget>[
                          const SizedBox(height: 16),
                          _RemoteFieldsSection(
                            i18n: i18n,
                            urlController: _urlController,
                            urlError: _urlError,
                            refreshInterval: _refreshInterval,
                            isEdit: _isEdit,
                            lastRefresh: _lastRefresh,
                            isRefreshing: _isRefreshing,
                            onUrlChanged: _onUrlChanged,
                            onIntervalChanged: (int value) {
                              setState(() {
                                _refreshInterval = value;
                              });
                            },
                            onRefreshNow: () => unawaited(_handleRefreshNow()),
                            onSubmit: () => unawaited(_handleSave()),
                          ),
                        ],
                        if (_selectedType == _HostTypeOption.group) ...<Widget>[
                          const SizedBox(height: 12),
                          _GroupFieldsSection(
                            i18n: i18n,
                            selectedIds: _selectedInclude,
                            onChanged: (List<HostId> nextIds) {
                              setState(() {
                                _selectedInclude = nextIds;
                              });
                            },
                          ),
                        ],
                        if (_selectedType == _HostTypeOption.folder) ...<Widget>[
                          const SizedBox(height: 16),
                          _FolderFieldsSection(
                            i18n: i18n,
                            selectedMode: _folderMode,
                            onSelectMode: (FolderMode mode) {
                              setState(() {
                                _folderMode = mode;
                              });
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _EditDialogFooter(
                  i18n: i18n,
                  isEdit: _isEdit,
                  isBusy: _isSaving,
                  onDelete: () => unawaited(_handleDelete()),
                  onCancel: _handleCancel,
                  onSave: () => unawaited(_handleSave()),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _DialogHeader extends StatelessWidget {
  const _DialogHeader({
    required this.title,
    required this.icon,
    required this.onClose,
  });

  final String title;
  final IconData icon;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border1)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: colors.fontColor),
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
              onPressed: onClose,
              icon: const Icon(Icons.close),
              iconSize: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              color: colors.fontWeak,
              tooltip: 'Close',
            ),
          ],
        ),
      ),
    );
  }
}

final class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: colors.fontColor,
      ),
    );
  }
}

final class _HostTypeSelectorRow extends StatelessWidget {
  const _HostTypeSelectorRow({
    required this.selectedType,
    required this.locked,
    required this.i18n,
    required this.onSelect,
  });

  final _HostTypeOption selectedType;
  final bool locked;
  final SwitchHostsI18n i18n;
  final ValueChanged<_HostTypeOption> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final option in _HostTypeOption.values)
          ChoiceChip(
            key: option.buttonKey,
            selected: selectedType == option,
            showCheckmark: false,
            onSelected: locked ? null : (_) => onSelect(option),
            avatar: Icon(
              option.iconData,
              size: 16,
              color: selectedType == option ? colors.primary : colors.fontWeak,
            ),
            label: Text(option.label(i18n)),
            selectedColor: colors.selectedBg,
            backgroundColor: colors.mainBg,
            disabledColor: selectedType == option
                ? colors.selectedBg
                : colors.hoverBg,
            side: BorderSide(
              color: selectedType == option ? colors.primary : colors.border0,
            ),
            labelStyle: TextStyle(
              fontSize: 13,
              color: selectedType == option ? colors.fontColor : colors.fontWeak,
              fontWeight: selectedType == option
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
      ],
    );
  }
}

final class _RemoteFieldsSection extends StatelessWidget {
  const _RemoteFieldsSection({
    required this.i18n,
    required this.urlController,
    required this.urlError,
    required this.refreshInterval,
    required this.isEdit,
    required this.lastRefresh,
    required this.isRefreshing,
    required this.onUrlChanged,
    required this.onIntervalChanged,
    required this.onRefreshNow,
    required this.onSubmit,
  });

  final SwitchHostsI18n i18n;
  final TextEditingController urlController;
  final String? urlError;
  final int refreshInterval;
  final bool isEdit;
  final String? lastRefresh;
  final bool isRefreshing;
  final ValueChanged<String> onUrlChanged;
  final ValueChanged<int> onIntervalChanged;
  final VoidCallback onRefreshNow;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SectionLabel(text: 'URL'),
        const SizedBox(height: 8),
        TextField(
          key: const Key('edit_host_url_field'),
          controller: urlController,
          onChanged: onUrlChanged,
          onSubmitted: (_) => onSubmit(),
          decoration: InputDecoration(
            hintText: i18n.trans('url_placeholder'),
            errorText: urlError,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: colors.border0),
            ),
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
        const SizedBox(height: 16),
        _SectionLabel(text: i18n.trans('auto_refresh')),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.mainBg,
              border: Border.all(color: colors.border0),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: const Key('edit_host_refresh_interval_dropdown'),
                  value: refreshInterval,
                  isDense: true,
                  dropdownColor: colors.mainBg,
                  style: TextStyle(fontSize: 13, color: colors.fontColor),
                  items: <DropdownMenuItem<int>>[
                    for (final seconds in _kRefreshIntervalSeconds)
                      DropdownMenuItem<int>(
                        value: seconds,
                        child: Text(_refreshIntervalLabel(i18n, seconds)),
                      ),
                  ],
                  onChanged: (int? value) {
                    if (value != null) {
                      onIntervalChanged(value);
                    }
                  },
                ),
              ),
            ),
          ),
        ),
        if (isEdit) ...<Widget>[
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${i18n.trans('last_refresh')}${lastRefresh ?? 'N/A'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: colors.fontWeak),
                ),
              ),
              TextButton.icon(
                key: const Key('edit_host_refresh_now_button'),
                onPressed: isRefreshing ? null : onRefreshNow,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(i18n.trans('refresh')),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

final class _GroupFieldsSection extends StatelessWidget {
  const _GroupFieldsSection({
    required this.i18n,
    required this.selectedIds,
    required this.onChanged,
  });

  final SwitchHostsI18n i18n;
  final List<HostId> selectedIds;
  final ValueChanged<List<HostId>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionLabel(text: i18n.trans('content')),
        const SizedBox(height: 8),
        SwitchHostsSelector<List<HostItem>>(
          selector: (SwitchHostsState state) => state.hostsList,
          builder: (BuildContext context, List<HostItem> hostsList, Widget? _) {
            final available = <HostItem>[
              for (final item in flattenHosts(hostsList))
                if (item is LocalHostItem || item is RemoteHostItem) item,
            ];
            return HostsTransferSelector(
              availableItems: available,
              selectedIds: selectedIds,
              onChanged: onChanged,
              availableTitle: i18n.trans('choices'),
              chosenTitle: i18n.trans('selected'),
              untitledLabel: i18n.trans('untitled'),
            );
          },
        ),
      ],
    );
  }
}

final class _FolderFieldsSection extends StatelessWidget {
  const _FolderFieldsSection({
    required this.i18n,
    required this.selectedMode,
    required this.onSelectMode,
  });

  final SwitchHostsI18n i18n;
  final FolderMode selectedMode;
  final ValueChanged<FolderMode> onSelectMode;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionLabel(text: i18n.trans('choice_mode')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            for (final mode in FolderMode.values)
              InkWell(
                key: _folderModeKey(mode),
                onTap: () => onSelectMode(mode),
                borderRadius: BorderRadius.circular(6),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selectedMode == mode
                        ? colors.selectedBg
                        : colors.mainBg,
                    border: Border.all(
                      color: selectedMode == mode
                          ? colors.primary
                          : colors.border0,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          selectedMode == mode
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 16,
                          color: selectedMode == mode
                              ? colors.primary
                              : colors.fontWeak,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _folderModeLabel(i18n, mode),
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.fontColor,
                            fontWeight: selectedMode == mode
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

final class _EditDialogFooter extends StatelessWidget {
  const _EditDialogFooter({
    required this.i18n,
    required this.isEdit,
    required this.isBusy,
    required this.onDelete,
    required this.onCancel,
    required this.onSave,
  });

  final SwitchHostsI18n i18n;
  final bool isEdit;
  final bool isBusy;
  final VoidCallback onDelete;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border1)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          children: <Widget>[
            if (isEdit)
              OutlinedButton.icon(
                key: const Key('edit_host_delete_button'),
                onPressed: isBusy ? null : onDelete,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: Text(i18n.trans('move_to_trashcan')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.editorError,
                  side: BorderSide(color: colors.editorError),
                ),
              ),
            const Spacer(),
            OutlinedButton(
              key: const Key('edit_host_cancel_button'),
              onPressed: isBusy ? null : onCancel,
              child: Text(i18n.trans('btn_cancel')),
            ),
            const SizedBox(width: 12),
            FilledButton(
              key: const Key('edit_host_save_button'),
              onPressed: isBusy ? null : onSave,
              child: Text(i18n.trans('btn_ok')),
            ),
          ],
        ),
      ),
    );
  }
}
