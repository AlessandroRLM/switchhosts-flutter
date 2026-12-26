# Dart 3 Patterns & Counterexamples

Minimal examples for rules that `dart analyze` does not enforce mechanically.

## 1. Boundary Parsing (`Object?` + Pattern Matching + `num`)

```dart
// Avoid: implicit dynamic, unsafe double cast on JSON int, lazy .cast<T>()
double parsePrice(Map<String, dynamic> json) => json['price'] as double;
List<String> parseTags(dynamic raw) => (raw as List).cast<String>();

// Prefer: trap dynamic into Object?, validate eagerly once at the boundary
final class Product {
  const Product({required this.id, required this.price, required this.tags});

  final ProductId id;
  final double price;
  final List<String> tags;

  static Product? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = ProductId.tryParse(raw['id']);
    if (id == null) return null;

    if (raw case {'price': final num price, 'tags': final List<Object?> rawTags}) {
      final tags = <String>[];
      for (final item in rawTags) {
        if (item is! String) return null;
        tags.add(item);
      }
      return Product(
        id: id,
        price: price.toDouble(),
        tags: List.unmodifiable(tags),
      );
    }
    return null;
  }
}
```

## 2. Nominal IDs: `extension type` vs `final class`

```dart
// Zero-cost compile-time separation with private constructor + validating parser
extension type const ProductId._(int value) {
  static ProductId? tryParse(Object? raw) => switch (raw) {
    final int id when id > 0 => ProductId._(id),
    _ => null, // Open type Object? requires a wildcard
  };
}

// Caveat: extension types erase at runtime.
// ProductId._(1) is int == true; `is` cannot distinguish two int-backed extension types.
// Use a `final class` instead whenever runtime `is` or `switch` discrimination is needed.
```

## 3. Class Modifiers & Exhaustive Closed Types

```dart
// Port/contract: implementable, not extendable
abstract interface class ProductRepository {
  Future<Result<List<Product>, LoadError>> fetchAll();
}

// Closed outcome: exhaustive switch without `_` or `default:`
sealed class Result<T, E> {
  const Result();
}

final class Ok<T, E> extends Result<T, E> {
  const Ok(this.value);
  final T value;
}

final class Err<T, E> extends Result<T, E> {
  const Err(this.error);
  final E error;
}

sealed class LoadError {
  const LoadError();
}

final class NetworkError extends LoadError {
  const NetworkError(this.message);
  final String message;
}

final class InvalidPayload extends LoadError {
  const InvalidPayload();
}

String describe(Result<List<Product>, LoadError> result) => switch (result) {
  Ok(:final value) => 'Loaded ${value.length}',
  Err(error: NetworkError(:final message)) => 'Network: $message',
  Err(error: InvalidPayload()) => 'Invalid payload',
};
```

## 4. Enhanced `enum`s Without Silent Fallbacks

```dart
enum OrderStatus {
  pending('pending'),
  active('active'),
  closed('closed');

  const OrderStatus(this.wireName);
  final String wireName;

  static OrderStatus? tryFromWire(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireName == normalized) return value;
    }
    return null; // Caller decides how to handle unknown values
  }
}
```

## 5. Null Promotion Without `!` or `late`

```dart
// Avoid: public/mutable fields do not promote, inviting repeated `!`
String? formatDateBad(DateTime? releaseDate) =>
    releaseDate != null ? '${releaseDate!.year}-${releaseDate!.month}' : null;

// Prefer: switch expression or local final binding
String? formatDate(DateTime? releaseDate) => switch (releaseDate) {
  final d? => '${d.year}-${d.month}',
  null => null,
};
```

## 6. Records for Lightweight Composite Values & Value Equality

```dart
// Plain classes default to reference equality (`==` checks identity).
// Records provide structural `==` and `hashCode` with zero boilerplate.
typedef HostEntry = ({String ip, String hostname});

const a = (ip: '127.0.0.1', hostname: 'localhost');
const b = (ip: '127.0.0.1', hostname: 'localhost');
// a == b is true
```

## 7. Safe Collections & Covariant Mutability

```dart
// Pitfall: List<int> is assignable to List<num>; mutating compiles and crashes at runtime.
// final List<num> nums = <int>[1];
// nums.add(1.5); // Compiles under strict mode, throws TypeError at runtime.

// Prefer: read-only boundaries, pattern matching instead of .first, removeWhere instead of in-loop remove
Iterable<int> positiveOnly(Iterable<int> items) =>
    List.unmodifiable([for (final n in items) if (n > 0) n]);

String? firstHost(List<String> hosts) => switch (hosts) {
  [final head, ...] => head,
  [] => null,
};
```

## 8. Async Callbacks & Specific Exception Handling

```dart
// Avoid: forEach ignores async closures (void Function accepts Future<void> Function)
// items.forEach((item) async => await save(item));

// Prefer: sequential `for-in` or concurrent `Future.wait`
Future<void> saveAllSequential(List<String> items, Future<void> Function(String) save) async {
  for (final item in items) {
    await save(item);
  }
}

// Catch specific exceptions at I/O boundaries; let Error bugs crash; use rethrow when propagating
Future<Result<String, LoadError>> readPayload(Future<String> Function() load) async {
  try {
    return Ok(await load());
  } on FormatException {
    return const Err(InvalidPayload());
  }
}
```
