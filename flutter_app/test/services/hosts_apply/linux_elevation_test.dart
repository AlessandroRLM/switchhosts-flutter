import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/hosts_apply/hosts_apply.dart';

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
  group('LinuxPkexecHostsWriter', () {
    test('stages temp file, invokes pkexec /bin/cp without shell, and deletes temp file', () async {
      final tempDir = await _createTempRoot('swh_pkexec_ok_');
      String? capturedExecutable;
      List<String>? capturedArgs;
      String? stagedContent;

      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        nowMicros: () => 42,
        processRunner: (executable, arguments) async {
          capturedExecutable = executable;
          capturedArgs = arguments;
          stagedContent = await File(arguments[1]).readAsString();
          return (exitCode: 0, stdout: '', stderr: '');
        },
      );

      final result = await writer.write(
        targetPath: '/tmp/target with spaces/hosts',
        content: '127.0.0.1 example.test\n',
      );

      expect(result.isOk, isTrue);
      expect(capturedExecutable, '/usr/bin/pkexec');
      expect(capturedArgs?.length, 3);
      expect(capturedArgs?[0], '/bin/cp');
      expect(capturedArgs?[2], '/tmp/target with spaces/hosts');
      expect(stagedContent, '127.0.0.1 example.test\n');
      expect(await tempDir.list().isEmpty, isTrue);
    });

    test('maps exit code 126 to HostsApplyElevationCanceled and cleans up temp file', () async {
      final tempDir = await _createTempRoot('swh_pkexec_cancel_');
      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        processRunner: (_, _) async =>
            (exitCode: 126, stdout: '', stderr: 'Request dismissed\n'),
      );

      final result = await writer.write(targetPath: '/etc/hosts', content: 'x');

      expect(
        result,
        const Err<void, HostsApplyError>(
          HostsApplyElevationCanceled(message: 'Request dismissed'),
        ),
      );
      expect(await tempDir.list().isEmpty, isTrue);
    });

    test('maps exit code 127 to HostsApplyPermissionDenied and uses default when stderr is empty', () async {
      final tempDir = await _createTempRoot('swh_pkexec_denied_');
      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        processRunner: (_, _) async => (exitCode: 127, stdout: '', stderr: ''),
      );

      final result = await writer.write(targetPath: '/etc/hosts', content: 'x');

      expect(
        result,
        const Err<void, HostsApplyError>(
          HostsApplyPermissionDenied(
            path: '/etc/hosts',
            message: 'Authorization refused by polkit.',
          ),
        ),
      );
      expect(await tempDir.list().isEmpty, isTrue);
    });

    test('maps other non-zero exit codes to HostsApplyIoError and cleans up temp file', () async {
      final tempDir = await _createTempRoot('swh_pkexec_io_');
      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        processRunner: (_, _) async =>
            (exitCode: 1, stdout: '', stderr: 'cp failed'),
      );

      final result = await writer.write(targetPath: '/etc/hosts', content: 'x');

      expect(
        result,
        const Err<void, HostsApplyError>(
          HostsApplyIoError(
            path: '/etc/hosts',
            message: 'pkexec exited with code 1: cp failed',
          ),
        ),
      );
      expect(await tempDir.list().isEmpty, isTrue);
    });

    test('maps ENOENT ProcessException to HostsApplyElevationToolMissing', () async {
      final tempDir = await _createTempRoot('swh_pkexec_missing_');
      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        pkexecExecutable: '/missing/pkexec',
        processRunner: (executable, arguments) async {
          throw ProcessException(
            executable,
            arguments,
            'No such file or directory',
            2,
          );
        },
      );

      final result = await writer.write(targetPath: '/etc/hosts', content: 'x');

      expect(result.errorOrNull, isA<HostsApplyElevationToolMissing>());
      expect(await tempDir.list().isEmpty, isTrue);
    });

    test('maps non-ENOENT ProcessException to HostsApplyIoError', () async {
      final tempDir = await _createTempRoot('swh_pkexec_procerr_');
      final writer = LinuxPkexecHostsWriter(
        tempDir: tempDir,
        processRunner: (executable, arguments) async {
          throw ProcessException(executable, arguments, 'Exec format error', 8);
        },
      );

      final result = await writer.write(targetPath: '/etc/hosts', content: 'x');

      expect(result.errorOrNull, isA<HostsApplyIoError>());
      expect(await tempDir.list().isEmpty, isTrue);
    });
  });
}
