import 'package:meta/meta.dart';

import '../../data/config/config_service.dart';
import '../../data/hosts/hosts_data_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import 'remote_error.dart';
import 'remote_fetcher.dart';

DateTime _defaultNow() => DateTime.now();

String formatRefreshTimestamp(DateTime dt) {
  final year = dt.year.toString().padLeft(4, '0');
  final month = dt.month.toString().padLeft(2, '0');
  final day = dt.day.toString().padLeft(2, '0');
  final hour = dt.hour.toString().padLeft(2, '0');
  final minute = dt.minute.toString().padLeft(2, '0');
  final second = dt.second.toString().padLeft(2, '0');
  return '$year-$month-$day $hour:$minute:$second';
}

@immutable
final class RefreshOutcome {
  const RefreshOutcome({
    required this.updatedItem,
    required this.contentChanged,
  });

  final RemoteHostItem updatedItem;
  final bool contentChanged;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RefreshOutcome &&
          other.updatedItem == updatedItem &&
          other.contentChanged == contentChanged);

  @override
  int get hashCode => Object.hash(updatedItem, contentChanged);

  @override
  String toString() =>
      'RefreshOutcome(id: ${updatedItem.id.value}, contentChanged: $contentChanged)';
}

final class RemoteRefreshService {
  RemoteRefreshService({
    required this._hostsService,
    required this._configService,
    RemoteHostsFetcher? fetcher,
    DateTime Function()? now,
  }) : _fetcher = fetcher ?? const HttpRemoteHostsFetcher(),
       _now = now ?? _defaultNow;

  final HostsDataService _hostsService;
  final ConfigService _configService;
  final RemoteHostsFetcher _fetcher;
  final DateTime Function() _now;

  Future<Result<RefreshOutcome, RemoteRefreshError>> refreshHost(
    HostId id,
  ) async {
    final listResult = await _hostsService.getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        return Err<RefreshOutcome, RemoteRefreshError>(
          RemoteStorageFailure(error),
        );
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }

    final item = findItemById(list, id);
    if (item == null) {
      return Err<RefreshOutcome, RemoteRefreshError>(InvalidHostId(id));
    }

    if (item is! RemoteHostItem) {
      return Err<RefreshOutcome, RemoteRefreshError>(NotRemoteHost(id));
    }

    final url = item.url;
    if (url == null || url.isEmpty) {
      return Err<RefreshOutcome, RemoteRefreshError>(MissingRemoteUrl(id));
    }

    final oldContentResult = await _hostsService.getContent(item.id);
    final String oldContent;
    switch (oldContentResult) {
      case Err<String, StorageError>(:final error):
        return Err<RefreshOutcome, RemoteRefreshError>(
          RemoteStorageFailure(error),
        );
      case Ok<String, StorageError>(:final value):
        oldContent = value;
    }

    final configResult = await _configService.getAll();
    final AppConfigs configs;
    switch (configResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<RefreshOutcome, RemoteRefreshError>(
          RemoteStorageFailure(error),
        );
      case Ok<AppConfigs, StorageError>(:final value):
        configs = value;
    }

    final fetchResult = await _fetcher.fetch(url, configs: configs);
    final String newContent;
    switch (fetchResult) {
      case Err<String, RemoteRefreshError>(:final error):
        return Err<RefreshOutcome, RemoteRefreshError>(error);
      case Ok<String, RemoteRefreshError>(:final value):
        newContent = value;
    }

    final timestamp = _now();
    final lastRefresh = formatRefreshTimestamp(timestamp);
    final lastRefreshMs = timestamp.millisecondsSinceEpoch;
    final updatedItem = item.copyWith(
      lastRefresh: lastRefresh,
      lastRefreshMs: lastRefreshMs,
    );

    final updatedList = updateOneItem(
      list,
      HostItemPatch(
        id: item.id,
        lastRefresh: lastRefresh,
        lastRefreshMs: lastRefreshMs,
      ),
    );

    final saveListResult = await _hostsService.setList(updatedList);
    if (saveListResult case Err<void, StorageError>(:final error)) {
      return Err<RefreshOutcome, RemoteRefreshError>(
        RemoteStorageFailure(error),
      );
    }

    final contentChanged = oldContent != newContent;
    if (contentChanged) {
      final saveContentResult = await _hostsService.setContent(
        item.id,
        newContent,
      );
      if (saveContentResult case Err<void, StorageError>(:final error)) {
        return Err<RefreshOutcome, RemoteRefreshError>(
          RemoteStorageFailure(error),
        );
      }
    }

    return Ok<RefreshOutcome, RemoteRefreshError>(
      RefreshOutcome(updatedItem: updatedItem, contentChanged: contentChanged),
    );
  }
}
