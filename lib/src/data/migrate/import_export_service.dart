import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import '../storage/atomic_file.dart';
import '../storage/storage_error.dart';
import '../storage/storage_repository.dart';
import 'migrate_error.dart';

const String kBackupFormatV5 = 'switchhosts-backup';
const int kBackupSchemaVersionV5 = 1;

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

typedef RemoteTextFetcher =
    Future<Result<String, MigrateError>> Function(Uri uri);

@immutable
final class ImportSummary {
  const ImportSummary({
    required this.itemCount,
    required this.contentCount,
    required this.trashcanCount,
    required this.detectedFormat,
  });

  final int itemCount;
  final int contentCount;
  final int trashcanCount;
  final String detectedFormat;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ImportSummary &&
          other.itemCount == itemCount &&
          other.contentCount == contentCount &&
          other.trashcanCount == trashcanCount &&
          other.detectedFormat == detectedFormat);

  @override
  int get hashCode =>
      Object.hash(itemCount, contentCount, trashcanCount, detectedFormat);

  @override
  String toString() =>
      'ImportSummary(format: $detectedFormat, items: $itemCount, '
      'contents: $contentCount, trashcan: $trashcanCount)';
}

final class _ValidatedImportPlan {
  _ValidatedImportPlan({
    required this.data,
    required List<(HostId, String)> entries,
    required List<HostsHistoryEntry> histories,
    required this.detectedFormat,
  }) : entries = List<(HostId, String)>.unmodifiable(entries),
       histories = List<HostsHistoryEntry>.unmodifiable(histories);

  final HostsBasicData data;
  final List<(HostId, String)> entries;
  final List<HostsHistoryEntry> histories;
  final String detectedFormat;
}

final class ImportExportService {
  const ImportExportService(this._storage, {this._fetcher});

  final StorageRepository _storage;
  final RemoteTextFetcher? _fetcher;

  Future<Result<String, MigrateError>> exportToJsonString({
    SchemaVersion version = kDefaultSchemaVersion,
  }) async {
    final basicResult = await _storage.loadBasicData(defaultVersion: version);
    final HostsBasicData basicData;
    switch (basicResult) {
      case Err<HostsBasicData, StorageError>(:final error):
        return Err<String, MigrateError>(MigrateStorageFailure(error));
      case Ok<HostsBasicData, StorageError>(:final value):
        basicData = value;
    }

    final hostsData = <Map<String, Object?>>[];
    final seenIds = <String>{};
    for (final item in flattenHosts(basicData.list)) {
      final rawId = item.id.value;
      if (rawId == '0' || !seenIds.add(rawId)) {
        continue;
      }
      if (item is FolderHostItem || item is GroupHostItem) {
        continue;
      }
      final contentResult = await _storage.readEntryContent(item.id);
      final String content;
      switch (contentResult) {
        case Err<String, StorageError>(:final error):
          return Err<String, MigrateError>(MigrateStorageFailure(error));
        case Ok<String, StorageError>(:final value):
          content = value;
      }
      hostsData.add(<String, Object?>{'id': rawId, 'content': content});
    }

    final versionList = <int>[version.$1, version.$2, version.$3, version.$4];
    final payload = <String, Object?>{
      'version': versionList,
      'data': <String, Object?>{
        'dict': <String, Object?>{
          'meta': <String, Object?>{'version': versionList},
        },
        'list': <String, Object?>{
          'tree': <Map<String, Object?>>[
            for (final item in basicData.list) _stripInlineContent(item).toJson(),
          ],
          'trashcan': <Map<String, Object?>>[
            for (final entry in basicData.trashcan) entry.toJson(),
          ],
        },
        'collection': <String, Object?>{
          'hosts': <String, Object?>{'data': hostsData},
        },
      },
    };

    return Ok<String, MigrateError>(_prettyJson.convert(payload));
  }

  Future<Result<File, MigrateError>> exportToFile(
    File target, {
    SchemaVersion version = kDefaultSchemaVersion,
  }) async {
    final jsonResult = await exportToJsonString(version: version);
    final String json;
    switch (jsonResult) {
      case Err<String, MigrateError>(:final error):
        return Err<File, MigrateError>(error);
      case Ok<String, MigrateError>(:final value):
        json = value;
    }

    final writeResult = await atomicWriteString(target, json);
    return switch (writeResult) {
      Err<void, StorageError>(:final error) => Err<File, MigrateError>(
        MigrateStorageFailure(error),
      ),
      Ok<void, StorageError>() => Ok<File, MigrateError>(target),
    };
  }

  Future<Result<ImportSummary, MigrateError>> importFromJsonString(
    String raw,
  ) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      return Err<ImportSummary, MigrateError>(
        MigrateParseError(reason: e.message),
      );
    }

    if (decoded is! Map<String, Object?>) {
      return const Err<ImportSummary, MigrateError>(
        MigrateInvalidData(reason: 'Expected top-level JSON object.'),
      );
    }

    final Result<_ValidatedImportPlan, MigrateError> planResult;
    if (decoded['format'] == kBackupFormatV5) {
      planResult = _parseV5Backup(decoded);
    } else {
      planResult = _parseVersionedBackup(decoded);
    }

    final _ValidatedImportPlan plan;
    switch (planResult) {
      case Err<_ValidatedImportPlan, MigrateError>(:final error):
        return Err<ImportSummary, MigrateError>(error);
      case Ok<_ValidatedImportPlan, MigrateError>(:final value):
        plan = value;
    }

    return _commitPlan(plan);
  }

  Future<Result<ImportSummary, MigrateError>> importFromFile(
    File source,
  ) async {
    final textResult = await readStringIfExists(source);
    final String? content;
    switch (textResult) {
      case Err<String?, StorageError>(:final error):
        return Err<ImportSummary, MigrateError>(MigrateStorageFailure(error));
      case Ok<String?, StorageError>(:final value):
        content = value;
    }

    if (content == null) {
      return Err<ImportSummary, MigrateError>(
        MigrateStorageFailure(
          StorageIoError(path: source.path, reason: 'File not found.'),
        ),
      );
    }

    return importFromJsonString(content);
  }

  Future<Result<ImportSummary, MigrateError>> importFromUrl(Uri url) async {
    final scheme = url.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || url.host.isEmpty) {
      return Err<ImportSummary, MigrateError>(
        MigrateNetworkError(message: 'Unsupported or invalid URL: $url'),
      );
    }

    final fetcher = _fetcher ?? defaultRemoteTextFetcher;
    final fetchResult = await fetcher(url);
    final String payload;
    switch (fetchResult) {
      case Err<String, MigrateError>(:final error):
        return Err<ImportSummary, MigrateError>(error);
      case Ok<String, MigrateError>(:final value):
        payload = value;
    }

    return importFromJsonString(payload);
  }

  Future<Result<ImportSummary, MigrateError>> _commitPlan(
    _ValidatedImportPlan plan,
  ) async {
    for (final (id, content) in plan.entries) {
      final writeResult = await _storage.writeEntryContent(id, content);
      if (writeResult case Err<void, StorageError>(:final error)) {
        return Err<ImportSummary, MigrateError>(MigrateStorageFailure(error));
      }
    }

    for (final history in plan.histories) {
      final writeResult = await _storage.writeHistory(history);
      if (writeResult case Err<void, StorageError>(:final error)) {
        return Err<ImportSummary, MigrateError>(MigrateStorageFailure(error));
      }
    }

    final trashcanWrite = await _storage.writeTrashcan(plan.data.trashcan);
    if (trashcanWrite case Err<void, StorageError>(:final error)) {
      return Err<ImportSummary, MigrateError>(MigrateStorageFailure(error));
    }

    final manifestWrite = await _storage.writeManifest(
      plan.data.list,
      version: plan.data.version,
    );
    if (manifestWrite case Err<void, StorageError>(:final error)) {
      return Err<ImportSummary, MigrateError>(MigrateStorageFailure(error));
    }

    return Ok<ImportSummary, MigrateError>(
      ImportSummary(
        itemCount: flattenHosts(plan.data.list).length,
        contentCount: plan.entries.length,
        trashcanCount: plan.data.trashcan.length,
        detectedFormat: plan.detectedFormat,
      ),
    );
  }
}

Future<Result<String, MigrateError>> defaultRemoteTextFetcher(Uri uri) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      return Err<String, MigrateError>(
        MigrateNetworkError(
          message: 'Remote server returned HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        ),
      );
    }
    final text = await utf8.decoder.bind(response).join();
    return Ok<String, MigrateError>(text);
  } on FormatException catch (e) {
    return Err<String, MigrateError>(MigrateParseError(reason: e.message));
  } on SocketException catch (e) {
    return Err<String, MigrateError>(MigrateNetworkError(message: e.message));
  } on HttpException catch (e) {
    return Err<String, MigrateError>(MigrateNetworkError(message: e.message));
  } on TlsException catch (e) {
    return Err<String, MigrateError>(MigrateNetworkError(message: e.message));
  } finally {
    client.close();
  }
}

Result<_ValidatedImportPlan, MigrateError> _parseVersionedBackup(
  Map<String, Object?> root,
) {
  final rawVersion = root['version'];
  if (rawVersion is! List<Object?> || rawVersion.isEmpty) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidData(reason: 'Missing or invalid "version" array.'),
    );
  }

  final major = switch (rawVersion.first) {
    final int n when n >= 0 => n,
    _ => null,
  };
  if (major == null) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidData(reason: 'Invalid major version number.'),
    );
  }

  if (major == 3) {
    return _parseV3Backup(root);
  }
  if (major > 4) {
    return Err<_ValidatedImportPlan, MigrateError>(
      MigrateNewVersion(majorVersion: major),
    );
  }
  if (major != 4) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidData(reason: 'Unsupported backup major version.'),
    );
  }

  final version = _parseSchemaVersionOrDefault(
    rawVersion,
    kDefaultSchemaVersion,
  );
  return _parseV4Backup(root, version);
}

Result<_ValidatedImportPlan, MigrateError> _parseV3Backup(
  Map<String, Object?> root,
) {
  final rawList = root['list'];
  if (rawList is! List<Object?>) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidV3Data(reason: 'Missing or invalid "list" array.'),
    );
  }

  final tree = <HostItem>[];
  final entries = <(HostId, String)>[];
  for (final rawNode in rawList) {
    final convertedResult = _convertV3Node(rawNode, entries);
    switch (convertedResult) {
      case Err<HostItem, MigrateError>(:final error):
        return Err<_ValidatedImportPlan, MigrateError>(error);
      case Ok<HostItem, MigrateError>(:final value):
        tree.add(value);
    }
  }

  final cleaned = cleanHostsList(
    HostsBasicData(
      list: tree,
      trashcan: const <TrashcanEntry>[],
      version: kDefaultSchemaVersion,
    ),
  );

  return Ok<_ValidatedImportPlan, MigrateError>(
    _ValidatedImportPlan(
      data: cleaned,
      entries: entries,
      histories: const <HostsHistoryEntry>[],
      detectedFormat: 'v3',
    ),
  );
}

Result<HostItem, MigrateError> _convertV3Node(
  Object? rawNode,
  List<(HostId, String)> entries,
) {
  if (rawNode is! Map<String, Object?>) {
    return const Err<HostItem, MigrateError>(
      MigrateInvalidV3Data(reason: 'Expected v3 host item object.'),
    );
  }

  final id = HostId.tryParse(rawNode['id']);
  if (id == null) {
    return const Err<HostItem, MigrateError>(
      MigrateInvalidV3Data(reason: 'Missing or invalid v3 host item "id".'),
    );
  }

  final converted = <String, Object?>{};
  for (final entry in rawNode.entries) {
    switch (entry.key) {
      case 'where':
      case 'content':
      case 'refresh_interval':
      case 'children':
        continue;
      default:
        converted[entry.key] = entry.value;
    }
  }

  final rawWhere = rawNode['where'];
  switch (rawWhere) {
    case null:
      break;
    case final String whereValue:
      converted['type'] = whereValue;
    default:
      return const Err<HostItem, MigrateError>(
        MigrateInvalidV3Data(reason: 'Invalid v3 host item "where" field.'),
      );
  }

  final rawInterval = rawNode['refresh_interval'];
  switch (rawInterval) {
    case null:
      break;
    case final num hours:
      converted['refresh_interval'] = hours == 0 ? 0 : (hours * 3600).round();
    default:
      return const Err<HostItem, MigrateError>(
        MigrateInvalidV3Data(
          reason: 'Invalid v3 host item "refresh_interval" field.',
        ),
      );
  }

  final rawChildren = rawNode['children'];
  switch (rawChildren) {
    case null:
      break;
    case final List<Object?> childrenList:
      final convertedChildren = <Map<String, Object?>>[];
      for (final child in childrenList) {
        final childResult = _convertV3Node(child, entries);
        switch (childResult) {
          case Err<HostItem, MigrateError>(:final error):
            return Err<HostItem, MigrateError>(error);
          case Ok<HostItem, MigrateError>(:final value):
            convertedChildren.add(value.toJson());
        }
      }
      converted['children'] = convertedChildren;
    default:
      return const Err<HostItem, MigrateError>(
        MigrateInvalidV3Data(reason: 'Invalid v3 host item "children" field.'),
      );
  }

  final parsed = HostItem.tryFromJson(converted);
  if (parsed == null) {
    return const Err<HostItem, MigrateError>(
      MigrateInvalidV3Data(reason: 'Failed to decode converted v3 host item.'),
    );
  }

  final isContainer = parsed is FolderHostItem || parsed is GroupHostItem;
  final rawContent = rawNode['content'];
  if (rawContent != null && rawContent is! String) {
    return const Err<HostItem, MigrateError>(
      MigrateInvalidV3Data(reason: 'Invalid v3 host item "content" field.'),
    );
  }
  if (!isContainer && id.value != '0' && rawContent is String) {
    final validId = validateStorageId(id.value);
    if (validId case Err<String, StorageError>(:final error)) {
      return Err<HostItem, MigrateError>(MigrateStorageFailure(error));
    }
    entries.add((id, rawContent));
  }

  return Ok<HostItem, MigrateError>(parsed);
}

Result<_ValidatedImportPlan, MigrateError> _parseV4Backup(
  Map<String, Object?> root,
  SchemaVersion version,
) {
  final rawData = root['data'];
  if (rawData is! Map<String, Object?>) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidDataKey(reason: 'Expected "data" to be a JSON object.'),
    );
  }

  final treeResult = _parseV4Tree(rawData['list']);
  final List<HostItem> treeItems;
  final List<TrashcanEntry> trashcanItems;
  switch (treeResult) {
    case Err<(List<HostItem>, List<TrashcanEntry>), MigrateError>(:final error):
      return Err<_ValidatedImportPlan, MigrateError>(error);
    case Ok<(List<HostItem>, List<TrashcanEntry>), MigrateError>(:final value):
      (treeItems, trashcanItems) = value;
  }

  final collectionResult = _parseV4Collection(rawData['collection']);
  final List<(HostId, String)> entries;
  final List<HostsHistoryEntry> histories;
  switch (collectionResult) {
    case Err<(List<(HostId, String)>, List<HostsHistoryEntry>), MigrateError>(
      :final error,
    ):
      return Err<_ValidatedImportPlan, MigrateError>(error);
    case Ok<(List<(HostId, String)>, List<HostsHistoryEntry>), MigrateError>(
      :final value,
    ):
      (entries, histories) = value;
  }

  final cleaned = cleanHostsList(
    HostsBasicData(list: treeItems, trashcan: trashcanItems, version: version),
  );

  return Ok<_ValidatedImportPlan, MigrateError>(
    _ValidatedImportPlan(
      data: cleaned,
      entries: entries,
      histories: histories,
      detectedFormat: 'v4',
    ),
  );
}

Result<(List<HostItem>, List<TrashcanEntry>), MigrateError> _parseV4Tree(
  Object? rawList,
) {
  if (rawList == null) {
    return const Ok<(List<HostItem>, List<TrashcanEntry>), MigrateError>((
      <HostItem>[],
      <TrashcanEntry>[],
    ));
  }
  if (rawList is! Map<String, Object?>) {
    return const Err<(List<HostItem>, List<TrashcanEntry>), MigrateError>(
      MigrateInvalidData(reason: 'Expected "data.list" to be a JSON object.'),
    );
  }

  final treeResult = _parseHostItemArray(rawList['tree'], fieldName: 'data.list.tree');
  final List<HostItem> treeItems;
  switch (treeResult) {
    case Err<List<HostItem>, MigrateError>(:final error):
      return Err<(List<HostItem>, List<TrashcanEntry>), MigrateError>(error);
    case Ok<List<HostItem>, MigrateError>(:final value):
      treeItems = value;
  }

  final trashcanResult = _parseTrashcanArray(
    rawList['trashcan'],
    fieldName: 'data.list.trashcan',
  );
  final List<TrashcanEntry> trashcanItems;
  switch (trashcanResult) {
    case Err<List<TrashcanEntry>, MigrateError>(:final error):
      return Err<(List<HostItem>, List<TrashcanEntry>), MigrateError>(error);
    case Ok<List<TrashcanEntry>, MigrateError>(:final value):
      trashcanItems = value;
  }

  return Ok<(List<HostItem>, List<TrashcanEntry>), MigrateError>((
    treeItems,
    trashcanItems,
  ));
}

Result<(List<(HostId, String)>, List<HostsHistoryEntry>), MigrateError>
_parseV4Collection(Object? rawCollection) {
  if (rawCollection == null) {
    return const Ok<
      (List<(HostId, String)>, List<HostsHistoryEntry>),
      MigrateError
    >((<(HostId, String)>[], <HostsHistoryEntry>[]));
  }
  if (rawCollection is! Map<String, Object?>) {
    return const Err<
      (List<(HostId, String)>, List<HostsHistoryEntry>),
      MigrateError
    >(
      MigrateInvalidData(
        reason: 'Expected "data.collection" to be a JSON object.',
      ),
    );
  }

  final entries = <(HostId, String)>[];
  final rawHosts = rawCollection['hosts'];
  if (rawHosts != null) {
    if (rawHosts is! Map<String, Object?>) {
      return const Err<
        (List<(HostId, String)>, List<HostsHistoryEntry>),
        MigrateError
      >(
        MigrateInvalidData(
          reason: 'Expected "data.collection.hosts" to be a JSON object.',
        ),
      );
    }
    final rawHostsData = rawHosts['data'];
    if (rawHostsData != null) {
      if (rawHostsData is! List<Object?>) {
        return const Err<
          (List<(HostId, String)>, List<HostsHistoryEntry>),
          MigrateError
        >(
          MigrateInvalidData(
            reason: 'Expected "data.collection.hosts.data" to be a JSON array.',
          ),
        );
      }
      for (final rawEntry in rawHostsData) {
        if (rawEntry is! Map<String, Object?>) {
          return const Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(
            MigrateInvalidData(
              reason: 'Invalid host content record in "collection.hosts.data".',
            ),
          );
        }
        final id = HostId.tryParse(rawEntry['id']);
        if (id == null) {
          return const Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(
            MigrateInvalidData(
              reason: 'Missing or invalid "id" in "collection.hosts.data".',
            ),
          );
        }
        final rawContent = rawEntry['content'];
        final String content;
        switch (rawContent) {
          case null:
            content = '';
          case final String text:
            content = text;
          default:
            return const Err<
              (List<(HostId, String)>, List<HostsHistoryEntry>),
              MigrateError
            >(
              MigrateInvalidData(
                reason: 'Invalid "content" in "collection.hosts.data".',
              ),
            );
        }
        if (id.value == '0') {
          continue;
        }
        final validId = validateStorageId(id.value);
        if (validId case Err<String, StorageError>(:final error)) {
          return Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(MigrateStorageFailure(error));
        }
        entries.add((id, content));
      }
    }
  }

  final histories = <HostsHistoryEntry>[];
  final rawHistory = rawCollection['history'];
  if (rawHistory != null) {
    if (rawHistory is! Map<String, Object?>) {
      return const Err<
        (List<(HostId, String)>, List<HostsHistoryEntry>),
        MigrateError
      >(
        MigrateInvalidData(
          reason: 'Expected "data.collection.history" to be a JSON object.',
        ),
      );
    }
    final rawHistoryData = rawHistory['data'];
    if (rawHistoryData != null) {
      if (rawHistoryData is! List<Object?>) {
        return const Err<
          (List<(HostId, String)>, List<HostsHistoryEntry>),
          MigrateError
        >(
          MigrateInvalidData(
            reason:
                'Expected "data.collection.history.data" to be a JSON array.',
          ),
        );
      }
      for (final rawRecord in rawHistoryData) {
        if (rawRecord is! Map<String, Object?>) {
          return const Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(
            MigrateInvalidData(
              reason: 'Invalid history record in "collection.history.data".',
            ),
          );
        }
        final normalized = _normalizeHistoryRecord(rawRecord);
        final parsed = HostsHistoryEntry.tryFromJson(normalized);
        if (parsed == null) {
          return const Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(
            MigrateInvalidData(
              reason: 'Failed to decode history record.',
            ),
          );
        }
        final validId = validateStorageId(parsed.id.value);
        if (validId case Err<String, StorageError>(:final error)) {
          return Err<
            (List<(HostId, String)>, List<HostsHistoryEntry>),
            MigrateError
          >(MigrateStorageFailure(error));
        }
        histories.add(parsed);
      }
    }
  }

  return Ok<(List<(HostId, String)>, List<HostsHistoryEntry>), MigrateError>((
    entries,
    histories,
  ));
}

Result<_ValidatedImportPlan, MigrateError> _parseV5Backup(
  Map<String, Object?> root,
) {
  final rawManifest = root['manifest'];
  if (rawManifest is! Map<String, Object?>) {
    return const Err<_ValidatedImportPlan, MigrateError>(
      MigrateInvalidData(
        reason: 'Missing or invalid "manifest" object in v5 backup.',
      ),
    );
  }

  final treeResult = _parseHostItemArray(
    rawManifest['root'],
    fieldName: 'manifest.root',
  );
  final List<HostItem> treeItems;
  switch (treeResult) {
    case Err<List<HostItem>, MigrateError>(:final error):
      return Err<_ValidatedImportPlan, MigrateError>(error);
    case Ok<List<HostItem>, MigrateError>(:final value):
      treeItems = value;
  }

  final entries = <(HostId, String)>[];
  final rawEntries = root['entries'];
  if (rawEntries != null) {
    if (rawEntries is! Map<String, Object?>) {
      return const Err<_ValidatedImportPlan, MigrateError>(
        MigrateInvalidData(reason: 'Expected "entries" to be a JSON object.'),
      );
    }
    for (final entry in rawEntries.entries) {
      if (entry.key == '0') {
        continue;
      }
      final id = HostId.tryParse(entry.key);
      if (id == null) {
        return const Err<_ValidatedImportPlan, MigrateError>(
          MigrateInvalidData(reason: 'Invalid entry id in v5 backup.'),
        );
      }
      final validId = validateStorageId(id.value);
      if (validId case Err<String, StorageError>(:final error)) {
        return Err<_ValidatedImportPlan, MigrateError>(
          MigrateStorageFailure(error),
        );
      }
      final String content;
      switch (entry.value) {
        case null:
          content = '';
        case final String text:
          content = text;
        default:
          return const Err<_ValidatedImportPlan, MigrateError>(
            MigrateInvalidData(
              reason: 'Expected entry content to be a string in v5 backup.',
            ),
          );
      }
      entries.add((id, content));
    }
  }

  var trashcanItems = const <TrashcanEntry>[];
  final rawTrashcan = root['trashcan'];
  if (rawTrashcan != null) {
    if (rawTrashcan is! Map<String, Object?>) {
      return const Err<_ValidatedImportPlan, MigrateError>(
        MigrateInvalidData(reason: 'Expected "trashcan" to be a JSON object.'),
      );
    }
    final trashcanResult = _parseTrashcanArray(
      rawTrashcan['items'],
      fieldName: 'trashcan.items',
    );
    switch (trashcanResult) {
      case Err<List<TrashcanEntry>, MigrateError>(:final error):
        return Err<_ValidatedImportPlan, MigrateError>(error);
      case Ok<List<TrashcanEntry>, MigrateError>(:final value):
        trashcanItems = value;
    }
  }

  final cleaned = cleanHostsList(
    HostsBasicData(
      list: treeItems,
      trashcan: trashcanItems,
      version: kDefaultSchemaVersion,
    ),
  );

  return Ok<_ValidatedImportPlan, MigrateError>(
    _ValidatedImportPlan(
      data: cleaned,
      entries: entries,
      histories: const <HostsHistoryEntry>[],
      detectedFormat: 'v5',
    ),
  );
}

Result<List<HostItem>, MigrateError> _parseHostItemArray(
  Object? raw, {
  required String fieldName,
}) {
  if (raw == null) {
    return const Ok<List<HostItem>, MigrateError>(<HostItem>[]);
  }
  if (raw is! List<Object?>) {
    return Err<List<HostItem>, MigrateError>(
      MigrateInvalidData(reason: 'Expected "$fieldName" to be a JSON array.'),
    );
  }
  final items = <HostItem>[];
  for (final element in raw) {
    final parsed = HostItem.tryFromJson(element);
    if (parsed == null) {
      return Err<List<HostItem>, MigrateError>(
        MigrateInvalidData(reason: 'Invalid host item in "$fieldName".'),
      );
    }
    items.add(parsed);
  }
  return Ok<List<HostItem>, MigrateError>(items);
}

Result<List<TrashcanEntry>, MigrateError> _parseTrashcanArray(
  Object? raw, {
  required String fieldName,
}) {
  if (raw == null) {
    return const Ok<List<TrashcanEntry>, MigrateError>(<TrashcanEntry>[]);
  }
  if (raw is! List<Object?>) {
    return Err<List<TrashcanEntry>, MigrateError>(
      MigrateInvalidData(reason: 'Expected "$fieldName" to be a JSON array.'),
    );
  }
  final entries = <TrashcanEntry>[];
  for (final element in raw) {
    if (element is! Map<String, Object?>) {
      return Err<List<TrashcanEntry>, MigrateError>(
        MigrateInvalidData(reason: 'Invalid trashcan entry in "$fieldName".'),
      );
    }
    final normalized = element.containsKey('parent_id')
        ? element
        : <String, Object?>{...element, 'parent_id': null};
    final parsed = TrashcanEntry.tryFromJson(normalized);
    if (parsed == null) {
      return Err<List<TrashcanEntry>, MigrateError>(
        MigrateInvalidData(reason: 'Invalid trashcan entry in "$fieldName".'),
      );
    }
    entries.add(parsed);
  }
  return Ok<List<TrashcanEntry>, MigrateError>(entries);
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

SchemaVersion _parseSchemaVersionOrDefault(
  List<Object?> raw,
  SchemaVersion fallback,
) => switch (raw) {
  [final int major, final int minor, final int patch, final int build] => (
    major,
    minor,
    patch,
    build,
  ),
  [final int major, final int minor, final int patch] => (
    major,
    minor,
    patch,
    0,
  ),
  [final int major, final int minor] => (major, minor, 0, 0),
  [final int major] => (major, 0, 0, 0),
  _ => fallback,
};

HostItem _stripInlineContent(HostItem item) => switch (item) {
  final FolderHostItem folder => folder.copyWith(
    content: '',
    children: <HostItem>[
      for (final child in folder.children) _stripInlineContent(child),
    ],
  ),
  final GroupHostItem group => group.copyWith(content: ''),
  final LocalHostItem local => switch (local.content) {
    final String c when c.isNotEmpty => local.copyWith(clearContent: true),
    _ => local,
  },
  final RemoteHostItem remote => switch (remote.content) {
    final String c when c.isNotEmpty => remote.copyWith(clearContent: true),
    _ => remote,
  },
};
