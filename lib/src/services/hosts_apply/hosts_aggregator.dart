import 'dart:isolate';

import '../../data/config/config_service.dart';
import '../../data/hosts/hosts_data_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/hosts_text/hosts_normalize.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';

/// Minimum character count above which CPU-heavy normalization runs in a
/// background isolate instead of blocking the UI/platform thread.
const int kIsolateOffloadThresholdChars = 65536;

String _normalizeOnWorker(String content) => normalizeHosts(
  content,
  options: const NormalizeOptions(removeDuplicateRecords: true, eol: '\n'),
);

final class HostsAggregator {
  const HostsAggregator({
    required this._hostsData,
    required this._configService,
  });

  final HostsDataService _hostsData;
  final ConfigService _configService;

  Future<Result<String, StorageError>> getContentOfHost(HostId id) async {
    final listResult = await _hostsData.getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<String, StorageError>(error);
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }

    final configResult = await _configService.getAll();
    final AppConfigs config;
    switch (configResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<String, StorageError>(error);
      case Ok<AppConfigs, StorageError>(:final value):
        config = value;
    }

    return _resolveContent(
      id,
      list: list,
      config: config,
      visited: <String>{},
    );
  }

  Future<Result<String, StorageError>> aggregateActiveHosts(
    List<HostItem> list,
  ) async {
    final configResult = await _configService.getAll();
    final AppConfigs config;
    switch (configResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<String, StorageError>(error);
      case Ok<AppConfigs, StorageError>(:final value):
        config = value;
    }

    final activeItems = <HostItem>[
      for (final item in flattenHosts(list))
        if (item.on == true) item,
    ];

    final sections = <String>[];
    for (final item in activeItems) {
      final contentResult = await _resolveContent(
        item.id,
        list: list,
        config: config,
        visited: <String>{},
      );
      switch (contentResult) {
        case Err<String, StorageError>(:final error):
          return Err<String, StorageError>(error);
        case Ok<String, StorageError>(:final value):
          sections.add(value);
      }
    }

    final joined = sections.join('\n\n');
    final String normalized;
    if (!config.removeDuplicateRecords) {
      normalized = joined;
    } else if (joined.length >= kIsolateOffloadThresholdChars) {
      normalized = await Isolate.run(() => _normalizeOnWorker(joined));
    } else {
      normalized = _normalizeOnWorker(joined);
    }
    return Ok<String, StorageError>(normalized);
  }

  Future<Result<String, StorageError>> _resolveContent(
    HostId id, {
    required List<HostItem> list,
    required AppConfigs config,
    required Set<String> visited,
  }) async {
    if (!visited.add(id.value)) {
      return const Ok<String, StorageError>('');
    }
    try {
      final item = findItemById(list, id);
      if (item == null) {
        return await _hostsData.getContent(id);
      }

      switch (item) {
        case LocalHostItem():
        case RemoteHostItem():
          return await _hostsData.getContent(id);

        case FolderHostItem(:final folderMode, :final children):
          final isSkipFolder =
              config.multiChoseFolderSwitchAll &&
              folderMode != FolderMode.single;
          if (isSkipFolder) {
            return const Ok<String, StorageError>('');
          }

          final flatChildren = flattenHosts(children);
          final sections = <String>[];
          for (final child in flatChildren) {
            final childResult = await _resolveContent(
              child.id,
              list: list,
              config: config,
              visited: visited,
            );
            switch (childResult) {
              case Err<String, StorageError>(:final error):
                return Err<String, StorageError>(error);
              case Ok<String, StorageError>(:final value):
                sections.add('# file: ${child.title ?? ''}\n$value');
            }
          }
          return Ok<String, StorageError>(sections.join('\n\n'));

        case GroupHostItem(:final include):
          final sections = <String>[];
          for (final memberId in include) {
            final member = findItemById(list, memberId);
            if (member == null) {
              sections.add('');
              continue;
            }

            final memberResult = await _resolveContent(
              memberId,
              list: list,
              config: config,
              visited: visited,
            );
            switch (memberResult) {
              case Err<String, StorageError>(:final error):
                return Err<String, StorageError>(error);
              case Ok<String, StorageError>(:final value):
                sections.add('# file: ${member.title ?? ''}\n$value');
            }
          }
          return Ok<String, StorageError>(sections.join('\n\n'));
      }
    } finally {
      visited.remove(id.value);
    }
  }
}
