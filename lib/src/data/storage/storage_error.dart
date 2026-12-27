import 'package:meta/meta.dart';

sealed class StorageError {
  const StorageError();

  String get message;
}

@immutable
final class StorageIoError extends StorageError {
  const StorageIoError({required this.path, required this.reason});

  final String path;
  final String reason;

  @override
  String get message => 'I/O error at $path: $reason';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StorageIoError && other.path == path && other.reason == reason);

  @override
  int get hashCode => Object.hash(StorageIoError, path, reason);

  @override
  String toString() => 'StorageIoError(path: $path, reason: $reason)';
}

@immutable
final class StorageParseError extends StorageError {
  const StorageParseError({required this.path, required this.reason});

  final String path;
  final String reason;

  @override
  String get message => 'Parse error at $path: $reason';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StorageParseError &&
          other.path == path &&
          other.reason == reason);

  @override
  int get hashCode => Object.hash(StorageParseError, path, reason);

  @override
  String toString() => 'StorageParseError(path: $path, reason: $reason)';
}

@immutable
final class StorageInvalidIdError extends StorageError {
  const StorageInvalidIdError({required this.id, required this.reason});

  final String id;
  final String reason;

  @override
  String get message => 'Invalid storage id "$id": $reason';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StorageInvalidIdError &&
          other.id == id &&
          other.reason == reason);

  @override
  int get hashCode => Object.hash(StorageInvalidIdError, id, reason);

  @override
  String toString() => 'StorageInvalidIdError(id: $id, reason: $reason)';
}

@immutable
final class StorageHomeDirNotFound extends StorageError {
  const StorageHomeDirNotFound();

  @override
  String get message => 'Home directory not found.';

  @override
  bool operator ==(Object other) => other is StorageHomeDirNotFound;

  @override
  int get hashCode => (StorageHomeDirNotFound).hashCode;

  @override
  String toString() => 'StorageHomeDirNotFound()';
}
