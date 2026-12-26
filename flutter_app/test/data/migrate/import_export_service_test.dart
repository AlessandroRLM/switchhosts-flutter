import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/migrate/migrate.dart';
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

Future<void> _seedExistingRepo(JsonStorageRepository repo) async {
  final sentinel = <HostItem>[
    LocalHostItem(id: HostId('keep-1'), title: 'Sentinel', on: true),
  ];
  expect((await repo.writeManifest(sentinel)).isOk, isTrue);
  expect(
    (await repo.writeEntryContent(HostId('keep-1'), '127.0.0.1 sentinel.local'))
        .isOk,
    isTrue,
  );
  expect(
    (await repo.writeTrashcan(<TrashcanEntry>[
      TrashcanEntry(
        item: LocalHostItem(id: HostId('trash-keep'), title: 'OldTrash'),
        addedAtMs: 111,
      ),
    ])).isOk,
    isTrue,
  );
}

Future<void> _expectExistingRepoUntouched(JsonStorageRepository repo) async {
  final manifest = (await repo.readManifest()).valueOrNull;
  expect(manifest?.list, <HostItem>[
    LocalHostItem(id: HostId('keep-1'), title: 'Sentinel', on: true),
  ]);
  final content = (await repo.readEntryContent(HostId('keep-1'))).valueOrNull;
  expect(content, '127.0.0.1 sentinel.local');
  final trashcan = (await repo.readTrashcan()).valueOrNull;
  expect(trashcan?.length, 1);
  expect(trashcan?.first.item.id, HostId('trash-keep'));
}

String _errorCode(MigrateError error) => switch (error) {
  MigrateParseError() => error.code,
  MigrateInvalidData() => error.code,
  MigrateInvalidV3Data() => error.code,
  MigrateNewVersion() => error.code,
  MigrateInvalidDataKey() => error.code,
  MigrateNetworkError() => error.code,
  MigrateStorageFailure() => error.code,
};

void main() {
  group('ImportExportService export/import round-trip', () {
    test('exports v4.3.0-compatible JSON and round-trips into clean repo', () async {
      final srcRoot = await _createTempRoot('swh_export_src_');
      final dstRoot = await _createTempRoot('swh_export_dst_');
      final srcRepo = JsonStorageRepository(StoragePaths.under(srcRoot));
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));

      final tree = <HostItem>[
        LocalHostItem(
          id: HostId('0'),
          title: 'System Hosts',
          isSys: true,
        ),
        LocalHostItem(
          id: HostId('local-1'),
          title: 'Dev',
          on: true,
        ),
        RemoteHostItem(
          id: HostId('remote-1'),
          title: 'Team',
          on: false,
          url: 'https://example.test/hosts',
          refreshInterval: 3600,
        ),
        GroupHostItem(
          id: HostId('group-1'),
          title: 'Bundle',
          on: true,
          include: <HostId>[HostId('local-1'), HostId('remote-1')],
        ),
        FolderHostItem(
          id: HostId('folder-1'),
          title: 'Work',
          folderMode: FolderMode.single,
          folderOpen: true,
          children: <HostItem>[
            LocalHostItem(
              id: HostId('child-1'),
              title: 'API',
              on: true,
            ),
          ],
        ),
      ];
      final trashcan = <TrashcanEntry>[
        TrashcanEntry(
          item: LocalHostItem(id: HostId('deleted-1'), title: 'Archived'),
          addedAtMs: 1700000000000,
          parentId: HostId('folder-1'),
        ),
      ];

      expect((await srcRepo.writeManifest(tree)).isOk, isTrue);
      expect((await srcRepo.writeTrashcan(trashcan)).isOk, isTrue);
      expect(
        (await srcRepo.writeEntryContent(
          HostId('local-1'),
          '127.0.0.1 dev.local',
        )).isOk,
        isTrue,
      );
      expect(
        (await srcRepo.writeEntryContent(
          HostId('remote-1'),
          '10.0.0.1 team.internal',
        )).isOk,
        isTrue,
      );
      expect(
        (await srcRepo.writeEntryContent(
          HostId('child-1'),
          '127.0.0.1 api.local',
        )).isOk,
        isTrue,
      );

      final exporter = ImportExportService(srcRepo);
      final exportResult = await exporter.exportToJsonString();
      final exportedJson = exportResult.valueOrNull;
      expect(exportedJson, isNotNull);

      final Object? decoded = jsonDecode(exportedJson ?? '');
      expect(decoded, isA<Map<String, Object?>>());
      if (decoded case {
        'version': final List<Object?> version,
        'data': {
          'dict': {'meta': {'version': final List<Object?> metaVersion}},
          'list': {
            'tree': final List<Object?> exportedTree,
            'trashcan': final List<Object?> exportedTrashcan,
          },
          'collection': {'hosts': {'data': final List<Object?> exportedHosts}},
        },
      }) {
        expect(version, <int>[4, 3, 0, 0]);
        expect(metaVersion, <int>[4, 3, 0, 0]);
        expect(exportedTree.length, 5);
        expect(exportedTrashcan.length, 1);
        final exportedIds = <Object?>[
          for (final entry in exportedHosts)
            if (entry case {'id': final Object? id}) id,
        ];
        expect(exportedIds, isNot(contains('0')));
        expect(exportedIds, <String>['local-1', 'remote-1', 'child-1']);
      } else {
        fail('Exported JSON did not match expected v4.3.0 structure.');
      }

      final importer = ImportExportService(dstRepo);
      final importResult = await importer.importFromJsonString(exportedJson ?? '');
      expect(
        importResult.valueOrNull,
        const ImportSummary(
          itemCount: 6,
          contentCount: 3,
          trashcanCount: 1,
          detectedFormat: 'v4',
        ),
      );

      final loaded = (await dstRepo.loadBasicData()).valueOrNull;
      expect(loaded?.version, kDefaultSchemaVersion);
      expect(loaded?.list.length, 5);
      expect(loaded?.trashcan, trashcan);
      expect(
        (await dstRepo.readEntryContent(HostId('local-1'))).valueOrNull,
        '127.0.0.1 dev.local',
      );
      expect(
        (await dstRepo.readEntryContent(HostId('remote-1'))).valueOrNull,
        '10.0.0.1 team.internal',
      );
      expect(
        (await dstRepo.readEntryContent(HostId('child-1'))).valueOrNull,
        '127.0.0.1 api.local',
      );
      expect(
        await StoragePaths.under(dstRoot).entriesDir.list().length,
        3,
      );
    });

    test('exportToFile and importFromFile round-trip on disk', () async {
      final srcRoot = await _createTempRoot('swh_file_src_');
      final dstRoot = await _createTempRoot('swh_file_dst_');
      final backupRoot = await _createTempRoot('swh_file_bak_');
      final backupFile = File(joinStoragePath(backupRoot.path, 'swh_data.json'));

      final srcRepo = JsonStorageRepository(StoragePaths.under(srcRoot));
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));

      expect(
        (await srcRepo.writeManifest(<HostItem>[
          LocalHostItem(id: HostId('a'), title: 'Alpha', on: true),
        ])).isOk,
        isTrue,
      );
      expect(
        (await srcRepo.writeEntryContent(HostId('a'), '127.0.0.1 alpha.local'))
            .isOk,
        isTrue,
      );

      final exportFileResult = await ImportExportService(
        srcRepo,
      ).exportToFile(backupFile);
      expect(exportFileResult.valueOrNull?.path, backupFile.path);
      expect(await backupFile.exists(), isTrue);

      final importResult = await ImportExportService(
        dstRepo,
      ).importFromFile(backupFile);
      expect(
        importResult.valueOrNull,
        const ImportSummary(
          itemCount: 1,
          contentCount: 1,
          trashcanCount: 0,
          detectedFormat: 'v4',
        ),
      );
      expect(
        (await dstRepo.readEntryContent(HostId('a'))).valueOrNull,
        '127.0.0.1 alpha.local',
      );
    });

    test('imports v4 backup with history records and missing parent_id', () async {
      final dstRoot = await _createTempRoot('swh_v4_hist_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));

      final raw = jsonEncode(<String, Object?>{
        'version': <int>[4, 2, 0, 1],
        'data': <String, Object?>{
          'list': <String, Object?>{
            'tree': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'n1',
                'title': 'Local One',
                'type': 'local',
                'on': true,
              },
            ],
            'trashcan': <Map<String, Object?>>[
              <String, Object?>{
                'data': <String, Object?>{
                  'id': 't1',
                  'title': 'Old Item',
                  'type': 'local',
                },
                'add_time_ms': 42,
              },
            ],
          },
          'collection': <String, Object?>{
            'hosts': <String, Object?>{
              'data': <Map<String, Object?>>[
                <String, Object?>{'id': '0', 'content': 'skip system'},
                <String, Object?>{'id': 'n1', 'content': '127.0.0.1 n1.local'},
              ],
            },
            'history': <String, Object?>{
              'data': <Map<String, Object?>>[
                <String, Object?>{
                  '_id': 'hist-1',
                  'content': '127.0.0.1 prev.local',
                  'add_time_ms': 1000,
                },
              ],
            },
          },
        },
      });

      final result = await ImportExportService(dstRepo).importFromJsonString(raw);
      expect(
        result.valueOrNull,
        const ImportSummary(
          itemCount: 1,
          contentCount: 1,
          trashcanCount: 1,
          detectedFormat: 'v4',
        ),
      );
      final histories = (await dstRepo.readHistories()).valueOrNull;
      expect(histories?.length, 1);
      expect(histories?.first.id, HistoryId('hist-1'));
      final trashcan = (await dstRepo.readTrashcan()).valueOrNull;
      expect(trashcan?.first.parentId, isNull);
    });
  });

  group('ImportExportService v3 compatibility', () {
    test('maps where->type, refresh_interval hours->seconds, and moves inline content', () async {
      final dstRoot = await _createTempRoot('swh_v3_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));
      await _seedExistingRepo(dstRepo);

      final v3Payload = jsonEncode(<String, Object?>{
        'version': <int>[3, 5, 0, 0],
        'list': <Map<String, Object?>>[
          <String, Object?>{
            'id': '0',
            'title': 'System',
            'where': 'local',
            'content': 'ignored system content',
          },
          <String, Object?>{
            'id': 'v3-local',
            'title': 'Legacy Local',
            'where': 'local',
            'on': true,
            'content': '127.0.0.1 legacy.local',
          },
          <String, Object?>{
            'id': 'v3-remote',
            'title': 'Legacy Remote',
            'where': 'remote',
            'url': 'https://example.test/v3.hosts',
            'refresh_interval': 2,
            'content': '10.0.0.2 remote.local',
          },
          <String, Object?>{
            'id': 'v3-folder',
            'title': 'Legacy Folder',
            'where': 'folder',
            'content': 'folder content must not become entry',
            'children': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'v3-half-hour',
                'title': 'Half Hour Remote',
                'where': 'remote',
                'refresh_interval': 0.5,
                'content': '10.0.0.3 half.local',
              },
              <String, Object?>{
                'id': 'v3-group',
                'title': 'Legacy Group',
                'where': 'group',
                'include': <String>['v3-local'],
                'content': 'group content must not become entry',
              },
            ],
          },
        ],
      });

      final result = await ImportExportService(
        dstRepo,
      ).importFromJsonString(v3Payload);
      expect(
        result.valueOrNull,
        const ImportSummary(
          itemCount: 6,
          contentCount: 3,
          trashcanCount: 0,
          detectedFormat: 'v3',
        ),
      );

      final manifest = (await dstRepo.readManifest()).valueOrNull;
      expect(manifest?.version, kDefaultSchemaVersion);
      final list = manifest?.list ?? const <HostItem>[];
      expect(list.length, 4);

      expect(list[1], isA<LocalHostItem>());
      expect(list[1].content, isNull);
      expect(list[2], isA<RemoteHostItem>());
      if (list[2] case final RemoteHostItem remote) {
        expect(remote.refreshInterval, 7200);
        expect(remote.content, isNull);
      }

      if (list[3] case final FolderHostItem folder) {
        expect(folder.content, '');
        expect(folder.children.length, 2);
        if (folder.children[0] case final RemoteHostItem halfHour) {
          expect(halfHour.refreshInterval, 1800);
          expect(halfHour.content, isNull);
        } else {
          fail('Expected RemoteHostItem for v3-half-hour.');
        }
        if (folder.children[1] case final GroupHostItem group) {
          expect(group.content, '');
          expect(group.include, <HostId>[HostId('v3-local')]);
        } else {
          fail('Expected GroupHostItem for v3-group.');
        }
      } else {
        fail('Expected FolderHostItem for v3-folder.');
      }

      expect(
        (await dstRepo.readEntryContent(HostId('v3-local'))).valueOrNull,
        '127.0.0.1 legacy.local',
      );
      expect(
        (await dstRepo.readEntryContent(HostId('v3-remote'))).valueOrNull,
        '10.0.0.2 remote.local',
      );
      expect(
        (await dstRepo.readEntryContent(HostId('v3-half-hour'))).valueOrNull,
        '10.0.0.3 half.local',
      );
      expect(
        await File(
          joinStoragePath(
            StoragePaths.under(dstRoot).entriesDir.path,
            '0.hosts',
          ),
        ).exists(),
        isFalse,
      );
      expect((await dstRepo.readTrashcan()).valueOrNull, isEmpty);
    });
  });

  group('ImportExportService v5 backup compatibility', () {
    test('imports switchhosts-backup format even when version major is 5', () async {
      final dstRoot = await _createTempRoot('swh_v5_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));

      final v5Payload = jsonEncode(<String, Object?>{
        'format': kBackupFormatV5,
        'schemaVersion': kBackupSchemaVersionV5,
        'version': <int>[5, 0, 0, 0],
        'exportedAt': '2026-04-11T12:00:00Z',
        'manifest': <String, Object?>{
          'format': kManifestFormat,
          'schemaVersion': kManifestSchemaVersion,
          'root': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'v5-1',
              'title': 'V5 Host',
              'type': 'local',
              'on': true,
            },
          ],
        },
        'entries': <String, Object?>{
          '0': 'ignore system',
          'v5-1': '127.0.0.1 v5.local',
        },
        'trashcan': <String, Object?>{
          'format': kTrashcanFormat,
          'schemaVersion': kTrashcanSchemaVersion,
          'items': <Map<String, Object?>>[
            <String, Object?>{
              'data': <String, Object?>{
                'id': 'v5-trash',
                'title': 'Trashed V5',
                'type': 'local',
              },
              'add_time_ms': 999,
              'parent_id': null,
            },
          ],
        },
      });

      final result = await ImportExportService(
        dstRepo,
      ).importFromJsonString(v5Payload);
      expect(
        result.valueOrNull,
        const ImportSummary(
          itemCount: 1,
          contentCount: 1,
          trashcanCount: 1,
          detectedFormat: 'v5',
        ),
      );
      expect(
        (await dstRepo.readEntryContent(HostId('v5-1'))).valueOrNull,
        '127.0.0.1 v5.local',
      );
      expect((await dstRepo.readTrashcan()).valueOrNull?.length, 1);
    });
  });

  group('ImportExportService importFromUrl', () {
    test('imports valid remote backup via injected fetcher without network', () async {
      final dstRoot = await _createTempRoot('swh_url_ok_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));
      Uri? requested;

      final payload = jsonEncode(<String, Object?>{
        'version': <int>[4, 3, 0, 0],
        'data': <String, Object?>{
          'list': <String, Object?>{
            'tree': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'net-1',
                'title': 'Remote Backup',
                'type': 'local',
              },
            ],
            'trashcan': const <Map<String, Object?>>[],
          },
          'collection': <String, Object?>{
            'hosts': <String, Object?>{
              'data': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'net-1',
                  'content': '127.0.0.1 remote-backup.local',
                },
              ],
            },
          },
        },
      });

      final service = ImportExportService(
        dstRepo,
        fetcher: (uri) async {
          requested = uri;
          return Ok<String, MigrateError>(payload);
        },
      );

      final uri = Uri.parse('https://example.test/backup.json');
      final result = await service.importFromUrl(uri);
      expect(requested, uri);
      expect(result.valueOrNull?.detectedFormat, 'v4');
      expect(
        (await dstRepo.readEntryContent(HostId('net-1'))).valueOrNull,
        '127.0.0.1 remote-backup.local',
      );
    });

    test('rejects bad URL schemes, missing host, and propagates fetch errors', () async {
      final dstRoot = await _createTempRoot('swh_url_err_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));
      await _seedExistingRepo(dstRepo);
      var fetchCalls = 0;

      final service = ImportExportService(
        dstRepo,
        fetcher: (_) async {
          fetchCalls++;
          return const Err<String, MigrateError>(
            MigrateNetworkError(message: 'HTTP 404', statusCode: 404),
          );
        },
      );

      final ftpResult = await service.importFromUrl(
        Uri.parse('ftp://example.test/backup.json'),
      );
      expect(ftpResult.errorOrNull, isA<MigrateNetworkError>());
      expect(fetchCalls, 0);

      final emptyHostResult = await service.importFromUrl(
        Uri.parse('https:///backup.json'),
      );
      expect(emptyHostResult.errorOrNull, isA<MigrateNetworkError>());
      expect(fetchCalls, 0);

      final httpError = await service.importFromUrl(
        Uri.parse('http://example.test/missing.json'),
      );
      expect(
        httpError.errorOrNull,
        const MigrateNetworkError(message: 'HTTP 404', statusCode: 404),
      );
      expect(fetchCalls, 1);

      await _expectExistingRepoUntouched(dstRepo);
    });
  });

  group('ImportExportService failure modes preserve existing data', () {
    test('rejects invalid inputs with exact v4.3.0 error codes without partial writes', () async {
      final dstRoot = await _createTempRoot('swh_failures_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));
      await _seedExistingRepo(dstRepo);
      final service = ImportExportService(dstRepo);

      final cases = <(String name, String payload, String expectedCode)>[
        ('invalid JSON', '{not json', 'parse_error'),
        ('non-object JSON', '[1, 2, 3]', 'invalid_data'),
        ('missing version', '{"data": {}}', 'invalid_data'),
        ('unsupported old version', '{"version": [2, 0, 0, 0]}', 'invalid_data'),
        ('future version 5 without v5 format', '{"version": [5, 0, 0, 0], "data": {}}', 'new_version'),
        ('missing data key in v4', '{"version": [4, 3, 0, 0]}', 'invalid_data_key'),
        (
          'corrupt v4 trashcan after valid tree',
          jsonEncode(<String, Object?>{
            'version': <int>[4, 3, 0, 0],
            'data': <String, Object?>{
              'list': <String, Object?>{
                'tree': <Map<String, Object?>>[
                  <String, Object?>{'id': 'tmp', 'type': 'local'},
                ],
                'trashcan': <Object?>['bad-entry'],
              },
              'collection': <String, Object?>{
                'hosts': <String, Object?>{
                  'data': <Map<String, Object?>>[
                    <String, Object?>{'id': 'tmp', 'content': 'should not persist'},
                  ],
                },
              },
            },
          }),
          'invalid_data',
        ),
        (
          'missing v3 list',
          jsonEncode(<String, Object?>{'version': <int>[3, 5, 0, 0]}),
          'invalid_v3_data',
        ),
        (
          'invalid v3 nested child',
          jsonEncode(<String, Object?>{
            'version': <int>[3, 5, 0, 0],
            'list': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'folder',
                'where': 'folder',
                'children': <Map<String, Object?>>[
                  <String, Object?>{'where': 'local', 'content': 'missing id'},
                ],
              },
            ],
          }),
          'invalid_v3_data',
        ),
        (
          'invalid v5 missing manifest',
          jsonEncode(<String, Object?>{
            'format': kBackupFormatV5,
            'version': <int>[5, 0, 0, 0],
          }),
          'invalid_data',
        ),
        (
          'invalid v5 non-string entry content',
          jsonEncode(<String, Object?>{
            'format': kBackupFormatV5,
            'version': <int>[5, 0, 0, 0],
            'manifest': <String, Object?>{'root': const <Object?>[]},
            'entries': <String, Object?>{'bad': 123},
          }),
          'invalid_data',
        ),
        (
          'path traversal entry id rejected before commit',
          jsonEncode(<String, Object?>{
            'version': <int>[4, 3, 0, 0],
            'data': <String, Object?>{
              'list': <String, Object?>{'tree': const <Object?>[]},
              'collection': <String, Object?>{
                'hosts': <String, Object?>{
                  'data': <Map<String, Object?>>[
                    <String, Object?>{'id': '../evil', 'content': 'nope'},
                  ],
                },
              },
            },
          }),
          'storage_error',
        ),
      ];

      for (final (name, payload, expectedCode) in cases) {
        final result = await service.importFromJsonString(payload);
        final error = result.errorOrNull;
        expect(error, isNotNull, reason: 'Expected failure for: $name');
        if (error != null) {
          expect(_errorCode(error), expectedCode, reason: 'Case: $name');
        }
        await _expectExistingRepoUntouched(dstRepo);
      }

      expect(
        await File(
          joinStoragePath(
            StoragePaths.under(dstRoot).entriesDir.path,
            'tmp.hosts',
          ),
        ).exists(),
        isFalse,
      );
    });

    test('importFromFile returns MigrateStorageFailure for missing file', () async {
      final dstRoot = await _createTempRoot('swh_missing_file_');
      final dstRepo = JsonStorageRepository(StoragePaths.under(dstRoot));
      await _seedExistingRepo(dstRepo);

      final missing = File(joinStoragePath(dstRoot.path, 'does_not_exist.json'));
      final result = await ImportExportService(dstRepo).importFromFile(missing);
      expect(result.errorOrNull, isA<MigrateStorageFailure>());
      await _expectExistingRepoUntouched(dstRepo);
    });
  });
}
