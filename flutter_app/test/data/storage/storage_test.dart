import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

void main() {
  group('StoragePaths', () {
    test('prefers SWITCHHOSTS_DATA_DIR over HOME', () {
      final result = StoragePaths.resolveDefault(
        environment: const <String, String>{
          'SWITCHHOSTS_DATA_DIR': '/tmp/custom-swh',
          'HOME': '/home/tester',
        },
      );

      final paths = result.valueOrNull;
      expect(paths, isNotNull);
      expect(paths?.root.path, '/tmp/custom-swh');
      expect(paths?.manifestFile.path, '/tmp/custom-swh/manifest.json');
      expect(paths?.trashcanFile.path, '/tmp/custom-swh/trashcan.json');
      expect(paths?.entriesDir.path, '/tmp/custom-swh/entries');
      expect(paths?.internalDir.path, '/tmp/custom-swh/internal');
      expect(paths?.configFile.path, '/tmp/custom-swh/internal/config.json');
      expect(paths?.stateFile.path, '/tmp/custom-swh/internal/state.json');
      expect(paths?.historiesDir.path, '/tmp/custom-swh/internal/histories');
    });

    test('falls back to HOME/.SwitchHosts and errors when HOME is absent', () {
      final fallback = StoragePaths.resolveDefault(
        environment: const <String, String>{'HOME': '/home/tester'},
      );
      expect(fallback.valueOrNull?.root.path, '/home/tester/.SwitchHosts');

      final blankOverride = StoragePaths.resolveDefault(
        environment: const <String, String>{
          'SWITCHHOSTS_DATA_DIR': '   ',
          'HOME': '/home/tester',
        },
      );
      expect(blankOverride.valueOrNull?.root.path, '/home/tester/.SwitchHosts');

      final missing = StoragePaths.resolveDefault(
        environment: const <String, String>{},
      );
      expect(
        missing,
        const Err<StoragePaths, StorageError>(StorageHomeDirNotFound()),
      );
    });

    test('ensureDirs creates layout and cleanupTmpFiles removes only .tmp', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final paths = StoragePaths.under(root);

      final ensureResult = await paths.ensureDirs();
      expect(ensureResult.isOk, isTrue);
      expect(await paths.entriesDir.exists(), isTrue);
      expect(await paths.internalDir.exists(), isTrue);
      expect(await paths.historiesDir.exists(), isTrue);

      final tmpFiles = <File>[
        File(joinStoragePath(paths.root.path, 'manifest.json.tmp')),
        File(joinStoragePath(paths.entriesDir.path, 'a.hosts.tmp')),
        File(joinStoragePath(paths.internalDir.path, 'config.json.tmp')),
        File(joinStoragePath(paths.historiesDir.path, 'h1.json.tmp')),
      ];
      final keepFile = File(joinStoragePath(paths.entriesDir.path, 'a.hosts'));

      for (final file in tmpFiles) {
        await file.writeAsString('partial');
      }
      await keepFile.writeAsString('127.0.0.1 localhost');

      final removed = await paths.cleanupTmpFiles();
      expect(removed, 4);
      for (final file in tmpFiles) {
        expect(await file.exists(), isFalse);
      }
      expect(await keepFile.exists(), isTrue);
    });
  });

  group('atomicWriteString and readStringIfExists', () {
    test('writes atomically, creates parent dirs, and leaves no .tmp', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final target = File(
        joinStoragePath(joinStoragePath(root.path, 'nested'), 'sample.json'),
      );

      final first = await atomicWriteString(target, '{"v":1}');
      expect(first.isOk, isTrue);
      expect(await target.readAsString(), '{"v":1}');
      expect(
        target.parent.listSync().where((e) => e.path.endsWith('.tmp')),
        isEmpty,
      );

      final second = await atomicWriteString(target, '{"v":2}');
      expect(second.isOk, isTrue);
      expect(await target.readAsString(), '{"v":2}');
      expect(
        target.parent.listSync().where((e) => e.path.endsWith('.tmp')),
        isEmpty,
      );
    });

    test('returns null when missing and StorageParseError on invalid utf8', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final missing = File(joinStoragePath(root.path, 'missing.txt'));
      expect(
        await readStringIfExists(missing),
        const Ok<String?, StorageError>(null),
      );

      final badUtf8 = File(joinStoragePath(root.path, 'bad.txt'));
      await badUtf8.writeAsBytes(const <int>[0xff, 0xfe, 0xfd]);
      final result = await readStringIfExists(badUtf8);
      expect(result.errorOrNull, isA<StorageParseError>());
    });
  });

  group('JsonStorageRepository', () {
    test('round-trips manifest with all HostItem variants', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));

      final empty = await repo.readManifest();
      expect(empty.valueOrNull?.list, isEmpty);
      expect(empty.valueOrNull?.version, kDefaultSchemaVersion);

      final items = <HostItem>[
        LocalHostItem(id: HostId('local-1'), title: 'Local', on: true),
        RemoteHostItem(
          id: HostId('remote-1'),
          title: 'Remote',
          on: false,
          url: 'https://example.com/hosts',
          lastRefresh: '2026-01-01 00:00:00',
          lastRefreshMs: 1767225600000,
          refreshInterval: 3600,
        ),
        GroupHostItem(
          id: HostId('group-1'),
          title: 'Group',
          on: true,
          include: <HostId>[HostId('local-1'), HostId('remote-1')],
        ),
        FolderHostItem(
          id: HostId('folder-1'),
          title: 'Folder',
          on: false,
          folderMode: FolderMode.single,
          folderOpen: true,
          children: <HostItem>[
            LocalHostItem(id: HostId('child-1'), title: 'Child', on: true),
          ],
        ),
      ];

      final writeResult = await repo.writeManifest(
        items,
        version: (4, 3, 0, 12),
      );
      expect(writeResult.isOk, isTrue);

      final readResult = await repo.readManifest();
      final data = readResult.valueOrNull;
      expect(data, isNotNull);
      expect(data?.list, items);
      expect(data?.version, (4, 3, 0, 12));
    });

    test('round-trips entries, returns empty for missing, deletes cleanly', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));
      final id = HostId('entry-1');

      final missingRead = await repo.readEntryContent(id);
      expect(missingRead, const Ok<String, StorageError>(''));

      final writeResult = await repo.writeEntryContent(
        id,
        '127.0.0.1 app.local\n',
      );
      expect(writeResult.isOk, isTrue);

      final readResult = await repo.readEntryContent(id);
      expect(readResult, const Ok<String, StorageError>('127.0.0.1 app.local\n'));

      final deleteResult = await repo.deleteEntryContent(id);
      expect(deleteResult.isOk, isTrue);
      expect(await repo.readEntryContent(id), const Ok<String, StorageError>(''));

      final deleteAgain = await repo.deleteEntryContent(id);
      expect(deleteAgain.isOk, isTrue);
    });

    test('rejects path-traversal HostId and HistoryId values', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));

      const invalidIds = <String>[
        '../evil',
        '..',
        '.',
        'nested/id',
        r'nested\id',
        'bad\u0000id',
        'foo..bar',
      ];

      for (final raw in invalidIds) {
        final hostId = HostId(raw);
        expect(
          (await repo.readEntryContent(hostId)).errorOrNull,
          isA<StorageInvalidIdError>(),
        );
        expect(
          (await repo.writeEntryContent(hostId, 'x')).errorOrNull,
          isA<StorageInvalidIdError>(),
        );
        expect(
          (await repo.deleteEntryContent(hostId)).errorOrNull,
          isA<StorageInvalidIdError>(),
        );

        final historyId = HistoryId(raw);
        expect(
          (await repo.writeHistory(
            HostsHistoryEntry(id: historyId, content: 'x', addedAtMs: 1),
          )).errorOrNull,
          isA<StorageInvalidIdError>(),
        );
        expect(
          (await repo.deleteHistory(historyId)).errorOrNull,
          isA<StorageInvalidIdError>(),
        );
      }
    });

    test('round-trips trashcan and config with envelope', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final paths = StoragePaths.under(root);
      final repo = JsonStorageRepository(paths);

      expect(
        (await repo.readTrashcan()).valueOrNull,
        isEmpty,
      );
      expect(
        (await repo.readConfig()).valueOrNull,
        const AppConfigs(),
      );

      final entries = <TrashcanEntry>[
        TrashcanEntry(
          item: LocalHostItem(id: HostId('deleted-1'), title: 'Old'),
          addedAtMs: 1700000000000,
          parentId: HostId('folder-1'),
        ),
        TrashcanEntry(
          item: LocalHostItem(id: HostId('deleted-2'), title: 'Root Old'),
          addedAtMs: 1700000001000,
        ),
      ];
      expect((await repo.writeTrashcan(entries)).isOk, isTrue);
      expect((await repo.readTrashcan()).valueOrNull, entries);

      const cfg = AppConfigs(
        locale: 'en',
        theme: AppThemeMode.dark,
        leftPanelWidth: 320,
        httpApiOn: true,
        writeMode: null,
        choiceMode: FolderMode.single,
      );
      expect((await repo.writeConfig(cfg)).isOk, isTrue);
      expect((await repo.readConfig()).valueOrNull, cfg);

      final Object? rawConfig = jsonDecode(await paths.configFile.readAsString());
      expect(rawConfig, isA<Map<String, Object?>>());
      if (rawConfig is Map<String, Object?>) {
        expect(rawConfig['format'], kConfigFormat);
        expect(rawConfig['schemaVersion'], kConfigSchemaVersion);
      }
    });

    test('round-trips histories sorted newest first and ignores .tmp files', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final paths = StoragePaths.under(root);
      final repo = JsonStorageRepository(paths);

      expect((await repo.readHistories()).valueOrNull, isEmpty);

      final h1 = HostsHistoryEntry(
        id: HistoryId('h-1'),
        content: 'first',
        addedAtMs: 1000,
        label: 'Initial',
      );
      final h2 = HostsHistoryEntry(
        id: HistoryId('h-2'),
        content: 'second',
        addedAtMs: 2000,
      );
      final h3 = HostsHistoryEntry(
        id: HistoryId('h-3'),
        content: 'tie-breaker',
        addedAtMs: 2000,
      );

      expect((await repo.writeHistory(h1)).isOk, isTrue);
      expect((await repo.writeHistory(h2)).isOk, isTrue);
      expect((await repo.writeHistory(h3)).isOk, isTrue);

      await File(
        joinStoragePath(paths.historiesDir.path, 'partial.json.tmp'),
      ).writeAsString('{broken');

      final list = (await repo.readHistories()).valueOrNull;
      expect(list, <HostsHistoryEntry>[h2, h3, h1]);

      expect((await repo.deleteHistory(HistoryId('h-2'))).isOk, isTrue);
      expect(
        (await repo.readHistories()).valueOrNull,
        <HostsHistoryEntry>[h3, h1],
      );
    });

    test('returns StorageParseError on corrupt JSON without overwriting file', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final paths = StoragePaths.under(root);
      final repo = JsonStorageRepository(paths);
      await paths.ensureDirs();

      await paths.manifestFile.writeAsString('{corrupt-manifest');
      await paths.trashcanFile.writeAsString('{corrupt-trashcan');
      await paths.configFile.writeAsString('{corrupt-config');
      await File(
        joinStoragePath(paths.historiesDir.path, 'bad.json'),
      ).writeAsString('{corrupt-history');

      expect((await repo.readManifest()).errorOrNull, isA<StorageParseError>());
      expect((await repo.readTrashcan()).errorOrNull, isA<StorageParseError>());
      expect((await repo.readConfig()).errorOrNull, isA<StorageParseError>());
      expect((await repo.readHistories()).errorOrNull, isA<StorageParseError>());

      expect(await paths.manifestFile.readAsString(), '{corrupt-manifest');
      expect(await paths.configFile.readAsString(), '{corrupt-config');
    });

    test('loadBasicData cleans inline content on folders and groups', () async {
      final root = await _createTempRoot('swh_storage_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));

      final tree = <HostItem>[
        LocalHostItem(
          id: HostId('local-1'),
          title: 'Local',
          content: '127.0.0.1 a.test',
        ),
        GroupHostItem(
          id: HostId('group-1'),
          title: 'Group',
          content: 'stale-group-content',
          include: <HostId>[HostId('local-1')],
        ),
        FolderHostItem(
          id: HostId('folder-1'),
          title: 'Folder',
          content: 'stale-folder-content',
          children: <HostItem>[
            GroupHostItem(
              id: HostId('group-2'),
              title: 'Nested Group',
              content: 'nested-stale-content',
            ),
          ],
        ),
      ];
      final trash = <TrashcanEntry>[
        TrashcanEntry(
          item: LocalHostItem(id: HostId('trash-1'), title: 'Deleted'),
          addedAtMs: 500,
        ),
      ];

      expect((await repo.writeManifest(tree, version: (4, 3, 0, 5))).isOk, isTrue);
      expect((await repo.writeTrashcan(trash)).isOk, isTrue);

      final result = await repo.loadBasicData();
      final basic = result.valueOrNull;
      expect(basic, isNotNull);
      expect(basic?.version, (4, 3, 0, 5));
      expect(basic?.trashcan, trash);
      expect(basic?.list[0].content, '127.0.0.1 a.test');
      expect(basic?.list[1].content, '');
      expect(basic?.list[2].content, '');
      final folder = basic?.list[2];
      expect(folder, isA<FolderHostItem>());
      if (folder is FolderHostItem) {
        expect(folder.children[0].content, '');
      }
    });
  });
}
