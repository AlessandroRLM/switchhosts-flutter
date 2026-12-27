import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/hosts/hosts.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/http_api/http_api.dart';

Future<Directory> _createTempDir(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    try {
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup errors during test teardown.
    }
  });
  return dir;
}

Future<({int statusCode, String body, ContentType? contentType})> _httpRequest(
  int port,
  String pathAndQuery, {
  String method = 'GET',
  String? userAgent,
}) async {
  final client = HttpClient();
  try {
    final uri = Uri.parse('http://127.0.0.1:$port$pathAndQuery');
    final request = await client.openUrl(method, uri);
    if (userAgent != null) {
      request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    }
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (
      statusCode: response.statusCode,
      body: body,
      contentType: response.headers.contentType,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('HttpApiServer', () {
    test('logs request metadata for incoming requests', () async {
      final dir = await _createTempDir('swh_http_log_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final fixedTime = DateTime(2026, 4, 5, 6, 7, 8);
      final logged = <({
        String method,
        String path,
        String? userAgent,
        DateTime timestamp,
      })>[];

      final server = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId _, bool _) async {},
        now: () => fixedTime,
        onRequest: (String method, String path, String? ua, DateTime ts) {
          logged.add((
            method: method,
            path: path,
            userAgent: ua,
            timestamp: ts,
          ));
        },
      );
      addTearDown(server.stop);

      final startResult = await server.start(onlyLocal: true, port: 0);
      final port = startResult.valueOrNull;
      expect(port, isNotNull);

      final res = await _httpRequest(
        port ?? 0,
        '/api/list',
        userAgent: 'flutter-test',
      );

      expect(res.statusCode, HttpStatus.ok);
      expect(logged, hasLength(1));
      expect(logged.first.method, 'GET');
      expect(logged.first.path, '/api/list');
      expect(logged.first.userAgent, 'flutter-test');
      expect(logged.first.timestamp, fixedTime);
    });

    test('responds on root and remote-test endpoints', () async {
      final dir = await _createTempDir('swh_http_basic_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final fixedTime = DateTime(2026, 5, 6, 7, 8, 9);

      final server = HttpApiServer(
        hostsService: HostsDataService(storage),
        onToggle: (HostId _, bool _) async {},
        now: () => fixedTime,
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;

      final rootRes = await _httpRequest(port, '/');
      expect(rootRes.statusCode, HttpStatus.ok);
      expect(rootRes.contentType?.mimeType, 'text/plain');
      expect(rootRes.body, 'Hello SwitchHosts!');

      final remoteTestRes = await _httpRequest(port, '/remote-test');
      expect(remoteTestRes.statusCode, HttpStatus.ok);
      expect(remoteTestRes.contentType?.mimeType, 'text/plain');
      expect(remoteTestRes.body, '# remote-test\n# $fixedTime');
    });

    test('flattens list data for /api/list endpoint', () async {
      final dir = await _createTempDir('swh_http_list_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      await hostsService.setList(<HostItem>[
        LocalHostItem(id: HostId('top-1'), title: 'Top 1'),
        FolderHostItem(
          id: HostId('folder-1'),
          children: <HostItem>[
            LocalHostItem(id: HostId('child-1'), title: 'Child 1'),
            LocalHostItem(id: HostId('child-2'), title: 'Child 2'),
          ],
        ),
      ]);

      final server = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;
      final res = await _httpRequest(port, '/api/list');

      expect(res.statusCode, HttpStatus.ok);
      expect(res.contentType?.mimeType, 'application/json');

      final Object? decoded = jsonDecode(res.body);
      expect(decoded, isA<Map<String, Object?>>());
      if (decoded case {'success': final bool success, 'data': final List<Object?> data}) {
        expect(success, isTrue);
        final ids = <String>[
          for (final entry in data)
            if (entry case {'id': final String id}) id,
        ];
        expect(ids, <String>['top-1', 'folder-1', 'child-1', 'child-2']);
      } else {
        fail('Unexpected JSON payload: ${res.body}');
      }
    });

    test('returns success false JSON when manifest storage fails', () async {
      final dir = await _createTempDir('swh_http_list_err_');
      final paths = StoragePaths.under(dir);
      await paths.manifestFile.parent.create(recursive: true);
      await paths.manifestFile.writeAsString('{invalid json');
      final storage = JsonStorageRepository(paths);

      final server = HttpApiServer(
        hostsService: HostsDataService(storage),
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;
      final res = await _httpRequest(port, '/api/list');

      expect(res.statusCode, HttpStatus.ok);
      expect(res.contentType?.mimeType, 'application/json');

      final Object? decoded = jsonDecode(res.body);
      if (decoded case {'success': final bool success, 'message': final String message}) {
        expect(success, isFalse);
        expect(message, isNotEmpty);
      } else {
        fail('Unexpected JSON payload: ${res.body}');
      }
    });

    test('handles /api/toggle missing, empty, unknown, and valid ids', () async {
      final dir = await _createTempDir('swh_http_toggle_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      await hostsService.setList(<HostItem>[
        LocalHostItem(id: HostId('item-1'), on: false, title: 'Item 1'),
        LocalHostItem(id: HostId('item-2'), on: true, title: 'Item 2'),
        LocalHostItem(id: HostId('item-3'), title: 'Item 3'),
      ]);

      final toggled = <(HostId, bool)>[];
      final server = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId id, bool targetOn) async {
          toggled.add((id, targetOn));
        },
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;

      final missingId = await _httpRequest(port, '/api/toggle');
      expect(missingId.statusCode, HttpStatus.ok);
      expect(missingId.body, 'bad id.');

      final emptyId = await _httpRequest(port, '/api/toggle?id=');
      expect(emptyId.statusCode, HttpStatus.ok);
      expect(emptyId.body, 'bad id.');

      final unknownId = await _httpRequest(port, '/api/toggle?id=missing');
      expect(unknownId.statusCode, HttpStatus.ok);
      expect(unknownId.body, 'not found.');
      expect(toggled, isEmpty);

      final toggleOne = await _httpRequest(port, '/api/toggle?id=item-1');
      expect(toggleOne.statusCode, HttpStatus.ok);
      expect(toggleOne.body, 'ok');

      final toggleTwo = await _httpRequest(port, '/api/toggle?id=item-2');
      expect(toggleTwo.statusCode, HttpStatus.ok);
      expect(toggleTwo.body, 'ok');

      final toggleThree = await _httpRequest(port, '/api/toggle?id=item-3');
      expect(toggleThree.statusCode, HttpStatus.ok);
      expect(toggleThree.body, 'ok');

      expect(toggled, <(HostId, bool)>[
        (HostId('item-1'), true),
        (HostId('item-2'), false),
        (HostId('item-3'), true),
      ]);
    });

    test('returns 404 for unknown paths and non-GET methods', () async {
      final dir = await _createTempDir('swh_http_404_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final server = HttpApiServer(
        hostsService: HostsDataService(storage),
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;

      final unknown = await _httpRequest(port, '/unknown');
      expect(unknown.statusCode, HttpStatus.notFound);
      expect(unknown.body, 'Not Found');

      final post = await _httpRequest(port, '/api/list', method: 'POST');
      expect(post.statusCode, HttpStatus.notFound);
      expect(post.body, 'Not Found');
    });

    test('binds loopback when onlyLocal is true and anyIPv4 when false', () async {
      final dir = await _createTempDir('swh_http_bind_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final server = HttpApiServer(
        hostsService: HostsDataService(storage),
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(server.stop);

      final localStart = await server.start(onlyLocal: true, port: 0);
      expect(localStart.isOk, isTrue);
      expect(server.isRunning, isTrue);
      expect(server.boundAddress, InternetAddress.loopbackIPv4);

      final anyStart = await server.start(onlyLocal: false, port: 0);
      expect(anyStart.isOk, isTrue);
      expect(server.isRunning, isTrue);
      expect(server.boundAddress, InternetAddress.anyIPv4);

      await server.stop();
      expect(server.isRunning, isFalse);
      expect(server.boundPort, isNull);
      await server.stop();
      expect(server.isRunning, isFalse);
    });

    test('returns Err(HttpApiBindError) when port is already occupied', () async {
      final dir = await _createTempDir('swh_http_conflict_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);

      final first = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(first.stop);

      final second = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId _, bool _) async {},
      );
      addTearDown(second.stop);

      final boundPort = (await first.start(onlyLocal: true, port: 0)).valueOrNull;
      expect(boundPort, isNotNull);

      final conflict = await second.start(
        onlyLocal: true,
        port: boundPort ?? 0,
      );
      expect(conflict.errorOrNull, isA<HttpApiBindError>());
      expect(second.isRunning, isFalse);
    });

    test('serves /api/list from cachedListProvider with explicit Content-Length', () async {
      final dir = await _createTempDir('swh_http_cached_');
      final storage = JsonStorageRepository(StoragePaths.under(dir));
      final hostsService = HostsDataService(storage);
      final cachedItems = <HostItem>[
        LocalHostItem(id: HostId('mem-1'), title: 'In Memory', on: true),
      ];

      final server = HttpApiServer(
        hostsService: hostsService,
        onToggle: (HostId _, bool _) async {},
        cachedListProvider: () => cachedItems,
      );
      addTearDown(server.stop);

      final port = (await server.start(onlyLocal: true, port: 0)).valueOrNull ?? 0;
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/api/list'),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, greaterThan(0));
      expect(response.headers.value(HttpHeaders.transferEncodingHeader), isNull);
      final Object? decoded = jsonDecode(body);
      expect(decoded, isA<Map<String, Object?>>());
      if (decoded case {
        'success': true,
        'data': [{'id': 'mem-1', 'title': 'In Memory', 'on': true}],
      }) {
        // Exact cached list payload verified.
      } else {
        fail('Unexpected /api/list response payload: $decoded');
      }
    });
  });
}
