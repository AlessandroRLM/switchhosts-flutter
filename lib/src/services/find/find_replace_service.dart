import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:meta/meta.dart';

import '../../data/hosts/hosts_data_service.dart';
import '../../data/storage/atomic_file.dart';
import '../../data/storage/storage_error.dart';
import '../../data/storage/storage_paths.dart';
import '../../domain/find/find_positions.dart';
import '../../domain/find/split_content.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';

const String kFindHistoryFileName = 'find_history.json';
const String kReplaceHistoryFileName = 'replace_history.json';

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i += 1) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

@immutable
final class FindOptions {
  const FindOptions({
    this.isRegExp = false,
    this.isIgnoreCase = true,
  });

  final bool isRegExp;
  final bool isIgnoreCase;

  FindOptions copyWith({
    bool? isRegExp,
    bool? isIgnoreCase,
  }) {
    return FindOptions(
      isRegExp: isRegExp ?? this.isRegExp,
      isIgnoreCase: isIgnoreCase ?? this.isIgnoreCase,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'is_regexp': isRegExp,
    'is_ignore_case': isIgnoreCase,
  };

  static FindOptions? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final isRegExp = switch (raw['is_regexp']) {
      null => false,
      final bool value => value,
      _ => null,
    };
    if (isRegExp == null) return null;

    final isIgnoreCase = switch (raw['is_ignore_case']) {
      null => true,
      final bool value => value,
      _ => null,
    };
    if (isIgnoreCase == null) return null;

    return FindOptions(isRegExp: isRegExp, isIgnoreCase: isIgnoreCase);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FindOptions &&
          other.isRegExp == isRegExp &&
          other.isIgnoreCase == isIgnoreCase);

  @override
  int get hashCode => Object.hash(isRegExp, isIgnoreCase);

  @override
  String toString() =>
      'FindOptions(isRegExp: $isRegExp, isIgnoreCase: $isIgnoreCase)';
}

@immutable
final class FindHostMatch {
  FindHostMatch({
    required this.itemId,
    required this.itemTitle,
    required this.itemType,
    required this.isEditable,
    required List<FindPosition> positions,
    required List<ContentSplitPart> splitters,
  }) : positions = List<FindPosition>.unmodifiable(positions),
       splitters = List<ContentSplitPart>.unmodifiable(splitters);

  final HostId itemId;
  final String itemTitle;
  final String itemType;
  final bool isEditable;
  final List<FindPosition> positions;
  final List<ContentSplitPart> splitters;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FindHostMatch &&
          other.itemId == itemId &&
          other.itemTitle == itemTitle &&
          other.itemType == itemType &&
          other.isEditable == isEditable &&
          _listEquals(other.positions, positions) &&
          _listEquals(other.splitters, splitters));

  @override
  int get hashCode => Object.hash(
    itemId,
    itemTitle,
    itemType,
    isEditable,
    Object.hashAll(positions),
    Object.hashAll(splitters),
  );

  @override
  String toString() =>
      'FindHostMatch(itemId: ${itemId.value}, itemTitle: $itemTitle, '
      'itemType: $itemType, isEditable: $isEditable, '
      'matches: ${positions.length})';
}

@immutable
final class FindHistoryEntry {
  const FindHistoryEntry({
    required this.value,
    this.options = const FindOptions(),
  });

  final String value;
  final FindOptions options;

  Map<String, Object?> toJson() => <String, Object?>{
    'value': value,
    'is_regexp': options.isRegExp,
    'is_ignore_case': options.isIgnoreCase,
  };

  static FindHistoryEntry? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final value = raw['value'];
    if (value is! String) return null;
    final optionsRaw = raw.containsKey('options') ? raw['options'] : raw;
    final options = FindOptions.tryFromJson(optionsRaw);
    if (options == null) return null;
    return FindHistoryEntry(value: value, options: options);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FindHistoryEntry &&
          other.value == value &&
          other.options == options);

  @override
  int get hashCode => Object.hash(value, options);

  @override
  String toString() => 'FindHistoryEntry(value: $value, options: $options)';
}

@immutable
final class ReplaceHistoryEntry {
  const ReplaceHistoryEntry({required this.value});

  final String value;

  Map<String, Object?> toJson() => <String, Object?>{'value': value};

  static ReplaceHistoryEntry? tryFromJson(Object? raw) => switch (raw) {
    final String value => ReplaceHistoryEntry(value: value),
    final Map<String, Object?> map => switch (map['value']) {
      final String value => ReplaceHistoryEntry(value: value),
      _ => null,
    },
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReplaceHistoryEntry && other.value == value);

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'ReplaceHistoryEntry(value: $value)';
}

String replaceMatchAt(
  String content,
  FindPosition position,
  String replacement,
) {
  final length = content.length;
  final start = position.start.clamp(0, length);
  final end = position.end.clamp(start, length);
  return content.replaceRange(start, end, replacement);
}

String replaceAllMatches(
  String content,
  List<FindPosition> positions,
  String replacement,
) {
  if (positions.isEmpty) {
    return content;
  }
  final sorted = List<FindPosition>.of(positions)
    ..sort((FindPosition a, FindPosition b) {
      final byStart = b.start.compareTo(a.start);
      if (byStart != 0) return byStart;
      return b.end.compareTo(a.end);
    });
  var result = content;
  for (final position in sorted) {
    result = replaceMatchAt(result, position, replacement);
  }
  return result;
}

final class FindReplaceService {
  FindReplaceService({
    required this._paths,
    required this._hostsDataService,
  });

  static const int maxHistoryLength = 20;

  final StoragePaths _paths;
  final HostsDataService _hostsDataService;

  File get _findHistoryFile =>
      File(joinStoragePath(_paths.internalDir.path, kFindHistoryFileName));

  File get _replaceHistoryFile =>
      File(joinStoragePath(_paths.internalDir.path, kReplaceHistoryFileName));

  Future<Result<List<FindHostMatch>, String>> findBy(
    String keyword,
    FindOptions options,
  ) async {
    if (keyword.isEmpty) {
      return const Ok<List<FindHostMatch>, String>(<FindHostMatch>[]);
    }

    final RegExp pattern;
    try {
      pattern = options.isRegExp
          ? RegExp(keyword, caseSensitive: !options.isIgnoreCase)
          : RegExp(RegExp.escape(keyword), caseSensitive: !options.isIgnoreCase);
    } on FormatException catch (e) {
      return Err<List<FindHostMatch>, String>(e.message);
    }

    final listResult = await _hostsDataService.getList();
    final List<HostItem> tree;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<List<FindHostMatch>, String>(error.message);
      case Ok<List<HostItem>, StorageError>(:final value):
        tree = value;
    }

    final inputs = <_FindHostInput>[];
    var totalChars = 0;
    for (final item in flattenHosts(tree)) {
      final bool isEditable;
      switch (item) {
        case GroupHostItem() || FolderHostItem():
          continue;
        case LocalHostItem():
          isEditable = true;
        case RemoteHostItem():
          isEditable = false;
      }

      final contentResult = await _hostsDataService.getContent(item.id);
      final String content;
      switch (contentResult) {
        case Err<String, StorageError>(:final error):
          return Err<List<FindHostMatch>, String>(error.message);
        case Ok<String, StorageError>(:final value):
          content = value;
      }

      totalChars += content.length;
      inputs.add(
        (
          itemId: item.id,
          itemTitle: item.title ?? '',
          itemType: item.typeWireName,
          isEditable: isEditable,
          content: content,
        ),
      );
    }

    final isRegExp = options.isRegExp;
    final isIgnoreCase = options.isIgnoreCase;
    final List<FindHostMatch> results;
    if (totalChars >= _kFindIsolateThresholdChars) {
      results = await Isolate.run(
        () => _runFindAcrossHosts(
          inputs: inputs,
          keyword: keyword,
          isRegExp: isRegExp,
          isIgnoreCase: isIgnoreCase,
        ),
      );
    } else {
      results = _runFindAcrossHosts(
        inputs: inputs,
        keyword: keyword,
        isRegExp: isRegExp,
        isIgnoreCase: isIgnoreCase,
        compiledPattern: pattern,
      );
    }

    return Ok<List<FindHostMatch>, String>(
      List<FindHostMatch>.unmodifiable(results),
    );
  }

  Future<List<FindHistoryEntry>> getFindHistory() async {
    final decoded = await _readJsonArray(_findHistoryFile);
    if (decoded == null) {
      return const <FindHistoryEntry>[];
    }

    final entries = <FindHistoryEntry>[];
    for (final raw in decoded) {
      final entry = FindHistoryEntry.tryFromJson(raw);
      if (entry != null) {
        entries.add(entry);
      }
    }
    return List<FindHistoryEntry>.unmodifiable(entries);
  }

  Future<List<FindHistoryEntry>> addFindHistory(FindHistoryEntry entry) async {
    final history = <FindHistoryEntry>[...await getFindHistory()]
      ..removeWhere((FindHistoryEntry item) => item.value == entry.value)
      ..add(entry);
    if (history.length > maxHistoryLength) {
      history.removeRange(0, history.length - maxHistoryLength);
    }
    final payload = <Map<String, Object?>>[
      for (final item in history) item.toJson(),
    ];
    await atomicWriteString(_findHistoryFile, _prettyJson.convert(payload));
    return List<FindHistoryEntry>.unmodifiable(history);
  }

  Future<void> clearFindHistory() async {
    await atomicWriteString(_findHistoryFile, '[]');
  }

  Future<List<ReplaceHistoryEntry>> getReplaceHistory() async {
    final decoded = await _readJsonArray(_replaceHistoryFile);
    if (decoded == null) {
      return const <ReplaceHistoryEntry>[];
    }

    final entries = <ReplaceHistoryEntry>[];
    for (final raw in decoded) {
      final entry = ReplaceHistoryEntry.tryFromJson(raw);
      if (entry != null) {
        entries.add(entry);
      }
    }
    return List<ReplaceHistoryEntry>.unmodifiable(entries);
  }

  Future<List<ReplaceHistoryEntry>> addReplaceHistory(String value) async {
    final history = <ReplaceHistoryEntry>[...await getReplaceHistory()]
      ..removeWhere((ReplaceHistoryEntry item) => item.value == value)
      ..add(ReplaceHistoryEntry(value: value));
    if (history.length > maxHistoryLength) {
      history.removeRange(0, history.length - maxHistoryLength);
    }
    final payload = <Map<String, Object?>>[
      for (final item in history) item.toJson(),
    ];
    await atomicWriteString(_replaceHistoryFile, _prettyJson.convert(payload));
    return List<ReplaceHistoryEntry>.unmodifiable(history);
  }

  Future<void> clearReplaceHistory() async {
    await atomicWriteString(_replaceHistoryFile, '[]');
  }

  Future<List<Object?>?> _readJsonArray(File file) async {
    final readResult = await readStringIfExists(file);
    final String? text;
    switch (readResult) {
      case Err<String?, StorageError>():
        return null;
      case Ok<String?, StorageError>(:final value):
        text = value;
    }
    if (text == null) {
      return null;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }

    if (decoded is! List<Object?>) {
      return null;
    }
    return decoded;
  }
}

const int _kFindIsolateThresholdChars = 65536;

typedef _FindHostInput = ({
  HostId itemId,
  String itemTitle,
  String itemType,
  bool isEditable,
  String content,
});

List<FindHostMatch> _runFindAcrossHosts({
  required List<_FindHostInput> inputs,
  required String keyword,
  required bool isRegExp,
  required bool isIgnoreCase,
  RegExp? compiledPattern,
}) {
  final pattern =
      compiledPattern ??
      (isRegExp
          ? RegExp(keyword, caseSensitive: !isIgnoreCase)
          : RegExp(RegExp.escape(keyword), caseSensitive: !isIgnoreCase));

  final results = <FindHostMatch>[];
  for (final input in inputs) {
    final positions = findPositionsInContent(input.content, pattern);
    if (positions.isEmpty) {
      continue;
    }
    final splitters = splitContent(input.content, positions);
    results.add(
      FindHostMatch(
        itemId: input.itemId,
        itemTitle: input.itemTitle,
        itemType: input.itemType,
        isEditable: input.isEditable,
        positions: positions,
        splitters: splitters,
      ),
    );
  }
  return results;
}
