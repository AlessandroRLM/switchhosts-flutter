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

Future<void> _writeJsonFile(File file, Object payload) async {
  await file.parent.create(recursive: true);
  await file.writeAsString(jsonEncode(payload));
}

Future<void> _seedPotDbFixture(Directory root) async {
  final layout = PotDbLayout.at(root);

  await _writeJsonFile(layout.treeFile, <Object?>[
    <String, Object?>{'id': 'local-1', 'title': 'Work', 'type': 'local', 'on': true},
    null,
    <String, Object?>{
      'id': 'folder-1',
      'title': 'Projects',
      'type': 'folder',
      'folder_mode': 1,
      'folder_open': true,
      'children': <Object?>[
        <String, Object?>{
          'id': 'remote-1',
          'title': 'Blocklist',
          'type': 'remote',
          'on': false,
          'url': 'https://example.com/hosts',
          'refresh_interval': 3600,
        },
      ],
    },
  ]);

  await _writeJsonFile(layout.trashcanFile, <Object?>[
    <String, Object?>{
      'data': <String, Object?>{'id': 'old-1', 'title': 'Old 1', 'type': 'local'},
      'add_time_ms': 1700000000000,
      'parent_id': 'folder-1',
    },
    <String, Object?>{
      'data': <String, Object?>{'id': 'old-2', 'title': 'Old 2', 'type': 'local'},
      'add_time_ms': 1700000000100,
    },
  ]);

  await _writeJsonFile(layout.cfgFile, <String, Object?>{
    'theme': 'dark',
    'locale': 'fr',
    'left_panel_width': 310,
    'http_api_on': true,
    'env': 'PROD',
  });

  final hostsDir = layout.hostsCollectionDir;
  await _writeJsonFile(
    File(joinStoragePath(hostsDir.path, 'ids.json')),
    <String>['sys0', 'h1', 'h2', 'missing_doc'],
  );
  await _writeJsonFile(
    File(joinStoragePath(joinStoragePath(hostsDir.path, 'data'), 'sys0.json')),
    <String, Object?>{'_id': 'sys0', 'id': '0', 'content': 'system snapshot'},
  );
  await _writeJsonFile(
    File(joinStoragePath(joinStoragePath(hostsDir.path, 'data'), 'h1.json')),
    <String, Object?>{'_id': 'h1', 'id': 'local-1', 'content': '127.0.0.1 work.test\n'},
  );
  await _writeJsonFile(
    File(joinStoragePath(joinStoragePath(hostsDir.path, 'data'), 'h2.json')),
    <String, Object?>{'_id': 'h2', 'id': 'remote-1', 'content': '0.0.0.0 ads.test\n'},
  );

  final historyDir = layout.historyCollectionDir;
  await _writeJsonFile(
    File(joinStoragePath(historyDir.path, 'ids.json')),
    <String>['hist_a', 'hist_b'],
  );
  await _writeJsonFile(
    File(joinStoragePath(joinStoragePath(historyDir.path, 'data'), 'hist_a.json')),
    <String, Object?>{
      '_id': 'hist_a',
      'id': 'hist-1',
      'content': '127.0.0.1 v1\n',
      'add_time_ms': 1000,
      'label': 'First',
    },
  );
  await _writeJsonFile(
    File(joinStoragePath(joinStoragePath(historyDir.path, 'data'), 'hist_b.json')),
    <String, Object?>{
      '_id': 'hist_b',
      'content': '127.0.0.1 v2\n',
      'add_time_ms': 2000,
    },
  );
}

void main() {
  group('PotDbReader and migrateFromPotDb', () {
    test('detects absence and presence of legacy data', () async {
      final emptyRoot = await _createTempRoot('swh_potdb_empty_');
      final emptyLayout = PotDbLayout.at(emptyRoot);
      expect(await emptyLayout.hasLegacyData(), isFalse);

      final seededRoot = await _createTempRoot('swh_potdb_seeded_');
      await _seedPotDbFixture(seededRoot);
      final seededLayout = PotDbLayout.at(seededRoot);
      expect(await seededLayout.hasLegacyData(), isTrue);
    });

    test('reads snapshot preserving system node id 0 and skipping stray nulls', () async {
      final root = await _createTempRoot('swh_potdb_read_');
      await _seedPotDbFixture(root);
      final layout = PotDbLayout.at(root);

      final result = await const PotDbReader().read(layout);
      final snapshot = result.valueOrNull;
      expect(snapshot, isNotNull);
      expect(snapshot?.tree.length, 2);
      expect(snapshot?.trashcan.length, 2);
      expect(snapshot?.config['theme'], 'dark');
      expect(
        snapshot?.hostsContent,
        <(String, String)>[
          ('0', 'system snapshot'),
          ('local-1', '127.0.0.1 work.test\n'),
          ('remote-1', '0.0.0.0 ads.test\n'),
        ],
      );
      expect(snapshot?.history.length, 2);
    });

    test('migrates full fixture into JsonStorageRepository and filters id 0', () async {
      final sourceRoot = await _createTempRoot('swh_potdb_src_');
      final targetRoot = await _createTempRoot('swh_potdb_dst_');
      await _seedPotDbFixture(sourceRoot);

      final targetPaths = StoragePaths.under(targetRoot);
      final targetRepo = JsonStorageRepository(targetPaths);

      final migrationResult = await migrateFromPotDb(
        PotDbLayout.at(sourceRoot),
        targetRepo,
        schemaVersion: (4, 3, 0, 0),
      );
      final summary = migrationResult.valueOrNull;
      expect(
        summary,
        const PotDbMigrationSummary(
          entriesWritten: 2,
          entriesSkippedSystem: 1,
          historyWritten: 2,
          treeItemsImported: 2,
          trashcanItemsImported: 2,
          configFallbackToDefaults: false,
        ),
      );

      expect(
        await File(joinStoragePath(targetPaths.entriesDir.path, '0.hosts')).exists(),
        isFalse,
      );
      expect(
        await targetRepo.readEntryContent(HostId('local-1')),
        const Ok<String, StorageError>('127.0.0.1 work.test\n'),
      );
      expect(
        await targetRepo.readEntryContent(HostId('remote-1')),
        const Ok<String, StorageError>('0.0.0.0 ads.test\n'),
      );

      final manifest = (await targetRepo.readManifest()).valueOrNull;
      expect(manifest?.list.length, 2);
      expect(manifest?.list[0].id, HostId('local-1'));
      expect(manifest?.list[1], isA<FolderHostItem>());

      final trashcan = (await targetRepo.readTrashcan()).valueOrNull;
      expect(trashcan?.length, 2);
      expect(trashcan?[0].parentId, HostId('folder-1'));
      expect(trashcan?[1].parentId, isNull);

      final config = (await targetRepo.readConfig()).valueOrNull;
      expect(config?.theme, AppThemeMode.dark);
      expect(config?.locale, 'fr');
      expect(config?.leftPanelWidth, 310);
      expect(config?.httpApiOn, isTrue);
      expect(config?.writeMode, WriteMode.append);

      final histories = (await targetRepo.readHistories()).valueOrNull;
      expect(histories?.length, 2);
      expect(histories?[0].id, HistoryId('hist_b'));
      expect(histories?[1].id, HistoryId('hist-1'));
      expect(histories?[1].label, 'First');
    });

    test('falls back to default config when legacy cfg.json has invalid field type', () async {
      final sourceRoot = await _createTempRoot('swh_potdb_badcfg_src_');
      final targetRoot = await _createTempRoot('swh_potdb_badcfg_dst_');
      final layout = PotDbLayout.at(sourceRoot);
      await _writeJsonFile(layout.cfgFile, <String, Object?>{
        'left_panel_width': 'not-a-number',
      });

      final targetRepo = JsonStorageRepository(StoragePaths.under(targetRoot));
      final result = await migrateFromPotDb(layout, targetRepo);
      final summary = result.valueOrNull;
      expect(summary?.configFallbackToDefaults, isTrue);
      expect((await targetRepo.readConfig()).valueOrNull, const AppConfigs());
    });

    test('rejects path-traversal internal id in PotDb ids.json', () async {
      final sourceRoot = await _createTempRoot('swh_potdb_evil_');
      final layout = PotDbLayout.at(sourceRoot);
      await _writeJsonFile(
        File(joinStoragePath(layout.hostsCollectionDir.path, 'ids.json')),
        <String>['../secret'],
      );

      final result = await const PotDbReader().read(layout);
      expect(result.errorOrNull, isA<StorageInvalidIdError>());
    });
  });
}
