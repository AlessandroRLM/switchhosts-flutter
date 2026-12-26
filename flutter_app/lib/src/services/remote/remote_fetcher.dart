import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/models/app_configs.dart';
import '../../domain/models/result.dart';
import 'remote_error.dart';

const String kDefaultRemoteUserAgent = 'SwitchHosts/4.3.0';
const Duration kDefaultRemoteTimeout = Duration(seconds: 30);

String? resolveFindProxyDirective(AppConfigs configs) {
  if (!configs.useProxy) return null;
  final host = configs.proxyHost.trim();
  if (host.isEmpty || configs.proxyPort <= 0) return null;
  return 'PROXY $host:${configs.proxyPort}';
}

abstract interface class RemoteHostsFetcher {
  Future<Result<String, RemoteRefreshError>> fetch(
    String url, {
    AppConfigs configs = const AppConfigs(),
    Duration timeout = kDefaultRemoteTimeout,
  });
}

final class HttpRemoteHostsFetcher implements RemoteHostsFetcher {
  const HttpRemoteHostsFetcher({this.userAgent = kDefaultRemoteUserAgent});

  final String userAgent;

  @override
  Future<Result<String, RemoteRefreshError>> fetch(
    String url, {
    AppConfigs configs = const AppConfigs(),
    Duration timeout = kDefaultRemoteTimeout,
  }) async {
    if (url.startsWith('file://')) {
      return _readLocalFile(url);
    }

    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: 'Invalid remote URL.'),
      );
    }

    final client = HttpClient();
    try {
      client.connectionTimeout = timeout;
      final proxyDirective = resolveFindProxyDirective(configs);
      if (proxyDirective != null) {
        client.findProxy = (Uri _) => proxyDirective;
      }

      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, userAgent);

      final response = await request.close().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>().timeout(timeout);
        return Err<String, RemoteRefreshError>(
          RemoteFetchFailed(
            url: url,
            reason: 'HTTP ${response.statusCode}',
            statusCode: response.statusCode,
          ),
        );
      }

      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      return Ok<String, RemoteRefreshError>(body);
    } on TimeoutException {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(
          url: url,
          reason: 'Request timed out after ${timeout.inMilliseconds}ms.',
        ),
      );
    } on IOException catch (e) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: e.toString()),
      );
    } on FormatException catch (e) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: e.message),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Result<String, RemoteRefreshError>> _readLocalFile(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'file' ||
        uri.path.isEmpty ||
        !uri.path.startsWith('/') ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.host.isNotEmpty && uri.host != 'localhost')) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: 'Invalid file URL.'),
      );
    }

    final fileUri = uri.host.isEmpty ? uri : Uri.tryParse('file://${uri.path}');
    if (fileUri == null) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: 'Invalid file URL.'),
      );
    }

    final filePath = fileUri.toFilePath();
    try {
      final content = await File(filePath).readAsString(encoding: utf8);
      return Ok<String, RemoteRefreshError>(content);
    } on FileSystemException catch (e) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: e.message),
      );
    } on FormatException catch (e) {
      return Err<String, RemoteRefreshError>(
        RemoteFetchFailed(url: url, reason: e.message),
      );
    }
  }
}
