# SwitchHosts (Flutter)

SwitchHosts (Flutter) is an unofficial, experimental Linux desktop port of SwitchHosts `v4.3.0`, built with Flutter and Dart to compare native AOT desktop execution against the upstream Electron (`v4.3.0`) and Tauri 2 (`v5.0.0-beta.22`) releases. This fork is maintained independently under the Apache-2.0 license and is not affiliated with or endorsed by `oldj`. It preserves the `v4.3.0` hosts management workflow, local HTTP API on port `50761`, Linux system tray integration, and automatic first-run import from legacy `~/.SwitchHosts` PotDb directories.

## Features

The application manages local, remote, group, and folder hosts entries in a resizable split layout with syntax highlighting, comment toggling, and global find and replace. Changes to system hosts support append and overwrite write modes, Linux `pkexec` elevation, post-apply shell commands with execution history, snapshot history restore, trashcan recovery, JSON backup import and export, and nine locales matching `v4.3.0`.

Runtime dependencies are limited to `material_ui`, `meta`, and `re_editor`. State management uses `ChangeNotifier` with `InheritedNotifier`, and Linux window and system tray integration run directly over GTK3 and `libayatana-appindicator3` method channels in `linux/runner/my_application.cc`.

## Requirements and Build

Building on Linux requires Flutter 3.50+ (Dart 3.14+), `clang`, `cmake`, `ninja`, GTK3 development headers, and `libayatana-appindicator3` development headers.

```bash
flutter pub get
flutter analyze
flutter test --test-randomize-ordering-seed=random
flutter build linux --release --split-debug-info=build/debug-info
```

The compiled Linux executable is written to `build/linux/x64/release/bundle/switchhosts_flutter`. For isolated testing without touching `~/.SwitchHosts` or `/etc/hosts`, set `SWITCHHOSTS_DATA_DIR` and `SWITCHHOSTS_SYSTEM_HOSTS_PATH` before launching the binary.

## Benchmarks

Full process-tree memory (`PSS`, `Private_Dirty`, `RSS` from `/proc/<pid>/smaps_rollup`), cold boot latency, 50,000-line hosts performance, and on-disk bundle footprints across Electron `v4.3.0`, Tauri 2 `v5.0.0-beta.22`, and Flutter are recorded in [port/benchmarks/REPORT.md](port/benchmarks/REPORT.md). Port tracking, architectural decisions, and differential oracle cases live under [port/MAP.md](port/MAP.md).

## Current Limits

Only Linux `x86_64` desktop has been built, profiled, and verified end to end. macOS and Windows runners, native tray channels, and privileged write flows are not implemented yet. On Linux, tray toggles use a native `libayatana-appindicator3` checkbox menu rather than a floating mini-window popup.

## License

Apache-2.0, preserving the upstream [LICENSE](LICENSE) from [oldj/SwitchHosts](https://github.com/oldj/SwitchHosts).
