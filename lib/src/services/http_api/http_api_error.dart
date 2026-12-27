import 'package:meta/meta.dart';

sealed class HttpApiError {
  const HttpApiError();

  String get message;
}

@immutable
final class HttpApiBindError extends HttpApiError {
  const HttpApiBindError({
    required this.host,
    required this.port,
    required this.reason,
  });

  final String host;
  final int port;
  final String reason;

  @override
  String get message => 'Failed to bind HTTP API server on $host:$port: $reason';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HttpApiBindError &&
          other.host == host &&
          other.port == port &&
          other.reason == reason);

  @override
  int get hashCode => Object.hash(HttpApiBindError, host, port, reason);

  @override
  String toString() =>
      'HttpApiBindError(host: $host, port: $port, reason: $reason)';
}
