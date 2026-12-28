# SwitchHosts (Flutter)

English | [Español](README.es.md)

An unofficial, experimental Flutter Linux desktop port of SwitchHosts `v4.3.0`. This fork is maintained independently under Apache-2.0 and is not affiliated with `oldj`.

SwitchHosts (Flutter) tests a practical alternative to the Electron-vs-Rust desktop split. It keeps `v4.3.0` behavior intact while compiling to a single native AOT process with Dart 3 and Flutter.

## Benchmarks: Electron vs Tauri 2 vs Flutter

All runs use identical Linux `x86_64` hardware (kernel `7.3.8-1-cachyos`, `AMD Ryzen 5 4600H`, Hyprland) and identical seeded datasets. Memory numbers sum `/proc/<pid>/smaps_rollup` across every process in the process tree, including Chromium helpers for Electron and `WebKitWebProcess` and `WebKitNetworkProcess` for Tauri 2.

![Full process-tree idle RAM comparison across Electron v4.3.0, Tauri 2 v5.0.0-beta.22, Flutter Phase 1, and Flutter Phase 2](port/benchmarks/charts/memory-footprint.png)

![Cold boot latency and extracted Linux bundle size comparison](port/benchmarks/charts/boot-and-bundle.png)

| Target | Processes | Idle cold boot | Idle PSS | Idle `Private_Dirty` | 50k hosts `Private_Dirty` | Bundle (compressed) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Electron `v4.3.0` | 8 | 883.2 ms | 430.1 MB | 206.9 MB | 211.1 MB | 292.5 MB (86.1 MB) |
| Tauri 2 `v5.0.0-beta.22` | 3 | 252.4 ms | 283.9 MB | 185.8 MB | 191.3 MB | 236.2 MB (73.5 MB)\* |
| Flutter Phase 1 (1:1) | 1 | 264.2 ms | 171.3 MB | 60.1 MB | 69.9 MB | 24.7 MB (10.1 MB) |
| **Flutter Phase 2 (Opt)** | **1** | **283.7 ms** | **175.2 MB** | **57.0 MB** | **66.5 MB** | **23.3 MB (9.5 MB)** |

\* Tauri's Linux AppImage bundles WebKitGTK (236.2 MB extracted, 73.5 MB compressed). Its system-WebKit `.deb` binary is 8.8 MB. Flutter Phase 2 `libapp.so` is 5.7 MB.

See [port/benchmarks/REPORT.md](port/benchmarks/REPORT.md), [port/benchmarks/results.json](port/benchmarks/results.json), and [port/benchmarks/run_bench.py](port/benchmarks/run_bench.py) to inspect raw runs or reproduce the benchmark.

## Profile-driven Phase 2 speedups

Phase 2 profiled `/proc/<pid>/smaps`, the Dart VM Service heap (`~8 MB` live Dart objects), and AOT micro-benchmarks before changing code. All persistence semantics in `lib/src/data/` stay untouched.

![Phase 1 vs Phase 2 latency on 50,000-line Dart AOT workloads and live HTTP API](port/benchmarks/charts/phase2-compute.png)

## What this port includes

- Full `v4.3.0` workflow: local, remote, group, and folder hosts, syntax highlighting, comment toggle, global Find and Replace, trashcan, snapshot history, backup import and export, and 9 locales.
- System apply and automation: `append` and `overwrite` write modes, Linux `pkexec` elevation, post-apply shell commands with history, local HTTP API on port `50761`, and native `libayatana-appindicator3` tray toggles.
- First-run migration: reads legacy `~/.SwitchHosts` PotDb data automatically when no JSON manifest exists.
- Lean runtime stack: 2 UI dependencies (`material_ui` and `re_editor`), `ChangeNotifier` with `InheritedNotifier`, and native GTK3 method channels in `linux/runner/my_application.cc`.
- Parity proof: 68 deterministic `v4.3.0` differential oracle cases in `port/oracle/`, 267 randomized tests, and 4 live desktop verification journeys in `integration_test/`. See [port/MAP.md](port/MAP.md).

## Build and run on Linux

Install Flutter 3.50+ (Dart 3.14+), `clang`, `cmake`, `ninja`, GTK3 headers, and `libayatana-appindicator3` headers.

```bash
flutter pub get
flutter analyze
flutter test --test-randomize-ordering-seed=random
flutter build linux --release --split-debug-info=build/debug-info
```

Run the compiled binary from `build/linux/x64/release/bundle/switchhosts_flutter`.

To test the app without touching `~/.SwitchHosts` or `/etc/hosts`, pass isolated paths first:

```bash
SWITCHHOSTS_DATA_DIR=/tmp/swh-test/data \
SWITCHHOSTS_SYSTEM_HOSTS_PATH=/tmp/swh-test/hosts \
./build/linux/x64/release/bundle/switchhosts_flutter
```

## Current limits

- Only Linux `x86_64` is built, profiled, and verified.
- macOS and Windows runners, tray channels, and privileged write flows are not implemented.
- The Linux tray uses a native `libayatana-appindicator3` checkbox menu instead of a popup mini-window.

## License

Apache-2.0. Preserves the upstream [LICENSE](LICENSE) (`Copyright 2011-2025 oldj`) from [oldj/SwitchHosts](https://github.com/oldj/SwitchHosts).
