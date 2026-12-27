import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import 'atomic_file.dart';
import 'storage_error.dart';
import 'storage_paths.dart';
import 'storage_repository.dart';

final class PotDbLayout {
  factory PotDbLayout.at(Directory root) => PotDbLayout._(
    root: root,
    swhdb: Directory(joinStoragePath(root.path, 'data')),
    cfgdb: Directory(joinStoragePath(root.path, 'config')),
  );

  const PotDbLayout._({
    required this.root,
    required this.swhdb,
    required this.cfgdb,
  });

  final Directory root;
  final Directory swhdb;
  final Directory cfgdb;

  File get treeFile =>
      File(joinStoragePath(joinStoragePath(swhdb.path, 'list'), 'tree.json'));

  File get trashcanFile => File(
    joinStoragePath(joinStoragePath(swhdb.path, 'list'), 'trashcan.json'),
  );

  File get cfgFile =>
      File(joinStoragePath(joinStoragePath(cfgdb.path, 'dict'), 'cfg.json'));

  Directory get hostsCollectionDir => Directory(
    joinStoragePath(joinStoragePath(swhdb.path, 'collection'), 'hosts'),
  );

  Directory get historyCollectionDir => Directory(
    joinStoragePath(joinStoragePath(swhdb.path, 'collection'), 'history'),
  );

  Future<bool> hasLegacyData() async {
    return treeFile.existsSync() ||
        trashcanFile.existsSync() ||
        cfgFile.existsSync();
  }
}

final class PotDbSnapshot {
  PotDbSnapshot({
    required List<Map<String, Object?>> tree,
    required List<Map<String, Object?>> trashcan,
    required Map<String, Object?> config,
    required List<(String id, String content)> hostsContent,
    required List<Map<String, Object?>> history,
  }) : tree = List<Map<String, Object?>>.unmodifiable(tree),
       trashcan = List<Map<String, Object?>>.unmodifiable(trashcan),
       config = Map<String, Object?>.unmodifiable(config),
       hostsContent = List<(String, String)>.unmodifiable(hostsContent),
       history = List<Map<String, Object?>>.unmodifiable(history);

  final List<Map<String, Object?>> tree;
  final List<Map<String, Object?>> trashcan;
  final Map<String, Object?> config;
  final List<(String id, String content)> hostsContent;
  final List<Map<String, Object?>> history;
}

@immutable
final class PotDbMigrationSummary {
  const PotDbMigrationSummary({
    required this.entriesWritten,
    required this.entriesSkippedSystem,
    required this.historyWritten,
    required this.treeItemsImported,
    required this.trashcanItemsImported,
    required this.configFallbackToDefaults,
  });

  final int entriesWritten;
  final int entriesSkippedSystem;
  final int historyWritten;
  final int treeItemsImported;
  final int trashcanItemsImported;
  final bool configFallbackToDefaults;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PotDbMigrationSummary &&
          other.entriesWritten == entriesWritten &&
          other.entriesSkippedSystem == entriesSkippedSystem &&
          other.historyWritten == historyWritten &&
          other.treeItemsImported == treeItemsImported &&
          other.trashcanItemsImported == trashcanItemsImported &&
          other.configFallbackToDefaults == configFallbackToDefaults);

  @override
  int get hashCode => Object.hash(
    entriesWritten,
    entriesSkippedSystem,
    historyWritten,
    treeItemsImported,
    trashcanItemsImported,
    configFallbackToDefaults,
  );

  @override
  String toString() =>
      'PotDbMigrationSummary(entries: $entriesWritten, skippedSystem: $entriesSkippedSystem, '
      'history: $historyWritten, tree: $treeItemsImported, trashcan: $trashcanItemsImported, '
      'configFallback: $configFallbackToDefaults)';
}

final class PotDbReader {
  const PotDbReader();

  Future<Result<PotDbSnapshot, StorageError>> read(PotDbLayout layout) async {
    final treeResult = await _readObjectArray(layout.treeFile);
    final List<Map<String, Object?>> tree;
    switch (treeResult) {
      case Err<List<Map<String, Object?>>, StorageError>(:final error):
        return Err<PotDbSnapshot, StorageError>(error);
      case Ok<List<Map<String, Object?>>, StorageError>(:final value):
        tree = value;
    }

    final trashcanResult = await _readObjectArray(layout.trashcanFile);
    final List<Map<String, Object?>> trashcan;
    switch (trashcanResult) {
      case Err<List<Map<String, Object?>>, StorageError>(:final error):
        return Err<PotDbSnapshot, StorageError>(error);
      case Ok<List<Map<String, Object?>>, StorageError>(:final value):
        trashcan = value;
    }

    final cfgResult = await _readJsonValue(layout.cfgFile);
    final Map<String, Object?> config;
    switch (cfgResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<PotDbSnapshot, StorageError>(error);
      case Ok<Object?, StorageError>(value: final Map<String, Object?> map):
        config = <String, Object?>{...map};
      case Ok<Object?, StorageError>():
        config = <String, Object?>{};
    }

    final hostsResult = await _readCollectionHosts(layout.hostsCollectionDir);
    final List<(String, String)> hostsContent;
    switch (hostsResult) {
      case Err<List<(String, String)>, StorageError>(:final error):
        return Err<PotDbSnapshot, StorageError>(error);
      case Ok<List<(String, String)>, StorageError>(:final value):
        hostsContent = value;
    }

    final historyResult = await _readCollectionObjects(
      layout.historyCollectionDir,
    );
    final List<Map<String, Object?>> history;
    switch (historyResult) {
      case Err<List<Map<String, Object?>>, StorageError>(:final error):
        return Err<PotDbSnapshot, StorageError>(error);
      case Ok<List<Map<String, Object?>>, StorageError>(:final value):
        history = value;
    }

    return Ok<PotDbSnapshot, StorageError>(
      PotDbSnapshot(
        tree: tree,
        trashcan: trashcan,
        config: config,
        hostsContent: hostsContent,
        history: history,
      ),
    );
  }
}

Future<Result<PotDbMigrationSummary, StorageError>> migrateFromPotDb(
  PotDbLayout source,
  StorageRepository target, {
  PotDbReader reader = const PotDbReader(),
  SchemaVersion schemaVersion = kDefaultSchemaVersion,
}) async {
  final snapshotResult = await reader.read(source);
  final PotDbSnapshot snapshot;
  switch (snapshotResult) {
    case Err<PotDbSnapshot, StorageError>(:final error):
      return Err<PotDbMigrationSummary, StorageError>(error);
    case Ok<PotDbSnapshot, StorageError>(:final value):
      snapshot = value;
  }

  var entriesWritten = 0;
  var entriesSkippedSystem = 0;
  for (final (id, content) in snapshot.hostsContent) {
    if (id == '0') {
      entriesSkippedSystem++;
      continue;
    }
    final hostId = HostId.tryParse(id);
    if (hostId == null) {
      return Err<PotDbMigrationSummary, StorageError>(
        StorageInvalidIdError(id: id, reason: 'id must not be empty'),
      );
    }
    final writeResult = await target.writeEntryContent(hostId, content);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<PotDbMigrationSummary, StorageError>(error);
    }
    entriesWritten++;
  }

  final trashcanEntries = <TrashcanEntry>[];
  for (final rawEntry in snapshot.trashcan) {
    final normalized = rawEntry.containsKey('parent_id')
        ? rawEntry
        : <String, Object?>{...rawEntry, 'parent_id': null};
    final parsed = TrashcanEntry.tryFromJson(normalized);
    if (parsed == null) {
      return Err<PotDbMigrationSummary, StorageError>(
        StorageParseError(
          path: source.trashcanFile.path,
          reason: 'Invalid legacy trashcan entry.',
        ),
      );
    }
    trashcanEntries.add(parsed);
  }
  final trashcanWrite = await target.writeTrashcan(trashcanEntries);
  if (trashcanWrite case Err<void, StorageError>(:final error)) {
    return Err<PotDbMigrationSummary, StorageError>(error);
  }

  final parsedConfig = AppConfigs.tryFromJson(snapshot.config);
  final configFallback = parsedConfig == null;
  final configToWrite = parsedConfig ?? const AppConfigs();
  final configWrite = await target.writeConfig(configToWrite);
  if (configWrite case Err<void, StorageError>(:final error)) {
    return Err<PotDbMigrationSummary, StorageError>(error);
  }

  var historyWritten = 0;
  for (final rawHistory in snapshot.history) {
    final normalized = _normalizeHistoryRecord(rawHistory);
    final parsed = HostsHistoryEntry.tryFromJson(normalized);
    if (parsed == null) {
      return Err<PotDbMigrationSummary, StorageError>(
        StorageParseError(
          path: source.historyCollectionDir.path,
          reason: 'Invalid legacy history entry.',
        ),
      );
    }
    final historyWrite = await target.writeHistory(parsed);
    if (historyWrite case Err<void, StorageError>(:final error)) {
      return Err<PotDbMigrationSummary, StorageError>(error);
    }
    historyWritten++;
  }

  final treeItems = <HostItem>[];
  for (final rawNode in snapshot.tree) {
    final parsed = HostItem.tryFromJson(rawNode);
    if (parsed == null) {
      return Err<PotDbMigrationSummary, StorageError>(
        StorageParseError(
          path: source.treeFile.path,
          reason: 'Invalid legacy host tree node.',
        ),
      );
    }
    treeItems.add(parsed);
  }
  final manifestWrite = await target.writeManifest(
    treeItems,
    version: schemaVersion,
  );
  if (manifestWrite case Err<void, StorageError>(:final error)) {
    return Err<PotDbMigrationSummary, StorageError>(error);
  }

  return Ok<PotDbMigrationSummary, StorageError>(
    PotDbMigrationSummary(
      entriesWritten: entriesWritten,
      entriesSkippedSystem: entriesSkippedSystem,
      historyWritten: historyWritten,
      treeItemsImported: treeItems.length,
      trashcanItemsImported: trashcanEntries.length,
      configFallbackToDefaults: configFallback,
    ),
  );
}

Map<String, Object?> _normalizeHistoryRecord(Map<String, Object?> raw) {
  if (raw['id'] is String) {
    return raw;
  }
  final fallbackId = raw['_id'];
  if (fallbackId is String && fallbackId.isNotEmpty) {
    return <String, Object?>{...raw, 'id': fallbackId};
  }
  return raw;
}

Future<Result<Object?, StorageError>> _readJsonValue(File file) async {
  final textResult = await readStringIfExists(file);
  final String? text;
  switch (textResult) {
    case Err<String?, StorageError>(:final error):
      return Err<Object?, StorageError>(error);
    case Ok<String?, StorageError>(:final value):
      text = value;
  }
  if (text == null) {
    return const Ok<Object?, StorageError>(null);
  }

  try {
    final Object? decoded = jsonDecode(text);
    return Ok<Object?, StorageError>(decoded);
  } on FormatException catch (e) {
    return Err<Object?, StorageError>(
      StorageParseError(path: file.path, reason: e.message),
    );
  }
}

Future<Result<List<Map<String, Object?>>, StorageError>> _readObjectArray(
  File file,
) async {
  final rawResult = await _readJsonValue(file);
  final Object? decoded;
  switch (rawResult) {
    case Err<Object?, StorageError>(:final error):
      return Err<List<Map<String, Object?>>, StorageError>(error);
    case Ok<Object?, StorageError>(:final value):
      decoded = value;
  }
  if (decoded is! List<Object?>) {
    return const Ok<List<Map<String, Object?>>, StorageError>(
      <Map<String, Object?>>[],
    );
  }

  final out = <Map<String, Object?>>[];
  for (final item in decoded) {
    if (item is Map<String, Object?>) {
      out.add(<String, Object?>{...item});
    }
  }
  return Ok<List<Map<String, Object?>>, StorageError>(out);
}

Future<Result<List<String>, StorageError>> _readCollectionIds(
  Directory dir,
) async {
  final idsFile = File(joinStoragePath(dir.path, 'ids.json'));
  final rawResult = await _readJsonValue(idsFile);
  final Object? decoded;
  switch (rawResult) {
    case Err<Object?, StorageError>(:final error):
      return Err<List<String>, StorageError>(error);
    case Ok<Object?, StorageError>(:final value):
      decoded = value;
  }
  if (decoded == null) {
    return const Ok<List<String>, StorageError>(<String>[]);
  }
  if (decoded is! List<Object?>) {
    return Err<List<String>, StorageError>(
      StorageParseError(
        path: idsFile.path,
        reason: 'Expected ids.json to be a JSON array of strings.',
      ),
    );
  }

  final ids = <String>[];
  for (final item in decoded) {
    if (item is! String) {
      return Err<List<String>, StorageError>(
        StorageParseError(
          path: idsFile.path,
          reason: 'Expected ids.json entries to be strings.',
        ),
      );
    }
    ids.add(item);
  }
  return Ok<List<String>, StorageError>(ids);
}

Future<Result<List<(String, String)>, StorageError>> _readCollectionHosts(
  Directory dir,
) async {
  final idsResult = await _readCollectionIds(dir);
  final List<String> ids;
  switch (idsResult) {
    case Err<List<String>, StorageError>(:final error):
      return Err<List<(String, String)>, StorageError>(error);
    case Ok<List<String>, StorageError>(:final value):
      ids = value;
  }

  final dataDirPath = joinStoragePath(dir.path, 'data');
  final out = <(String, String)>[];
  for (final internalId in ids) {
    final validId = validateStorageId(internalId);
    if (validId case Err<String, StorageError>(:final error)) {
      return Err<List<(String, String)>, StorageError>(error);
    }
    final entryFile = File(joinStoragePath(dataDirPath, '$internalId.json'));
    final rawResult = await _readJsonValue(entryFile);
    final Object? decoded;
    switch (rawResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<List<(String, String)>, StorageError>(error);
      case Ok<Object?, StorageError>(:final value):
        decoded = value;
    }
    if (decoded case {'id': final String id, 'content': final String content}) {
      out.add((id, content));
    }
  }
  return Ok<List<(String, String)>, StorageError>(out);
}

Future<Result<List<Map<String, Object?>>, StorageError>> _readCollectionObjects(
  Directory dir,
) async {
  final idsResult = await _readCollectionIds(dir);
  final List<String> ids;
  switch (idsResult) {
    case Err<List<String>, StorageError>(:final error):
      return Err<List<Map<String, Object?>>, StorageError>(error);
    case Ok<List<String>, StorageError>(:final value):
      ids = value;
  }

  final dataDirPath = joinStoragePath(dir.path, 'data');
  final out = <Map<String, Object?>>[];
  for (final internalId in ids) {
    final validId = validateStorageId(internalId);
    if (validId case Err<String, StorageError>(:final error)) {
      return Err<List<Map<String, Object?>>, StorageError>(error);
    }
    final entryFile = File(joinStoragePath(dataDirPath, '$internalId.json'));
    final rawResult = await _readJsonValue(entryFile);
    final Object? decoded;
    switch (rawResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<List<Map<String, Object?>>, StorageError>(error);
      case Ok<Object?, StorageError>(:final value):
        decoded = value;
    }
    if (decoded is Map<String, Object?>) {
      out.add(<String, Object?>{...decoded});
    }
  }
  return Ok<List<Map<String, Object?>>, StorageError>(out);
}
