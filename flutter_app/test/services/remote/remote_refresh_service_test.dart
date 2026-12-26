import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/config/config.dart';
import 'package:switchhosts_flutter/src/data/hosts/hosts.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/domain/tree/hosts_tree_ops.dart';
import 'package:switchhosts_flutter/src/services/remote/remote.dart';

Future<Directory> _createTempDir(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup errors during test teardown.
    }
  });
  return dir;
}

Future<HttpServer> _startLoopbackServer(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final subscription = server.listen((HttpRequest request) {
    unawaited(handler(request));
  });
  addTearDown(() async {
    await subscription.cancel();
    await server.close(force: true);
  });
  return server;
}

final class _FakeFetcher implements RemoteHostsFetcher {
  _FakeFetcher(this._handler);

  final Future<Result<String, RemoteRefreshError>> Function(
    String url,
    AppConfigs configs,
  )
  _handler;

  final List<String> requestedUrls = <String>[];
  final List<AppConfigs> receivedConfigs = <AppConfigs>[];

  @override
  Future<Result<String, RemoteRefreshError>> fetch(
    String url, {
    AppConfigs configs = const AppConfigs(),
    Duration timeout = kDefaultRemoteTimeout,
  }) {
    requestedUrls.add(url);
    receivedConfigs.add(configs);
    return _handler(url, configs);
  }
}

void main() {
  group('resolveFindProxyDirective', () {
    test('returns null when proxy is disabled or incomplete', () {
      expect(resolveFindProxyDirective(const AppConfigs()), isNull);
      expect(
        resolveFindProxyDirective(
          const AppConfigs(useProxy: true, proxyHost: '', proxyPort: 8080),
        ),
        isNull,
      );
      expect(
        resolveFindProxyDirective(
          const AppConfigs(
            useProxy: true,
            proxyHost: '127.0.0.1',
            proxyPort: 0,
          ),
        ),
        isNull,
      );
    });

    test('returns PAC proxy directive when configured', () {
      expect(
        resolveFindProxyDirective(
          const AppConfigs(
            useProxy: true,
            proxyProtocol: ProxyProtocol.https,
            proxyHost: ' 127.0.0.1 ',
            proxyPort: 8888,
          ),
        ),
        'PROXY 127.0.0.1:8888',
      );
    });
  });

  group('formatRefreshTimestamp', () {
    test('formats YYYY-MM-DD HH:mm:ss with zero padding', () {
      expect(
        formatRefreshTimestamp(DateTime(2026, 1, 2, 3, 4, 5)),
        '2026-01-02 03:04:05',
      );
      expect(
        formatRefreshTimestamp(DateTime(2026, 12, 31, 23, 59, 59)),
        '2026-12-31 23:59:59',
      );
      expect(
        formatRefreshTimestamp(DateTime(2026, 2, 9, 0, 0, 0)),
        '2026-02-09 00:00:00',
      );
    });
  });

  group('HttpRemoteHostsFetcher', () {
    test('reads local file:// URL as UTF-8 including encoded spaces', () async {
      final dir = await _createTempDir('swh_remote_file_');
      final file = File('${dir.path}/sample file.hosts');
      await file.writeAsString('127.0.0.1 local.test\n# note\n');

      const fetcher = HttpRemoteHostsFetcher();
      final result = await fetcher.fetch(Uri.file(file.path).toString());

      expect(
        result,
        const Ok<String, RemoteRefreshError>('127.0.0.1 local.test\n# note\n'),
      );
    });

    test('returns error for missing or invalid file:// URLs', () async {
      final dir = await _createTempDir('swh_remote_missing_');
      const fetcher = HttpRemoteHostsFetcher();

      final missing = await fetcher.fetch(
        Uri.file('${dir.path}/missing.hosts').toString(),
      );
      expect(missing.errorOrNull, isA<RemoteFetchFailed>());

      final withHost = await fetcher.fetch('file://example.com/tmp/a.hosts');
      expect(withHost.errorOrNull, isA<RemoteFetchFailed>());

      final emptyPath = await fetcher.fetch('file://');
      expect(emptyPath.errorOrNull, isA<RemoteFetchFailed>());
    });

    test('fetches from loopback HTTP server with user-agent header', () async {
      String? capturedUa;
      final server = await _startLoopbackServer((HttpRequest request) async {
        capturedUa = request.headers.value(HttpHeaders.userAgentHeader);
        request.response.statusCode = HttpStatus.ok;
        request.response.write('10.0.0.1 api.internal');
        await request.response.close();
      });

      const fetcher = HttpRemoteHostsFetcher(userAgent: 'SwitchHostsTest/4.3.0');
      final result = await fetcher.fetch(
        'http://127.0.0.1:${server.port}/hosts.txt',
      );

      expect(
        result,
        const Ok<String, RemoteRefreshError>('10.0.0.1 api.internal'),
      );
      expect(capturedUa, 'SwitchHostsTest/4.3.0');
    });

    test('returns statusCode error on non-2xx HTTP response', () async {
      final server = await _startLoopbackServer((HttpRequest request) async {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write('missing');
        await request.response.close();
      });

      const fetcher = HttpRemoteHostsFetcher();
      final url = 'http://127.0.0.1:${server.port}/nope';
      final result = await fetcher.fetch(url);

      expect(
        result,
        Err<String, RemoteRefreshError>(
          RemoteFetchFailed(url: url, reason: 'HTTP 404', statusCode: 404),
        ),
      );
    });

    test('rejects unsupported URL schemes', () async {
      const fetcher = HttpRemoteHostsFetcher();
      final result = await fetcher.fetch('ftp://127.0.0.1/hosts.txt');
      expect(result.errorOrNull, isA<RemoteFetchFailed>());
    });

    test('routes HTTP request through configured loopback proxy', () async {
      String? proxiedTarget;
      final proxyServer = await _startLoopbackServer(
        (HttpRequest request) async {
          proxiedTarget = request.uri.toString();
          request.response.statusCode = HttpStatus.ok;
          request.response.write('127.0.0.2 via-proxy.test');
          await request.response.close();
        },
      );

      const fetcher = HttpRemoteHostsFetcher();
      final result = await fetcher.fetch(
        'http://remote.invalid/hosts.txt',
        configs: AppConfigs(
          useProxy: true,
          proxyHost: '127.0.0.1',
          proxyPort: proxyServer.port,
        ),
      );

      expect(
        result,
        const Ok<String, RemoteRefreshError>('127.0.0.2 via-proxy.test'),
      );
      expect(proxiedTarget, 'http://remote.invalid/hosts.txt');
    });
  });

  group('RemoteRefreshService', () {
    test('returns invalid_id when host item is missing', () async {
      final dir = await _createTempDir('swh_refresh_invalid_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final service = RemoteRefreshService(
        hostsService: HostsDataService(storage),
        configService: ConfigService(storage),
      );

      final result = await service.refreshHost(HostId('missing'));
      expect(result.errorOrNull, InvalidHostId(HostId('missing')));
      expect(result.errorOrNull?.code, 'invalid_id');
    });

    test('returns not_remote for local, group, and folder items', () async {
      final dir = await _createTempDir('swh_refresh_not_remote_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      await hostsService.setList(<HostItem>[
        LocalHostItem(id: HostId('local-1'), title: 'Local'),
        GroupHostItem(id: HostId('group-1'), title: 'Group'),
        FolderHostItem(id: HostId('folder-1'), title: 'Folder'),
      ]);

      final service = RemoteRefreshService(
        hostsService: hostsService,
        configService: ConfigService(storage),
      );

      for (final rawId in <String>['local-1', 'group-1', 'folder-1']) {
        final id = HostId(rawId);
        final result = await service.refreshHost(id);
        expect(result.errorOrNull, NotRemoteHost(id));
        expect(result.errorOrNull?.code, 'not_remote');
      }
    });

    test('returns no_url when remote host has null or empty URL', () async {
      final dir = await _createTempDir('swh_refresh_no_url_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      await hostsService.setList(<HostItem>[
        RemoteHostItem(id: HostId('r-null'), title: 'Null URL'),
        RemoteHostItem(id: HostId('r-empty'), title: 'Empty URL', url: ''),
      ]);

      final service = RemoteRefreshService(
        hostsService: hostsService,
        configService: ConfigService(storage),
      );

      for (final rawId in <String>['r-null', 'r-empty']) {
        final id = HostId(rawId);
        final result = await service.refreshHost(id);
        expect(result.errorOrNull, MissingRemoteUrl(id));
        expect(result.errorOrNull?.code, 'no_url');
      }
    });

    test('refreshes file:// remote and tracks contentChanged', () async {
      final dir = await _createTempDir('swh_refresh_file_');
      final sourceFile = File('${dir.path}/remote.hosts');
      await sourceFile.writeAsString('127.0.0.1 first.test');

      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final remoteId = HostId('r-1');
      await hostsService.setList(<HostItem>[
        RemoteHostItem(
          id: remoteId,
          title: 'File Remote',
          url: Uri.file(sourceFile.path).toString(),
        ),
      ]);

      var currentNow = DateTime(2026, 3, 4, 5, 6, 7);
      final service = RemoteRefreshService(
        hostsService: hostsService,
        configService: ConfigService(storage),
        now: () => currentNow,
      );

      final first = await service.refreshHost(remoteId);
      final firstOutcome = first.valueOrNull;
      expect(firstOutcome, isNotNull);
      expect(firstOutcome?.contentChanged, isTrue);
      expect(firstOutcome?.updatedItem.lastRefresh, '2026-03-04 05:06:07');
      expect(
        firstOutcome?.updatedItem.lastRefreshMs,
        currentNow.millisecondsSinceEpoch,
      );
      expect(
        await hostsService.getContent(remoteId),
        const Ok<String, StorageError>('127.0.0.1 first.test'),
      );

      currentNow = DateTime(2026, 3, 4, 5, 7, 8);
      final second = await service.refreshHost(remoteId);
      final secondOutcome = second.valueOrNull;
      expect(secondOutcome?.contentChanged, isFalse);
      expect(secondOutcome?.updatedItem.lastRefresh, '2026-03-04 05:07:08');
      expect(
        secondOutcome?.updatedItem.lastRefreshMs,
        currentNow.millisecondsSinceEpoch,
      );

      final persistedItem = (await hostsService.getItem(remoteId)).valueOrNull;
      expect(
        persistedItem,
        isA<RemoteHostItem>().having(
          (RemoteHostItem item) => item.lastRefresh,
          'lastRefresh',
          '2026-03-04 05:07:08',
        ),
      );
    });

    test('refreshes nested remote over loopback HTTP and forwards proxy config',
        () async {
      final server = await _startLoopbackServer((HttpRequest request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.write('10.1.2.3 nested.test');
        await request.response.close();
      });

      final dir = await _createTempDir('swh_refresh_http_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final configService = ConfigService(storage);
      await configService.update(
        (AppConfigs c) => c.copyWith(
          useProxy: true,
          proxyHost: '127.0.0.1',
          proxyPort: 9999,
        ),
      );

      final remoteId = HostId('nested-remote');
      final url = 'http://127.0.0.1:${server.port}/nested';
      await hostsService.setList(<HostItem>[
        FolderHostItem(
          id: HostId('folder-1'),
          title: 'Folder',
          children: <HostItem>[
            RemoteHostItem(id: remoteId, title: 'Nested', url: url),
          ],
        ),
      ]);

      final proxySeen = <AppConfigs>[];
      final realFetcher = const HttpRemoteHostsFetcher();
      final service = RemoteRefreshService(
        hostsService: hostsService,
        configService: configService,
        fetcher: _FakeFetcher((String targetUrl, AppConfigs cfg) {
          proxySeen.add(cfg);
          return realFetcher.fetch(targetUrl);
        }),
        now: () => DateTime(2026, 6, 7, 8, 9, 10),
      );

      final result = await service.refreshHost(remoteId);
      expect(result.valueOrNull?.contentChanged, isTrue);
      expect(result.valueOrNull?.updatedItem.lastRefresh, '2026-06-07 08:09:10');
      expect(proxySeen, hasLength(1));
      expect(proxySeen.first.useProxy, isTrue);
      expect(proxySeen.first.proxyPort, 9999);

      final loaded = (await hostsService.getList()).valueOrNull;
      expect(loaded, isNotNull);
      final nested = findItemById(loaded ?? const <HostItem>[], remoteId);
      expect(
        nested,
        isA<RemoteHostItem>().having(
          (RemoteHostItem item) => item.lastRefresh,
          'lastRefresh',
          '2026-06-07 08:09:10',
        ),
      );
      expect(
        await hostsService.getContent(remoteId),
        const Ok<String, StorageError>('10.1.2.3 nested.test'),
      );
    });

    test('propagates fetch failure without modifying stored data', () async {
      final dir = await _createTempDir('swh_refresh_fail_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final remoteId = HostId('r-fail');
      await hostsService.setList(<HostItem>[
        RemoteHostItem(
          id: remoteId,
          title: 'Failing',
          url: 'http://127.0.0.1/fail',
          lastRefresh: '2026-01-01 00:00:00',
          lastRefreshMs: 1000,
        ),
      ]);
      await hostsService.setContent(remoteId, '127.0.0.1 old.test');

      final service = RemoteRefreshService(
        hostsService: hostsService,
        configService: ConfigService(storage),
        fetcher: _FakeFetcher(
          (String url, AppConfigs _) async => Err<String, RemoteRefreshError>(
            RemoteFetchFailed(url: url, reason: 'HTTP 503', statusCode: 503),
          ),
        ),
      );

      final result = await service.refreshHost(remoteId);
      expect(
        result,
        const Err<RefreshOutcome, RemoteRefreshError>(
          RemoteFetchFailed(
            url: 'http://127.0.0.1/fail',
            reason: 'HTTP 503',
            statusCode: 503,
          ),
        ),
      );
      expect(
        await hostsService.getContent(remoteId),
        const Ok<String, StorageError>('127.0.0.1 old.test'),
      );
      final persisted = (await hostsService.getItem(remoteId)).valueOrNull;
      expect(
        persisted,
        isA<RemoteHostItem>().having(
          (RemoteHostItem item) => item.lastRefreshMs,
          'lastRefreshMs',
          1000,
        ),
      );
    });
  });

  group('isRefreshDue', () {
    test('returns false when interval is missing or non-positive', () {
      const nowMs = 1000000;
      expect(
        isRefreshDue(
          RemoteHostItem(id: HostId('1'), url: 'https://example.com/a'),
          nowMs,
        ),
        isFalse,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('2'),
            url: 'https://example.com/a',
            refreshInterval: 0,
          ),
          nowMs,
        ),
        isFalse,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('3'),
            url: 'https://example.com/a',
            refreshInterval: -10,
          ),
          nowMs,
        ),
        isFalse,
      );
    });

    test('returns false for non-HTTP(S) URLs including file://', () {
      const nowMs = 1000000;
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('1'),
            url: 'file:///tmp/hosts',
            refreshInterval: 60,
          ),
          nowMs,
        ),
        isFalse,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(id: HostId('2'), refreshInterval: 60),
          nowMs,
        ),
        isFalse,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('3'),
            url: 'ftp://example.com/hosts',
            refreshInterval: 60,
          ),
          nowMs,
        ),
        isFalse,
      );
    });

    test('returns true when never refreshed or elapsed >= interval', () {
      const nowMs = 100000;
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('1'),
            url: 'HTTPS://example.com/a',
            refreshInterval: 60,
          ),
          nowMs,
        ),
        isTrue,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('2'),
            url: 'http://example.com/b',
            refreshInterval: 60,
            lastRefreshMs: 40001,
          ),
          nowMs,
        ),
        isFalse,
      );
      expect(
        isRefreshDue(
          RemoteHostItem(
            id: HostId('3'),
            url: 'http://example.com/c',
            refreshInterval: 60,
            lastRefreshMs: 40000,
          ),
          nowMs,
        ),
        isTrue,
      );
    });
  });

  group('RefreshScheduler', () {
    test(
      'refreshes only due HTTP(S) remotes and continues past failures',
      () async {
        final dir = await _createTempDir('swh_scheduler_');
        final storage = JsonStorageRepository(StoragePaths.under(dir));
        final hostsService = HostsDataService(storage);
        final configService = ConfigService(storage);
        const nowMs = 100000;

        await hostsService.setList(<HostItem>[
          RemoteHostItem(
            id: HostId('file-remote'),
            url: 'file:///tmp/skip.hosts',
            refreshInterval: 10,
          ),
          RemoteHostItem(
            id: HostId('no-interval'),
            url: 'http://example.com/no-interval',
            refreshInterval: 0,
          ),
          RemoteHostItem(
            id: HostId('not-due'),
            url: 'http://example.com/not-due',
            refreshInterval: 60,
            lastRefreshMs: nowMs - 30000,
          ),
          RemoteHostItem(
            id: HostId('failing-due'),
            url: 'http://example.com/fail',
            refreshInterval: 60,
            lastRefreshMs: nowMs - 60000,
          ),
          FolderHostItem(
            id: HostId('folder-1'),
            children: <HostItem>[
              RemoteHostItem(
                id: HostId('ok-due'),
                url: 'https://example.com/ok',
                refreshInterval: 60,
              ),
            ],
          ),
        ]);

        final fetcher = _FakeFetcher((String url, AppConfigs _) async {
          if (url.contains('/fail')) {
            return Err<String, RemoteRefreshError>(
              RemoteFetchFailed(url: url, reason: 'HTTP 500', statusCode: 500),
            );
          }
          return const Ok<String, RemoteRefreshError>('127.0.0.1 ok.test');
        });

        final refreshService = RemoteRefreshService(
          hostsService: hostsService,
          configService: configService,
          fetcher: fetcher,
          now: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
        );

        var cycleCount = 0;
        final scheduler = RefreshScheduler(
          refreshService: refreshService,
          hostsService: hostsService,
          nowMs: () => nowMs,
          onCycleCompleted: () => cycleCount++,
        );
        addTearDown(scheduler.dispose);

        final results = await scheduler.checkOnce();

        expect(fetcher.requestedUrls, <String>[
          'http://example.com/fail',
          'https://example.com/ok',
        ]);
        expect(results, hasLength(2));
        expect(results[0].errorOrNull, isA<RemoteFetchFailed>());
        expect(results[1].valueOrNull?.updatedItem.id, HostId('ok-due'));
        expect(
          await hostsService.getContent(HostId('ok-due')),
          const Ok<String, StorageError>('127.0.0.1 ok.test'),
        );
        expect(cycleCount, 1);
      },
    );

    test('start and dispose toggle active state idempotently', () {
      final dir = Directory.systemTemp;
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final scheduler = RefreshScheduler(
        refreshService: RemoteRefreshService(
          hostsService: hostsService,
          configService: ConfigService(storage),
        ),
        hostsService: hostsService,
      );
      addTearDown(scheduler.dispose);

      expect(scheduler.isActive, isFalse);
      scheduler.start(interval: const Duration(hours: 1));
      expect(scheduler.isActive, isTrue);
      scheduler.dispose();
      expect(scheduler.isActive, isFalse);
      scheduler.dispose();
      expect(scheduler.isActive, isFalse);
    });
  });
}
