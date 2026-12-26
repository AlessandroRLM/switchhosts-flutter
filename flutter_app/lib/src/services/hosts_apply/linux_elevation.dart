import 'dart:convert';
import 'dart:io';

import '../../domain/models/result.dart';
import 'hosts_apply_error.dart';

typedef ProcessExecutionResult = ({int exitCode, String stdout, String stderr});

typedef ProcessRunner = Future<ProcessExecutionResult> Function(
  String executable,
  List<String> arguments,
);

const String kDefaultPkexecExecutable = '/usr/bin/pkexec';
const String kDefaultCopyExecutable = '/bin/cp';
const int _enoentErrorCode = 2;

Future<ProcessExecutionResult> _defaultProcessRunner(
  String executable,
  List<String> arguments,
) async {
  final result = await Process.run(
    executable,
    arguments,
    runInShell: false,
  );
  return (
    exitCode: result.exitCode,
    stdout: _coerceProcessStream(result.stdout),
    stderr: _coerceProcessStream(result.stderr),
  );
}

String _coerceProcessStream(Object? raw) => switch (raw) {
  final String text => text,
  null => '',
  final Object other => other.toString(),
};

int _defaultNowMicros() => DateTime.now().microsecondsSinceEpoch;

abstract interface class PrivilegedHostsWriter {
  Future<Result<void, HostsApplyError>> write({
    required String targetPath,
    required String content,
  });
}

final class LinuxPkexecHostsWriter implements PrivilegedHostsWriter {
  LinuxPkexecHostsWriter({
    ProcessRunner? processRunner,
    this._tempDir,
    this._pkexecExecutable = kDefaultPkexecExecutable,
    this._copyExecutable = kDefaultCopyExecutable,
    int Function()? nowMicros,
  }) : _processRunner = processRunner ?? _defaultProcessRunner,
       _nowMicros = nowMicros ?? _defaultNowMicros;

  static int _sequence = 0;

  final ProcessRunner _processRunner;
  final Directory? _tempDir;
  final String _pkexecExecutable;
  final String _copyExecutable;
  final int Function() _nowMicros;

  @override
  Future<Result<void, HostsApplyError>> write({
    required String targetPath,
    required String content,
  }) async {
    final baseDir = _tempDir ?? Directory.systemTemp;
    final stamp = _nowMicros();
    final seq = ++_sequence;
    final separator = baseDir.path.endsWith(Platform.pathSeparator)
        ? ''
        : Platform.pathSeparator;
    final tmpFile = File(
      '${baseDir.path}${separator}swh_apply_${stamp}_$seq.hosts',
    );

    try {
      await tmpFile.writeAsString(content, encoding: utf8, flush: true);
    } on FileSystemException catch (e) {
      return Err<void, HostsApplyError>(
        HostsApplyIoError(
          path: tmpFile.path,
          message: 'Staging temp file failed: ${_formatFsError(e)}',
        ),
      );
    }

    try {
      final ProcessExecutionResult output;
      try {
        output = await _processRunner(
          _pkexecExecutable,
          <String>[_copyExecutable, tmpFile.path, targetPath],
        );
      } on ProcessException catch (e) {
        if (e.errorCode == _enoentErrorCode) {
          return Err<void, HostsApplyError>(
            HostsApplyElevationToolMissing(
              executable: _pkexecExecutable,
              message: 'Elevation tool not found: ${e.message}',
            ),
          );
        }
        return Err<void, HostsApplyError>(
          HostsApplyIoError(
            path: targetPath,
            message: 'Failed to launch $_pkexecExecutable: ${e.message}',
          ),
        );
      }

      if (output.exitCode == 0) {
        return const Ok<void, HostsApplyError>(null);
      }

      final stderrTrimmed = output.stderr.trim();
      return switch (output.exitCode) {
        126 => Err<void, HostsApplyError>(
          HostsApplyElevationCanceled(
            message: stderrTrimmed.isEmpty
                ? 'Authentication canceled or failed.'
                : stderrTrimmed,
          ),
        ),
        127 => Err<void, HostsApplyError>(
          HostsApplyPermissionDenied(
            path: targetPath,
            message: stderrTrimmed.isEmpty
                ? 'Authorization refused by polkit.'
                : stderrTrimmed,
          ),
        ),
        _ => Err<void, HostsApplyError>(
          HostsApplyIoError(
            path: targetPath,
            message: stderrTrimmed.isEmpty
                ? 'pkexec exited with code ${output.exitCode}.'
                : 'pkexec exited with code ${output.exitCode}: $stderrTrimmed',
          ),
        ),
      };
    } finally {
      try {
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } on FileSystemException {
        // Best-effort temp cleanup.
      }
    }
  }
}

String _formatFsError(FileSystemException e) {
  final osError = e.osError;
  if (osError != null && osError.message.isNotEmpty) {
    return '${e.message} (${osError.message})';
  }
  return e.message;
}
