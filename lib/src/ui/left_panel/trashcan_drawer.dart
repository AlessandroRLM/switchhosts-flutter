import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'host_type_icon.dart';

typedef _TrashcanTriggerSlice = ({int count, bool isOpen, String label});
typedef _TrashcanHeaderSlice = ({
  String title,
  String clearLabel,
  String closeLabel,
});
typedef _TrashcanEntryTileSlice = ({
  bool isSelected,
  String untitledLabel,
  String restoreTooltip,
  String deleteTooltip,
});

final class TrashcanTriggerButton extends StatelessWidget {
  const TrashcanTriggerButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<_TrashcanTriggerSlice>(
      selector: (SwitchHostsState s) => (
        count: s.trashcan.length,
        isOpen: s.trashcanDrawerOpen,
        label: s.i18n.trans('trashcan'),
      ),
      builder:
          (BuildContext context, _TrashcanTriggerSlice slice, Widget? child) {
            return DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.border1)),
              ),
              child: Material(
                color: slice.isOpen ? colors.selectedBg : colors.leftPanelBg,
                child: InkWell(
                  key: const Key('trashcan_button'),
                  hoverColor: colors.hoverBg,
                  onTap: () {
                    SwitchHostsScope.read(
                      context,
                    ).setTrashcanDrawerOpen(!slice.isOpen);
                  },
                  child: SizedBox(
                    height: 36,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: slice.isOpen
                                ? colors.primary
                                : colors.fontWeak,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              slice.label.isEmpty ? 'Trashcan' : slice.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.fontColor,
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: slice.count > 0
                                  ? colors.primary.withValues(alpha: 0.16)
                                  : colors.border1.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1,
                              ),
                              child: Text(
                                '${slice.count}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: slice.count > 0
                                      ? colors.primary
                                      : colors.fontWeak,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
    );
  }
}

final class TrashcanDrawer extends StatelessWidget {
  const TrashcanDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<List<TrashcanEntry>>(
      selector: (SwitchHostsState s) => s.trashcan,
      builder:
          (BuildContext context, List<TrashcanEntry> entries, Widget? child) {
            return DecoratedBox(
              key: const Key('trashcan_drawer'),
              decoration: BoxDecoration(
                color: colors.leftPanelBg,
                border: Border(right: BorderSide(color: colors.border1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 12,
                    offset: const Offset(2, 0),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _TrashcanHeader(itemCount: entries.length),
                  Expanded(
                    child: entries.isEmpty
                        ? const _EmptyTrashcanNotice()
                        : CustomScrollView(
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                sliver: SliverList.builder(
                                  itemCount: entries.length,
                                  itemBuilder:
                                      (BuildContext context, int index) {
                                        final entry = entries[index];
                                        return _TrashcanEntryTile(
                                          key: ValueKey<String>(
                                            entry.item.id.value,
                                          ),
                                          entry: entry,
                                        );
                                      },
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            );
          },
    );
  }
}

final class _TrashcanHeader extends StatelessWidget {
  const _TrashcanHeader({required this.itemCount});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<_TrashcanHeaderSlice>(
      selector: (SwitchHostsState s) => (
        title: s.i18n.trans('trashcan'),
        clearLabel: s.i18n.trans('trashcan_clear'),
        closeLabel: s.i18n.trans('close'),
      ),
      builder:
          (BuildContext context, _TrashcanHeaderSlice slice, Widget? child) {
            return DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.border1)),
              ),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: colors.fontWeak,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${slice.title.isEmpty ? 'Trashcan' : slice.title} ($itemCount)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.fontColor,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: slice.clearLabel.isEmpty
                            ? 'Empty the trashcan'
                            : slice.clearLabel,
                        child: IconButton(
                          key: const Key('trashcan_clear_button'),
                          iconSize: 16,
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: Icon(
                            Icons.delete_sweep_outlined,
                            color: itemCount > 0
                                ? colors.editorError
                                : colors.fontWeak,
                          ),
                          onPressed: itemCount > 0
                              ? () {
                                  unawaited(
                                    SwitchHostsScope.read(
                                      context,
                                    ).clearTrashcan(),
                                  );
                                }
                              : null,
                        ),
                      ),
                      Tooltip(
                        message: slice.closeLabel.isEmpty
                            ? 'Close'
                            : slice.closeLabel,
                        child: IconButton(
                          key: const Key('trashcan_close_button'),
                          iconSize: 16,
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: Icon(Icons.close, color: colors.fontWeak),
                          onPressed: () {
                            SwitchHostsScope.read(
                              context,
                            ).setTrashcanDrawerOpen(false);
                          },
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

final class _EmptyTrashcanNotice extends StatelessWidget {
  const _EmptyTrashcanNotice();

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<String>(
      selector: (SwitchHostsState s) => s.i18n.trans('no_record'),
      builder: (BuildContext context, String label, Widget? child) {
        return Center(
          child: Text(
            label.isEmpty ? 'No record' : label,
            style: TextStyle(fontSize: 12, color: colors.fontWeak),
          ),
        );
      },
    );
  }
}

final class _TrashcanEntryTile extends StatelessWidget {
  const _TrashcanEntryTile({required this.entry, super.key});

  final TrashcanEntry entry;

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final idValue = item.id.value;
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<_TrashcanEntryTileSlice>(
      selector: (SwitchHostsState s) => (
        isSelected: s.selectedTarget == TrashcanEntryTarget(item.id),
        untitledLabel: s.i18n.trans('untitled'),
        restoreTooltip: s.i18n.trans('trashcan_restore'),
        deleteTooltip: s.i18n.trans('delete'),
      ),
      builder:
          (BuildContext context, _TrashcanEntryTileSlice slice, Widget? child) {
            final rawTitle = item.title;
            final displayTitle = (rawTitle == null || rawTitle.isEmpty)
                ? (slice.untitledLabel.isEmpty
                      ? 'Untitled'
                      : slice.untitledLabel)
                : rawTitle;

            return Material(
              color: slice.isSelected ? colors.selectedBg : Colors.transparent,
              child: InkWell(
                key: Key('trashcan_tile_$idValue'),
                hoverColor: colors.hoverBg,
                onTap: () {
                  unawaited(
                    SwitchHostsScope.read(
                      context,
                    ).selectTrashcanEntry(item.id),
                  );
                },
                child: SizedBox(
                  height: 36,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 6),
                    child: Row(
                      children: [
                        HostTypeIcon(
                          item: item,
                          size: 15,
                          color: colors.fontWeak,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.fontColor,
                            ),
                          ),
                        ),
                        Tooltip(
                          message: slice.restoreTooltip.isEmpty
                              ? 'Restore'
                              : slice.restoreTooltip,
                          child: IconButton(
                            key: Key('trashcan_restore_$idValue'),
                            iconSize: 15,
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            icon: Icon(
                              Icons.restore_outlined,
                              color: colors.primary,
                            ),
                            onPressed: () {
                              unawaited(
                                SwitchHostsScope.read(
                                  context,
                                ).restoreFromTrashcan(item.id),
                              );
                            },
                          ),
                        ),
                        Tooltip(
                          message: slice.deleteTooltip.isEmpty
                              ? 'Delete'
                              : slice.deleteTooltip,
                          child: IconButton(
                            key: Key('trashcan_delete_$idValue'),
                            iconSize: 15,
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            icon: Icon(
                              Icons.delete_forever_outlined,
                              color: colors.editorError,
                            ),
                            onPressed: () {
                              unawaited(
                                SwitchHostsScope.read(
                                  context,
                                ).deleteFromTrashcan(item.id),
                              );
                            },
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
