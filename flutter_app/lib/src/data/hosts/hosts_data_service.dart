import 'package:meta/meta.dart';

import '../../domain/hosts_text/newlines.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import '../storage/storage_error.dart';
import '../storage/storage_repository.dart';

int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

@immutable
final class TrashMoveOutcome {
  const TrashMoveOutcome({
    required this.moved,
    required this.wasActive,
    this.entry,
  });

  final bool moved;
  final bool wasActive;
  final TrashcanEntry? entry;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrashMoveOutcome &&
          other.moved == moved &&
          other.wasActive == wasActive &&
          other.entry == entry);

  @override
  int get hashCode => Object.hash(moved, wasActive, entry);

  @override
  String toString() =>
      'TrashMoveOutcome(moved: $moved, wasActive: $wasActive, entry: $entry)';
}

final class HostsDataService {
  HostsDataService(this._storage, {int Function()? nowMs})
    : _nowMs = nowMs ?? _defaultNowMs;

  final StorageRepository _storage;
  final int Function() _nowMs;

  Future<Result<List<HostItem>, StorageError>> getList() async {
    final result = await _storage.readManifest();
    return switch (result) {
      Err<ManifestData, StorageError>(:final error) =>
        Err<List<HostItem>, StorageError>(error),
      Ok<ManifestData, StorageError>(:final value) =>
        Ok<List<HostItem>, StorageError>(value.list),
    };
  }

  Future<Result<void, StorageError>> setList(List<HostItem> list) {
    return _storage.writeManifest(list);
  }

  Future<Result<HostItem?, StorageError>> getItem(HostId id) async {
    final listResult = await getList();
    return switch (listResult) {
      Err<List<HostItem>, StorageError>(:final error) =>
        Err<HostItem?, StorageError>(error),
      Ok<List<HostItem>, StorageError>(:final value) =>
        Ok<HostItem?, StorageError>(findItemById(value, id)),
    };
  }

  Future<Result<String, StorageError>> getContent(HostId id) async {
    final result = await _storage.readEntryContent(id);
    return switch (result) {
      Err<String, StorageError>(:final error) => Err<String, StorageError>(
        error,
      ),
      Ok<String, StorageError>(:final value) => Ok<String, StorageError>(
        normalizeLineEndings(value),
      ),
    };
  }

  Future<Result<void, StorageError>> setContent(HostId id, String content) {
    final normalized = normalizeLineEndings(content);
    return _storage.writeEntryContent(id, normalized);
  }

  Future<Result<List<TrashcanEntry>, StorageError>> getTrashcanList() {
    return _storage.readTrashcan();
  }

  Future<Result<TrashMoveOutcome, StorageError>> moveItemToTrashcan(
    HostId id,
  ) async {
    final listResult = await getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<TrashMoveOutcome, StorageError>(error);
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }

    final node = findItemById(list, id);
    if (node == null) {
      return const Ok<TrashMoveOutcome, StorageError>(
        TrashMoveOutcome(moved: false, wasActive: false),
      );
    }

    final trashResult = await _storage.readTrashcan();
    final List<TrashcanEntry> trashcan;
    switch (trashResult) {
      case Err<List<TrashcanEntry>, StorageError>(:final error):
        return Err<TrashMoveOutcome, StorageError>(error);
      case Ok<List<TrashcanEntry>, StorageError>(:final value):
        trashcan = value;
    }

    final wasActive = node.on == true;
    final parentId = getParentOfItem(list, id)?.id;
    final entry = TrashcanEntry(
      item: node.withOn(false),
      addedAtMs: _nowMs(),
      parentId: parentId,
    );

    final updatedTrashcan = List<TrashcanEntry>.unmodifiable(<TrashcanEntry>[
      ...trashcan,
      entry,
    ]);
    final writeTrashResult = await _storage.writeTrashcan(updatedTrashcan);
    if (writeTrashResult case Err<void, StorageError>(:final error)) {
      return Err<TrashMoveOutcome, StorageError>(error);
    }

    final updatedList = deleteItemById(list, id);
    final writeListResult = await _storage.writeManifest(updatedList);
    if (writeListResult case Err<void, StorageError>(:final error)) {
      return Err<TrashMoveOutcome, StorageError>(error);
    }

    return Ok<TrashMoveOutcome, StorageError>(
      TrashMoveOutcome(moved: true, wasActive: wasActive, entry: entry),
    );
  }

  Future<Result<List<TrashMoveOutcome>, StorageError>> moveManyToTrashcan(
    List<HostId> ids,
  ) async {
    final outcomes = <TrashMoveOutcome>[];
    for (final id in ids) {
      final result = await moveItemToTrashcan(id);
      switch (result) {
        case Err<TrashMoveOutcome, StorageError>(:final error):
          return Err<List<TrashMoveOutcome>, StorageError>(error);
        case Ok<TrashMoveOutcome, StorageError>(:final value):
          outcomes.add(value);
      }
    }
    return Ok<List<TrashMoveOutcome>, StorageError>(
      List<TrashMoveOutcome>.unmodifiable(outcomes),
    );
  }

  Future<Result<bool, StorageError>> restoreItemFromTrashcan(HostId id) async {
    final trashResult = await _storage.readTrashcan();
    final List<TrashcanEntry> trashcan;
    switch (trashResult) {
      case Err<List<TrashcanEntry>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<TrashcanEntry>, StorageError>(:final value):
        trashcan = value;
    }

    TrashcanEntry? target;
    for (final entry in trashcan) {
      if (entry.item.id == id) {
        target = entry;
        break;
      }
    }
    if (target == null) {
      return const Ok<bool, StorageError>(false);
    }

    final listResult = await getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }

    final parentId = target.parentId;
    final List<HostItem> updatedList;
    if (parentId == null) {
      updatedList = List<HostItem>.unmodifiable(<HostItem>[
        ...list,
        target.item,
      ]);
    } else {
      final parent = findItemById(list, parentId);
      if (parent is! FolderHostItem) {
        return const Ok<bool, StorageError>(false);
      }
      updatedList = updateOneItem(
        list,
        HostItemPatch(
          id: parent.id,
          children: <HostItem>[...parent.children, target.item],
        ),
      );
    }

    final writeListResult = await _storage.writeManifest(updatedList);
    if (writeListResult case Err<void, StorageError>(:final error)) {
      return Err<bool, StorageError>(error);
    }

    final remaining = List<TrashcanEntry>.unmodifiable(<TrashcanEntry>[
      for (final entry in trashcan)
        if (entry.item.id != id) entry,
    ]);
    final writeTrashResult = await _storage.writeTrashcan(remaining);
    if (writeTrashResult case Err<void, StorageError>(:final error)) {
      return Err<bool, StorageError>(error);
    }

    return const Ok<bool, StorageError>(true);
  }

  Future<Result<bool, StorageError>> deleteItemFromTrashcan(HostId id) async {
    final trashResult = await _storage.readTrashcan();
    final List<TrashcanEntry> trashcan;
    switch (trashResult) {
      case Err<List<TrashcanEntry>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<TrashcanEntry>, StorageError>(:final value):
        trashcan = value;
    }

    TrashcanEntry? target;
    for (final entry in trashcan) {
      if (entry.item.id == id) {
        target = entry;
        break;
      }
    }
    if (target == null) {
      return const Ok<bool, StorageError>(false);
    }

    final idsToDelete = <HostId>[
      for (final node in flattenHosts(<HostItem>[target.item])) node.id,
    ];
    for (final itemId in idsToDelete) {
      final deleteResult = await _storage.deleteEntryContent(itemId);
      if (deleteResult case Err<void, StorageError>(:final error)) {
        return Err<bool, StorageError>(error);
      }
    }

    final listResult = await getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }
    if (list.any((item) => item.id == id)) {
      final updatedList = List<HostItem>.unmodifiable(<HostItem>[
        for (final item in list)
          if (item.id != id) item,
      ]);
      final writeListResult = await _storage.writeManifest(updatedList);
      if (writeListResult case Err<void, StorageError>(:final error)) {
        return Err<bool, StorageError>(error);
      }
    }

    final remaining = List<TrashcanEntry>.unmodifiable(<TrashcanEntry>[
      for (final entry in trashcan)
        if (entry.item.id != id) entry,
    ]);
    final writeTrashResult = await _storage.writeTrashcan(remaining);
    if (writeTrashResult case Err<void, StorageError>(:final error)) {
      return Err<bool, StorageError>(error);
    }

    return const Ok<bool, StorageError>(true);
  }

  Future<Result<bool, StorageError>> clearTrashcan() async {
    final trashResult = await _storage.readTrashcan();
    final List<TrashcanEntry> trashcan;
    switch (trashResult) {
      case Err<List<TrashcanEntry>, StorageError>(:final error):
        return Err<bool, StorageError>(error);
      case Ok<List<TrashcanEntry>, StorageError>(:final value):
        trashcan = value;
    }

    final idSet = <HostId>{};
    for (final entry in trashcan) {
      for (final node in flattenHosts(<HostItem>[entry.item])) {
        idSet.add(node.id);
      }
    }

    for (final itemId in idSet) {
      final deleteResult = await _storage.deleteEntryContent(itemId);
      if (deleteResult case Err<void, StorageError>(:final error)) {
        return Err<bool, StorageError>(error);
      }
    }

    if (idSet.isNotEmpty) {
      final listResult = await getList();
      final List<HostItem> list;
      switch (listResult) {
        case Err<List<HostItem>, StorageError>(:final error):
          return Err<bool, StorageError>(error);
        case Ok<List<HostItem>, StorageError>(:final value):
          list = value;
      }
      if (list.any((item) => idSet.contains(item.id))) {
        final updatedList = List<HostItem>.unmodifiable(<HostItem>[
          for (final item in list)
            if (!idSet.contains(item.id)) item,
        ]);
        final writeListResult = await _storage.writeManifest(updatedList);
        if (writeListResult case Err<void, StorageError>(:final error)) {
          return Err<bool, StorageError>(error);
        }
      }
    }

    final writeTrashResult = await _storage.writeTrashcan(
      const <TrashcanEntry>[],
    );
    if (writeTrashResult case Err<void, StorageError>(:final error)) {
      return Err<bool, StorageError>(error);
    }

    return const Ok<bool, StorageError>(true);
  }
}
