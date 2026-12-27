# SwitchHosts Linux Desktop Benchmark Report

Measured on identical Linux `x86_64` hardware and seeded datasets (`ADR-007`).
All memory figures sum `/proc/<pid>/smaps_rollup` across the **entire process tree**
(including Chromium GPU/renderer/utility processes for Electron and `WebKitWebProcess` / `WebKitNetworkProcess` for Tauri).

- **Host:** `Linux x86_64` · kernel `7.3.8-1-cachyos` · CPU `AMD Ryzen 5 4600H with Radeon Graphics`
- **Measured at:** `2026-12-27T03:07:34Z`
- **Methodology:** Cold launch to Hyprland mapped window (`N=5` idle runs, `N=3` 50k-line runs, `3.0s` post-map settle).

## Idle Profile (1 Local Host, Steady State)

| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | Total RSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 8 | 883.2 ms | 430.1 MB | 206.9 MB | 959.5 MB |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 3 | 252.4 ms | 283.9 MB | 185.8 MB | 428.8 MB |
| SwitchHosts Flutter Phase 1 | 1 | 264.2 ms | 171.3 MB | 60.1 MB | 204.6 MB |
| SwitchHosts Flutter Phase 2 | 1 | 283.7 ms | 175.2 MB | 57.0 MB | 200.0 MB |

## Large Dataset Profile (20 Hosts incl. 50,000-Line Entry + Local HTTP API)

| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | `/api/list` Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 8 | 820.5 ms | 437.5 MB | 211.1 MB | 20 hosts (34.22 ms) |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 3 | 251.5 ms | 289.6 MB | 191.3 MB | 20 hosts (0.94 ms) |
| SwitchHosts Flutter Phase 1 | 1 | 287.1 ms | 180.5 MB | 69.9 MB | 20 hosts (14.51 ms) |
| SwitchHosts Flutter Phase 2 | 1 | 268.1 ms | 184.9 MB | 66.5 MB | 20 hosts (17.47 ms) |

## On-Disk Footprint

| Target | Extracted Bundle | Compressed Dist | Core Binary / `libapp.so` |
| --- | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 292.5 MB | 86.1 MB | 190.6 MB |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 236.2 MB | 73.5 MB | 8.8 MB |
| SwitchHosts Flutter Phase 1 | 24.7 MB | 10.1 MB | 7.0 MB |
| SwitchHosts Flutter Phase 2 | 23.3 MB | 9.5 MB | 5.7 MB |

> **Fairness note on Tauri on-disk size:** The Tauri Linux AppImage bundles WebKitGTK/GTK libraries (`236.2 MB` extracted / `73.5 MB` compressed), while the `.deb`/`.rpm` system-WebKitGTK binary (`usr/bin/switchhosts`) is `8.8 MB` on disk and dynamically links the host's WebKitGTK runtime.

## Representative Idle Process Trees

- **SwitchHosts v4.3.0 (Electron):** `switchhosts` (131.6 MB PSS / 86.6 MB Private_Dirty), `switchhosts` (116.1 MB PSS / 43.8 MB Private_Dirty), `switchhosts` (46.0 MB PSS / 22.5 MB Private_Dirty), `switchhosts` (42.5 MB PSS / 19.9 MB Private_Dirty), `switchhosts` (39.6 MB PSS / 17.4 MB Private_Dirty), `switchhosts` (28.9 MB PSS / 14.6 MB Private_Dirty), `switchhosts` (14.0 MB PSS / 0.8 MB Private_Dirty), `switchhosts` (11.5 MB PSS / 0.8 MB Private_Dirty)
- **SwitchHosts v5.0.0-beta.22 (Tauri 2):** `WebKitWebProces` (148.7 MB PSS / 110.2 MB Private_Dirty), `switchhosts` (101.3 MB PSS / 53.8 MB Private_Dirty), `WebKitNetworkPr` (33.9 MB PSS / 21.7 MB Private_Dirty)
- **SwitchHosts Flutter Phase 1:** `switchhosts_flu` (171.3 MB PSS / 60.1 MB Private_Dirty)
- **SwitchHosts Flutter Phase 2:** `switchhosts_flu` (175.2 MB PSS / 56.9 MB Private_Dirty)

## Phase 2 Profiled Improvements (Dart AOT 50,000-Line Workload & Warm API)

Profiled before optimization via `/proc/<pid>/smaps` VMA breakdown, Dart VM Service (`getMemoryUsage` / `getAllocationProfile`), and Dart AOT micro-benchmarks (`lib/src/data/` storage semantics preserved intact):

- **Memory anatomy (`/proc/<pid>/smaps` + Dart VM Service):** Live Dart heap is `~19.1 MB` total (`~8 MB` live Dart objects); `~81.6 MB` of PSS is shared Linux GPU drivers (`libLLVM.so` `34.1 MB`, `libnvidia-gpucomp.so` `29.7 MB`, `libgallium` `11.1 MB`, `libnvidia-eglcore` `6.7 MB`). Private_Dirty dropped from `60.1 MB` -> `57.0 MB` (idle) and `69.9 MB` -> `66.5 MB` (50k), while `--split-debug-info` reduced `libapp.so` from `7.0 MB` -> `5.7 MB`.
- **50k-line `FindReplaceService.findBy` (100 matches):** `798 ms` (UI thread) -> `46 ms` (`Isolate.run`, **17.3× faster**, 0 ms UI block) after replacing $O(N \times M)$ repeated `substring`/`split` with $O(N)$ offset tracking in `findPositionsInContent`.
- **50k-line `FindReplaceService.findBy` (49,999 matches):** `>10,000 ms` (quadratic hang) -> `90 ms` (`Isolate.run`, **>110× faster**).
- **50k-line `normalizeHosts` (`removeDuplicateRecords: true`):** `188 ms` -> `52 ms` (**3.6× faster**); `HostsAggregator.aggregateActiveHosts` `211 ms` (UI thread) -> `78 ms` (`Isolate.run`, 0 ms UI block).
- **Warm `/api/list` steady-state latency (30 sequential `urllib` calls):** `9.36 ms` median -> `2.90 ms` median (**3.2× faster**) via explicit `Content-Length` framing and controller-backed in-memory list reads.

