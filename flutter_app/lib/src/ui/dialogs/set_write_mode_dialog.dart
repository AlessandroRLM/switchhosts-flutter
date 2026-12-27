import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

Future<WriteMode?> showSetWriteModeDialog(
  BuildContext context, {
  HostId? pendingToggleId,
  bool? pendingToggleOn,
}) {
  return showDialog<WriteMode>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) {
      return SetWriteModeDialog(
        pendingToggleId: pendingToggleId,
        pendingToggleOn: pendingToggleOn,
      );
    },
  );
}

final class SetWriteModeDialog extends StatefulWidget {
  const SetWriteModeDialog({
    this.pendingToggleId,
    this.pendingToggleOn,
    super.key,
  });

  final HostId? pendingToggleId;
  final bool? pendingToggleOn;

  @override
  State<SetWriteModeDialog> createState() => _SetWriteModeDialogState();
}

final class _SetWriteModeDialogState extends State<SetWriteModeDialog> {
  bool _initialized = false;
  bool _isSaving = false;
  WriteMode _selectedMode = WriteMode.append;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final controller = SwitchHostsScope.read(context);
      _selectedMode = controller.state.configs.writeMode ?? WriteMode.append;
    }
  }

  void _selectMode(WriteMode mode) {
    if (_isSaving || _selectedMode == mode) return;
    setState(() {
      _selectedMode = mode;
    });
  }

  Future<void> _handleConfirm() async {
    if (_isSaving) return;
    final controller = SwitchHostsScope.read(context);
    final selected = _selectedMode;
    final pendingId = widget.pendingToggleId;
    final pendingOn = widget.pendingToggleOn;

    setState(() {
      _isSaving = true;
    });

    try {
      await controller.setWriteMode(selected);
      if (pendingId != null && pendingOn != null) {
        await controller.toggleHost(pendingId, pendingOn);
      }
      if (!mounted) return;
      Navigator.of(context).pop(selected);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _handleCancel() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<SwitchHostsI18n>(
      selector: (SwitchHostsState state) => state.i18n,
      builder: (BuildContext context, SwitchHostsI18n i18n, Widget? _) {
        final helpText = switch (_selectedMode) {
          WriteMode.append => i18n.trans('write_mode_append_help'),
          WriteMode.overwrite => i18n.trans('write_mode_overwrite_help'),
        };

        return Dialog(
          key: const Key('set_write_mode_dialog'),
          backgroundColor: colors.mainBg,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.border1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 380, maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              i18n.trans('write_mode_set'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.fontColor,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _handleCancel,
                            icon: const Icon(Icons.close),
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 28,
                              height: 28,
                            ),
                            color: colors.fontWeak,
                            tooltip: 'Close',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _WriteModeOptionTile(
                              key: const Key('write_mode_append_option'),
                              label: i18n.trans('append'),
                              selected: _selectedMode == WriteMode.append,
                              onTap: () => _selectMode(WriteMode.append),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _WriteModeOptionTile(
                              key: const Key('write_mode_overwrite_option'),
                              label: i18n.trans('overwrite'),
                              selected: _selectedMode == WriteMode.overwrite,
                              onTap: () => _selectMode(WriteMode.overwrite),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Text(
                          helpText,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.fontWeak,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.border1)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        OutlinedButton(
                          key: const Key('write_mode_cancel_button'),
                          onPressed: _isSaving ? null : _handleCancel,
                          child: Text(i18n.trans('btn_cancel')),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          key: const Key('write_mode_ok_button'),
                          onPressed: _isSaving
                              ? null
                              : () => unawaited(_handleConfirm()),
                          child: Text(i18n.trans('btn_ok')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _WriteModeOptionTile extends StatelessWidget {
  const _WriteModeOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? colors.selectedBg : colors.mainBg,
          border: Border.all(
            color: selected ? colors.primary : colors.border0,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: selected ? colors.primary : colors.fontWeak,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: colors.fontColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
