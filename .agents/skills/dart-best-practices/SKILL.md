---
name: dart-best-practices
description: "Trigger: Dart, .dart files, Dart types, sealed class, extension type, analysis_options.yaml. Enforce strict Dart 3 type safety and boundary discipline."
paths: ["**/*.dart"]
license: Apache-2.0
metadata:
  author: "AlessandroRLM"
  version: "0.1"
---

## Activation Contract

Load when reading, writing, reviewing, or refactoring `.dart` files or `analysis_options.yaml`.

## Hard Rules

| Rule | Requirement |
| --- | --- |
| Analyzer before review | Enable `strict-casts`, `strict-inference`, `strict-raw-types`, and the error-level lints in `assets/analysis_options.yaml`. Run `dart analyze` before review; every diagnostic blocks. |
| Parse once at boundaries | External data (`jsonDecode`, files, IPC) enters as `Object?` or `Map<String, Object?>`. Parse eagerly with Dart 3 patterns into domain types; decode JSON numbers via `num`, never `as double`. |
| No lazy or blind casts | Never use `.cast<T>()` on untrusted collections or raw `as` casts instead of patterns or `is` checks. |
| Lock down subtyping | Avoid plain `class` for domain models or contracts: use `final class` for models/implementations, `abstract interface class` for contracts, `sealed class` for closed variants, `base class` only for required inheritance. |
| No `late` or `!` shortcuts | Avoid `late` (except lazy `late final x = ...`) and `!`. Promote via local `final` copies, private `final` fields, or `switch`/`if-case` patterns. |
| Exhaustive closed switches | Never add `_` or `default:` to a `switch` over an `enum` or `sealed class`. |
| Safe immutable boundaries | Expose `Iterable<T>` or `List.unmodifiable(...)` across boundaries. Prefer non-nullable `List<T>` (`const []`), `firstOrNull`/list patterns, and `removeWhere`. |
| Typed failures, loud bugs | Return `sealed class Result<T, E>` (or domain failure) for expected failures. Catch specific `on` exceptions at I/O edges only; never catch `Error`; propagate with `rethrow`. |
| Explicit async & isolates | Return `Future<void>` (never `void async` outside `main`), never pass `async` closures to `void Function` callbacks, and send only immutable data across `Isolate.run`. |

## Decisions

| Need | Dart 3 Mechanism |
| --- | --- |
| Closed constants with metadata | Enhanced `enum` |
| Closed variants with payloads | `sealed class` + `final class` subtypes |
| Composite value with structural `==` | Record (`({T a, U b})`) |
| Zero-cost distinct ID (static only) | `extension type` (`._()` + `tryParse`) |
| Distinct wrapper needing runtime `is`/`switch` | `final class` (extension types erase at runtime) |

## Execution Steps

1. Verify `analysis_options.yaml` includes the strict settings and lints from `assets/analysis_options.yaml`.
2. Define domain types, modifiers, and failure variants before writing logic.
3. Parse external inputs at the boundary; keep domain code free of `dynamic`, `late`, `!`, and raw maps.
4. Run `dart analyze` and tests; resolve every diagnostic.

## Output Contract

Return files changed, `dart analyze` status, and any justified `dynamic`, `late`, `!`, or `as` exceptions.

## References

- `assets/analysis_options.yaml` — strict analyzer and error-level lint baseline.
- `references/patterns.md` — minimal Dart 3 examples for each rule.
