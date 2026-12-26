import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/config/config.dart';
import 'package:switchhosts_flutter/src/data/history/history.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/hosts_text/newlines.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/hosts_apply/hosts_apply.dart';

final class _FakePrivilegedWriter implements PrivilegedHostsWriter {
  _FakePrivilegedWriter({this.onWrite});

  final Future<Result<void, HostsApplyError>> Function(
    String targetPath,
    String content,
  )?
  onWrite;
  int callCount = 0;
  String? lastTargetPath;
  String? lastContent;

  @override
  Future<Result<void, HostsApplyError>> write({
    required String targetPath,
    required String content,
  }) async {
    callCount += 1;
    lastTargetPath = targetPath;
    lastContent = content;
    final callback = onWrite;
    if (callback != null) {
      return callback(targetPath, content);
    }
    await File(targetPath).writeAsString(content, flush: true);
    return const Ok<void, HostsApplyError>(null);
  }
}

final class _FakeShellExecutor implements ShellCommandExecutor {
  final List<String> commands = <String>[];

  @override
  Future<ShellCommandOutcome> run(String command) async {
    commands.add(command);
    return (success: true, stdout: 'done', stderr: '');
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

Future<({
  File targetFile,
  ConfigService configService,
  HostsHistoryService historyService,
  _FakePrivilegedWriter privilegedWriter,
  _FakeShellExecutor shellExecutor,
  List<int> updateEvents,
  SystemHostsService service,
})>
_createFixture(
  String prefix, {
  String? initialContent = '127.0.0.1 localhost\n',
  DirectFileWriter? directWriter,
  Future<Result<void, HostsApplyError>> Function(String, String)? onElevate,
}) async {
  final root = await _createTempRoot(prefix);
  final paths = StoragePaths.under(root);
  final targetFile = File('${root.path}${Platform.pathSeparator}system-hosts');
  if (initialContent != null) {
    await targetFile.writeAsString(initialContent, flush: true);
  }
  final repo = JsonStorageRepository(paths);
  final configService = ConfigService(repo);
  var tick = 1000;
  var seq = 0;
  final historyService = HostsHistoryService(
    repo,
    nowMs: () => tick += 100,
    idGenerator: () => 'h-${++seq}',
  );
  final commandHistory = CommandHistoryService(
    paths,
    nowMs: () => tick += 10,
    idGenerator: () => 'c-${++seq}',
  );
  final shellExecutor = _FakeShellExecutor();
  final commandRunner = PostApplyCommandRunner(
    configService: configService,
    commandHistoryService: commandHistory,
    executor: shellExecutor,
  );
  final privilegedWriter = _FakePrivilegedWriter(onWrite: onElevate);
  final updateEvents = <int>[];
  final service = SystemHostsService(
    configService: configService,
    historyService: historyService,
    commandRunner: commandRunner,
    privilegedWriter: privilegedWriter,
    directWriter: directWriter,
    pathResolver: () => targetFile.path,
    platformLineEndingResolver: () => LineEnding.lf,
    onSystemHostsUpdated: () => updateEvents.add(updateEvents.length + 1),
  );
  return (
    targetFile: targetFile,
    configService: configService,
    historyService: historyService,
    privilegedWriter: privilegedWriter,
    shellExecutor: shellExecutor,
    updateEvents: updateEvents,
    service: service,
  );
}

void main() {
  group('resolveSystemHostsPath', () {
    test('prefers SWITCHHOSTS_SYSTEM_HOSTS_PATH override', () {
      expect(
        resolveSystemHostsPath(
          environment: const <String, String>{
            kSystemHostsPathEnvKey: '/tmp/custom-hosts',
            'windir': r'D:\Windows',
          },
          operatingSystem: 'windows',
        ),
        '/tmp/custom-hosts',
      );
    });

    test('resolves OS defaults when override is absent or empty', () {
      expect(
        resolveSystemHostsPath(
          environment: const <String, String>{kSystemHostsPathEnvKey: ''},
          operatingSystem: 'linux',
        ),
        '/etc/hosts',
      );
      expect(
        resolveSystemHostsPath(
          environment: const <String, String>{},
          operatingSystem: 'macos',
        ),
        '/etc/hosts',
      );
      expect(
        resolveSystemHostsPath(
          environment: const <String, String>{'windir': r'D:\WIN'},
          operatingSystem: 'windows',
        ),
        r'D:\WIN\system32\drivers\etc\hosts',
      );
      expect(
        resolveSystemHostsPath(
          environment: const <String, String>{},
          operatingSystem: 'windows',
        ),
        r'C:\WINDOWS\system32\drivers\etc\hosts',
      );
    });
  });

  group('makeAppendContent', () {
    test('appends marker block on first apply without trimming existing text', () {
      expect(
        makeAppendContent('127.0.0.1 localhost\n\n', '1.1.1.1 app.test'),
        '127.0.0.1 localhost\n\n\n\n$kSwitchHostsContentStart\n\n1.1.1.1 app.test',
      );
    });

    test('replaces content after marker and trims trailing whitespace before marker', () {
      final existing =
          '127.0.0.1 localhost\r\n  \r\n$kSwitchHostsContentStart\r\n\r\n9.9.9.9 old.test';
      expect(
        makeAppendContent(existing, '1.1.1.1 new.test'),
        '127.0.0.1 localhost\n\n$kSwitchHostsContentStart\n\n1.1.1.1 new.test',
      );
    });

    test('clears managed section when managed content is empty', () {
      final existing =
          '127.0.0.1 localhost\n\n$kSwitchHostsContentStart\n\n9.9.9.9 old.test';
      expect(makeAppendContent(existing, ''), '127.0.0.1 localhost\n');
    });
  });

  group('SystemHostsService', () {
    test('getSystemHosts returns empty string when missing and normalizes CRLF', () async {
      final f = await _createFixture(
        'swh_sys_read_',
        initialContent: null,
      );
      expect((await f.service.getSystemHosts()).valueOrNull, '');

      await f.targetFile.writeAsString('1.1.1.1 a.test\r\n# c\r\n', flush: true);
      expect(
        (await f.service.getSystemHosts()).valueOrNull,
        '1.1.1.1 a.test\n# c\n',
      );
    });

    test('writes CRLF in overwrite mode when platform line ending is CRLF', () async {
      final f = await _createFixture('swh_sys_crlf_');
      expect(
        (await f.configService.update(
          (c) => c.copyWith(writeMode: WriteMode.overwrite),
        )).isOk,
        isTrue,
      );

      final result = await f.service.applySystemHosts(
        '1.1.1.1 example.test\n# note\n',
        lineEndingOverride: LineEnding.crlf,
      );

      expect(result.isOk, isTrue);
      expect(result.valueOrNull?.changed, isTrue);
      expect(result.valueOrNull?.usedElevation, isFalse);
      expect(
        await f.targetFile.readAsString(),
        '1.1.1.1 example.test\r\n# note\r\n',
      );
    });

    test('append mode preserves prefix and replaces managed section on re-apply', () async {
      final f = await _createFixture(
        'swh_sys_append_',
        initialContent: '127.0.0.1 localhost\n',
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(writeMode: WriteMode.append),
        )).isOk,
        isTrue,
      );

      expect(
        (await f.service.applySystemHosts('1.1.1.1 first.test')).isOk,
        isTrue,
      );
      expect(
        await f.targetFile.readAsString(),
        '127.0.0.1 localhost\n\n\n$kSwitchHostsContentStart\n\n1.1.1.1 first.test',
      );

      expect(
        (await f.service.applySystemHosts('2.2.2.2 second.test')).isOk,
        isTrue,
      );
      expect(
        await f.targetFile.readAsString(),
        '127.0.0.1 localhost\n\n$kSwitchHostsContentStart\n\n2.2.2.2 second.test',
      );
    });

    test('deduplicates unchanged oldContent snapshot and enforces historyLimit', () async {
      final f = await _createFixture(
        'swh_sys_history_',
        initialContent: '127.0.0.1 base\n',
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(writeMode: WriteMode.overwrite, historyLimit: 3),
        )).isOk,
        isTrue,
      );

      expect((await f.service.applySystemHosts('1.1.1.1 v1')).isOk, isTrue);
      // Applying v2 immediately sees newest history == v1, so v1 is not duplicated.
      expect((await f.service.applySystemHosts('1.1.1.1 v2')).isOk, isTrue);

      var histories = (await f.historyService.getHistoryList()).valueOrNull;
      expect(
        histories?.map((e) => e.content).toList(),
        <String>['1.1.1.1 v2', '1.1.1.1 v1', '127.0.0.1 base\n'],
      );

      // External edit drifts target file; oldContent should be recorded and oldest pruned.
      await f.targetFile.writeAsString('9.9.9.9 drift', flush: true);
      expect((await f.service.applySystemHosts('1.1.1.1 v3')).isOk, isTrue);

      histories = (await f.historyService.getHistoryList()).valueOrNull;
      expect(
        histories?.map((e) => e.content).toList(),
        <String>['1.1.1.1 v3', '9.9.9.9 drift', '1.1.1.1 v2'],
      );
    });

    test('skips disk write and elevation when content is unchanged', () async {
      final f = await _createFixture(
        'swh_sys_unchanged_',
        initialContent: '127.0.0.1 same\n',
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(
            writeMode: WriteMode.overwrite,
            cmdAfterHostsApply: 'echo ok',
          ),
        )).isOk,
        isTrue,
      );

      final result = await f.service.applySystemHosts('127.0.0.1 same\n');
      expect(result.isOk, isTrue);
      expect(result.valueOrNull?.changed, isFalse);
      expect(result.valueOrNull?.usedElevation, isFalse);
      expect(f.privilegedWriter.callCount, 0);
      expect(f.updateEvents, <int>[1]);
      expect(f.shellExecutor.commands, <String>['echo ok']);
      final histories = (await f.historyService.getHistoryList()).valueOrNull;
      expect(histories?.map((e) => e.content).toList(), <String>[
        '127.0.0.1 same\n',
      ]);
    });

    test('falls back to PrivilegedHostsWriter on EACCES and records history + post-apply command', () async {
      final f = await _createFixture(
        'swh_sys_elevate_',
        initialContent: '127.0.0.1 old\n',
        directWriter: (target, content) async {
          throw FileSystemException(
            'Cannot open file',
            target.path,
            const OSError('Permission denied', 13),
          );
        },
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(
            writeMode: WriteMode.overwrite,
            cmdAfterHostsApply: 'echo after',
          ),
        )).isOk,
        isTrue,
      );

      final result = await f.service.applySystemHosts('1.1.1.1 new\n');
      expect(result.isOk, isTrue);
      expect(result.valueOrNull?.changed, isTrue);
      expect(result.valueOrNull?.usedElevation, isTrue);
      expect(f.privilegedWriter.callCount, 1);
      expect(await f.targetFile.readAsString(), '1.1.1.1 new\n');
      expect(f.shellExecutor.commands, <String>['echo after']);
      expect(result.valueOrNull?.commandResult?.stdout, 'done');
    });

    test('returns elevation error without recording history or running post-apply command', () async {
      final f = await _createFixture(
        'swh_sys_cancel_',
        initialContent: '127.0.0.1 old\n',
        directWriter: (target, content) async {
          throw FileSystemException(
            'Operation failed',
            target.path,
            const OSError('Operation not permitted', 1),
          );
        },
        onElevate: (_, _) async =>
            const Err<void, HostsApplyError>(HostsApplyElevationCanceled()),
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(
            writeMode: WriteMode.overwrite,
            cmdAfterHostsApply: 'echo should-not-run',
          ),
        )).isOk,
        isTrue,
      );

      final result = await f.service.applySystemHosts('1.1.1.1 blocked\n');
      expect(
        result,
        const Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyElevationCanceled(),
        ),
      );
      expect(f.privilegedWriter.callCount, 1);
      expect(f.shellExecutor.commands, isEmpty);
      expect(f.updateEvents, isEmpty);
      expect((await f.historyService.getHistoryList()).valueOrNull, isEmpty);
    });

    test('does not invoke elevation on non-permission FileSystemException', () async {
      final f = await _createFixture(
        'swh_sys_diskfull_',
        initialContent: '127.0.0.1 old\n',
        directWriter: (target, content) async {
          throw FileSystemException(
            'Write failed',
            target.path,
            const OSError('No space left on device', 28),
          );
        },
      );
      expect(
        (await f.configService.update(
          (c) => c.copyWith(writeMode: WriteMode.overwrite),
        )).isOk,
        isTrue,
      );

      final result = await f.service.applySystemHosts('1.1.1.1 fail\n');
      expect(result.errorOrNull, isA<HostsApplyIoError>());
      expect(f.privilegedWriter.callCount, 0);
      expect((await f.historyService.getHistoryList()).valueOrNull, isEmpty);
    });
  });
}
