import 'dart:convert';
import 'dart:io';

import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import 'atomic_file.dart';
import 'storage_error.dart';
import 'storage_paths.dart';

const String kManifestFormat = 'switchhosts-data';
const int kManifestSchemaVersion = 1;

const String kTrashcanFormat = 'switchhosts-trashcan';
const int kTrashcanSchemaVersion = 1;

const String kConfigFormat = 'switchhosts-config';
const int kConfigSchemaVersion = 1;

const SchemaVersion kDefaultSchemaVersion = (4, 3, 0, 0);

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

typedef ManifestData = ({List<HostItem> list, SchemaVersion version});

Result<String, StorageError> validateStorageId(String raw) {
  if (raw.isEmpty) {
    return Err<String, StorageError>(
      StorageInvalidIdError(id: raw, reason: 'id must not be empty'),
    );
  }
  if (raw == '.' ||
      raw.contains('/') ||
      raw.contains(r'\') ||
      raw.contains('\u0000') ||
      raw.contains('..')) {
    return Err<String, StorageError>(
      StorageInvalidIdError(id: raw, reason: 'id contains illegal path characters'),
    );
  }
  return Ok<String, StorageError>(raw);
}

abstract interface class StorageRepository {
  Future<Result<ManifestData, StorageError>> readManifest({
    SchemaVersion defaultVersion = kDefaultSchemaVersion,
  });

  Future<Result<void, StorageError>> writeManifest(
    List<HostItem> list, {
    SchemaVersion version = kDefaultSchemaVersion,
  });

  Future<Result<List<TrashcanEntry>, StorageError>> readTrashcan();

  Future<Result<void, StorageError>> writeTrashcan(List<TrashcanEntry> entries);

  Future<Result<String, StorageError>> readEntryContent(HostId id);

  Future<Result<void, StorageError>> writeEntryContent(
    HostId id,
    String content,
  );

  Future<Result<void, StorageError>> deleteEntryContent(HostId id);

  Future<Result<AppConfigs, StorageError>> readConfig();

  Future<Result<void, StorageError>> writeConfig(AppConfigs config);

  Future<Result<List<HostsHistoryEntry>, StorageError>> readHistories();

  Future<Result<void, StorageError>> writeHistory(HostsHistoryEntry entry);

  Future<Result<void, StorageError>> deleteHistory(HistoryId id);

  Future<Result<HostsBasicData, StorageError>> loadBasicData({
    SchemaVersion defaultVersion = kDefaultSchemaVersion,
  });
}

final class JsonStorageRepository implements StorageRepository {
  const JsonStorageRepository(this.paths);

  final StoragePaths paths;

  @override
  Future<Result<ManifestData, StorageError>> readManifest({
    SchemaVersion defaultVersion = kDefaultSchemaVersion,
  }) async {
    final rawResult = await _readJsonIfExists(paths.manifestFile);
    final Object? decoded;
    switch (rawResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<ManifestData, StorageError>(error);
      case Ok<Object?, StorageError>(:final value):
        decoded = value;
    }

    if (decoded == null) {
      return Ok<ManifestData, StorageError>((
        list: const <HostItem>[],
        version: defaultVersion,
      ));
    }

    if (decoded is! Map<String, Object?>) {
      return Err<ManifestData, StorageError>(
        StorageParseError(
          path: paths.manifestFile.path,
          reason: 'Expected manifest JSON object.',
        ),
      );
    }

    final rawRoot = decoded['root'];
    if (rawRoot is! List<Object?>) {
      return Err<ManifestData, StorageError>(
        StorageParseError(
          path: paths.manifestFile.path,
          reason: 'Expected "root" to be a JSON array.',
        ),
      );
    }

    final items = <HostItem>[];
    for (final entry in rawRoot) {
      final parsed = HostItem.tryFromJson(entry);
      if (parsed == null) {
        return Err<ManifestData, StorageError>(
          StorageParseError(
            path: paths.manifestFile.path,
            reason: 'Invalid host item in manifest "root".',
          ),
        );
      }
      items.add(parsed);
    }

    final SchemaVersion version;
    if (decoded.containsKey('version') && decoded['version'] != null) {
      final parsedVersion = _parseSchemaVersion(decoded['version']);
      if (parsedVersion == null) {
        return Err<ManifestData, StorageError>(
          StorageParseError(
            path: paths.manifestFile.path,
            reason: 'Expected "version" to be a 4-integer array.',
          ),
        );
      }
      version = parsedVersion;
    } else {
      version = defaultVersion;
    }

    return Ok<ManifestData, StorageError>((
      list: List<HostItem>.unmodifiable(items),
      version: version,
    ));
  }

  @override
  Future<Result<void, StorageError>> writeManifest(
    List<HostItem> list, {
    SchemaVersion version = kDefaultSchemaVersion,
  }) async {
    final payload = <String, Object?>{
      'format': kManifestFormat,
      'schemaVersion': kManifestSchemaVersion,
      'version': <int>[version.$1, version.$2, version.$3, version.$4],
      'root': <Map<String, Object?>>[for (final item in list) item.toJson()],
    };
    return atomicWriteString(paths.manifestFile, _prettyJson.convert(payload));
  }

  @override
  Future<Result<List<TrashcanEntry>, StorageError>> readTrashcan() async {
    final rawResult = await _readJsonIfExists(paths.trashcanFile);
    final Object? decoded;
    switch (rawResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<List<TrashcanEntry>, StorageError>(error);
      case Ok<Object?, StorageError>(:final value):
        decoded = value;
    }

    if (decoded == null) {
      return const Ok<List<TrashcanEntry>, StorageError>(<TrashcanEntry>[]);
    }

    if (decoded is! Map<String, Object?>) {
      return Err<List<TrashcanEntry>, StorageError>(
        StorageParseError(
          path: paths.trashcanFile.path,
          reason: 'Expected trashcan JSON object.',
        ),
      );
    }

    final rawItems = decoded['items'];
    if (rawItems is! List<Object?>) {
      return Err<List<TrashcanEntry>, StorageError>(
        StorageParseError(
          path: paths.trashcanFile.path,
          reason: 'Expected "items" to be a JSON array.',
        ),
      );
    }

    final entries = <TrashcanEntry>[];
    for (final entry in rawItems) {
      final parsed = TrashcanEntry.tryFromJson(entry);
      if (parsed == null) {
        return Err<List<TrashcanEntry>, StorageError>(
          StorageParseError(
            path: paths.trashcanFile.path,
            reason: 'Invalid trashcan entry in "items".',
          ),
        );
      }
      entries.add(parsed);
    }

    return Ok<List<TrashcanEntry>, StorageError>(
      List<TrashcanEntry>.unmodifiable(entries),
    );
  }

  @override
  Future<Result<void, StorageError>> writeTrashcan(
    List<TrashcanEntry> entries,
  ) async {
    final payload = <String, Object?>{
      'format': kTrashcanFormat,
      'schemaVersion': kTrashcanSchemaVersion,
      'items': <Map<String, Object?>>[
        for (final entry in entries) entry.toJson(),
      ],
    };
    return atomicWriteString(paths.trashcanFile, _prettyJson.convert(payload));
  }

  @override
  Future<Result<String, StorageError>> readEntryContent(HostId id) async {
    final fileResult = _entryFileFor(id);
    final File file;
    switch (fileResult) {
      case Err<File, StorageError>(:final error):
        return Err<String, StorageError>(error);
      case Ok<File, StorageError>(:final value):
        file = value;
    }

    final contentResult = await readStringIfExists(file);
    return switch (contentResult) {
      Err<String?, StorageError>(:final error) => Err<String, StorageError>(
        error,
      ),
      Ok<String?, StorageError>(:final value) => Ok<String, StorageError>(
        value ?? '',
      ),
    };
  }

  @override
  Future<Result<void, StorageError>> writeEntryContent(
    HostId id,
    String content,
  ) async {
    final fileResult = _entryFileFor(id);
    final File file;
    switch (fileResult) {
      case Err<File, StorageError>(:final error):
        return Err<void, StorageError>(error);
      case Ok<File, StorageError>(:final value):
        file = value;
    }
    return atomicWriteString(file, content);
  }

  @override
  Future<Result<void, StorageError>> deleteEntryContent(HostId id) async {
    final fileResult = _entryFileFor(id);
    final File file;
    switch (fileResult) {
      case Err<File, StorageError>(:final error):
        return Err<void, StorageError>(error);
      case Ok<File, StorageError>(:final value):
        file = value;
    }
    return deleteFileIfExists(file);
  }

  @override
  Future<Result<AppConfigs, StorageError>> readConfig() async {
    final rawResult = await _readJsonIfExists(paths.configFile);
    final Object? decoded;
    switch (rawResult) {
      case Err<Object?, StorageError>(:final error):
        return Err<AppConfigs, StorageError>(error);
      case Ok<Object?, StorageError>(:final value):
        decoded = value;
    }

    if (decoded == null) {
      return const Ok<AppConfigs, StorageError>(AppConfigs());
    }

    if (decoded is! Map<String, Object?>) {
      return Err<AppConfigs, StorageError>(
        StorageParseError(
          path: paths.configFile.path,
          reason: 'Expected config JSON object.',
        ),
      );
    }

    final stripped = <String, Object?>{
      for (final entry in decoded.entries)
        if (entry.key != 'format' && entry.key != 'schemaVersion')
          entry.key: entry.value,
    };

    final parsed = AppConfigs.tryFromJson(stripped);
    if (parsed == null) {
      return Err<AppConfigs, StorageError>(
        StorageParseError(
          path: paths.configFile.path,
          reason: 'Invalid config field value.',
        ),
      );
    }
    return Ok<AppConfigs, StorageError>(parsed);
  }

  @override
  Future<Result<void, StorageError>> writeConfig(AppConfigs config) async {
    final payload = <String, Object?>{
      'format': kConfigFormat,
      'schemaVersion': kConfigSchemaVersion,
      ...config.toJson(),
    };
    return atomicWriteString(paths.configFile, _prettyJson.convert(payload));
  }

  @override
  Future<Result<List<HostsHistoryEntry>, StorageError>> readHistories() async {
    final dir = paths.historiesDir;
    final bool exists;
    try {
      exists = await dir.exists();
    } on FileSystemException catch (e) {
      return Err<List<HostsHistoryEntry>, StorageError>(
        StorageIoError(path: dir.path, reason: e.message),
      );
    }
    if (!exists) {
      return const Ok<List<HostsHistoryEntry>, StorageError>(
        <HostsHistoryEntry>[],
      );
    }

    final files = <File>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.json')) {
          files.add(entity);
        }
      }
    } on FileSystemException catch (e) {
      return Err<List<HostsHistoryEntry>, StorageError>(
        StorageIoError(path: dir.path, reason: e.message),
      );
    }

    files.sort((a, b) => a.path.compareTo(b.path));

    final entries = <HostsHistoryEntry>[];
    for (final file in files) {
      final rawResult = await _readJsonIfExists(file);
      final Object? decoded;
      switch (rawResult) {
        case Err<Object?, StorageError>(:final error):
          return Err<List<HostsHistoryEntry>, StorageError>(error);
        case Ok<Object?, StorageError>(:final value):
          decoded = value;
      }
      if (decoded == null) continue;
      final parsed = HostsHistoryEntry.tryFromJson(decoded);
      if (parsed == null) {
        return Err<List<HostsHistoryEntry>, StorageError>(
          StorageParseError(
            path: file.path,
            reason: 'Invalid history entry JSON.',
          ),
        );
      }
      entries.add(parsed);
    }

    entries.sort((a, b) {
      final byTime = b.addedAtMs.compareTo(a.addedAtMs);
      if (byTime != 0) return byTime;
      return a.id.value.compareTo(b.id.value);
    });

    return Ok<List<HostsHistoryEntry>, StorageError>(
      List<HostsHistoryEntry>.unmodifiable(entries),
    );
  }

  @override
  Future<Result<void, StorageError>> writeHistory(
    HostsHistoryEntry entry,
  ) async {
    final fileResult = _historyFileFor(entry.id);
    final File file;
    switch (fileResult) {
      case Err<File, StorageError>(:final error):
        return Err<void, StorageError>(error);
      case Ok<File, StorageError>(:final value):
        file = value;
    }
    return atomicWriteString(file, _prettyJson.convert(entry.toJson()));
  }

  @override
  Future<Result<void, StorageError>> deleteHistory(HistoryId id) async {
    final fileResult = _historyFileFor(id);
    final File file;
    switch (fileResult) {
      case Err<File, StorageError>(:final error):
        return Err<void, StorageError>(error);
      case Ok<File, StorageError>(:final value):
        file = value;
    }
    return deleteFileIfExists(file);
  }

  @override
  Future<Result<HostsBasicData, StorageError>> loadBasicData({
    SchemaVersion defaultVersion = kDefaultSchemaVersion,
  }) async {
    final manifestResult = await readManifest(defaultVersion: defaultVersion);
    final ManifestData manifest;
    switch (manifestResult) {
      case Err<ManifestData, StorageError>(:final error):
        return Err<HostsBasicData, StorageError>(error);
      case Ok<ManifestData, StorageError>(:final value):
        manifest = value;
    }

    final trashcanResult = await readTrashcan();
    final List<TrashcanEntry> trashcan;
    switch (trashcanResult) {
      case Err<List<TrashcanEntry>, StorageError>(:final error):
        return Err<HostsBasicData, StorageError>(error);
      case Ok<List<TrashcanEntry>, StorageError>(:final value):
        trashcan = value;
    }

    final raw = HostsBasicData(
      list: manifest.list,
      trashcan: trashcan,
      version: manifest.version,
    );
    return Ok<HostsBasicData, StorageError>(cleanHostsList(raw));
  }

  Result<File, StorageError> _entryFileFor(HostId id) {
    final valid = validateStorageId(id.value);
    return switch (valid) {
      Err<String, StorageError>(:final error) => Err<File, StorageError>(error),
      Ok<String, StorageError>(:final value) => Ok<File, StorageError>(
        File(joinStoragePath(paths.entriesDir.path, '$value.hosts')),
      ),
    };
  }

  Result<File, StorageError> _historyFileFor(HistoryId id) {
    final valid = validateStorageId(id.value);
    return switch (valid) {
      Err<String, StorageError>(:final error) => Err<File, StorageError>(error),
      Ok<String, StorageError>(:final value) => Ok<File, StorageError>(
        File(joinStoragePath(paths.historiesDir.path, '$value.json')),
      ),
    };
  }
}

Future<Result<Object?, StorageError>> _readJsonIfExists(File file) async {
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

SchemaVersion? _parseSchemaVersion(Object? raw) => switch (raw) {
  [
    final int major,
    final int minor,
    final int patch,
    final int build,
  ] =>
    (major, minor, patch, build),
  _ => null,
};
