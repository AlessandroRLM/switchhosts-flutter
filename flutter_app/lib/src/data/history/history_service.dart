import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../storage/storage_error.dart';
import '../storage/storage_repository.dart';
import 'history_id_generator.dart';

const int kDefaultHostsHistoryLimit = 50;

int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

List<HostsHistoryEntry> _sortNewestFirst(List<HostsHistoryEntry> entries) {
  final sorted = List<HostsHistoryEntry>.of(entries)
    ..sort((a, b) {
      final byTime = b.addedAtMs.compareTo(a.addedAtMs);
      if (byTime != 0) return byTime;
      return a.id.value.compareTo(b.id.value);
    });
  return List<HostsHistoryEntry>.unmodifiable(sorted);
}

final class HostsHistoryService {
  HostsHistoryService(
    this._storage, {
    int Function()? nowMs,
    String Function()? idGenerator,
  }) : _nowMs = nowMs ?? _defaultNowMs,
       _idGenerator = idGenerator ?? generateHistoryUuidV4;

  final StorageRepository _storage;
  final int Function() _nowMs;
  final String Function() _idGenerator;

  Future<Result<List<HostsHistoryEntry>, StorageError>> getHistoryList() async {
    final result = await _storage.readHistories();
    return switch (result) {
      Err<List<HostsHistoryEntry>, StorageError>(:final error) =>
        Err<List<HostsHistoryEntry>, StorageError>(error),
      Ok<List<HostsHistoryEntry>, StorageError>(:final value) =>
        Ok<List<HostsHistoryEntry>, StorageError>(_sortNewestFirst(value)),
    };
  }

  Future<Result<HostsHistoryEntry, StorageError>> recordSnapshot(
    String content, {
    String? label,
    int historyLimit = kDefaultHostsHistoryLimit,
  }) async {
    final rawId = _idGenerator();
    final id = HistoryId.tryParse(rawId);
    if (id == null) {
      return Err<HostsHistoryEntry, StorageError>(
        StorageInvalidIdError(id: rawId, reason: 'id must not be empty'),
      );
    }

    final entry = HostsHistoryEntry(
      id: id,
      content: content,
      addedAtMs: _nowMs(),
      label: label,
    );

    final writeResult = await _storage.writeHistory(entry);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<HostsHistoryEntry, StorageError>(error);
    }

    if (historyLimit > 0) {
      final listResult = await getHistoryList();
      final List<HostsHistoryEntry> entries;
      switch (listResult) {
        case Err<List<HostsHistoryEntry>, StorageError>(:final error):
          return Err<HostsHistoryEntry, StorageError>(error);
        case Ok<List<HostsHistoryEntry>, StorageError>(:final value):
          entries = value;
      }

      if (entries.length > historyLimit) {
        for (final stale in entries.sublist(historyLimit)) {
          final deleteResult = await _storage.deleteHistory(stale.id);
          if (deleteResult case Err<void, StorageError>(:final error)) {
            return Err<HostsHistoryEntry, StorageError>(error);
          }
        }
      }
    }

    return Ok<HostsHistoryEntry, StorageError>(entry);
  }

  Future<Result<void, StorageError>> deleteHistory(HistoryId id) {
    return _storage.deleteHistory(id);
  }

  Future<Result<void, StorageError>> clearHistory() async {
    final listResult = await _storage.readHistories();
    final List<HostsHistoryEntry> entries;
    switch (listResult) {
      case Err<List<HostsHistoryEntry>, StorageError>(:final error):
        return Err<void, StorageError>(error);
      case Ok<List<HostsHistoryEntry>, StorageError>(:final value):
        entries = value;
    }

    for (final entry in entries) {
      final deleteResult = await _storage.deleteHistory(entry.id);
      if (deleteResult case Err<void, StorageError>(:final error)) {
        return Err<void, StorageError>(error);
      }
    }

    return const Ok<void, StorageError>(null);
  }
}
