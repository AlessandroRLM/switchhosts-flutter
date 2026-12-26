import 'dart:io';

import '../../data/config/config_service.dart';
import '../../data/history/command_history_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';

const int kPostApplyCommandHistoryLimit = 200;

typedef ShellCommandOutcome = ({bool success, String stdout, String stderr});

abstract interface class ShellCommandExecutor {
  Future<ShellCommandOutcome> run(String command);
}

final class SystemShellCommandExecutor implements ShellCommandExecutor {
  const SystemShellCommandExecutor();

  @override
  Future<ShellCommandOutcome> run(String command) async {
    try {
      final ProcessResult result;
      if (Platform.isWindows) {
        result = await Process.run(
          'cmd',
          <String>['/c', command],
          runInShell: false,
        );
      } else {
        result = await Process.run(
          'sh',
          <String>['-c', command],
          runInShell: false,
        );
      }
      return (
        success: result.exitCode == 0,
        stdout: _coerceProcessStream(result.stdout),
        stderr: _coerceProcessStream(result.stderr),
      );
    } on ProcessException catch (e) {
      return (success: false, stdout: '', stderr: e.message);
    }
  }
}

String _coerceProcessStream(Object? raw) => switch (raw) {
  final String text => text,
  null => '',
  final Object other => other.toString(),
};

final class PostApplyCommandRunner {
  const PostApplyCommandRunner({
    required this._configService,
    required this._commandHistoryService,
    this._executor = const SystemShellCommandExecutor(),
    this._onCommandResult,
  });

  final ConfigService _configService;
  final CommandHistoryService _commandHistoryService;
  final ShellCommandExecutor _executor;
  final void Function(CommandRunResult result)? _onCommandResult;

  Future<Result<CommandRunResult?, StorageError>> tryToRun() async {
    final cmdResult = await _configService.getValue<String>(
      (config) => config.cmdAfterHostsApply,
    );
    final String cmd;
    switch (cmdResult) {
      case Err<String, StorageError>(:final error):
        return Err<CommandRunResult?, StorageError>(error);
      case Ok<String, StorageError>(:final value):
        cmd = value;
    }

    if (cmd.trim().isEmpty) {
      return const Ok<CommandRunResult?, StorageError>(null);
    }

    final outcome = await _executor.run(cmd);
    final recordResult = await _commandHistoryService.recordOutput(
      success: outcome.success,
      stdout: outcome.stdout,
      stderr: outcome.stderr,
      limit: kPostApplyCommandHistoryLimit,
    );
    switch (recordResult) {
      case Err<CommandRunResult, StorageError>(:final error):
        return Err<CommandRunResult?, StorageError>(error);
      case Ok<CommandRunResult, StorageError>(:final value):
        _onCommandResult?.call(value);
        return Ok<CommandRunResult?, StorageError>(value);
    }
  }
}
