import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../left_panel/host_type_icon.dart';
import '../theme/switch_hosts_theme.dart';

final class HostsTransferSelector extends StatelessWidget {
  const HostsTransferSelector({
    required this.availableItems,
    required this.selectedIds,
    required this.onChanged,
    required this.availableTitle,
    required this.chosenTitle,
    this.untitledLabel = 'Untitled',
    super.key,
  });

  final List<HostItem> availableItems;
  final List<HostId> selectedIds;
  final ValueChanged<List<HostId>> onChanged;
  final String availableTitle;
  final String chosenTitle;
  final String untitledLabel;

  void _addItem(HostId id) {
    if (selectedIds.contains(id)) return;
    onChanged(List<HostId>.unmodifiable(<HostId>[...selectedIds, id]));
  }

  void _removeItem(List<HostItem> chosenItems, HostId id) {
    final nextIds = <HostId>[
      for (final item in chosenItems)
        if (item.id != id) item.id,
    ];
    onChanged(List<HostId>.unmodifiable(nextIds));
  }

  void _moveItem(List<HostItem> chosenItems, int index, int delta) {
    final targetIndex = index + delta;
    if (index < 0 || index >= chosenItems.length) return;
    if (targetIndex < 0 || targetIndex >= chosenItems.length) return;
    final nextIds = <HostId>[for (final item in chosenItems) item.id];
    final current = nextIds[index];
    nextIds[index] = nextIds[targetIndex];
    nextIds[targetIndex] = current;
    onChanged(List<HostId>.unmodifiable(nextIds));
  }

  @override
  Widget build(BuildContext context) {
    final selectedSet = selectedIds.toSet();
    final itemById = <HostId, HostItem>{
      for (final item in availableItems) item.id: item,
    };
    final unselectedItems = <HostItem>[
      for (final item in availableItems)
        if (!selectedSet.contains(item.id)) item,
    ];
    final chosenItems = <HostItem>[
      for (final id in selectedIds)
        if (itemById[id] case final HostItem item) item,
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: _TransferColumn(
            title: '$availableTitle (${unselectedItems.length})',
            listKey: const Key('transfer_available_list'),
            itemCount: unselectedItems.length,
            itemBuilder: (BuildContext context, int index) {
              final item = unselectedItems[index];
              return _AvailableTransferRow(
                key: ValueKey<String>('transfer_avail_row_${item.id.value}'),
                item: item,
                untitledLabel: untitledLabel,
                onAdd: () => _addItem(item.id),
              );
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _TransferColumn(
            title: '$chosenTitle (${chosenItems.length})',
            listKey: const Key('transfer_chosen_list'),
            itemCount: chosenItems.length,
            itemBuilder: (BuildContext context, int index) {
              final item = chosenItems[index];
              return _ChosenTransferRow(
                key: ValueKey<String>('transfer_chosen_row_${item.id.value}'),
                item: item,
                untitledLabel: untitledLabel,
                canMoveUp: index > 0,
                canMoveDown: index < chosenItems.length - 1,
                onMoveUp: () => _moveItem(chosenItems, index, -1),
                onMoveDown: () => _moveItem(chosenItems, index, 1),
                onRemove: () => _removeItem(chosenItems, item.id),
              );
            },
          ),
        ),
      ],
    );
  }
}

final class _TransferColumn extends StatelessWidget {
  const _TransferColumn({
    required this.title,
    required this.listKey,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String title;
  final Key listKey;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.mainBg,
        border: Border.all(color: colors.border0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border0)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.fontColor,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 156,
            child: ListView.builder(
              key: listKey,
              primary: false,
              itemCount: itemCount,
              itemBuilder: itemBuilder,
            ),
          ),
        ],
      ),
    );
  }
}

final class _AvailableTransferRow extends StatelessWidget {
  const _AvailableTransferRow({
    required this.item,
    required this.untitledLabel,
    required this.onAdd,
    super.key,
  });

  final HostItem item;
  final String untitledLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final rawTitle = item.title?.trim() ?? '';
    final label = rawTitle.isEmpty ? untitledLabel : rawTitle;

    return InkWell(
      onTap: onAdd,
      hoverColor: colors.hoverBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: <Widget>[
            HostTypeIcon(item: item, size: 15),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.fontColor),
              ),
            ),
            IconButton(
              key: Key('transfer_add_${item.id.value}'),
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline),
              iconSize: 16,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              color: colors.primary,
              tooltip: 'Add',
            ),
          ],
        ),
      ),
    );
  }
}

final class _ChosenTransferRow extends StatelessWidget {
  const _ChosenTransferRow({
    required this.item,
    required this.untitledLabel,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
    super.key,
  });

  final HostItem item;
  final String untitledLabel;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final rawTitle = item.title?.trim() ?? '';
    final label = rawTitle.isEmpty ? untitledLabel : rawTitle;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: <Widget>[
          HostTypeIcon(item: item, size: 15),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colors.fontColor),
            ),
          ),
          IconButton(
            key: Key('transfer_up_${item.id.value}'),
            onPressed: canMoveUp ? onMoveUp : null,
            icon: const Icon(Icons.arrow_upward),
            iconSize: 15,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            color: colors.fontColor,
            tooltip: 'Move up',
          ),
          IconButton(
            key: Key('transfer_down_${item.id.value}'),
            onPressed: canMoveDown ? onMoveDown : null,
            icon: const Icon(Icons.arrow_downward),
            iconSize: 15,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            color: colors.fontColor,
            tooltip: 'Move down',
          ),
          IconButton(
            key: Key('transfer_remove_${item.id.value}'),
            onPressed: onRemove,
            icon: const Icon(Icons.close),
            iconSize: 15,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 26),
            color: colors.editorError,
            tooltip: 'Remove',
          ),
        ],
      ),
    );
  }
}
