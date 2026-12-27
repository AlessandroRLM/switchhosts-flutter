import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'host_switch_button.dart';
import 'host_type_icon.dart';

typedef _HostTreeRowSlice = ({
  bool isSelected,
  String untitledLabel,
  String deleteTooltip,
  String singleTooltip,
  String multipleTooltip,
});

final class VisibleHostNode {
  const VisibleHostNode({
    required this.item,
    required this.depth,
    required this.hasChildren,
    required this.isExpanded,
    required this.indexInParent,
    required this.siblingCount,
    this.parentId,
  });

  final HostItem item;
  final int depth;
  final bool hasChildren;
  final bool isExpanded;
  final int indexInParent;
  final int siblingCount;
  final HostId? parentId;
}

List<VisibleHostNode> flattenVisibleHostNodes(List<HostItem> list) {
  final result = <VisibleHostNode>[];

  void visit(List<HostItem> items, int depth, HostId? parentId) {
    final count = items.length;
    for (var i = 0; i < count; i++) {
      final item = items[i];
      switch (item) {
        case final FolderHostItem folder:
          final expanded = folder.folderOpen ?? true;
          result.add(
            VisibleHostNode(
              item: folder,
              depth: depth,
              hasChildren: folder.children.isNotEmpty,
              isExpanded: expanded,
              indexInParent: i,
              siblingCount: count,
              parentId: parentId,
            ),
          );
          if (expanded) {
            visit(folder.children, depth + 1, folder.id);
          }
        case final LocalHostItem local:
          result.add(
            VisibleHostNode(
              item: local,
              depth: depth,
              hasChildren: false,
              isExpanded: false,
              indexInParent: i,
              siblingCount: count,
              parentId: parentId,
            ),
          );
        case final RemoteHostItem remote:
          result.add(
            VisibleHostNode(
              item: remote,
              depth: depth,
              hasChildren: false,
              isExpanded: false,
              indexInParent: i,
              siblingCount: count,
              parentId: parentId,
            ),
          );
        case final GroupHostItem group:
          result.add(
            VisibleHostNode(
              item: group,
              depth: depth,
              hasChildren: false,
              isExpanded: false,
              indexInParent: i,
              siblingCount: count,
              parentId: parentId,
            ),
          );
      }
    }
  }

  visit(list, 0, null);
  return List<VisibleHostNode>.unmodifiable(result);
}

List<HostItem> swapSiblingInTree(List<HostItem> list, HostId id, int delta) {
  final idx = list.indexWhere((HostItem item) => item.id == id);
  if (idx >= 0) {
    final targetIdx = idx + delta;
    if (targetIdx < 0 || targetIdx >= list.length) {
      return List<HostItem>.unmodifiable(list);
    }
    final next = List<HostItem>.of(list);
    final moving = next[idx];
    next[idx] = next[targetIdx];
    next[targetIdx] = moving;
    return List<HostItem>.unmodifiable(next);
  }

  var changed = false;
  final nextList = <HostItem>[];
  for (final item in list) {
    switch (item) {
      case final FolderHostItem folder:
        final nextChildren = swapSiblingInTree(folder.children, id, delta);
        if (!identical(nextChildren, folder.children) &&
            !_sameIds(nextChildren, folder.children)) {
          changed = true;
          nextList.add(folder.copyWith(children: nextChildren));
        } else {
          nextList.add(folder);
        }
      case final LocalHostItem local:
        nextList.add(local);
      case final RemoteHostItem remote:
        nextList.add(remote);
      case final GroupHostItem group:
        nextList.add(group);
    }
  }
  if (!changed) {
    return List<HostItem>.unmodifiable(list);
  }
  return List<HostItem>.unmodifiable(nextList);
}

bool _sameIds(List<HostItem> a, List<HostItem> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id) return false;
    final itemA = a[i];
    final itemB = b[i];
    if (itemA is FolderHostItem && itemB is FolderHostItem) {
      if (!_sameIds(itemA.children, itemB.children)) return false;
    }
  }
  return true;
}

final class HostsTreeView extends StatelessWidget {
  const HostsTreeView({this.onEditHost, super.key});

  final ValueChanged<HostItem>? onEditHost;

  @override
  Widget build(BuildContext context) {
    final editCallback = onEditHost;
    return SwitchHostsSelector<List<HostItem>>(
      selector: (SwitchHostsState s) => s.hostsList,
      builder: (BuildContext context, List<HostItem> hostsList, Widget? child) {
        final visibleNodes = flattenVisibleHostNodes(hostsList);

        if (visibleNodes.isEmpty) {
          return const _EmptyHostsTreeNotice();
        }

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              sliver: SliverList.builder(
                itemCount: visibleNodes.length,
                itemBuilder: (BuildContext context, int index) {
                  final node = visibleNodes[index];
                  return _HostTreeRow(
                    key: ValueKey<String>(node.item.id.value),
                    node: node,
                    onEditHost: editCallback,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

final class _EmptyHostsTreeNotice extends StatelessWidget {
  const _EmptyHostsTreeNotice();

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<String>(
      selector: (SwitchHostsState s) => s.i18n.trans('no_record'),
      builder: (BuildContext context, String label, Widget? child) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              label.isEmpty ? 'No hosts yet' : label,
              style: TextStyle(fontSize: 12, color: colors.fontWeak),
            ),
          ),
        );
      },
    );
  }
}

final class _HostTreeRow extends StatefulWidget {
  const _HostTreeRow({required this.node, this.onEditHost, super.key});

  final VisibleHostNode node;
  final ValueChanged<HostItem>? onEditHost;

  @override
  State<_HostTreeRow> createState() => _HostTreeRowState();
}

final class _HostTreeRowState extends State<_HostTreeRow> {
  bool _hovered = false;

  void _moveSibling(int delta) {
    final controller = SwitchHostsScope.read(context);
    final state = controller.state;
    final updated = swapSiblingInTree(
      state.hostsList,
      widget.node.item.id,
      delta,
    );
    if (_sameIds(updated, state.hostsList)) return;
    unawaited(controller.reorderHosts(updated));
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final item = node.item;
    final idValue = item.id.value;
    final colors = SwitchHostsColors.of(context);
    final isOn = item.on ?? false;
    final canMoveUp = node.indexInParent > 0;
    final canMoveDown = node.indexInParent < node.siblingCount - 1;

    return SwitchHostsSelector<_HostTreeRowSlice>(
      selector: (SwitchHostsState s) => (
        isSelected: s.selectedTarget == HostItemTarget(item.id),
        untitledLabel: s.i18n.trans('untitled'),
        deleteTooltip: s.i18n.trans('move_to_trashcan'),
        singleTooltip: s.i18n.trans('choice_mode_single'),
        multipleTooltip: s.i18n.trans('choice_mode_multiple'),
      ),
      builder: (BuildContext context, _HostTreeRowSlice slice, Widget? child) {
        final rawTitle = item.title;
        final displayTitle = (rawTitle == null || rawTitle.isEmpty)
            ? (slice.untitledLabel.isEmpty ? 'Untitled' : slice.untitledLabel)
            : rawTitle;

        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Material(
            color: slice.isSelected
                ? colors.selectedBg
                : (_hovered ? colors.hoverBg : Colors.transparent),
            child: InkWell(
              key: Key('host_tile_$idValue'),
              hoverColor: colors.hoverBg,
              onTap: () {
                unawaited(SwitchHostsScope.read(context).selectHost(item.id));
              },
              onDoubleTap: widget.onEditHost == null
                  ? null
                  : () => widget.onEditHost?.call(item),
              child: SizedBox(
                height: 32,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 8 + node.depth * 16.0,
                    right: 8,
                  ),
                  child: Row(
                    children: [
                      if (item is FolderHostItem)
                        _CompactIconAction(
                          key: Key('folder_expand_$idValue'),
                          icon: node.isExpanded
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_right,
                          color: colors.fontWeak,
                          tooltip: node.isExpanded ? 'Collapse' : 'Expand',
                          onTap: () {
                            unawaited(
                              SwitchHostsScope.read(
                                context,
                              ).toggleFolderOpen(item.id),
                            );
                          },
                        )
                      else
                        const SizedBox(width: 20),
                      HostTypeIcon(
                        item: item,
                        size: 15,
                        color: slice.isSelected
                            ? colors.primary
                            : colors.fontWeak,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: slice.isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: colors.fontColor,
                          ),
                        ),
                      ),
                      if (item is FolderHostItem)
                        _FolderModeBadge(
                          mode: item.folderMode,
                          singleTooltip: slice.singleTooltip.isEmpty
                              ? 'Single choice'
                              : slice.singleTooltip,
                          multipleTooltip: slice.multipleTooltip.isEmpty
                              ? 'Multiple choice'
                              : slice.multipleTooltip,
                        ),
                      if (_hovered && canMoveUp)
                        _CompactIconAction(
                          key: Key('host_move_up_$idValue'),
                          icon: Icons.arrow_upward,
                          size: 13,
                          color: colors.fontWeak,
                          tooltip: 'Move up',
                          onTap: () => _moveSibling(-1),
                        ),
                      if (_hovered && canMoveDown)
                        _CompactIconAction(
                          key: Key('host_move_down_$idValue'),
                          icon: Icons.arrow_downward,
                          size: 13,
                          color: colors.fontWeak,
                          tooltip: 'Move down',
                          onTap: () => _moveSibling(1),
                        ),
                      if (widget.onEditHost != null)
                        _CompactIconAction(
                          key: Key('host_edit_$idValue'),
                          icon: Icons.edit_outlined,
                          size: 14,
                          color: _hovered
                              ? colors.primary
                              : colors.fontWeak.withValues(alpha: 0.7),
                          tooltip: 'Edit',
                          onTap: () => widget.onEditHost?.call(item),
                        ),
                      _CompactIconAction(
                        key: Key('host_delete_$idValue'),
                        icon: Icons.delete_outline,
                        size: 14,
                        color: _hovered
                            ? colors.editorError
                            : colors.fontWeak.withValues(alpha: 0.7),
                        tooltip: slice.deleteTooltip.isEmpty
                            ? 'Move to trashcan'
                            : slice.deleteTooltip,
                        onTap: () {
                          unawaited(
                            SwitchHostsScope.read(
                              context,
                            ).moveToTrashcan(item.id),
                          );
                        },
                      ),
                      const SizedBox(width: 4),
                      HostSwitchButton(
                        key: Key('host_switch_$idValue'),
                        value: isOn,
                        semanticLabel: displayTitle,
                        onChanged: (bool nextOn) {
                          unawaited(
                            SwitchHostsScope.read(
                              context,
                            ).toggleHost(item.id, nextOn),
                          );
                        },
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

final class _FolderModeBadge extends StatelessWidget {
  const _FolderModeBadge({
    required this.mode,
    required this.singleTooltip,
    required this.multipleTooltip,
  });

  final FolderMode? mode;
  final String singleTooltip;
  final String multipleTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final (String label, String tooltip)? badge = switch (mode) {
      FolderMode.single => ('1', singleTooltip),
      FolderMode.multiple => ('*', multipleTooltip),
      FolderMode.inherit => null,
      null => null,
    };
    if (badge == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: badge.$2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.border1.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              badge.$1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: colors.fontColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _CompactIconAction extends StatelessWidget {
  const _CompactIconAction({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.tooltip,
    this.size = 16,
    super.key,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: SizedBox(
          width: 20,
          height: 20,
          child: Center(
            child: Icon(icon, size: size, color: color),
          ),
        ),
      ),
    );
  }
}
