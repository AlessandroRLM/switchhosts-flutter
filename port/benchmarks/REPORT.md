# SwitchHosts Linux Desktop Benchmark Report

Measured on identical Linux `x86_64` hardware and seeded datasets (`ADR-007`).
All memory figures sum `/proc/<pid>/smaps_rollup` across the **entire process tree**
(including Chromium GPU/renderer/utility processes for Electron and `WebKitWebProcess` / `WebKitNetworkProcess` for Tauri).

- **Host:** `Linux x86_64` · kernel `7.3.8-1-cachyos` · CPU `AMD Ryzen 5 4600H with Radeon Graphics`
- **Measured at:** `2026-12-27T02:31:03Z`
- **Methodology:** Cold launch to Hyprland mapped window (`N=5` idle runs, `N=3` 50k-line runs, `3.0s` post-map settle).

## Idle Profile (1 Local Host, Steady State)

| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | Total RSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 8 | 883.2 ms | 430.1 MB | 206.9 MB | 959.5 MB |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 3 | 252.4 ms | 283.9 MB | 185.8 MB | 428.8 MB |
| SwitchHosts Flutter Phase 1 | 1 | 264.2 ms | 171.3 MB | 60.1 MB | 204.6 MB |

## Large Dataset Profile (20 Hosts incl. 50,000-Line Entry + Local HTTP API)

| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | `/api/list` Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 8 | 820.5 ms | 437.5 MB | 211.1 MB | 20 hosts (34.22 ms) |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 3 | 251.5 ms | 289.6 MB | 191.3 MB | 20 hosts (0.94 ms) |
| SwitchHosts Flutter Phase 1 | 1 | 287.1 ms | 180.5 MB | 69.9 MB | 20 hosts (14.51 ms) |

## On-Disk Footprint

| Target | Extracted Bundle | Compressed Dist | Core Binary / `libapp.so` |
| --- | ---: | ---: | ---: |
| SwitchHosts v4.3.0 (Electron) | 292.5 MB | 86.1 MB | 190.6 MB |
| SwitchHosts v5.0.0-beta.22 (Tauri 2) | 236.2 MB | 73.5 MB | 8.8 MB |
| SwitchHosts Flutter Phase 1 | 24.7 MB | 10.1 MB | 7.0 MB |

> **Fairness note on Tauri on-disk size:** The Tauri Linux AppImage bundles WebKitGTK/GTK libraries (`236.2 MB` extracted / `73.5 MB` compressed), while the `.deb`/`.rpm` system-WebKitGTK binary (`usr/bin/switchhosts`) is `8.8 MB` on disk and dynamically links the host's WebKitGTK runtime.

## Representative Idle Process Trees

- **SwitchHosts v4.3.0 (Electron):** `switchhosts` (131.6 MB PSS / 86.6 MB Private_Dirty), `switchhosts` (116.1 MB PSS / 43.8 MB Private_Dirty), `switchhosts` (46.0 MB PSS / 22.5 MB Private_Dirty), `switchhosts` (42.5 MB PSS / 19.9 MB Private_Dirty), `switchhosts` (39.6 MB PSS / 17.4 MB Private_Dirty), `switchhosts` (28.9 MB PSS / 14.6 MB Private_Dirty), `switchhosts` (14.0 MB PSS / 0.8 MB Private_Dirty), `switchhosts` (11.5 MB PSS / 0.8 MB Private_Dirty)
- **SwitchHosts v5.0.0-beta.22 (Tauri 2):** `WebKitWebProces` (148.7 MB PSS / 110.2 MB Private_Dirty), `switchhosts` (101.3 MB PSS / 53.8 MB Private_Dirty), `WebKitNetworkPr` (33.9 MB PSS / 21.7 MB Private_Dirty)
- **SwitchHosts Flutter Phase 1:** `switchhosts_flu` (171.3 MB PSS / 60.1 MB Private_Dirty)
