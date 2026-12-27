import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../left_panel/host_switch_button.dart';
import '../left_panel/host_type_icon.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

typedef _TopBarSlice = ({
  bool leftPanelVisible,
  bool isReadOnly,
  AppThemeMode themeMode,
  SelectedTarget selectedTarget,
  HostItem? selectedHostItem,
  TrashcanEntry? selectedTrashcanEntry,
  String systemHostsLabel,
  String untitledLabel,
  String readOnlyLabel,
  String addLabel,
  String refreshLabel,
});

final class QuickAddHostDialog extends StatefulWidget {
  const QuickAddHostDialog({super.key});

  @override
  State<QuickAddHostDialog> createState() => _QuickAddHostDialogState();
}

final class _QuickAddHostDialogState extends State<QuickAddHostDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add new hosts'),
      content: SizedBox(
        width: 340,
        child: TextField(
          key: const Key('quick_add_title_field'),
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Hosts title',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onSubmitted: (_) => _confirm(),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('quick_add_cancel_button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('quick_add_confirm_button'),
          onPressed: _confirm,
          child: const Text('OK'),
        ),
      ],
    );
  }
}

final class TopBar extends StatelessWidget {
  const TopBar({
    this.onAddHost,
    this.onOpenFind,
    this.onOpenHistory,
    this.onOpenPreferences,
    super.key,
  });

  final VoidCallback? onAddHost;
  final VoidCallback? onOpenFind;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onOpenPreferences;

  Future<void> _handleAddHost(BuildContext context) async {
    final customAdd = onAddHost;
    if (customAdd != null) {
      customAdd();
      return;
    }
    final title = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const QuickAddHostDialog(),
    );
    if (!context.mounted || title == null || title.isEmpty) return;
    await SwitchHostsScope.read(context).addLocalHost(title: title);
  }

  AppThemeMode _nextThemeMode(AppThemeMode current) => switch (current) {
    AppThemeMode.light => AppThemeMode.dark,
    AppThemeMode.dark => AppThemeMode.system,
    AppThemeMode.system => AppThemeMode.light,
  };

  IconData _themeIcon(AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => Icons.light_mode_outlined,
    AppThemeMode.dark => Icons.dark_mode_outlined,
    AppThemeMode.system => Icons.brightness_auto_outlined,
  };

  String _themeTooltip(AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => 'Theme: Light',
    AppThemeMode.dark => 'Theme: Dark',
    AppThemeMode.system => 'Theme: System',
  };

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final findCallback = onOpenFind;
    final historyCallback = onOpenHistory;
    final preferencesCallback = onOpenPreferences;

    return SwitchHostsSelector<_TopBarSlice>(
      selector: (SwitchHostsState s) => (
        leftPanelVisible: s.leftPanelVisible,
        isReadOnly: s.isReadOnly,
        themeMode: s.configs.theme,
        selectedTarget: s.selectedTarget,
        selectedHostItem: s.selectedHostItem,
        selectedTrashcanEntry: s.selectedTrashcanEntry,
        systemHostsLabel: s.i18n.trans('system_hosts'),
        untitledLabel: s.i18n.trans('untitled'),
        readOnlyLabel: s.i18n.trans('read_only'),
        addLabel: s.i18n.trans('hosts_add'),
        refreshLabel: s.i18n.trans('refresh'),
      ),
      builder: (BuildContext context, _TopBarSlice slice, Widget? child) {
        final fallbackUntitled = slice.untitledLabel.isEmpty
            ? 'Untitled'
            : slice.untitledLabel;
        final selectedTarget = slice.selectedTarget;
        final selectedHostItem = slice.selectedHostItem;
        final selectedTrashcanEntry = slice.selectedTrashcanEntry;

        final (HostItem? titleItem, String titleText) = switch (selectedTarget) {
          SystemHostsTarget() => (
            null,
            slice.systemHostsLabel.isEmpty
                ? 'System Hosts'
                : slice.systemHostsLabel,
          ),
          HostItemTarget() => (
            selectedHostItem,
            _resolveItemTitle(selectedHostItem, fallbackUntitled),
          ),
          TrashcanEntryTarget() => (
            selectedTrashcanEntry?.item,
            _resolveItemTitle(selectedTrashcanEntry?.item, fallbackUntitled),
          ),
        };

        return DecoratedBox(
          decoration: BoxDecoration(
            color: slice.isReadOnly ? colors.topBarReadOnlyBg : colors.topBarBg,
            border: Border(bottom: BorderSide(color: colors.border1)),
          ),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  _TopBarIconButton(
                    key: const Key('toggle_left_panel_button'),
                    icon: slice.leftPanelVisible
                        ? Icons.view_sidebar_outlined
                        : Icons.menu_open_outlined,
                    tooltip: slice.leftPanelVisible
                        ? 'Hide sidebar'
                        : 'Show sidebar',
                    color: colors.fontColor,
                    onPressed: () {
                      unawaited(SwitchHostsScope.read(context).toggleLeftPanel());
                    },
                  ),
                  const SizedBox(width: 4),
                  _TopBarIconButton(
                    key: const Key('add_host_button'),
                    icon: Icons.add,
                    tooltip: slice.addLabel.isEmpty
                        ? 'Add new hosts'
                        : slice.addLabel,
                    color: colors.fontColor,
                    onPressed: () {
                      unawaited(_handleAddHost(context));
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (titleItem == null)
                          HostTypeIcon.system(size: 16, color: colors.fontWeak)
                        else
                          HostTypeIcon(
                            item: titleItem,
                            size: 16,
                            color: colors.fontWeak,
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            titleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.fontColor,
                            ),
                          ),
                        ),
                        if (slice.isReadOnly) ...[
                          const SizedBox(width: 8),
                          _ReadOnlyBadge(
                            label: slice.readOnlyLabel.isEmpty
                                ? 'Read only'
                                : slice.readOnlyLabel,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (selectedTarget is HostItemTarget &&
                      selectedHostItem != null) ...[
                    if (selectedHostItem is RemoteHostItem) ...[
                      _TopBarIconButton(
                        key: const Key('topbar_refresh_remote_button'),
                        icon: Icons.refresh,
                        tooltip: slice.refreshLabel.isEmpty
                            ? 'Refresh'
                            : slice.refreshLabel,
                        color: colors.fontColor,
                        onPressed: () {
                          unawaited(
                            SwitchHostsScope.read(
                              context,
                            ).refreshRemoteHost(selectedHostItem.id),
                          );
                        },
                      ),
                      const SizedBox(width: 4),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: HostSwitchButton(
                        key: const Key('topbar_host_switch'),
                        value: selectedHostItem.on ?? false,
                        semanticLabel: titleText,
                        onChanged: (bool nextOn) {
                          unawaited(
                            SwitchHostsScope.read(
                              context,
                            ).toggleHost(selectedHostItem.id, nextOn),
                          );
                        },
                      ),
                    ),
                  ],
                  if (findCallback != null)
                    _TopBarIconButton(
                      key: const Key('topbar_find_button'),
                      icon: Icons.search,
                      tooltip: 'Find',
                      color: colors.fontColor,
                      onPressed: findCallback,
                    ),
                  if (historyCallback != null)
                    _TopBarIconButton(
                      key: const Key('topbar_history_button'),
                      icon: Icons.history,
                      tooltip: 'History',
                      color: colors.fontColor,
                      onPressed: historyCallback,
                    ),
                  _TopBarIconButton(
                    key: const Key('theme_cycle_button'),
                    icon: _themeIcon(slice.themeMode),
                    tooltip: _themeTooltip(slice.themeMode),
                    color: colors.fontColor,
                    onPressed: () {
                      unawaited(
                        SwitchHostsScope.read(
                          context,
                        ).setTheme(_nextThemeMode(slice.themeMode)),
                      );
                    },
                  ),
                  if (preferencesCallback != null)
                    _TopBarIconButton(
                      key: const Key('topbar_preferences_button'),
                      icon: Icons.settings_outlined,
                      tooltip: 'Preferences',
                      color: colors.fontColor,
                      onPressed: preferencesCallback,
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

String _resolveItemTitle(HostItem? item, String fallbackUntitled) {
  final raw = item?.title;
  if (raw == null || raw.isEmpty) {
    return fallbackUntitled;
  }
  return raw;
}

final class _ReadOnlyBadge extends StatelessWidget {
  const _ReadOnlyBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.border1.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: colors.fontWeak,
          ),
        ),
      ),
    );
  }
}

final class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        iconSize: 18,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        icon: Icon(icon, color: color),
        onPressed: onPressed,
      ),
    );
  }
}
