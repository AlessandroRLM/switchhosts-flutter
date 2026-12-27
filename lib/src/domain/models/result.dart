import 'package:meta/meta.dart';

sealed class Result<T, E> {
  const Result();

  bool get isOk => switch (this) {
    Ok<T, E>() => true,
    Err<T, E>() => false,
  };

  bool get isErr => !isOk;

  T? get valueOrNull => switch (this) {
    Ok<T, E>(:final value) => value,
    Err<T, E>() => null,
  };

  E? get errorOrNull => switch (this) {
    Ok<T, E>() => null,
    Err<T, E>(:final error) => error,
  };
}

@immutable
final class Ok<T, E> extends Result<T, E> {
  const Ok(this.value);

  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Ok<T, E> && other.value == value);

  @override
  int get hashCode => Object.hash(true, value);

  @override
  String toString() => 'Ok($value)';
}

@immutable
final class Err<T, E> extends Result<T, E> {
  const Err(this.error);

  final E error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Err<T, E> && other.error == error);

  @override
  int get hashCode => Object.hash(false, error);

  @override
  String toString() => 'Err($error)';
}
