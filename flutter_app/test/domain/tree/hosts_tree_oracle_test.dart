import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/domain/tree/hosts_tree_ops.dart';

List<HostItem> _parseHostList(Object? raw) {
  expect(raw, isA<List<Object?>>());
  if (raw is! List<Object?>) {
    fail('Expected host list array.');
  }
  final items = <HostItem>[];
  for (final element in raw) {
    final parsed = HostItem.tryFromJson(element);
    expect(parsed, isNotNull, reason: 'Failed to parse HostItem: $element');
    if (parsed == null) {
      fail('Failed to parse HostItem.');
    }
    items.add(parsed);
  }
  return items;
}

List<TreeNode?> _parseTreeNodeList(Object? raw) {
  expect(raw, isA<List<Object?>>());
  if (raw is! List<Object?>) {
    fail('Expected tree node list array.');
  }
  final nodes = <TreeNode?>[];
  for (final element in raw) {
    if (element == null) {
      nodes.add(null);
    } else {
      final parsed = TreeNode.tryFromJson(element);
      expect(parsed, isNotNull, reason: 'Failed to parse TreeNode: $element');
      if (parsed == null) {
        fail('Failed to parse TreeNode.');
      }
      nodes.add(parsed);
    }
  }
  return nodes;
}

HostId _parseHostId(Object? raw) {
  final id = HostId.tryParse(raw);
  expect(id, isNotNull, reason: 'Failed to parse HostId: $raw');
  if (id == null) {
    fail('Failed to parse HostId.');
  }
  return id;
}

Object? _replayCase(String fn, List<Object?> args) {
  switch (fn) {
    case 'hostsFn.flatten':
      final list = _parseHostList(args[0]);
      return <Map<String, Object?>>[
        for (final item in flattenHosts(list)) item.toJson(),
      ];
    case 'hostsFn.cleanHostsList':
      final data = HostsBasicData.tryFromJson(args[0]);
      expect(data, isNotNull);
      if (data == null) fail('Failed to parse HostsBasicData.');
      return cleanHostsList(data).toJson();
    case 'hostsFn.findItemById':
      final list = _parseHostList(args[0]);
      final id = _parseHostId(args[1]);
      return findItemById(list, id)?.toJson();
    case 'hostsFn.getParentOfItem':
      final list = _parseHostList(args[0]);
      final id = _parseHostId(args[1]);
      return getParentOfItem(list, id)?.toJson();
    case 'hostsFn.updateOneItem':
      final list = _parseHostList(args[0]);
      final patch = HostItemPatch.tryFromJson(args[1]);
      expect(patch, isNotNull);
      if (patch == null) fail('Failed to parse HostItemPatch.');
      return <Map<String, Object?>>[
        for (final item in updateOneItem(list, patch)) item.toJson(),
      ];
    case 'hostsFn.deleteItemById':
      final list = _parseHostList(args[0]);
      final id = _parseHostId(args[1]);
      return <Map<String, Object?>>[
        for (final item in deleteItemById(list, id)) item.toJson(),
      ];
    case 'hostsFn.setOnStateOfItem':
      final list = _parseHostList(args[0]);
      final id = _parseHostId(args[1]);
      final on = args[2];
      final defaultChoiceMode = FolderMode.tryFromWire(args[3]);
      final multiSwitchAll = args[4];
      if (on is! bool ||
          defaultChoiceMode == null ||
          multiSwitchAll is! bool) {
        fail('Invalid arguments for setOnStateOfItem: $args');
      }
      final updated = setOnStateOfItem(
        list,
        id,
        on,
        defaultChoiceMode: defaultChoiceMode,
        multiChoseFolderSwitchAll: multiSwitchAll,
      );
      return <Map<String, Object?>>[
        for (final item in updated) item.toJson(),
      ];
    case 'tree.flatten':
      final nodes = _parseTreeNodeList(args[0]);
      final flat = flattenTree<TreeNode>(
        nodes,
        getChildren: (node) => node.children,
      );
      return <Map<String, Object?>>[
        for (final node in flat) node.toJson(),
      ];
    case 'tree.getNodeById':
      final list = _parseHostList(args[0]);
      final id = args[1];
      if (id is! String) fail('Expected String id for tree.getNodeById.');
      final found = getNodeById<HostItem>(
        list,
        id,
        getId: (item) => item.id.value,
        getChildren: (item) => switch (item) {
          FolderHostItem(:final children) => children,
          LocalHostItem() || RemoteHostItem() || GroupHostItem() => null,
        },
      );
      return found?.toJson();
    default:
      fail('Unsupported oracle function: $fn');
  }
}

void main() {
  test('replays all 18 W1-3 oracle cases with exact structural parity', () {
    final oracleFile = File('../port/oracle/W1-3/cases.jsonl');
    expect(
      oracleFile.existsSync(),
      isTrue,
      reason: 'Missing oracle file at ${oracleFile.path}',
    );

    final lines = oracleFile
        .readAsLinesSync()
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
    expect(lines.length, 18);

    for (final line in lines) {
      final Object? decoded = jsonDecode(line);
      expect(decoded, isA<Map<String, Object?>>());
      if (decoded is! Map<String, Object?>) {
        fail('Oracle line is not a JSON object.');
      }

      final id = decoded['id'];
      final fn = decoded['fn'];
      final args = decoded['args'];
      final status = decoded['status'];
      final expected = decoded['output'];

      if (id is! String ||
          fn is! String ||
          args is! List<Object?> ||
          status != 'ok') {
        fail('Malformed oracle case header: $decoded');
      }

      final actual = _replayCase(fn, args);
      expect(actual, equals(expected), reason: 'Oracle case "$id" ($fn) drifted');
    }
  });

  group('Additional pure tree helpers', () {
    test('getNextSelectedItem picks next item, previous item, or first on miss', () {
      final tree = <HostItem>[
        LocalHostItem(id: HostId('1')),
        FolderHostItem(
          id: HostId('2'),
          children: <HostItem>[
            LocalHostItem(id: HostId('2.1')),
            LocalHostItem(id: HostId('2.2')),
          ],
        ),
        LocalHostItem(id: HostId('3')),
      ];

      expect(
        getNextSelectedItem(tree, (item) => item.id == HostId('2.1'))?.id,
        HostId('2.2'),
      );
      expect(
        getNextSelectedItem(tree, (item) => item.id == HostId('3'))?.id,
        HostId('2.2'),
      );
      // When no item matches, lastIdx + 1 evaluates to 0 and returns the first node.
      expect(
        getNextSelectedItem(tree, (item) => item.id == HostId('missing'))?.id,
        HostId('1'),
      );
      expect(
        getNextSelectedItem(const <HostItem>[], (_) => true),
        isNull,
      );
    });

    test('tree operations do not mutate caller inputs and return unmodifiable lists', () {
      final input = <HostItem>[
        FolderHostItem(
          id: HostId('f1'),
          folderMode: FolderMode.multiple,
          on: false,
          children: <HostItem>[
            LocalHostItem(id: HostId('c1'), on: false),
            LocalHostItem(id: HostId('c2'), on: true),
          ],
        ),
      ];

      final toggled = setOnStateOfItem(
        input,
        HostId('c1'),
        true,
        defaultChoiceMode: FolderMode.multiple,
        multiChoseFolderSwitchAll: true,
      );

      expect(input[0].on, isFalse);
      expect(toggled[0].on, isTrue);
      expect(
        () => toggled.add(LocalHostItem(id: HostId('extra'))),
        throwsUnsupportedError,
      );
    });

    test('setOnStateOfItem handles single-choice top-level with switch-all', () {
      final input = <HostItem>[
        LocalHostItem(id: HostId('1'), on: false),
        FolderHostItem(
          id: HostId('f2'),
          folderMode: FolderMode.multiple,
          on: true,
          children: <HostItem>[
            LocalHostItem(id: HostId('f2.1'), on: true),
          ],
        ),
      ];

      final toggled = setOnStateOfItem(
        input,
        HostId('1'),
        true,
        defaultChoiceMode: FolderMode.single,
        multiChoseFolderSwitchAll: true,
      );

      expect(toggled[0].on, isTrue);
      expect(toggled[1].on, isFalse);
      final folder = toggled[1];
      expect(folder, isA<FolderHostItem>());
      if (folder is FolderHostItem) {
        expect(folder.children[0].on, isFalse);
      }
    });
  });
}
