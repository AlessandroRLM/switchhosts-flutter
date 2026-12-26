import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/hosts/hosts.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';

Future<Directory> _createTempRoot(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup failures in test teardown.
    }
  });
  return dir;
}

Future<int> _countEntryFiles(StoragePaths paths) async {
  if (!await paths.entriesDir.exists()) return 0;
  var count = 0;
  await for (final entity in paths.entriesDir.list(followLinks: false)) {
    if (entity is File && entity.path.endsWith('.hosts')) {
      count++;
    }
  }
  return count;
}

List<HostItem> _buildNestedFixture() => <HostItem>[
  LocalHostItem(id: HostId('1')),
  LocalHostItem(id: HostId('2')),
  FolderHostItem(
    id: HostId('3'),
    children: <HostItem>[
      LocalHostItem(id: HostId('3.1')),
      LocalHostItem(id: HostId('3.2')),
      FolderHostItem(
        id: HostId('3.3'),
        children: <HostItem>[
          LocalHostItem(id: HostId('3.3.1')),
          LocalHostItem(id: HostId('3.3.2')),
          LocalHostItem(id: HostId('3.3.3')),
        ],
      ),
      LocalHostItem(id: HostId('3.4')),
    ],
  ),
  LocalHostItem(id: HostId('4')),
];

Future<void> _seedElevenContents(HostsDataService service) async {
  const ids = <String>[
    '1',
    '2',
    '3',
    '3.1',
    '3.2',
    '3.3',
    '3.3.1',
    '3.3.2',
    '3.3.3',
    '3.4',
    '4',
  ];
  for (final id in ids) {
    final result = await service.setContent(HostId(id), '# $id');
    expect(result.isOk, isTrue);
  }
}

void main() {
  group('HostsDataService (trashcan parity)', () {
    test('basic add and delete hosts', () async {
      final root = await _createTempRoot('swh_hosts_basic_');
      final paths = StoragePaths.under(root);
      final repo = JsonStorageRepository(paths);
      const fixedNowMs = 1700000001234;
      final service = HostsDataService(repo, nowMs: () => fixedNowMs);

      final initial = (await repo.loadBasicData()).valueOrNull;
      expect(initial?.list, isEmpty);
      expect(initial?.trashcan, isEmpty);

      expect(
        (await service.setList(<HostItem>[LocalHostItem(id: HostId('111'))]))
            .isOk,
        isTrue,
      );
      expect((await service.getList()).valueOrNull, hasLength(1));
      expect((await repo.loadBasicData()).valueOrNull?.list, hasLength(1));
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);

      final moveOutcome = (await service.moveItemToTrashcan(
        HostId('111'),
      )).valueOrNull;
      expect(moveOutcome?.moved, isTrue);
      expect(moveOutcome?.wasActive, isFalse);
      expect((await service.getList()).valueOrNull, isEmpty);

      final trashList = (await service.getTrashcanList()).valueOrNull;
      expect(trashList, hasLength(1));
      expect(trashList?[0].item.id, HostId('111'));
      expect(trashList?[0].addedAtMs, fixedNowMs);
      expect(trashList?[0].parentId, isNull);

      expect(
        (await service.restoreItemFromTrashcan(HostId('111'))).valueOrNull,
        isTrue,
      );
      final restoredList = (await service.getList()).valueOrNull;
      expect(restoredList, hasLength(1));
      expect(restoredList?[0].id, HostId('111'));
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);

      expect(
        (await service.setContent(HostId('111'), 'hosts_111')).isOk,
        isTrue,
      );
      expect((await service.getContent(HostId('111'))).valueOrNull, 'hosts_111');

      expect(
        (await service.moveItemToTrashcan(HostId('111'))).valueOrNull?.moved,
        isTrue,
      );
      expect((await service.getList()).valueOrNull, isEmpty);
      expect((await service.getTrashcanList()).valueOrNull, hasLength(1));
      expect((await service.getContent(HostId('111'))).valueOrNull, 'hosts_111');

      expect(
        (await service.deleteItemFromTrashcan(HostId('111'))).valueOrNull,
        isTrue,
      );
      expect((await service.getList()).valueOrNull, isEmpty);
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);
      expect((await service.getContent(HostId('111'))).valueOrNull, '');
    });

    test('folder nested restore preserves append ordering', () async {
      final root = await _createTempRoot('swh_hosts_folder_');
      final paths = StoragePaths.under(root);
      final service = HostsDataService(
        JsonStorageRepository(paths),
        nowMs: () => 1700000002000,
      );

      expect((await service.setList(_buildNestedFixture())).isOk, isTrue);
      expect((await service.getList()).valueOrNull, hasLength(4));
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);

      expect(
        (await service.moveItemToTrashcan(HostId('2'))).valueOrNull?.moved,
        isTrue,
      );
      expect((await service.getList()).valueOrNull, hasLength(3));
      var trashList = (await service.getTrashcanList()).valueOrNull;
      expect(trashList, hasLength(1));
      expect(trashList?[0].item.id, HostId('2'));
      expect(trashList?[0].parentId, isNull);

      expect(
        (await service.restoreItemFromTrashcan(HostId('2'))).valueOrNull,
        isTrue,
      );
      var list = (await service.getList()).valueOrNull;
      expect(list, hasLength(4));
      expect(list?[3].id, HostId('2'));

      expect(
        (await service.moveItemToTrashcan(HostId('3.3.1'))).valueOrNull?.moved,
        isTrue,
      );
      list = (await service.getList()).valueOrNull;
      expect(list, hasLength(4));
      expect(list?[1].id, HostId('3'));
      final folder3AfterMove = list?[1];
      expect(folder3AfterMove, isA<FolderHostItem>());
      final nested33AfterMove = switch (folder3AfterMove) {
        final FolderHostItem f => f.children[2],
        LocalHostItem() ||
        RemoteHostItem() ||
        GroupHostItem() ||
        null => null,
      };
      expect(nested33AfterMove?.id, HostId('3.3'));
      expect(
        switch (nested33AfterMove) {
          final FolderHostItem f => f.children.map((c) => c.id.value).toList(),
          LocalHostItem() ||
          RemoteHostItem() ||
          GroupHostItem() ||
          null => const <String>[],
        },
        <String>['3.3.2', '3.3.3'],
      );

      trashList = (await service.getTrashcanList()).valueOrNull;
      expect(trashList, hasLength(1));
      expect(trashList?[0].item.id, HostId('3.3.1'));
      expect(trashList?[0].parentId, HostId('3.3'));

      expect(
        (await service.restoreItemFromTrashcan(HostId('3.3.1'))).valueOrNull,
        isTrue,
      );
      list = (await service.getList()).valueOrNull;
      final restoredNested33 = switch (list?[1]) {
        final FolderHostItem f => f.children[2],
        LocalHostItem() ||
        RemoteHostItem() ||
        GroupHostItem() ||
        null => null,
      };
      expect(restoredNested33?.id, HostId('3.3'));
      expect(
        switch (restoredNested33) {
          final FolderHostItem f => f.children.map((c) => c.id.value).toList(),
          LocalHostItem() ||
          RemoteHostItem() ||
          GroupHostItem() ||
          null => const <String>[],
        },
        <String>['3.3.2', '3.3.3', '3.3.1'],
      );
    });

    test('folder permanent delete cleans all descendant entry files', () async {
      final root = await _createTempRoot('swh_hosts_folder_del_');
      final paths = StoragePaths.under(root);
      final service = HostsDataService(
        JsonStorageRepository(paths),
        nowMs: () => 1700000003000,
      );

      expect((await service.setList(_buildNestedFixture())).isOk, isTrue);
      expect(await _countEntryFiles(paths), 0);

      await _seedElevenContents(service);
      expect((await service.getList()).valueOrNull, hasLength(4));
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);
      expect(await _countEntryFiles(paths), 11);
      expect((await service.getContent(HostId('1'))).valueOrNull, '# 1');

      expect(
        (await service.moveItemToTrashcan(HostId('3.2'))).valueOrNull?.moved,
        isTrue,
      );
      expect(await _countEntryFiles(paths), 11);
      expect(
        (await service.deleteItemFromTrashcan(HostId('3.2'))).valueOrNull,
        isTrue,
      );
      expect(await _countEntryFiles(paths), 10);

      expect(
        (await service.moveItemToTrashcan(HostId('3'))).valueOrNull?.moved,
        isTrue,
      );
      expect(await _countEntryFiles(paths), 10);
      expect(
        (await service.deleteItemFromTrashcan(HostId('3'))).valueOrNull,
        isTrue,
      );
      expect(await _countEntryFiles(paths), 3);
      expect((await service.getContent(HostId('1'))).valueOrNull, '# 1');
      expect((await service.getContent(HostId('2'))).valueOrNull, '# 2');
      expect((await service.getContent(HostId('4'))).valueOrNull, '# 4');
      expect((await service.getContent(HostId('3.3.1'))).valueOrNull, '');
    });

    test('clear trashcan removes all 11 entry files', () async {
      final root = await _createTempRoot('swh_hosts_clear_');
      final paths = StoragePaths.under(root);
      final service = HostsDataService(
        JsonStorageRepository(paths),
        nowMs: () => 1700000004000,
      );

      expect((await service.setList(_buildNestedFixture())).isOk, isTrue);
      expect(await _countEntryFiles(paths), 0);

      await _seedElevenContents(service);
      expect((await service.getList()).valueOrNull, hasLength(4));
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);
      expect(await _countEntryFiles(paths), 11);

      expect(
        (await service.moveManyToTrashcan(<HostId>[
          HostId('1'),
          HostId('2'),
          HostId('3'),
          HostId('4'),
        ])).isOk,
        isTrue,
      );
      expect(await _countEntryFiles(paths), 11);

      expect((await service.clearTrashcan()).valueOrNull, isTrue);
      expect(await _countEntryFiles(paths), 0);
      expect((await service.getList()).valueOrNull, isEmpty);
      expect((await service.getTrashcanList()).valueOrNull, isEmpty);
    });
  });

  group('HostsDataService (additional contracts)', () {
    test('reports wasActive and sets on=false when moving active item', () async {
      final root = await _createTempRoot('swh_hosts_active_');
      final service = HostsDataService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => 1700000005000,
      );

      await service.setList(<HostItem>[
        LocalHostItem(id: HostId('active'), title: 'Active', on: true),
        LocalHostItem(id: HostId('inactive'), title: 'Inactive', on: false),
      ]);

      final activeOutcome = (await service.moveItemToTrashcan(
        HostId('active'),
      )).valueOrNull;
      expect(activeOutcome?.moved, isTrue);
      expect(activeOutcome?.wasActive, isTrue);
      expect(activeOutcome?.entry?.item.on, isFalse);
      expect(activeOutcome?.entry?.addedAtMs, 1700000005000);

      final inactiveOutcome = (await service.moveItemToTrashcan(
        HostId('inactive'),
      )).valueOrNull;
      expect(inactiveOutcome?.moved, isTrue);
      expect(inactiveOutcome?.wasActive, isFalse);
      expect(inactiveOutcome?.entry?.item.on, isFalse);

      final missingOutcome = (await service.moveItemToTrashcan(
        HostId('does-not-exist'),
      )).valueOrNull;
      expect(
        missingOutcome,
        const TrashMoveOutcome(moved: false, wasActive: false),
      );
    });

    test('restore returns false when parent folder or trash entry is missing', () async {
      final root = await _createTempRoot('swh_hosts_missing_parent_');
      final service = HostsDataService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => 1700000006000,
      );

      await service.setList(<HostItem>[
        FolderHostItem(
          id: HostId('folder-a'),
          children: <HostItem>[LocalHostItem(id: HostId('child-a'))],
        ),
      ]);

      expect(
        (await service.restoreItemFromTrashcan(HostId('unknown'))).valueOrNull,
        isFalse,
      );

      await service.moveManyToTrashcan(<HostId>[
        HostId('child-a'),
        HostId('folder-a'),
      ]);
      expect((await service.getList()).valueOrNull, isEmpty);
      expect((await service.getTrashcanList()).valueOrNull, hasLength(2));

      final restoreOrphan = (await service.restoreItemFromTrashcan(
        HostId('child-a'),
      )).valueOrNull;
      expect(restoreOrphan, isFalse);
      expect((await service.getList()).valueOrNull, isEmpty);
      expect((await service.getTrashcanList()).valueOrNull, hasLength(2));

      expect(
        (await service.restoreItemFromTrashcan(HostId('folder-a'))).valueOrNull,
        isTrue,
      );
      expect(
        (await service.restoreItemFromTrashcan(HostId('child-a'))).valueOrNull,
        isTrue,
      );
      final restored = (await service.getList()).valueOrNull;
      expect(restored, hasLength(1));
      final restoredFolder = restored?[0];
      expect(
        switch (restoredFolder) {
          final FolderHostItem f => f.children.map((c) => c.id.value).toList(),
          LocalHostItem() ||
          RemoteHostItem() ||
          GroupHostItem() ||
          null => const <String>[],
        },
        <String>['child-a'],
      );
    });

    test('moveManyToTrashcan preserves sequential outcomes and getItem finds nested items', () async {
      final root = await _createTempRoot('swh_hosts_many_');
      var clock = 1000;
      final service = HostsDataService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => clock += 10,
      );

      await service.setList(_buildNestedFixture());
      final nested = (await service.getItem(HostId('3.3.2'))).valueOrNull;
      expect(nested?.id, HostId('3.3.2'));
      expect((await service.getItem(HostId('nope'))).valueOrNull, isNull);

      final outcomes = (await service.moveManyToTrashcan(<HostId>[
        HostId('3.3.2'),
        HostId('nope'),
        HostId('4'),
      ])).valueOrNull;

      expect(outcomes, hasLength(3));
      expect(outcomes?[0].moved, isTrue);
      expect(outcomes?[0].entry?.addedAtMs, 1010);
      expect(outcomes?[0].entry?.parentId, HostId('3.3'));
      expect(outcomes?[1].moved, isFalse);
      expect(outcomes?[2].moved, isTrue);
      expect(outcomes?[2].entry?.addedAtMs, 1020);
      expect(outcomes?[2].entry?.parentId, isNull);
    });

    test('setContent and getContent normalize line endings to LF', () async {
      final root = await _createTempRoot('swh_hosts_newlines_');
      final paths = StoragePaths.under(root);
      final repo = JsonStorageRepository(paths);
      final service = HostsDataService(repo);

      await service.setContent(HostId('nl'), '127.0.0.1 a\r\n127.0.0.1 b\r127.0.0.1 c');
      final rawOnDisk = (await repo.readEntryContent(HostId('nl'))).valueOrNull;
      expect(rawOnDisk, '127.0.0.1 a\n127.0.0.1 b\n127.0.0.1 c');

      final readBack = (await service.getContent(HostId('nl'))).valueOrNull;
      expect(readBack, '127.0.0.1 a\n127.0.0.1 b\n127.0.0.1 c');
    });

    test('deleteItemFromTrashcan returns false for unknown id', () async {
      final root = await _createTempRoot('swh_hosts_del_missing_');
      final service = HostsDataService(
        JsonStorageRepository(StoragePaths.under(root)),
      );

      expect(
        (await service.deleteItemFromTrashcan(HostId('missing'))).valueOrNull,
        isFalse,
      );
    });
  });
}
