import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/history/history.dart';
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
  group('HostsHistoryService', () {
    test('returns empty list initially and orders recorded snapshots newest-first', () async {
      final root = await _createTempRoot('swh_history_order_');
      final repo = JsonStorageRepository(StoragePaths.under(root));
      var tick = 1000;
      var seq = 0;
      final service = HostsHistoryService(
        repo,
        nowMs: () => tick += 100,
        idGenerator: () => 'h-${++seq}',
      );

      expect((await service.getHistoryList()).valueOrNull, isEmpty);

      final first = (await service.recordSnapshot('first', label: 'initial'))
          .valueOrNull;
      final second = (await service.recordSnapshot('second')).valueOrNull;
      final third = (await service.recordSnapshot('third', label: 'latest'))
          .valueOrNull;

      expect(first?.id, HistoryId('h-1'));
      expect(first?.addedAtMs, 1100);
      expect(first?.label, 'initial');
      expect(second?.id, HistoryId('h-2'));
      expect(third?.id, HistoryId('h-3'));

      final list = (await service.getHistoryList()).valueOrNull;
      expect(
        list?.map((e) => (e.id.value, e.content, e.addedAtMs, e.label)).toList(),
        <(String, String, int, String?)>[
          ('h-3', 'third', 1300, 'latest'),
          ('h-2', 'second', 1200, null),
          ('h-1', 'first', 1100, 'initial'),
        ],
      );
    });

    test('prunes oldest entries when exceeding historyLimit', () async {
      final root = await _createTempRoot('swh_history_prune_');
      final paths = StoragePaths.under(root);
      var tick = 0;
      var seq = 0;
      final service = HostsHistoryService(
        JsonStorageRepository(paths),
        nowMs: () => tick += 10,
        idGenerator: () => 'snap-${++seq}',
      );

      for (var i = 1; i <= 5; i++) {
        final result = await service.recordSnapshot('v$i', historyLimit: 3);
        expect(result.isOk, isTrue);
      }

      final remaining = (await service.getHistoryList()).valueOrNull;
      expect(
        remaining?.map((e) => e.id.value).toList(),
        <String>['snap-5', 'snap-4', 'snap-3'],
      );
      expect(await File('${paths.historiesDir.path}/snap-1.json').exists(), isFalse);
      expect(await File('${paths.historiesDir.path}/snap-2.json').exists(), isFalse);
      expect(await File('${paths.historiesDir.path}/snap-5.json').exists(), isTrue);
    });

    test('does not prune when historyLimit is 0 (unlimited)', () async {
      final root = await _createTempRoot('swh_history_unlimited_');
      var tick = 0;
      var seq = 0;
      final service = HostsHistoryService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => tick += 10,
        idGenerator: () => 'u-${++seq}',
      );

      for (var i = 1; i <= 5; i++) {
        final result = await service.recordSnapshot('v$i', historyLimit: 0);
        expect(result.isOk, isTrue);
      }

      expect((await service.getHistoryList()).valueOrNull, hasLength(5));
    });

    test('deleteHistory and clearHistory remove persisted snapshots', () async {
      final root = await _createTempRoot('swh_history_delete_');
      var tick = 0;
      var seq = 0;
      final service = HostsHistoryService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => tick += 10,
        idGenerator: () => 'd-${++seq}',
      );

      await service.recordSnapshot('one');
      await service.recordSnapshot('two');
      await service.recordSnapshot('three');

      expect((await service.deleteHistory(HistoryId('d-2'))).isOk, isTrue);
      expect(
        (await service.getHistoryList()).valueOrNull?.map((e) => e.id.value).toList(),
        <String>['d-3', 'd-1'],
      );

      expect((await service.clearHistory()).isOk, isTrue);
      expect((await service.getHistoryList()).valueOrNull, isEmpty);
    });

    test('rejects empty id produced by idGenerator', () async {
      final root = await _createTempRoot('swh_history_bad_id_');
      final service = HostsHistoryService(
        JsonStorageRepository(StoragePaths.under(root)),
        nowMs: () => 500,
        idGenerator: () => '',
      );

      final result = await service.recordSnapshot('content');
      expect(result.errorOrNull, isA<StorageInvalidIdError>());
    });
  });

  group('CommandHistoryService', () {
    test('returns empty list when file is absent and persists cmd_history.json', () async {
      final root = await _createTempRoot('swh_cmd_history_persist_');
      final paths = StoragePaths.under(root);
      var tick = 2000;
      var seq = 0;
      final service = CommandHistoryService(
        paths,
        nowMs: () => tick += 50,
        idGenerator: () => 'cmd-${++seq}',
      );

      final cmdFile = File('${paths.internalDir.path}/cmd_history.json');
      expect(await cmdFile.exists(), isFalse);
      expect((await service.getHistoryList()).valueOrNull, isEmpty);

      final r1 = (await service.recordRun(
        const CommandRunResult(
          success: true,
          stdout: 'flushed',
          stderr: '',
          addedAtMs: 1999,
        ),
      )).valueOrNull;
      expect(r1?.id, 'cmd-1');
      expect(r1?.addedAtMs, 1999);
      expect(await cmdFile.exists(), isTrue);

      final r2 = (await service.recordOutput(
        success: false,
        stdout: '',
        stderr: 'boom',
      )).valueOrNull;
      expect(r2?.id, 'cmd-2');
      expect(r2?.addedAtMs, 2050);

      final r3 = (await service.recordRun(
        const CommandRunResult(
          id: 'custom-id',
          success: true,
          stdout: 'ok',
          stderr: '',
          addedAtMs: 3000,
        ),
      )).valueOrNull;
      expect(r3?.id, 'custom-id');

      final reloaded = (await service.getHistoryList()).valueOrNull;
      expect(
        reloaded?.map((e) => e.id).toList(),
        <String>['cmd-1', 'cmd-2', 'custom-id'],
      );
      expect(reloaded?[1].success, isFalse);
      expect(reloaded?[1].stderr, 'boom');
    });

    test('prunes oldest entries when exceeding limit and preserves all when limit is 0', () async {
      final root = await _createTempRoot('swh_cmd_history_prune_');
      final paths = StoragePaths.under(root);
      var tick = 0;
      var seq = 0;
      final service = CommandHistoryService(
        paths,
        nowMs: () => tick += 10,
        idGenerator: () => 'c-${++seq}',
      );

      for (var i = 1; i <= 5; i++) {
        final result = await service.recordOutput(
          success: true,
          stdout: 'out-$i',
          stderr: '',
          limit: 3,
        );
        expect(result.isOk, isTrue);
      }

      expect(
        (await service.getHistoryList()).valueOrNull?.map((e) => e.id).toList(),
        <String>['c-3', 'c-4', 'c-5'],
      );

      for (var i = 6; i <= 7; i++) {
        final result = await service.recordOutput(
          success: true,
          stdout: 'out-$i',
          stderr: '',
          limit: 0,
        );
        expect(result.isOk, isTrue);
      }

      expect((await service.getHistoryList()).valueOrNull, hasLength(5));
    });

    test('deleteHistory and clearHistory update persisted array', () async {
      final root = await _createTempRoot('swh_cmd_history_del_');
      final paths = StoragePaths.under(root);
      var tick = 0;
      var seq = 0;
      final service = CommandHistoryService(
        paths,
        nowMs: () => tick += 10,
        idGenerator: () => 'x-${++seq}',
      );

      expect((await service.deleteHistory('missing')).valueOrNull, isFalse);

      await service.recordOutput(success: true, stdout: '1', stderr: '');
      await service.recordOutput(success: true, stdout: '2', stderr: '');
      await service.recordOutput(success: true, stdout: '3', stderr: '');

      expect((await service.deleteHistory('x-2')).valueOrNull, isTrue);
      expect((await service.deleteHistory('x-2')).valueOrNull, isFalse);
      expect(
        (await service.getHistoryList()).valueOrNull?.map((e) => e.id).toList(),
        <String>['x-1', 'x-3'],
      );

      expect((await service.clearHistory()).isOk, isTrue);
      final cmdFile = File('${paths.internalDir.path}/cmd_history.json');
      expect(await cmdFile.readAsString(), '[]');
      expect((await service.getHistoryList()).valueOrNull, isEmpty);
    });

    test('returns StorageParseError on invalid JSON payload', () async {
      final root = await _createTempRoot('swh_cmd_history_corrupt_');
      final paths = StoragePaths.under(root);
      await paths.internalDir.create(recursive: true);
      final cmdFile = File('${paths.internalDir.path}/cmd_history.json');
      await cmdFile.writeAsString('{not-an-array');

      final service = CommandHistoryService(paths);
      expect((await service.getHistoryList()).errorOrNull, isA<StorageParseError>());

      await cmdFile.writeAsString('{"valid_json":"but_not_list"}');
      expect((await service.getHistoryList()).errorOrNull, isA<StorageParseError>());

      await cmdFile.writeAsString('[{"success":true}]');
      expect((await service.getHistoryList()).errorOrNull, isA<StorageParseError>());
    });
  });
}
