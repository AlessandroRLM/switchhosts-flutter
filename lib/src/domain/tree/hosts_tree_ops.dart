import 'package:meta/meta.dart';

import '../models/host_item.dart';

bool _nullableListEquals<T>(List<T?>? a, List<T?>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

@immutable
final class TreeNode {
  TreeNode({
    required this.id,
    this.title,
    this.canSelect,
    this.canDrag,
    this.canDropBefore,
    this.canDropIn,
    this.canDropAfter,
    this.isCollapsed,
    List<TreeNode?>? children,
  }) : children = children == null
           ? null
           : List<TreeNode?>.unmodifiable(children);

  final String id;
  final String? title;
  final bool? canSelect;
  final bool? canDrag;
  final bool? canDropBefore;
  final bool? canDropIn;
  final bool? canDropAfter;
  final bool? isCollapsed;
  final List<TreeNode?>? children;

  Map<String, Object?> toJson() {
    final out = <String, Object?>{'id': id};
    if (title case final t?) out['title'] = t;
    if (canSelect case final v?) out['can_select'] = v;
    if (canDrag case final v?) out['can_drag'] = v;
    if (canDropBefore case final v?) out['can_drop_before'] = v;
    if (canDropIn case final v?) out['can_drop_in'] = v;
    if (canDropAfter case final v?) out['can_drop_after'] = v;
    if (isCollapsed case final v?) out['is_collapsed'] = v;
    if (children case final items?) {
      out['children'] = <Map<String, Object?>?>[
        for (final child in items) child?.toJson(),
      ];
    }
    return out;
  }

  static TreeNode? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'];
    if (id is! String) return null;

    final (titleOk, title) = _readOptionalString(raw['title']);
    if (!titleOk) return null;

    final canSelect = _readOptionalBool(raw['can_select']);
    if (!canSelect.$1) return null;
    final canDrag = _readOptionalBool(raw['can_drag']);
    if (!canDrag.$1) return null;
    final canDropBefore = _readOptionalBool(raw['can_drop_before']);
    if (!canDropBefore.$1) return null;
    final canDropIn = _readOptionalBool(raw['can_drop_in']);
    if (!canDropIn.$1) return null;
    final canDropAfter = _readOptionalBool(raw['can_drop_after']);
    if (!canDropAfter.$1) return null;
    final isCollapsed = _readOptionalBool(raw['is_collapsed']);
    if (!isCollapsed.$1) return null;

    List<TreeNode?>? children;
    if (raw.containsKey('children') && raw['children'] != null) {
      final rawChildren = raw['children'];
      if (rawChildren is! List<Object?>) return null;
      final parsedChildren = <TreeNode?>[];
      for (final entry in rawChildren) {
        if (entry == null) {
          parsedChildren.add(null);
        } else {
          final parsed = TreeNode.tryFromJson(entry);
          if (parsed == null) return null;
          parsedChildren.add(parsed);
        }
      }
      children = parsedChildren;
    }

    return TreeNode(
      id: id,
      title: title,
      canSelect: canSelect.$2,
      canDrag: canDrag.$2,
      canDropBefore: canDropBefore.$2,
      canDropIn: canDropIn.$2,
      canDropAfter: canDropAfter.$2,
      isCollapsed: isCollapsed.$2,
      children: children,
    );
  }

  static (bool, String?) _readOptionalString(Object? raw) => switch (raw) {
    null => (true, null),
    final String value => (true, value),
    _ => (false, null),
  };

  static (bool, bool?) _readOptionalBool(Object? raw) => switch (raw) {
    null => (true, null),
    final bool value => (true, value),
    _ => (false, null),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TreeNode &&
          other.id == id &&
          other.title == title &&
          other.canSelect == canSelect &&
          other.canDrag == canDrag &&
          other.canDropBefore == canDropBefore &&
          other.canDropIn == canDropIn &&
          other.canDropAfter == canDropAfter &&
          other.isCollapsed == isCollapsed &&
          _nullableListEquals(other.children, children));

  @override
  int get hashCode {
    final childNodes = children;
    return Object.hash(
      id,
      title,
      canSelect,
      canDrag,
      canDropBefore,
      canDropIn,
      canDropAfter,
      isCollapsed,
      childNodes == null ? null : Object.hashAll(childNodes),
    );
  }

  @override
  String toString() => 'TreeNode(id: $id, title: $title)';
}

List<T> flattenTree<T extends Object>(
  List<T?> treeList, {
  required List<T?>? Function(T node) getChildren,
}) {
  final result = <T>[];
  void visit(List<T?> nodes) {
    for (final item in nodes) {
      if (item == null) continue;
      result.add(item);
      final children = getChildren(item);
      if (children != null) {
        visit(children);
      }
    }
  }

  visit(treeList);
  return List<T>.unmodifiable(result);
}

T? getNodeById<T extends Object>(
  List<T?> treeList,
  String id, {
  required String Function(T node) getId,
  required List<T?>? Function(T node) getChildren,
}) {
  for (final node in flattenTree<T>(treeList, getChildren: getChildren)) {
    if (getId(node) == id) return node;
  }
  return null;
}

List<HostItem> flattenHosts(List<HostItem> list) {
  final result = <HostItem>[];
  void visit(List<HostItem> items) {
    for (final item in items) {
      result.add(item);
      if (item case final FolderHostItem folder) {
        visit(folder.children);
      }
    }
  }

  visit(list);
  return List<HostItem>.unmodifiable(result);
}

HostItem _cleanItem(HostItem item) => switch (item) {
  final FolderHostItem folder => folder.copyWith(
    content: '',
    children: <HostItem>[for (final child in folder.children) _cleanItem(child)],
  ),
  final GroupHostItem group => group.copyWith(
    content: '',
    include: group.include,
  ),
  final LocalHostItem local => local,
  final RemoteHostItem remote => remote,
};

HostsBasicData cleanHostsList(HostsBasicData data) => data.copyWith(
  list: <HostItem>[for (final item in data.list) _cleanItem(item)],
);

HostItem? findItemById(List<HostItem> list, HostId id) {
  for (final item in flattenHosts(list)) {
    if (item.id == id) return item;
  }
  return null;
}

HostItem? getParentOfItem(List<HostItem> list, HostId itemId) {
  for (final item in list) {
    if (item.id == itemId) return null;
  }
  for (final item in flattenHosts(list)) {
    if (item case final FolderHostItem folder) {
      for (final child in folder.children) {
        if (child.id == itemId) return folder;
      }
    }
  }
  return null;
}

List<HostItem> updateOneItem(List<HostItem> list, HostItemPatch patch) {
  var updated = false;

  HostItem visitItem(HostItem item) {
    if (!updated && item.id == patch.id) {
      updated = true;
      return patch.applyTo(item);
    }
    return switch (item) {
      final FolderHostItem folder => folder.copyWith(
        children: <HostItem>[
          for (final child in folder.children) visitItem(child),
        ],
      ),
      final LocalHostItem local => local,
      final RemoteHostItem remote => remote,
      final GroupHostItem group => group,
    };
  }

  return List<HostItem>.unmodifiable(<HostItem>[
    for (final item in list) visitItem(item),
  ]);
}

List<HostItem> deleteItemById(List<HostItem> list, HostId id) {
  final idx = list.indexWhere((item) => item.id == id);
  if (idx >= 0) {
    return List<HostItem>.unmodifiable(<HostItem>[
      for (var i = 0; i < list.length; i++)
        if (i != idx) list[i],
    ]);
  }
  return List<HostItem>.unmodifiable(<HostItem>[
    for (final item in list)
      switch (item) {
        final FolderHostItem folder => folder.copyWith(
          children: deleteItemById(folder.children, id),
        ),
        final LocalHostItem local => local,
        final RemoteHostItem remote => remote,
        final GroupHostItem group => group,
      },
  ]);
}

HostItem? getNextSelectedItem(
  List<HostItem> tree,
  bool Function(HostItem item) predicate,
) {
  final flat = flattenHosts(tree);
  var firstIdx = -1;
  var lastIdx = -1;

  for (var i = 0; i < flat.length; i++) {
    if (predicate(flat[i])) {
      if (firstIdx == -1) {
        firstIdx = i;
      }
      lastIdx = i;
    }
  }

  final nextIdx = lastIdx + 1;
  if (nextIdx >= 0 && nextIdx < flat.length) {
    return flat[nextIdx];
  }
  final prevIdx = firstIdx - 1;
  if (prevIdx >= 0 && prevIdx < flat.length) {
    return flat[prevIdx];
  }
  return null;
}

bool _isInTopLevel(List<HostItem> list, HostId id) {
  for (final item in list) {
    if (item.id == id) return true;
  }
  return false;
}

List<HostItem> _replaceItemInTree(
  List<HostItem> list,
  HostId id,
  HostItem Function(HostItem current) transform,
) {
  var replaced = false;

  HostItem visit(HostItem item) {
    if (!replaced && item.id == id) {
      replaced = true;
      return transform(item);
    }
    return switch (item) {
      final FolderHostItem folder => folder.copyWith(
        children: <HostItem>[
          for (final child in folder.children) visit(child),
        ],
      ),
      final LocalHostItem local => local,
      final RemoteHostItem remote => remote,
      final GroupHostItem group => group,
    };
  }

  return List<HostItem>.unmodifiable(<HostItem>[
    for (final item in list) visit(item),
  ]);
}

HostItem switchFolderChild(HostItem item, bool on) {
  if (item is! FolderHostItem) return item;
  if (item.folderMode == FolderMode.single) return item;

  return item.copyWith(
    children: <HostItem>[
      for (final child in item.children)
        switchFolderChild(child.withOn(on), on),
    ],
  );
}

List<HostItem> switchItemParentIsOn(
  List<HostItem> list,
  HostItem item,
  bool on,
) {
  final parent = getParentOfItem(list, item.id);
  if (parent is! FolderHostItem) return List<HostItem>.unmodifiable(list);
  if (parent.folderMode == FolderMode.single) {
    return List<HostItem>.unmodifiable(list);
  }

  final parentOn = on && parent.children.every((child) => child.on == true);
  final updatedParent = parent.copyWith(on: parentOn);
  final updatedList = _replaceItemInTree(
    list,
    parent.id,
    (_) => updatedParent,
  );

  if (!_isInTopLevel(updatedList, parent.id)) {
    return switchItemParentIsOn(updatedList, updatedParent, on);
  }
  return updatedList;
}

List<HostItem> setOnStateOfItem(
  List<HostItem> list,
  HostId id,
  bool on, {
  FolderMode defaultChoiceMode = FolderMode.inherit,
  bool multiChoseFolderSwitchAll = false,
}) {
  final initialTarget = findItemById(list, id);
  if (initialTarget == null) {
    return List<HostItem>.unmodifiable(list);
  }

  final itemIsInTopLevel = _isInTopLevel(list, id);
  var target = initialTarget.withOn(on);
  if (multiChoseFolderSwitchAll) {
    target = switchFolderChild(target, on);
  }

  var updatedList = _replaceItemInTree(list, id, (_) => target);

  if (multiChoseFolderSwitchAll && !itemIsInTopLevel) {
    updatedList = switchItemParentIsOn(updatedList, target, on);
  }

  if (!on) {
    return updatedList;
  }

  if (itemIsInTopLevel) {
    if (defaultChoiceMode == FolderMode.single) {
      return List<HostItem>.unmodifiable(<HostItem>[
        for (final sibling in updatedList)
          if (sibling.id == id)
            sibling
          else if (multiChoseFolderSwitchAll)
            switchFolderChild(sibling.withOn(false), false)
          else
            sibling.withOn(false),
      ]);
    }
    return updatedList;
  }

  final parent = getParentOfItem(updatedList, id);
  if (parent is FolderHostItem) {
    final effectiveMode = switch (parent.folderMode) {
      null || FolderMode.inherit => defaultChoiceMode,
      FolderMode.single => FolderMode.single,
      FolderMode.multiple => FolderMode.multiple,
    };
    if (effectiveMode == FolderMode.single) {
      final updatedChildren = <HostItem>[
        for (final sibling in parent.children)
          if (sibling.id == id)
            sibling
          else if (multiChoseFolderSwitchAll)
            switchFolderChild(sibling.withOn(false), false)
          else
            sibling.withOn(false),
      ];
      return _replaceItemInTree(
        updatedList,
        parent.id,
        (_) => parent.copyWith(children: updatedChildren),
      );
    }
  }

  return updatedList;
}
