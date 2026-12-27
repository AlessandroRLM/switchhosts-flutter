import 'dart:convert';
import 'dart:io';

import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../storage/atomic_file.dart';
import '../storage/storage_error.dart';
import '../storage/storage_paths.dart';
import 'history_id_generator.dart';

const String kCommandHistoryFileName = 'cmd_history.json';
const int kDefaultCommandHistoryLimit = 50;

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

final class CommandHistoryService {
  CommandHistoryService(
    this._paths, {
    int Function()? nowMs,
    String Function()? idGenerator,
  }) : _nowMs = nowMs ?? _defaultNowMs,
       _idGenerator = idGenerator ?? generateHistoryUuidV4;

  final StoragePaths _paths;
  final int Function() _nowMs;
  final String Function() _idGenerator;

  File get _historyFile =>
      File(joinStoragePath(_paths.internalDir.path, kCommandHistoryFileName));

  Future<Result<List<CommandRunResult>, StorageError>> getHistoryList() async {
    final file = _historyFile;
    final textResult = await readStringIfExists(file);
    final String? text;
    switch (textResult) {
      case Err<String?, StorageError>(:final error):
        return Err<List<CommandRunResult>, StorageError>(error);
      case Ok<String?, StorageError>(:final value):
        text = value;
    }

    if (text == null) {
      return const Ok<List<CommandRunResult>, StorageError>(
        <CommandRunResult>[],
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (e) {
      return Err<List<CommandRunResult>, StorageError>(
        StorageParseError(path: file.path, reason: e.message),
      );
    }

    if (decoded is! List<Object?>) {
      return Err<List<CommandRunResult>, StorageError>(
        StorageParseError(
          path: file.path,
          reason: 'Expected command history JSON array.',
        ),
      );
    }

    final entries = <CommandRunResult>[];
    for (final rawEntry in decoded) {
      final parsed = CommandRunResult.tryFromJson(rawEntry);
      if (parsed == null) {
        return Err<List<CommandRunResult>, StorageError>(
          StorageParseError(
            path: file.path,
            reason: 'Invalid command history entry.',
          ),
        );
      }
      entries.add(parsed);
    }

    return Ok<List<CommandRunResult>, StorageError>(
      List<CommandRunResult>.unmodifiable(entries),
    );
  }

  Future<Result<CommandRunResult, StorageError>> recordRun(
    CommandRunResult result, {
    int limit = kDefaultCommandHistoryLimit,
  }) async {
    final listResult = await getHistoryList();
    final List<CommandRunResult> existing;
    switch (listResult) {
      case Err<List<CommandRunResult>, StorageError>(:final error):
        return Err<CommandRunResult, StorageError>(error);
      case Ok<List<CommandRunResult>, StorageError>(:final value):
        existing = value;
    }

    final resolvedId = switch (result.id) {
      final id? when id.isNotEmpty => id,
      _ => _idGenerator(),
    };
    if (resolvedId.isEmpty) {
      return Err<CommandRunResult, StorageError>(
        StorageInvalidIdError(id: resolvedId, reason: 'id must not be empty'),
      );
    }

    final entry = result.copyWith(id: resolvedId);
    final updated = <CommandRunResult>[...existing, entry];
    final pruned = limit > 0 && updated.length > limit
        ? updated.sublist(updated.length - limit)
        : updated;

    final writeResult = await _writeEntries(pruned);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<CommandRunResult, StorageError>(error);
    }

    return Ok<CommandRunResult, StorageError>(entry);
  }

  Future<Result<CommandRunResult, StorageError>> recordOutput({
    required bool success,
    required String stdout,
    required String stderr,
    String? id,
    int limit = kDefaultCommandHistoryLimit,
  }) {
    return recordRun(
      CommandRunResult(
        id: id,
        success: success,
        stdout: stdout,
        stderr: stderr,
        addedAtMs: _nowMs(),
      ),
      limit: limit,
    );
  }

  Future<Result<bool, StorageError>> deleteHistory(String id) async {
    final listResult = await getHistoryList();
    final List<CommandRunResult> existing;
    switch (listResult) {
      case Err<List<CommandRunResult>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<CommandRunResult>, StorageError>(:final value):
        existing = value;
    }

    final remaining = <CommandRunResult>[
      for (final entry in existing)
        if (entry.id != id) entry,
    ];
    if (remaining.length == existing.length) {
      return const Ok<bool, StorageError>(false);
    }

    final writeResult = await _writeEntries(remaining);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<bool, StorageError>(error);
    }

    return const Ok<bool, StorageError>(true);
  }

  Future<Result<void, StorageError>> clearHistory() {
    return _writeEntries(const <CommandRunResult>[]);
  }

  Future<Result<void, StorageError>> _writeEntries(
    List<CommandRunResult> entries,
  ) {
    final payload = <Map<String, Object?>>[
      for (final entry in entries) entry.toJson(),
    ];
    return atomicWriteString(_historyFile, _prettyJson.convert(payload));
  }
}
