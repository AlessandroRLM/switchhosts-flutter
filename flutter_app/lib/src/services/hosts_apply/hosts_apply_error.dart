import 'package:meta/meta.dart';

import '../../data/storage/storage_error.dart';

sealed class HostsApplyError {
  const HostsApplyError();

  String get message;
}

@immutable
final class HostsApplyPermissionDenied extends HostsApplyError {
  const HostsApplyPermissionDenied({
    required this.path,
    required this.message,
  });

  final String path;

  @override
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsApplyPermissionDenied &&
          other.path == path &&
          other.message == message);

  @override
  int get hashCode => Object.hash(HostsApplyPermissionDenied, path, message);

  @override
  String toString() =>
      'HostsApplyPermissionDenied(path: $path, message: $message)';
}

@immutable
final class HostsApplyElevationCanceled extends HostsApplyError {
  const HostsApplyElevationCanceled({
    this.message = 'Elevation was canceled.',
  });

  @override
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsApplyElevationCanceled && other.message == message);

  @override
  int get hashCode => Object.hash(HostsApplyElevationCanceled, message);

  @override
  String toString() => 'HostsApplyElevationCanceled(message: $message)';
}

@immutable
final class HostsApplyElevationToolMissing extends HostsApplyError {
  const HostsApplyElevationToolMissing({
    required this.executable,
    required this.message,
  });

  final String executable;

  @override
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsApplyElevationToolMissing &&
          other.executable == executable &&
          other.message == message);

  @override
  int get hashCode =>
      Object.hash(HostsApplyElevationToolMissing, executable, message);

  @override
  String toString() =>
      'HostsApplyElevationToolMissing(executable: $executable, message: $message)';
}

@immutable
final class HostsApplyIoError extends HostsApplyError {
  const HostsApplyIoError({
    required this.path,
    required this.message,
  });

  final String path;

  @override
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsApplyIoError &&
          other.path == path &&
          other.message == message);

  @override
  int get hashCode => Object.hash(HostsApplyIoError, path, message);

  @override
  String toString() => 'HostsApplyIoError(path: $path, message: $message)';
}

@immutable
final class HostsApplyStorageFailure extends HostsApplyError {
  const HostsApplyStorageFailure(this.error);

  final StorageError error;

  @override
  String get message => error.message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HostsApplyStorageFailure && other.error == error);

  @override
  int get hashCode => Object.hash(HostsApplyStorageFailure, error);

  @override
  String toString() => 'HostsApplyStorageFailure($error)';
}
