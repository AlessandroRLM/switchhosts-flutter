import 'package:meta/meta.dart';

import '../../data/storage/storage_error.dart';
import '../../domain/models/host_item.dart';

sealed class RemoteRefreshError {
  const RemoteRefreshError();

  String get message;

  String? get code => null;
}

@immutable
final class InvalidHostId extends RemoteRefreshError {
  const InvalidHostId(this.id);

  final HostId id;

  @override
  String get code => 'invalid_id';

  @override
  String get message => 'Host item "${id.value}" was not found.';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is InvalidHostId && other.id == id);

  @override
  int get hashCode => Object.hash(InvalidHostId, id);

  @override
  String toString() => 'InvalidHostId(${id.value})';
}

@immutable
final class NotRemoteHost extends RemoteRefreshError {
  const NotRemoteHost(this.id);

  final HostId id;

  @override
  String get code => 'not_remote';

  @override
  String get message => 'Host item "${id.value}" is not a remote host.';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is NotRemoteHost && other.id == id);

  @override
  int get hashCode => Object.hash(NotRemoteHost, id);

  @override
  String toString() => 'NotRemoteHost(${id.value})';
}

@immutable
final class MissingRemoteUrl extends RemoteRefreshError {
  const MissingRemoteUrl(this.id);

  final HostId id;

  @override
  String get code => 'no_url';

  @override
  String get message => 'Remote host "${id.value}" has no URL configured.';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MissingRemoteUrl && other.id == id);

  @override
  int get hashCode => Object.hash(MissingRemoteUrl, id);

  @override
  String toString() => 'MissingRemoteUrl(${id.value})';
}

@immutable
final class RemoteFetchFailed extends RemoteRefreshError {
  const RemoteFetchFailed({
    required this.url,
    required this.reason,
    this.statusCode,
  });

  final String url;
  final String reason;
  final int? statusCode;

  @override
  String get message => 'Failed to fetch "$url": $reason';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RemoteFetchFailed &&
          other.url == url &&
          other.reason == reason &&
          other.statusCode == statusCode);

  @override
  int get hashCode => Object.hash(RemoteFetchFailed, url, reason, statusCode);

  @override
  String toString() =>
      'RemoteFetchFailed(url: $url, statusCode: $statusCode, reason: $reason)';
}

@immutable
final class RemoteStorageFailure extends RemoteRefreshError {
  const RemoteStorageFailure(this.error);

  final StorageError error;

  @override
  String get message => error.message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RemoteStorageFailure && other.error == error);

  @override
  int get hashCode => Object.hash(RemoteStorageFailure, error);

  @override
  String toString() => 'RemoteStorageFailure($error)';
}
