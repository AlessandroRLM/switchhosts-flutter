import 'dart:async';

import '../../data/hosts/hosts_data_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import 'remote_error.dart';
import 'remote_refresh_service.dart';

const Duration kDefaultRefreshCheckInterval = Duration(seconds: 60);

final RegExp _httpUrlPattern = RegExp(r'^https?://', caseSensitive: false);

int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

bool isRefreshDue(RemoteHostItem host, int nowMs) {
  final interval = host.refreshInterval;
  if (interval == null || interval <= 0) return false;
  final url = host.url;
  if (url == null || !_httpUrlPattern.hasMatch(url)) return false;

  final lastRefreshMs = host.lastRefreshMs;
  if (lastRefreshMs == null) return true;

  return (nowMs - lastRefreshMs) / 1000 >= interval;
}

final class RefreshScheduler {
  RefreshScheduler({
    required this._refreshService,
    required this._hostsService,
    int Function()? nowMs,
    this._onCycleCompleted,
  }) : _nowMs = nowMs ?? _defaultNowMs;

  final RemoteRefreshService _refreshService;
  final HostsDataService _hostsService;
  final int Function() _nowMs;
  final void Function()? _onCycleCompleted;

  Timer? _timer;
  bool _isRunning = false;

  bool get isActive => _timer != null;

  Future<List<Result<RefreshOutcome, RemoteRefreshError>>> checkOnce() async {
    if (_isRunning) {
      return const <Result<RefreshOutcome, RemoteRefreshError>>[];
    }
    _isRunning = true;
    try {
      final listResult = await _hostsService.getList();
      final List<HostItem> list;
      switch (listResult) {
        case Err<List<HostItem>, StorageError>(:final error):
          return List<Result<RefreshOutcome, RemoteRefreshError>>.unmodifiable(
            <Result<RefreshOutcome, RemoteRefreshError>>[
              Err<RefreshOutcome, RemoteRefreshError>(
                RemoteStorageFailure(error),
              ),
            ],
          );
        case Ok<List<HostItem>, StorageError>(:final value):
          list = value;
      }

      final remoteHosts = <RemoteHostItem>[
        for (final item in flattenHosts(list))
          if (item is RemoteHostItem) item,
      ];

      final results = <Result<RefreshOutcome, RemoteRefreshError>>[];
      for (final host in remoteHosts) {
        if (isRefreshDue(host, _nowMs())) {
          final outcome = await _refreshService.refreshHost(host.id);
          results.add(outcome);
        }
      }

      _onCycleCompleted?.call();
      return List<Result<RefreshOutcome, RemoteRefreshError>>.unmodifiable(
        results,
      );
    } finally {
      _isRunning = false;
    }
  }

  void start({Duration interval = kDefaultRefreshCheckInterval}) {
    dispose();
    _timer = Timer.periodic(interval, (Timer _) {
      unawaited(checkOnce());
    });
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
