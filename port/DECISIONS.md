# SwitchHosts Flutter Port — Architecture Decision Records

## ADR-001: Reference Baseline and 4-Way Benchmark Targets
Status: accepted
Context: Upstream SwitchHosts moved from Electron (`v4.3.0`) to Tauri in `v5.0.0-beta.22` (commit `bde063b2`, identical UI/config/CodeJar) before redesigning the UI, editor (CodeMirror 6), and preferences in `v5.0.0`. Benchmarking Flutter against `v5.0.0` alone introduces feature drift between Electron and Tauri.
Decision: Port SwitchHosts `v4.3.0` (frozen git tag `v4.3.0`) faithfully into Flutter, then optimize in Phase 2, and benchmark four feature-identical targets on identical hardware and datasets:
1. SwitchHosts `v4.3.0` (Electron)
2. SwitchHosts `v5.0.0-beta.22` (commit `bde063b2`, Tauri 2 — exact 1:1 port of `v4.3.0`; `v5.0.0` stable tracked optionally as a secondary reference)
3. Flutter Phase 1 (1:1 faithful port of `v4.3.0`, `--release` AOT)
4. Flutter Phase 2 (Flutter-optimized port of `v4.3.0`, `--release` AOT)
Consequences: `v4.3.0` is the single behavioral source of truth for Phase 1. All four primary benchmark builds carry the exact same feature set.

## ADR-002: Linux-First Phase 1 Scope
Status: accepted
Context: Development and benchmarking run on Linux (`x86_64`). Maintaining untested macOS/Windows native elevation code would add unverified surface area.
Decision: Scope Phase 1 parity and benchmarks to Linux desktop (`x86_64`), including Linux hosts writing/elevation, system tray, local HTTP API, and all `v4.3.0` UI workflows. Defer macOS/Windows-specific native helpers until Linux parity and benchmarks complete.
Consequences: Every ported unit is executable and verifiable live on the local machine. OS-specific elevation and tray code stay behind `abstract interface class` boundaries so macOS/Windows adapters can be added cleanly later.

## ADR-003: Two-Layer Verification Contract
Status: accepted
Context: Desktop GUI apps cannot wrap an Electron UI inside a Flutter Impeller window via an FFI front door, yet behavioral equivalence still requires objective proof against `v4.3.0`.
Decision: Verify every unit through two complementary layers:
1. **Headless Core (`Record -> Port -> Diff`):** Run `v4.3.0` functions against edge-case inputs and existing Vitest fixtures, save golden traces (`port/oracle/<unit>/cases.jsonl`), and replay them against Dart via `dart test` until zero diffs remain.
2. **Desktop UI & OS Shell (`verify-switchhosts`):** Generate and maintain a project-local verification skill (`.agents/skills/verify-switchhosts/`) following the 5-dimension protocol (Surface, Run, Drive, Observe, Isolate) with a per-feature map under `features/`, driving the real compiled Flutter Linux binary against isolated data directories and checking both visual state and on-disk side effects.
Consequences: No unit is marked `done` until `dart`/`flutter analyze`, golden differential replay (where applicable), and live feature verification pass.

## ADR-004: Faithful First, Optimize Second
Status: accepted
Context: Mixing behavioral changes or optimizations into an initial port makes it impossible to distinguish intentional changes from regressions.
Decision: Phase 1 translates `v4.3.0` behavior faithfully (including edge-case quirks). Phase 2 optimizes rendering, isolates, memory, and binary size only after Phase 1 achieves 100% oracle and feature-map parity, and re-runs the exact same verification suite after each optimization.
Consequences: Any intentional behavioral deviation requires a dedicated entry in `port/RULES.md` and an explicit user decision.

## ADR-005: On-Disk Data Compatibility, Elevation, and Isolation
Status: accepted
Context: SwitchHosts `v4.3.0` persists `swh_local`, `config`, and `data` via Node-only `potdb` and elevates Linux writes via an in-app sudo password dialog. `v5.0.0-beta.22` replaced `potdb` with plain JSON files (`manifest.json`, `entries/`, `trashcan.json`, `internal/config.json`, `internal/histories/`) plus a first-run PotDb reader, and switched Linux elevation to `pkexec`. Automated runs must never mutate real user data or `/etc/hosts`.
Decision: Store data as clean plain JSON files matching `v5.0.0-beta.22`'s non-Node backend layout while providing a PotDb reader/importer for `v4.3.0` datasets, use Linux `pkexec` for privileged writes, and support environment overrides (`SWITCHHOSTS_DATA_DIR`, `SWITCHHOSTS_SYSTEM_HOSTS_PATH`) for isolated verification and benchmarking.
Consequences: Avoids re-implementing Node's `potdb` internals or an in-app sudo password modal, keeps apples-to-apples parity with `v5.0.0-beta.22`'s Linux backend footprint, and keeps automated runs deterministic and safe.

## ADR-006: Dart/Flutter Engineering Standards and Core Packages
Status: accepted
Context: Strict static checking and engine-aligned Flutter patterns prevent runtime type crashes, rebuild stalls, and memory leaks.
Decision:
- Enforce `.agents/skills/dart-best-practices/` and `.agents/skills/flutter-best-practices/` with strict `analysis_options.yaml` (`strict-casts`, `strict-inference`, `strict-raw-types`, error-level lints).
- Model domain entities in pure Dart 3 (`sealed class`, `final class`, `abstract interface class`, enhanced `enum`, `extension type`, Records) without codegen unless model boilerplate justifies it.
- Keep third-party dependencies strictly minimal: use Dart/Flutter built-ins (`dart:io`, `ChangeNotifier` + `InheritedNotifier`, `MethodChannel`) for storage, networking, HTTP API, app state, and Linux GTK window/tray integration (`linux/runner/` + `libayatana-appindicator3`). Keep only `material_ui` for desktop UI primitives and `re_editor` for virtualized large-hosts editing (wired directly to our Wave 1 `hosts_highlight.dart` tokenizer via `spanBuilder`, avoiding `re_highlight` at runtime).
Consequences: Fast compile cycles, strict compile-time safety, minimal bundle/RAM footprint (eliminates `cnativeapi` / `flutter_riverpod` / `cupertino_icons`), and clean `abstract interface class` boundaries for future macOS/Windows adapters.

## ADR-007: Reproducible Benchmark Protocol
Status: accepted
Context: Debug JIT builds, inconsistent datasets, or single-process RSS measurements skew Electron/Tauri/Flutter comparisons.
Decision: Benchmark only production `--release` builds on the same Linux host, with identical seeded hosts datasets (small idle profile + large multi-thousand-line profile) and isolated data directories. Record:
1. Total process-tree PSS and RSS from `/proc/<pid>/smaps_rollup` (capturing all Chromium/WebKitGTK child processes).
2. Cold boot time to usable ready state (median of N runs).
3. Peak/steady RAM after toggling hosts and opening a large hosts entry in the editor.
4. On-disk installed bundle/binary size.
Consequences: Results are apples-to-apples, reproducible by script, and directly comparable across Electron, Tauri, and both Flutter phases.
