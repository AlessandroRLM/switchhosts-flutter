import 'dart:convert';
import 'dart:io';

import '../../data/config/config_service.dart';
import '../../data/history/history_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/hosts_text/newlines.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import 'hosts_apply_error.dart';
import 'linux_elevation.dart';
import 'post_apply_cmd_runner.dart';

const String kSwitchHostsContentStart = '# --- SWITCHHOSTS_CONTENT_START ---';
const String kSystemHostsPathEnvKey = 'SWITCHHOSTS_SYSTEM_HOSTS_PATH';

const int _epermErrorCode = 1;
const int _eaccesErrorCode = 13;

String resolveSystemHostsPath({
  Map<String, String>? environment,
  String? operatingSystem,
}) {
  final env = environment ?? Platform.environment;
  final override = env[kSystemHostsPathEnvKey];
  if (override != null && override.isNotEmpty) {
    return override;
  }

  final os = operatingSystem ?? Platform.operatingSystem;
  if (os == 'windows') {
    final winDir = env['windir'];
    final root = (winDir != null && winDir.isNotEmpty) ? winDir : r'C:\WINDOWS';
    return '$root\\system32\\drivers\\etc\\hosts';
  }

  return '/etc/hosts';
}

String makeAppendContent(String existingSystemHosts, String managedContent) {
  final oldContent = normalizeLineEndings(existingSystemHosts);
  final index = oldContent.indexOf(kSwitchHostsContentStart);
  final prefix = index > -1
      ? oldContent.substring(0, index).trimRight()
      : oldContent;

  if (managedContent.isEmpty) {
    return '$prefix\n';
  }

  return '$prefix\n\n$kSwitchHostsContentStart\n\n$managedContent';
}

final class SystemHostsApplyResult {
  const SystemHostsApplyResult({
    required this.changed,
    this.oldContent,
    this.newContent,
    this.usedElevation = false,
    this.commandResult,
  });

  final bool changed;
  final String? oldContent;
  final String? newContent;
  final bool usedElevation;
  final CommandRunResult? commandResult;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SystemHostsApplyResult &&
          other.changed == changed &&
          other.oldContent == oldContent &&
          other.newContent == newContent &&
          other.usedElevation == usedElevation &&
          other.commandResult == commandResult);

  @override
  int get hashCode => Object.hash(
    changed,
    oldContent,
    newContent,
    usedElevation,
    commandResult,
  );

  @override
  String toString() =>
      'SystemHostsApplyResult(changed: $changed, usedElevation: $usedElevation, commandResult: $commandResult)';
}

typedef DirectFileWriter = Future<void> Function(File target, String content);

Future<void> _defaultDirectFileWriter(File target, String content) =>
    target.writeAsString(content, encoding: utf8, flush: true);

LineEnding _defaultPlatformLineEnding() => getLineEndingForPlatform(
  Platform.operatingSystem == 'windows' ? 'win32' : Platform.operatingSystem,
);

final class SystemHostsService {
  SystemHostsService({
    required this._configService,
    required this._historyService,
    required this._commandRunner,
    PrivilegedHostsWriter? privilegedWriter,
    DirectFileWriter? directWriter,
    String Function()? pathResolver,
    LineEnding Function()? platformLineEndingResolver,
    this._onSystemHostsUpdated,
  }) : _privilegedWriter = privilegedWriter ?? LinuxPkexecHostsWriter(),
       _directWriter = directWriter ?? _defaultDirectFileWriter,
       _pathResolver = pathResolver ?? resolveSystemHostsPath,
       _platformLineEndingResolver =
           platformLineEndingResolver ?? _defaultPlatformLineEnding;

  final ConfigService _configService;
  final HostsHistoryService _historyService;
  final PostApplyCommandRunner _commandRunner;
  final PrivilegedHostsWriter _privilegedWriter;
  final DirectFileWriter _directWriter;
  final String Function() _pathResolver;
  final LineEnding Function() _platformLineEndingResolver;
  final void Function()? _onSystemHostsUpdated;

  Future<Result<String, HostsApplyError>> getSystemHosts() async {
    final targetPath = _pathResolver();
    final readResult = await _readExistingRaw(File(targetPath));
    return switch (readResult) {
      Err<({bool exists, String content}), HostsApplyError>(:final error) =>
        Err<String, HostsApplyError>(error),
      Ok<({bool exists, String content}), HostsApplyError>(:final value) =>
        Ok<String, HostsApplyError>(normalizeLineEndings(value.content)),
    };
  }

  Future<Result<SystemHostsApplyResult, HostsApplyError>> applySystemHosts(
    String content, {
    LineEnding? lineEndingOverride,
  }) async {
    final normalizedInput = normalizeLineEndings(content);
    final configResult = await _configService.getAll();
    final AppConfigs config;
    switch (configResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyStorageFailure(error),
        );
      case Ok<AppConfigs, StorageError>(:final value):
        config = value;
    }

    final targetPath = _pathResolver();
    final targetFile = File(targetPath);
    final existingResult = await _readExistingRaw(targetFile);
    final bool exists;
    final String existingRaw;
    switch (existingResult) {
      case Err<({bool exists, String content}), HostsApplyError>(:final error):
        return Err<SystemHostsApplyResult, HostsApplyError>(error);
      case Ok<({bool exists, String content}), HostsApplyError>(:final value):
        exists = value.exists;
        existingRaw = value.content;
    }

    final targetContent = config.writeMode == WriteMode.append
        ? makeAppendContent(existingRaw, normalizedInput)
        : normalizedInput;

    final lineEnding = lineEndingOverride ?? _platformLineEndingResolver();
    final diskContent = restoreLineEndings(targetContent, lineEnding);

    if (exists && existingRaw == diskContent) {
      final recordResult = await _historyService.recordSnapshot(
        targetContent,
        historyLimit: config.historyLimit,
      );
      if (recordResult case Err<HostsHistoryEntry, StorageError>(
        :final error,
      )) {
        return Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyStorageFailure(error),
        );
      }

      _onSystemHostsUpdated?.call();

      final cmdResult = await _commandRunner.tryToRun();
      return switch (cmdResult) {
        Err<CommandRunResult?, StorageError>(:final error) =>
          Err<SystemHostsApplyResult, HostsApplyError>(
            HostsApplyStorageFailure(error),
          ),
        Ok<CommandRunResult?, StorageError>(:final value) =>
          Ok<SystemHostsApplyResult, HostsApplyError>(
            SystemHostsApplyResult(
              changed: false,
              usedElevation: false,
              commandResult: value,
            ),
          ),
      };
    }

    final oldContent = normalizeLineEndings(existingRaw);
    var usedElevation = false;

    try {
      await _directWriter(targetFile, diskContent);
    } on FileSystemException catch (e) {
      if (!_isPermissionError(e)) {
        return Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyIoError(
            path: targetPath,
            message: _formatFsError(e),
          ),
        );
      }

      final elevatedResult = await _privilegedWriter.write(
        targetPath: targetPath,
        content: diskContent,
      );
      if (elevatedResult case Err<void, HostsApplyError>(:final error)) {
        return Err<SystemHostsApplyResult, HostsApplyError>(error);
      }
      usedElevation = true;
    }

    final historiesResult = await _historyService.getHistoryList();
    final List<HostsHistoryEntry> histories;
    switch (historiesResult) {
      case Err<List<HostsHistoryEntry>, StorageError>(:final error):
        return Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyStorageFailure(error),
        );
      case Ok<List<HostsHistoryEntry>, StorageError>(:final value):
        histories = value;
    }

    final shouldRecordOld = switch (histories) {
      [final latest, ...] => latest.content != oldContent,
      [] => true,
    };
    if (shouldRecordOld) {
      final oldRecordResult = await _historyService.recordSnapshot(
        oldContent,
        historyLimit: config.historyLimit,
      );
      if (oldRecordResult case Err<HostsHistoryEntry, StorageError>(
        :final error,
      )) {
        return Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyStorageFailure(error),
        );
      }
    }

    final newRecordResult = await _historyService.recordSnapshot(
      targetContent,
      historyLimit: config.historyLimit,
    );
    if (newRecordResult case Err<HostsHistoryEntry, StorageError>(
      :final error,
    )) {
      return Err<SystemHostsApplyResult, HostsApplyError>(
        HostsApplyStorageFailure(error),
      );
    }

    _onSystemHostsUpdated?.call();

    final cmdResult = await _commandRunner.tryToRun();
    return switch (cmdResult) {
      Err<CommandRunResult?, StorageError>(:final error) =>
        Err<SystemHostsApplyResult, HostsApplyError>(
          HostsApplyStorageFailure(error),
        ),
      Ok<CommandRunResult?, StorageError>(:final value) =>
        Ok<SystemHostsApplyResult, HostsApplyError>(
          SystemHostsApplyResult(
            changed: true,
            oldContent: oldContent,
            newContent: targetContent,
            usedElevation: usedElevation,
            commandResult: value,
          ),
        ),
    };
  }

  Future<Result<({bool exists, String content}), HostsApplyError>>
  _readExistingRaw(File file) async {
    final bool exists;
    try {
      exists = await file.exists();
    } on FileSystemException catch (e) {
      return Err<({bool exists, String content}), HostsApplyError>(
        HostsApplyIoError(path: file.path, message: _formatFsError(e)),
      );
    }
    if (!exists) {
      return const Ok<({bool exists, String content}), HostsApplyError>((
        exists: false,
        content: '',
      ));
    }

    try {
      final content = await file.readAsString(encoding: utf8);
      return Ok<({bool exists, String content}), HostsApplyError>((
        exists: true,
        content: content,
      ));
    } on PathNotFoundException {
      return const Ok<({bool exists, String content}), HostsApplyError>((
        exists: false,
        content: '',
      ));
    } on FileSystemException catch (e) {
      if (_isPermissionError(e)) {
        return Err<({bool exists, String content}), HostsApplyError>(
          HostsApplyPermissionDenied(
            path: file.path,
            message: _formatFsError(e),
          ),
        );
      }
      return Err<({bool exists, String content}), HostsApplyError>(
        HostsApplyIoError(path: file.path, message: _formatFsError(e)),
      );
    } on FormatException catch (e) {
      return Err<({bool exists, String content}), HostsApplyError>(
        HostsApplyIoError(path: file.path, message: e.message),
      );
    }
  }
}

bool _isPermissionError(FileSystemException e) {
  final code = e.osError?.errorCode;
  if (code == _eaccesErrorCode || code == _epermErrorCode) {
    return true;
  }
  final lowerMessage = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
  return lowerMessage.contains('permission denied') ||
      lowerMessage.contains('operation not permitted');
}

String _formatFsError(FileSystemException e) {
  final osError = e.osError;
  if (osError != null && osError.message.isNotEmpty) {
    return '${e.message} (${osError.message})';
  }
  return e.message;
}
