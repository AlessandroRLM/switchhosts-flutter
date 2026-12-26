import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/config/config.dart';
import 'package:switchhosts_flutter/src/data/history/history.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/hosts_apply/hosts_apply.dart';

final class _FakeShellExecutor implements ShellCommandExecutor {
  _FakeShellExecutor(this._handler);

  final ShellCommandOutcome Function(String command) _handler;
  final List<String> commands = <String>[];

  @override
  Future<ShellCommandOutcome> run(String command) async {
    commands.add(command);
    return _handler(command);
  }
}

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
  group('PostApplyCommandRunner', () {
    test('skips execution when command is empty or whitespace-only', () async {
      final root = await _createTempRoot('swh_cmd_empty_');
      final paths = StoragePaths.under(root);
      final configService = ConfigService(JsonStorageRepository(paths));
      final historyService = CommandHistoryService(paths);
      final executor = _FakeShellExecutor(
        (_) => (success: true, stdout: 'ran', stderr: ''),
      );
      final runner = PostApplyCommandRunner(
        configService: configService,
        commandHistoryService: historyService,
        executor: executor,
      );

      expect((await runner.tryToRun()).valueOrNull, isNull);
      expect(
        (await configService.update(
          (c) => c.copyWith(cmdAfterHostsApply: '   \t\n  '),
        )).isOk,
        isTrue,
      );
      expect((await runner.tryToRun()).valueOrNull, isNull);
      expect(executor.commands, isEmpty);
      expect((await historyService.getHistoryList()).valueOrNull, isEmpty);
    });

    test('records command output, failure flag, and notifies callback', () async {
      final root = await _createTempRoot('swh_cmd_record_');
      final paths = StoragePaths.under(root);
      final configService = ConfigService(JsonStorageRepository(paths));
      var tick = 1000;
      var seq = 0;
      final historyService = CommandHistoryService(
        paths,
        nowMs: () => tick += 10,
        idGenerator: () => 'cmd-${++seq}',
      );
      final notified = <CommandRunResult>[];
      var nextOutcome = (success: true, stdout: 'flushed', stderr: '');
      final executor = _FakeShellExecutor((_) => nextOutcome);
      final runner = PostApplyCommandRunner(
        configService: configService,
        commandHistoryService: historyService,
        executor: executor,
        onCommandResult: notified.add,
      );

      expect(
        (await configService.update(
          (c) => c.copyWith(cmdAfterHostsApply: 'echo flush'),
        )).isOk,
        isTrue,
      );
      final first = (await runner.tryToRun()).valueOrNull;
      expect(first?.success, isTrue);
      expect(first?.stdout, 'flushed');
      expect(first?.id, 'cmd-1');
      expect(first?.addedAtMs, 1010);

      nextOutcome = (success: false, stdout: '', stderr: 'boom');
      final second = (await runner.tryToRun()).valueOrNull;
      expect(second?.success, isFalse);
      expect(second?.stderr, 'boom');
      expect(second?.id, 'cmd-2');

      expect(executor.commands, <String>['echo flush', 'echo flush']);
      expect(notified.length, 2);
      expect((await historyService.getHistoryList()).valueOrNull?.length, 2);
    });

    test('caps recorded command history at 200 entries', () async {
      final root = await _createTempRoot('swh_cmd_cap_');
      final paths = StoragePaths.under(root);
      final configService = ConfigService(JsonStorageRepository(paths));
      var seq = 0;
      final historyService = CommandHistoryService(
        paths,
        nowMs: () => seq,
        idGenerator: () => 'run-${++seq}',
      );
      final executor = _FakeShellExecutor(
        (_) => (success: true, stdout: 'ok-$seq', stderr: ''),
      );
      final runner = PostApplyCommandRunner(
        configService: configService,
        commandHistoryService: historyService,
        executor: executor,
      );

      expect(
        (await configService.update(
          (c) => c.copyWith(cmdAfterHostsApply: 'true'),
        )).isOk,
        isTrue,
      );

      for (var i = 0; i < 205; i++) {
        expect((await runner.tryToRun()).isOk, isTrue);
      }

      final entries = (await historyService.getHistoryList()).valueOrNull;
      expect(entries?.length, 200);
      expect(entries?.first.id, 'run-6');
      expect(entries?.last.id, 'run-205');
    });
  });
}
