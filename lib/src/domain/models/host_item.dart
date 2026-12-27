import 'package:meta/meta.dart';

extension type const HostId._(String value) {
  factory HostId(String raw) {
    if (raw.isEmpty) {
      throw ArgumentError.value(raw, 'raw', 'HostId must not be empty.');
    }
    return HostId._(raw);
  }

  static HostId? tryParse(Object? raw) => switch (raw) {
    final String id when id.isNotEmpty => HostId._(id),
    _ => null,
  };
}

extension type const HistoryId._(String value) {
  factory HistoryId(String raw) {
    if (raw.isEmpty) {
      throw ArgumentError.value(raw, 'raw', 'HistoryId must not be empty.');
    }
    return HistoryId._(raw);
  }

  static HistoryId? tryParse(Object? raw) => switch (raw) {
    final String id when id.isNotEmpty => HistoryId._(id),
    _ => null,
  };
}

enum FolderMode {
  inherit(0),
  single(1),
  multiple(2);

  const FolderMode(this.wireValue);

  final int wireValue;

  static FolderMode? tryFromWire(Object? raw) => switch (raw) {
    0 => FolderMode.inherit,
    1 => FolderMode.single,
    2 => FolderMode.multiple,
    _ => null,
  };
}

typedef SchemaVersion = (int major, int minor, int patch, int build);

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

(bool, String?) _parseOptionalString(Map<String, Object?> map, String key) {
  return switch (map[key]) {
    null => (true, null),
    final String s => (true, s),
    _ => (false, null),
  };
}

(bool, bool?) _parseOptionalBool(Map<String, Object?> map, String key) {
  return switch (map[key]) {
    null => (true, null),
    final bool b => (true, b),
    _ => (false, null),
  };
}

(bool, int?) _parseOptionalInt(Map<String, Object?> map, String key) {
  return switch (map[key]) {
    null => (true, null),
    final int n => (true, n),
    _ => (false, null),
  };
}

(bool, FolderMode?) _parseOptionalFolderMode(
  Map<String, Object?> map,
  String key,
) {
  final raw = map[key];
  if (raw == null) return (true, null);
  final mode = FolderMode.tryFromWire(raw);
  if (mode == null) return (false, null);
  return (true, mode);
}

List<HostId>? _parseHostIdList(Object? raw) {
  if (raw == null) return const <HostId>[];
  if (raw is! List<Object?>) return null;
  final result = <HostId>[];
  for (final element in raw) {
    final id = HostId.tryParse(element);
    if (id == null) return null;
    result.add(id);
  }
  return List<HostId>.unmodifiable(result);
}

List<HostItem>? _parseHostItemList(Object? raw) {
  if (raw == null) return const <HostItem>[];
  if (raw is! List<Object?>) return null;
  final result = <HostItem>[];
  for (final element in raw) {
    final item = HostItem.tryFromJson(element);
    if (item == null) return null;
    result.add(item);
  }
  return List<HostItem>.unmodifiable(result);
}

void _writeCommonJson(Map<String, Object?> out, HostItem item) {
  out['id'] = item.id.value;
  if (item.title case final title?) out['title'] = title;
  out['type'] = item.typeWireName;
  if (item.on case final isOn?) out['on'] = isOn;
  if (item.isSys case final sys?) out['is_sys'] = sys;
  if (item.content case final content?) out['content'] = content;
}

sealed class HostItem {
  const HostItem({
    required this.id,
    this.title,
    this.on,
    this.isSys,
    this.content,
  });

  final HostId id;
  final String? title;
  final bool? on;
  final bool? isSys;
  final String? content;

  String get typeWireName;

  Map<String, Object?> toJson();

  HostItem withOn(bool value) => switch (this) {
    final LocalHostItem local => local.copyWith(on: value),
    final RemoteHostItem remote => remote.copyWith(on: value),
    final GroupHostItem group => group.copyWith(on: value),
    final FolderHostItem folder => folder.copyWith(on: value),
  };

  static HostItem? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = HostId.tryParse(raw['id']);
    if (id == null) return null;

    final (titleOk, title) = _parseOptionalString(raw, 'title');
    if (!titleOk) return null;
    final (onOk, on) = _parseOptionalBool(raw, 'on');
    if (!onOk) return null;
    final (isSysOk, isSys) = _parseOptionalBool(raw, 'is_sys');
    if (!isSysOk) return null;
    final (contentOk, content) = _parseOptionalString(raw, 'content');
    if (!contentOk) return null;

    final rawType = raw['type'];
    final typeName = switch (rawType) {
      null => 'local',
      final String s => s,
      _ => null,
    };
    if (typeName == null) return null;

    switch (typeName) {
      case 'local':
        return LocalHostItem(
          id: id,
          title: title,
          on: on,
          isSys: isSys,
          content: content,
        );
      case 'remote':
        final (urlOk, url) = _parseOptionalString(raw, 'url');
        if (!urlOk) return null;
        final (lastRefreshOk, lastRefresh) = _parseOptionalString(
          raw,
          'last_refresh',
        );
        if (!lastRefreshOk) return null;
        final (lastRefreshMsOk, lastRefreshMs) = _parseOptionalInt(
          raw,
          'last_refresh_ms',
        );
        if (!lastRefreshMsOk) return null;
        final (intervalOk, refreshInterval) = _parseOptionalInt(
          raw,
          'refresh_interval',
        );
        if (!intervalOk) return null;
        return RemoteHostItem(
          id: id,
          title: title,
          on: on,
          isSys: isSys,
          content: content,
          url: url,
          lastRefresh: lastRefresh,
          lastRefreshMs: lastRefreshMs,
          refreshInterval: refreshInterval,
        );
      case 'group':
        final include = _parseHostIdList(raw['include']);
        if (include == null) return null;
        return GroupHostItem(
          id: id,
          title: title,
          on: on,
          isSys: isSys,
          content: content,
          include: include,
        );
      case 'folder':
        final (folderModeOk, folderMode) = _parseOptionalFolderMode(
          raw,
          'folder_mode',
        );
        if (!folderModeOk) return null;
        final (folderOpenOk, folderOpen) = _parseOptionalBool(
          raw,
          'folder_open',
        );
        if (!folderOpenOk) return null;
        final children = _parseHostItemList(raw['children']);
        if (children == null) return null;
        return FolderHostItem(
          id: id,
          title: title,
          on: on,
          isSys: isSys,
          content: content,
          folderMode: folderMode,
          folderOpen: folderOpen,
          children: children,
        );
      default:
        return null;
    }
  }
}

@immutable
final class LocalHostItem extends HostItem {
  const LocalHostItem({
    required super.id,
    super.title,
    super.on,
    super.isSys,
    super.content,
  });

  @override
  String get typeWireName => 'local';

  LocalHostItem copyWith({
    HostId? id,
    String? title,
    bool clearTitle = false,
    bool? on,
    bool clearOn = false,
    bool? isSys,
    bool clearIsSys = false,
    String? content,
    bool clearContent = false,
  }) {
    return LocalHostItem(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
      on: clearOn ? null : (on ?? this.on),
      isSys: clearIsSys ? null : (isSys ?? this.isSys),
      content: clearContent ? null : (content ?? this.content),
    );
  }

  @override
  Map<String, Object?> toJson() {
    final out = <String, Object?>{};
    _writeCommonJson(out, this);
    return out;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalHostItem &&
          other.id == id &&
          other.title == title &&
          other.on == on &&
          other.isSys == isSys &&
          other.content == content);

  @override
  int get hashCode => Object.hash('local', id, title, on, isSys, content);

  @override
  String toString() => 'LocalHostItem(id: ${id.value}, title: $title, on: $on)';
}

@immutable
final class RemoteHostItem extends HostItem {
  const RemoteHostItem({
    required super.id,
    super.title,
    super.on,
    super.isSys,
    super.content,
    this.url,
    this.lastRefresh,
    this.lastRefreshMs,
    this.refreshInterval,
  });

  final String? url;
  final String? lastRefresh;
  final int? lastRefreshMs;
  final int? refreshInterval;

  @override
  String get typeWireName => 'remote';

  RemoteHostItem copyWith({
    HostId? id,
    String? title,
    bool clearTitle = false,
    bool? on,
    bool clearOn = false,
    bool? isSys,
    bool clearIsSys = false,
    String? content,
    bool clearContent = false,
    String? url,
    bool clearUrl = false,
    String? lastRefresh,
    bool clearLastRefresh = false,
    int? lastRefreshMs,
    bool clearLastRefreshMs = false,
    int? refreshInterval,
    bool clearRefreshInterval = false,
  }) {
    return RemoteHostItem(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
      on: clearOn ? null : (on ?? this.on),
      isSys: clearIsSys ? null : (isSys ?? this.isSys),
      content: clearContent ? null : (content ?? this.content),
      url: clearUrl ? null : (url ?? this.url),
      lastRefresh: clearLastRefresh ? null : (lastRefresh ?? this.lastRefresh),
      lastRefreshMs: clearLastRefreshMs
          ? null
          : (lastRefreshMs ?? this.lastRefreshMs),
      refreshInterval: clearRefreshInterval
          ? null
          : (refreshInterval ?? this.refreshInterval),
    );
  }

  @override
  Map<String, Object?> toJson() {
    final out = <String, Object?>{};
    _writeCommonJson(out, this);
    if (url case final u?) out['url'] = u;
    if (lastRefresh case final lr?) out['last_refresh'] = lr;
    if (lastRefreshMs case final lrMs?) out['last_refresh_ms'] = lrMs;
    if (refreshInterval case final interval?) out['refresh_interval'] = interval;
    return out;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RemoteHostItem &&
          other.id == id &&
          other.title == title &&
          other.on == on &&
          other.isSys == isSys &&
          other.content == content &&
          other.url == url &&
          other.lastRefresh == lastRefresh &&
          other.lastRefreshMs == lastRefreshMs &&
          other.refreshInterval == refreshInterval);

  @override
  int get hashCode => Object.hash(
    'remote',
    id,
    title,
    on,
    isSys,
    content,
    url,
    lastRefresh,
    lastRefreshMs,
    refreshInterval,
  );

  @override
  String toString() =>
      'RemoteHostItem(id: ${id.value}, title: $title, on: $on, url: $url)';
}

@immutable
final class GroupHostItem extends HostItem {
  GroupHostItem({
    required super.id,
    super.title,
    super.on,
    super.isSys,
    super.content,
    List<HostId> include = const <HostId>[],
  }) : include = List<HostId>.unmodifiable(include);

  final List<HostId> include;

  @override
  String get typeWireName => 'group';

  GroupHostItem copyWith({
    HostId? id,
    String? title,
    bool clearTitle = false,
    bool? on,
    bool clearOn = false,
    bool? isSys,
    bool clearIsSys = false,
    String? content,
    bool clearContent = false,
    List<HostId>? include,
  }) {
    return GroupHostItem(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
      on: clearOn ? null : (on ?? this.on),
      isSys: clearIsSys ? null : (isSys ?? this.isSys),
      content: clearContent ? null : (content ?? this.content),
      include: include ?? this.include,
    );
  }

  @override
  Map<String, Object?> toJson() {
    final out = <String, Object?>{};
    _writeCommonJson(out, this);
    out['include'] = <String>[for (final entry in include) entry.value];
    return out;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupHostItem &&
          other.id == id &&
          other.title == title &&
          other.on == on &&
          other.isSys == isSys &&
          other.content == content &&
          _listEquals(other.include, include));

  @override
  int get hashCode => Object.hash(
    'group',
    id,
    title,
    on,
    isSys,
    content,
    Object.hashAll(include),
  );

  @override
  String toString() =>
      'GroupHostItem(id: ${id.value}, title: $title, include: ${include.length})';
}

@immutable
final class FolderHostItem extends HostItem {
  FolderHostItem({
    required super.id,
    super.title,
    super.on,
    super.isSys,
    super.content,
    this.folderMode,
    this.folderOpen,
    List<HostItem> children = const <HostItem>[],
  }) : children = List<HostItem>.unmodifiable(children);

  final FolderMode? folderMode;
  final bool? folderOpen;
  final List<HostItem> children;

  @override
  String get typeWireName => 'folder';

  FolderHostItem copyWith({
    HostId? id,
    String? title,
    bool clearTitle = false,
    bool? on,
    bool clearOn = false,
    bool? isSys,
    bool clearIsSys = false,
    String? content,
    bool clearContent = false,
    FolderMode? folderMode,
    bool clearFolderMode = false,
    bool? folderOpen,
    bool clearFolderOpen = false,
    List<HostItem>? children,
  }) {
    return FolderHostItem(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
      on: clearOn ? null : (on ?? this.on),
      isSys: clearIsSys ? null : (isSys ?? this.isSys),
      content: clearContent ? null : (content ?? this.content),
      folderMode: clearFolderMode ? null : (folderMode ?? this.folderMode),
      folderOpen: clearFolderOpen ? null : (folderOpen ?? this.folderOpen),
      children: children ?? this.children,
    );
  }

  @override
  Map<String, Object?> toJson() {
    final out = <String, Object?>{};
    _writeCommonJson(out, this);
    if (folderMode case final mode?) out['folder_mode'] = mode.wireValue;
    if (folderOpen case final open?) out['folder_open'] = open;
    out['children'] = <Map<String, Object?>>[
      for (final child in children) child.toJson(),
    ];
    return out;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FolderHostItem &&
          other.id == id &&
          other.title == title &&
          other.on == on &&
          other.isSys == isSys &&
          other.content == content &&
          other.folderMode == folderMode &&
          other.folderOpen == folderOpen &&
          _listEquals(other.children, children));

  @override
  int get hashCode => Object.hash(
    'folder',
    id,
    title,
    on,
    isSys,
    content,
    folderMode,
    folderOpen,
    Object.hashAll(children),
  );

  @override
  String toString() =>
      'FolderHostItem(id: ${id.value}, title: $title, children: ${children.length})';
}

final class HostItemPatch {
  HostItemPatch({
    required this.id,
    this.title,
    this.clearTitle = false,
    this.on,
    this.clearOn = false,
    this.isSys,
    this.clearIsSys = false,
    this.content,
    this.clearContent = false,
    this.url,
    this.clearUrl = false,
    this.lastRefresh,
    this.clearLastRefresh = false,
    this.lastRefreshMs,
    this.clearLastRefreshMs = false,
    this.refreshInterval,
    this.clearRefreshInterval = false,
    List<HostId>? include,
    this.folderMode,
    this.clearFolderMode = false,
    this.folderOpen,
    this.clearFolderOpen = false,
    List<HostItem>? children,
  }) : include = include == null ? null : List<HostId>.unmodifiable(include),
       children = children == null
           ? null
           : List<HostItem>.unmodifiable(children);

  final HostId id;
  final String? title;
  final bool clearTitle;
  final bool? on;
  final bool clearOn;
  final bool? isSys;
  final bool clearIsSys;
  final String? content;
  final bool clearContent;
  final String? url;
  final bool clearUrl;
  final String? lastRefresh;
  final bool clearLastRefresh;
  final int? lastRefreshMs;
  final bool clearLastRefreshMs;
  final int? refreshInterval;
  final bool clearRefreshInterval;
  final List<HostId>? include;
  final FolderMode? folderMode;
  final bool clearFolderMode;
  final bool? folderOpen;
  final bool clearFolderOpen;
  final List<HostItem>? children;

  HostItem applyTo(HostItem item) => switch (item) {
    final LocalHostItem local => local.copyWith(
      title: title,
      clearTitle: clearTitle,
      on: on,
      clearOn: clearOn,
      isSys: isSys,
      clearIsSys: clearIsSys,
      content: content,
      clearContent: clearContent,
    ),
    final RemoteHostItem remote => remote.copyWith(
      title: title,
      clearTitle: clearTitle,
      on: on,
      clearOn: clearOn,
      isSys: isSys,
      clearIsSys: clearIsSys,
      content: content,
      clearContent: clearContent,
      url: url,
      clearUrl: clearUrl,
      lastRefresh: lastRefresh,
      clearLastRefresh: clearLastRefresh,
      lastRefreshMs: lastRefreshMs,
      clearLastRefreshMs: clearLastRefreshMs,
      refreshInterval: refreshInterval,
      clearRefreshInterval: clearRefreshInterval,
    ),
    final GroupHostItem group => group.copyWith(
      title: title,
      clearTitle: clearTitle,
      on: on,
      clearOn: clearOn,
      isSys: isSys,
      clearIsSys: clearIsSys,
      content: content,
      clearContent: clearContent,
      include: include,
    ),
    final FolderHostItem folder => folder.copyWith(
      title: title,
      clearTitle: clearTitle,
      on: on,
      clearOn: clearOn,
      isSys: isSys,
      clearIsSys: clearIsSys,
      content: content,
      clearContent: clearContent,
      folderMode: folderMode,
      clearFolderMode: clearFolderMode,
      folderOpen: folderOpen,
      clearFolderOpen: clearFolderOpen,
      children: children,
    ),
  };

  static HostItemPatch? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = HostId.tryParse(raw['id']);
    if (id == null) return null;

    final (titleOk, title) = _parseOptionalString(raw, 'title');
    if (!titleOk) return null;
    final (onOk, on) = _parseOptionalBool(raw, 'on');
    if (!onOk) return null;
    final (isSysOk, isSys) = _parseOptionalBool(raw, 'is_sys');
    if (!isSysOk) return null;
    final (contentOk, content) = _parseOptionalString(raw, 'content');
    if (!contentOk) return null;
    final (urlOk, url) = _parseOptionalString(raw, 'url');
    if (!urlOk) return null;
    final (lastRefreshOk, lastRefresh) = _parseOptionalString(
      raw,
      'last_refresh',
    );
    if (!lastRefreshOk) return null;
    final (lastRefreshMsOk, lastRefreshMs) = _parseOptionalInt(
      raw,
      'last_refresh_ms',
    );
    if (!lastRefreshMsOk) return null;
    final (intervalOk, refreshInterval) = _parseOptionalInt(
      raw,
      'refresh_interval',
    );
    if (!intervalOk) return null;
    final (folderModeOk, folderMode) = _parseOptionalFolderMode(
      raw,
      'folder_mode',
    );
    if (!folderModeOk) return null;
    final (folderOpenOk, folderOpen) = _parseOptionalBool(raw, 'folder_open');
    if (!folderOpenOk) return null;

    List<HostId>? include;
    if (raw.containsKey('include') && raw['include'] != null) {
      include = _parseHostIdList(raw['include']);
      if (include == null) return null;
    }

    List<HostItem>? children;
    if (raw.containsKey('children') && raw['children'] != null) {
      children = _parseHostItemList(raw['children']);
      if (children == null) return null;
    }

    return HostItemPatch(
      id: id,
      title: title,
      clearTitle: raw.containsKey('title') && raw['title'] == null,
      on: on,
      clearOn: raw.containsKey('on') && raw['on'] == null,
      isSys: isSys,
      clearIsSys: raw.containsKey('is_sys') && raw['is_sys'] == null,
      content: content,
      clearContent: raw.containsKey('content') && raw['content'] == null,
      url: url,
      clearUrl: raw.containsKey('url') && raw['url'] == null,
      lastRefresh: lastRefresh,
      clearLastRefresh:
          raw.containsKey('last_refresh') && raw['last_refresh'] == null,
      lastRefreshMs: lastRefreshMs,
      clearLastRefreshMs:
          raw.containsKey('last_refresh_ms') && raw['last_refresh_ms'] == null,
      refreshInterval: refreshInterval,
      clearRefreshInterval:
          raw.containsKey('refresh_interval') &&
          raw['refresh_interval'] == null,
      include: include,
      folderMode: folderMode,
      clearFolderMode:
          raw.containsKey('folder_mode') && raw['folder_mode'] == null,
      folderOpen: folderOpen,
      clearFolderOpen:
          raw.containsKey('folder_open') && raw['folder_open'] == null,
      children: children,
    );
  }
}

@immutable
final class HostContent {
  const HostContent({required this.id, required this.content});

  final HostId id;
  final String content;

  HostContent copyWith({HostId? id, String? content}) =>
      HostContent(id: id ?? this.id, content: content ?? this.content);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id.value,
    'content': content,
  };

  static HostContent? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = HostId.tryParse(raw['id']);
    if (id == null) return null;
    return switch (raw['content']) {
      final String content => HostContent(id: id, content: content),
      _ => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostContent && other.id == id && other.content == content);

  @override
  int get hashCode => Object.hash(id, content);

  @override
  String toString() => 'HostContent(id: ${id.value}, length: ${content.length})';
}

@immutable
final class TrashcanEntry {
  const TrashcanEntry({
    required this.item,
    required this.addedAtMs,
    this.parentId,
  });

  final HostItem item;
  final int addedAtMs;
  final HostId? parentId;

  TrashcanEntry copyWith({
    HostItem? item,
    int? addedAtMs,
    HostId? parentId,
    bool clearParentId = false,
  }) => TrashcanEntry(
    item: item ?? this.item,
    addedAtMs: addedAtMs ?? this.addedAtMs,
    parentId: clearParentId ? null : (parentId ?? this.parentId),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'data': item.toJson(),
    'add_time_ms': addedAtMs,
    'parent_id': parentId?.value,
  };

  static TrashcanEntry? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    if (!raw.containsKey('parent_id')) return null;

    final item = HostItem.tryFromJson(raw['data']);
    if (item == null) return null;

    final addedAtMs = raw['add_time_ms'];
    if (addedAtMs is! int) return null;

    final rawParent = raw['parent_id'];
    final HostId? parentId;
    if (rawParent == null) {
      parentId = null;
    } else {
      parentId = HostId.tryParse(rawParent);
      if (parentId == null) return null;
    }

    return TrashcanEntry(item: item, addedAtMs: addedAtMs, parentId: parentId);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrashcanEntry &&
          other.item == item &&
          other.addedAtMs == addedAtMs &&
          other.parentId == parentId);

  @override
  int get hashCode => Object.hash(item, addedAtMs, parentId);

  @override
  String toString() =>
      'TrashcanEntry(id: ${item.id.value}, addedAtMs: $addedAtMs, parentId: $parentId)';
}

@immutable
final class HostsHistoryEntry {
  const HostsHistoryEntry({
    required this.id,
    required this.content,
    required this.addedAtMs,
    this.label,
  });

  final HistoryId id;
  final String content;
  final int addedAtMs;
  final String? label;

  HostsHistoryEntry copyWith({
    HistoryId? id,
    String? content,
    int? addedAtMs,
    String? label,
    bool clearLabel = false,
  }) => HostsHistoryEntry(
    id: id ?? this.id,
    content: content ?? this.content,
    addedAtMs: addedAtMs ?? this.addedAtMs,
    label: clearLabel ? null : (label ?? this.label),
  );

  Map<String, Object?> toJson() {
    final out = <String, Object?>{
      'id': id.value,
      'content': content,
      'add_time_ms': addedAtMs,
    };
    if (label case final l?) out['label'] = l;
    return out;
  }

  static HostsHistoryEntry? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = HistoryId.tryParse(raw['id']);
    if (id == null) return null;
    final content = raw['content'];
    if (content is! String) return null;
    final addedAtMs = raw['add_time_ms'];
    if (addedAtMs is! int) return null;
    final (labelOk, label) = _parseOptionalString(raw, 'label');
    if (!labelOk) return null;

    return HostsHistoryEntry(
      id: id,
      content: content,
      addedAtMs: addedAtMs,
      label: label,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsHistoryEntry &&
          other.id == id &&
          other.content == content &&
          other.addedAtMs == addedAtMs &&
          other.label == label);

  @override
  int get hashCode => Object.hash(id, content, addedAtMs, label);

  @override
  String toString() =>
      'HostsHistoryEntry(id: ${id.value}, addedAtMs: $addedAtMs, label: $label)';
}

@immutable
final class HostsBasicData {
  HostsBasicData({
    required List<HostItem> list,
    required List<TrashcanEntry> trashcan,
    required this.version,
  }) : list = List<HostItem>.unmodifiable(list),
       trashcan = List<TrashcanEntry>.unmodifiable(trashcan);

  final List<HostItem> list;
  final List<TrashcanEntry> trashcan;
  final SchemaVersion version;

  HostsBasicData copyWith({
    List<HostItem>? list,
    List<TrashcanEntry>? trashcan,
    SchemaVersion? version,
  }) => HostsBasicData(
    list: list ?? this.list,
    trashcan: trashcan ?? this.trashcan,
    version: version ?? this.version,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'list': <Map<String, Object?>>[for (final item in list) item.toJson()],
    'trashcan': <Map<String, Object?>>[
      for (final entry in trashcan) entry.toJson(),
    ],
    'version': <int>[version.$1, version.$2, version.$3, version.$4],
  };

  static HostsBasicData? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;

    final rawList = raw['list'];
    if (rawList is! List<Object?>) return null;
    final list = _parseHostItemList(rawList);
    if (list == null) return null;

    final rawTrashcan = raw['trashcan'];
    if (rawTrashcan is! List<Object?>) return null;
    final trashcan = <TrashcanEntry>[];
    for (final entry in rawTrashcan) {
      final parsed = TrashcanEntry.tryFromJson(entry);
      if (parsed == null) return null;
      trashcan.add(parsed);
    }

    final rawVersion = raw['version'];
    final SchemaVersion version;
    if (rawVersion case [
      final int major,
      final int minor,
      final int patch,
      final int build,
    ]) {
      version = (major, minor, patch, build);
    } else {
      return null;
    }

    return HostsBasicData(list: list, trashcan: trashcan, version: version);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsBasicData &&
          _listEquals(other.list, list) &&
          _listEquals(other.trashcan, trashcan) &&
          other.version == version);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(list), Object.hashAll(trashcan), version);

  @override
  String toString() =>
      'HostsBasicData(list: ${list.length}, trashcan: ${trashcan.length}, version: $version)';
}

@immutable
final class CommandRunResult {
  const CommandRunResult({
    this.id,
    required this.success,
    required this.stdout,
    required this.stderr,
    required this.addedAtMs,
  });

  final String? id;
  final bool success;
  final String stdout;
  final String stderr;
  final int addedAtMs;

  CommandRunResult copyWith({
    String? id,
    bool clearId = false,
    bool? success,
    String? stdout,
    String? stderr,
    int? addedAtMs,
  }) => CommandRunResult(
    id: clearId ? null : (id ?? this.id),
    success: success ?? this.success,
    stdout: stdout ?? this.stdout,
    stderr: stderr ?? this.stderr,
    addedAtMs: addedAtMs ?? this.addedAtMs,
  );

  Map<String, Object?> toJson() {
    final out = <String, Object?>{
      'success': success,
      'stdout': stdout,
      'stderr': stderr,
      'add_time_ms': addedAtMs,
    };
    if (id case final recordId?) out['_id'] = recordId;
    return out;
  }

  static CommandRunResult? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final (idOk, id) = _parseOptionalString(raw, '_id');
    if (!idOk) return null;
    final success = raw['success'];
    if (success is! bool) return null;
    final stdout = raw['stdout'];
    if (stdout is! String) return null;
    final stderr = raw['stderr'];
    if (stderr is! String) return null;
    final addedAtMs = raw['add_time_ms'];
    if (addedAtMs is! int) return null;

    return CommandRunResult(
      id: id,
      success: success,
      stdout: stdout,
      stderr: stderr,
      addedAtMs: addedAtMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CommandRunResult &&
          other.id == id &&
          other.success == success &&
          other.stdout == stdout &&
          other.stderr == stderr &&
          other.addedAtMs == addedAtMs);

  @override
  int get hashCode => Object.hash(id, success, stdout, stderr, addedAtMs);

  @override
  String toString() =>
      'CommandRunResult(id: $id, success: $success, addedAtMs: $addedAtMs)';
}
