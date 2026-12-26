---
name: flutter-best-practices
description: "Trigger: Flutter, Widget, BuildContext, State, desktop Flutter, widget tests, flutter analyze. Enforce Flutter 3-tree, lifecycle, rebuild, and desktop rules."
paths: ["**/*.dart"]
license: Apache-2.0
metadata:
  author: "AlessandroRLM"
  version: "0.1"
---

## Activation Contract

Load when reading, writing, reviewing, or refactoring Flutter UI, `State`, desktop integration, or widget tests. Pair with `dart-best-practices` for Dart type-system rules.

## Hard Rules

| Rule | Requirement |
| --- | --- |
| Analyzer before review | Enable `flutter_lints`, Dart strict modes, and the Flutter rules in `assets/analysis_options.yaml`. Run `flutter analyze` before review; every diagnostic blocks. |
| Pure `build()`, no inline async | Never create a `Future`/`Stream`, controller, or I/O call inside `build()`. Cache async handles in `initState()`/`didUpdateWidget()` or lift them into a ViewModel/state container. |
| Dispose owned resources | Dispose every `Controller`, `FocusNode`, `Timer`, listener, and subscription in `dispose()`. Make conditional resources nullable (`controller?.dispose()`). |
| Safe lifecycle & `mounted` order | Never read `InheritedWidget` (`Theme.of`, `MediaQuery.of`) in `initState()`. After `await`, guard `if (!mounted) return;` before `setState` and `if (!context.mounted) return;` before using `BuildContext`. |
| Narrow rebuild scopes | Prefer `MediaQuery.sizeOf(context)` over `MediaQuery.of(context).size`, `select`/`Selector` over full watches, `read`/`listen: false` in callbacks, and `child:` to reuse static subtrees. |
| Classes over widget helpers | Extract reusable or isolatable UI into `const`-capable `StatelessWidget` classes, not `Widget _build*()` methods, preserving `Element` boundaries and `const` short-circuiting. |
| Avoid layout & GPU stalls | Replace `shrinkWrap: true` lists with `CustomScrollView` + slivers, avoid `IntrinsicWidth`/`IntrinsicHeight`, and avoid `Opacity` or `Clip.antiAliasWithSaveLayer` over subtrees (`Color.withValues` / `FadeTransition` instead). |
| Stable keys & off-thread work | Never allocate `UniqueKey()` in `build()`; use `ValueKey(id)` for reorderable lists. Run CPU-heavy parsing or blocking I/O in `Isolate.run` so the merged UI/platform thread stays responsive. |
| Desktop & platform boundaries | Size from `LayoutBuilder`/constraints, check `kIsWeb` + `defaultTargetPlatform` instead of `dart:io` `Platform` in shared UI, wrap window/tray/FFI behind Services, and scope `Shortcuts` below text inputs. |
| Deterministic widget tests | Inject fake Repositories; use `tester.pump(duration)` instead of `pumpAndSettle()` when persistent animations run. |

## Decisions

| Force | Choice |
| --- | --- |
| Async loading, caching, retries | State/async container (e.g., `flutter_riverpod`) over `FutureBuilder` + `initState` |
| Complex forms vs small dialogs | `reactive_forms` vs built-in `Form` + `ValueNotifier` |
| Large 2D grids or trees | `two_dimensional_scrollables` (`TableView` / `TreeView`) |
| Large desktop text/code editing | Dedicated editor (e.g., `re_editor`) over `TextField` |
| Desktop window/tray/elevation | Thin Service over FFI/native assets or `window_manager`/`tray_manager` |
| Benchmarking | Measure `--release` AOT builds only, never Debug JIT |

## Execution Steps

1. Verify `analysis_options.yaml` includes `assets/analysis_options.yaml` plus Dart strict modes.
2. Keep UI widgets separate from ViewModels and OS/network Services.
3. Audit rebuild scopes, `dispose()` symmetry, `mounted` guards, slivers, and `Isolate.run` boundaries.
4. Run `flutter analyze` and `flutter test`; resolve every diagnostic.

## Output Contract

Return files changed, `flutter analyze`/`flutter test` results, and any justified `shrinkWrap`, `GlobalKey`, or main-thread exceptions.

## References

- `assets/analysis_options.yaml` — strict Flutter + Dart analyzer baseline.
- `references/patterns.md` — minimal Flutter before/after examples.
