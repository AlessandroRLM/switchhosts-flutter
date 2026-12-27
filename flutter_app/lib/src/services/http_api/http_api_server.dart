import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../data/hosts/hosts_data_service.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/models/constants.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import 'http_api_error.dart';

typedef OnToggleHostCallback = Future<void> Function(HostId id, bool targetOn);

typedef HttpRequestLogger =
    void Function(
      String method,
      String pathAndQuery,
      String? userAgent,
      DateTime timestamp,
    );

typedef CachedHostsListProvider = List<HostItem> Function();

DateTime _defaultNow() => DateTime.now();

final class HttpApiServer {
  HttpApiServer({
    required this._hostsService,
    required this._onToggle,
    this._cachedListProvider,
    DateTime Function()? now,
    this._onRequest,
  }) : _now = now ?? _defaultNow;

  final HostsDataService _hostsService;
  final OnToggleHostCallback _onToggle;
  final CachedHostsListProvider? _cachedListProvider;
  final DateTime Function() _now;
  final HttpRequestLogger? _onRequest;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  bool get isRunning => _server != null;

  int? get boundPort => _server?.port;

  InternetAddress? get boundAddress => _server?.address;

  Future<Result<int, HttpApiError>> start({
    required bool onlyLocal,
    int port = kHttpApiPort,
  }) async {
    await stop();

    final address = onlyLocal
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4;

    final HttpServer server;
    try {
      server = await HttpServer.bind(address, port);
    } on SocketException catch (e) {
      return Err<int, HttpApiError>(
        HttpApiBindError(
          host: address.address,
          port: port,
          reason: e.message,
        ),
      );
    } on IOException catch (e) {
      return Err<int, HttpApiError>(
        HttpApiBindError(
          host: address.address,
          port: port,
          reason: e.toString(),
        ),
      );
    }

    _server = server;
    _subscription = server.listen(
      (HttpRequest request) {
        unawaited(_handleRequest(request));
      },
      onError: (Object _) {
        // Ignore transient connection-level stream errors.
      },
    );

    return Ok<int, HttpApiError>(server.port);
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;

    try {
      await _subscription?.cancel();
    } on IOException {
      // Ignore errors while tearing down listener subscription.
    } finally {
      _subscription = null;
    }

    if (server != null) {
      try {
        await server.close(force: true);
      } on IOException {
        // Ignore errors while closing server socket.
      }
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final timestamp = _now();
    final uri = request.uri;
    final pathAndQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
    final userAgent = request.headers.value(HttpHeaders.userAgentHeader);
    _onRequest?.call(request.method, pathAndQuery, userAgent, timestamp);

    final response = request.response;
    try {
      if (request.method != 'GET') {
        _writeText(response, HttpStatus.notFound, 'Not Found');
        return;
      }

      switch (uri.path) {
        case '/':
          _writeText(response, HttpStatus.ok, 'Hello SwitchHosts!');
        case '/remote-test':
          _writeText(response, HttpStatus.ok, '# remote-test\n# $timestamp');
        case '/api/list':
          await _handleList(response);
        case '/api/toggle':
          await _handleToggle(uri, response);
        default:
          _writeText(response, HttpStatus.notFound, 'Not Found');
      }
    } on IOException {
      // Client disconnected before response completed.
    } finally {
      try {
        await response.close();
      } on IOException {
        // Ignore close errors on already-closed connections.
      }
    }
  }

  Future<void> _handleList(HttpResponse response) async {
    final cachedProvider = _cachedListProvider;
    if (cachedProvider != null) {
      final flat = flattenHosts(cachedProvider());
      _writeJson(response, HttpStatus.ok, <String, Object?>{
        'success': true,
        'data': <Map<String, Object?>>[
          for (final item in flat) item.toJson(),
        ],
      });
      return;
    }

    final listResult = await _hostsService.getList();
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        _writeJson(response, HttpStatus.ok, <String, Object?>{
          'success': false,
          'message': error.message,
        });
      case Ok<List<HostItem>, StorageError>(:final value):
        final flat = flattenHosts(value);
        _writeJson(response, HttpStatus.ok, <String, Object?>{
          'success': true,
          'data': <Map<String, Object?>>[
            for (final item in flat) item.toJson(),
          ],
        });
    }
  }

  Future<void> _handleToggle(Uri uri, HttpResponse response) async {
    final rawId = uri.queryParameters['id'];
    if (rawId == null || rawId.isEmpty) {
      _writeText(response, HttpStatus.ok, 'bad id.');
      return;
    }

    final hostId = HostId.tryParse(rawId);
    if (hostId == null) {
      _writeText(response, HttpStatus.ok, 'bad id.');
      return;
    }

    final listResult = await _hostsService.getList();
    final List<HostItem> list;
    switch (listResult) {
      case Err<List<HostItem>, StorageError>(:final error):
        _writeText(response, HttpStatus.internalServerError, error.message);
        return;
      case Ok<List<HostItem>, StorageError>(:final value):
        list = value;
    }

    final item = findItemById(list, hostId);
    if (item == null) {
      _writeText(response, HttpStatus.ok, 'not found.');
      return;
    }

    await _onToggle(item.id, !(item.on ?? false));
    _writeText(response, HttpStatus.ok, 'ok');
  }

  void _writeText(HttpResponse response, int statusCode, String body) {
    final bytes = utf8.encode(body);
    response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.text
      ..contentLength = bytes.length
      ..add(bytes);
  }

  void _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, Object?> payload,
  ) {
    final bytes = utf8.encode(jsonEncode(payload));
    response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.json
      ..contentLength = bytes.length
      ..add(bytes);
  }
}
