import 'package:meta/meta.dart';

import '../storage/storage_error.dart';

sealed class MigrateError {
  const MigrateError();

  String get code;

  String get message;
}

@immutable
final class MigrateParseError extends MigrateError {
  const MigrateParseError({this.reason});

  final String? reason;

  @override
  String get code => 'parse_error';

  @override
  String get message => switch (reason) {
    final String r when r.isNotEmpty => 'Failed to parse backup JSON: $r',
    _ => 'Failed to parse backup JSON.',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateParseError && other.reason == reason);

  @override
  int get hashCode => Object.hash(MigrateParseError, reason);

  @override
  String toString() => 'MigrateParseError(reason: $reason)';
}

@immutable
final class MigrateInvalidData extends MigrateError {
  const MigrateInvalidData({this.reason});

  final String? reason;

  @override
  String get code => 'invalid_data';

  @override
  String get message => switch (reason) {
    final String r when r.isNotEmpty => 'Invalid backup data: $r',
    _ => 'Invalid backup data.',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateInvalidData && other.reason == reason);

  @override
  int get hashCode => Object.hash(MigrateInvalidData, reason);

  @override
  String toString() => 'MigrateInvalidData(reason: $reason)';
}

@immutable
final class MigrateInvalidV3Data extends MigrateError {
  const MigrateInvalidV3Data({this.reason});

  final String? reason;

  @override
  String get code => 'invalid_v3_data';

  @override
  String get message => switch (reason) {
    final String r when r.isNotEmpty => 'Invalid v3 backup data: $r',
    _ => 'Invalid v3 backup data.',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateInvalidV3Data && other.reason == reason);

  @override
  int get hashCode => Object.hash(MigrateInvalidV3Data, reason);

  @override
  String toString() => 'MigrateInvalidV3Data(reason: $reason)';
}

@immutable
final class MigrateNewVersion extends MigrateError {
  const MigrateNewVersion({this.majorVersion});

  final int? majorVersion;

  @override
  String get code => 'new_version';

  @override
  String get message => switch (majorVersion) {
    final int major =>
      'Backup version $major is newer than supported version 4.',
    null => 'Backup version is newer than supported version 4.',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateNewVersion && other.majorVersion == majorVersion);

  @override
  int get hashCode => Object.hash(MigrateNewVersion, majorVersion);

  @override
  String toString() => 'MigrateNewVersion(majorVersion: $majorVersion)';
}

@immutable
final class MigrateInvalidDataKey extends MigrateError {
  const MigrateInvalidDataKey({this.reason});

  final String? reason;

  @override
  String get code => 'invalid_data_key';

  @override
  String get message => switch (reason) {
    final String r when r.isNotEmpty => 'Invalid backup "data" key: $r',
    _ => 'Missing or invalid backup "data" key.',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateInvalidDataKey && other.reason == reason);

  @override
  int get hashCode => Object.hash(MigrateInvalidDataKey, reason);

  @override
  String toString() => 'MigrateInvalidDataKey(reason: $reason)';
}

@immutable
final class MigrateNetworkError extends MigrateError {
  const MigrateNetworkError({required this.message, this.statusCode});

  @override
  final String message;

  final int? statusCode;

  @override
  String get code => 'network_error';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateNetworkError &&
          other.message == message &&
          other.statusCode == statusCode);

  @override
  int get hashCode => Object.hash(MigrateNetworkError, message, statusCode);

  @override
  String toString() =>
      'MigrateNetworkError(statusCode: $statusCode, message: $message)';
}

@immutable
final class MigrateStorageFailure extends MigrateError {
  const MigrateStorageFailure(this.error);

  final StorageError error;

  @override
  String get code => 'storage_error';

  @override
  String get message => error.message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrateStorageFailure && other.error == error);

  @override
  int get hashCode => Object.hash(MigrateStorageFailure, error);

  @override
  String toString() => 'MigrateStorageFailure($error)';
}
