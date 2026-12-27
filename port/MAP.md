# SwitchHosts `v4.3.0` -> Flutter Port Map

Reference baseline: git tag `v4.3.0` (Electron 39.5.1 + React 19 + PotDb + Hono).
Benchmark targets: `v4.3.0` (Electron), `v5.0.0-beta.22` (`bde063b2`, Tauri 1:1), Flutter Phase 1 (1:1), Flutter Phase 2 (Optimized).
Supporting docs: [DECISIONS.md](DECISIONS.md) · [GLOSSARY.md](GLOSSARY.md) · [RULES.md](RULES.md).

## Per-Unit Loop

1. Claim one unit below (update status to `in-progress` with target paths).
2. Read `DECISIONS.md`, `GLOSSARY.md`, and `RULES.md`.
3. Record `v4.3.0` oracle fixtures (`port/oracle/<unit>/cases.jsonl`) or lock the feature spec in `.agents/skills/verify-switchhosts/features/`.
4. Implement in `flutter_app/` following `dart-best-practices` and `flutter-best-practices`.
5. Run `flutter analyze`, unit/differential tests, and live verification; fix every issue.
6. Review diff against `v4.3.0` source, append any correction to `RULES.md`, and mark unit `done` with proof notes.

---

## Wave 0 — Scaffold, Oracle Runner & Verification Skill

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W0-1` | Scaffold `flutter_app/` (Linux desktop) with merged strict `analysis_options.yaml` and runnable smoke window | `package.json`, `src/main/main.ts` | `flutter analyze` + `flutter build linux --release` | `done` (`flutter analyze` 0 issues, widget test passed, release bundle `21M`) |
| `W0-2` | Oracle recorder helper to run `v4.3.0` functions and emit `port/oracle/<unit>/cases.jsonl` | `test/`, `src/common/` | Runs against `v4.3.0` twice (noise check) | `done` (`68` deterministic cases across `W1-2`, `W1-3`, `W1-4`; byte-identical across re-runs) |
| `W0-3` | Generate & prove `.agents/skills/verify-switchhosts/` against the live Flutter Linux binary (`Surface/Run/Drive/Observe/Isolate` + seeded feature map) | `src/renderer/pages/`, `e2e/` | End-to-end launch -> doctor -> drive -> evidence -> cleanup | `done` (`w0-3-proof`: `launch` -> `doctor` -> `metrics` (`99.8 MB` PSS / `55.4 MB` Private_Dirty / `21.3 MB` bundle) -> `drive app-shell` visually inspected `screen.png` -> `cleanup` verified) |

## Wave 1 — Pure Domain & Algorithms (100% Differential Oracle)

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W1-1` | Domain models (`HostItem` sealed hierarchy, `HostId`, `FolderMode`, `AppConfigs`, `TrashcanEntry`, `HostsHistoryEntry`, `Result<T, E>`) | `src/common/data.d.ts`, `src/common/default_configs.ts`, `src/common/constants.ts` | `cases.jsonl` JSON round-trip + `dart test` | `done` (`flutter analyze` 0 issues, 0 escape hatches, models round-trip tests pass) |
| `W1-2` | Hosts text parsing, normalization, deduplication, and newline handling | `src/common/hostsFn.ts`, `src/common/normalize.ts`, `src/common/newlines.ts` | `cases.jsonl` (including `test/common/mock/normalize.001.*`) | `done` (`22/22` `W1-2/cases.jsonl` exact match) |
| `W1-3` | Tree operations (flatten, lookup, reorder, folder choice-mode toggle rules) | `src/common/tree.ts`, `src/renderer/components/Tree/fn.ts` | `cases.jsonl` diff replay | `done` (`18/18` `W1-3/cases.jsonl` exact match) |
| `W1-4` | Find/replace position matching, content splitting, and hosts syntax highlighter tokenizer | `src/main/actions/find/findPositionsInContent.ts`, `splitContent.ts`, `src/renderer/components/Editor/hosts_highlight.ts` | `cases.jsonl` (including `findInContent`, `splitContent`, `hosts_highlight` tests) | `done` (`28/28` `W1-4/cases.jsonl` exact match) |
| `W1-5` | Localization tables (all 9 `v4.3.0` locales + fallback resolution) | `src/common/i18n/` | Key-completeness test against `v4.3.0` locales | `done` (`1,638/1,638` exact key-value pairs across 9 locales, `0` escapes) |

## Wave 2 — Persistence, Config, History & Trashcan

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W2-1` | Plain JSON storage repository (`manifest.json`, `entries/`, `trashcan.json`, `config.json`, `histories/`) + PotDb reader/importer with `SWITCHHOSTS_DATA_DIR` isolation | `v4.3.0:src/main/data/index.ts`, `bde063b2:src-tauri/src/storage/` | `cases.jsonl` read/write + PotDb import parity | `done` (`flutter analyze` 0 issues, atomic I/O + PotDb migration + path-traversal tests pass) |
| `W2-2` | Configs CRUD (`get`/`set`/`update`/`all`) and basic data loading | `src/main/actions/config/*`, `src/main/actions/getBasicData.ts` | `cases.jsonl` diff replay | `done` (`ConfigService` defaults, `systemLocale`, partial patch, `ConfigChangeSet` tests pass) |
| `W2-3` | Hosts list & content CRUD, trashcan move/restore/delete/clear | `src/main/actions/list/*`, `src/main/actions/trashcan/*` | `cases.jsonl` (including `test/main/trashcan.test.ts`) | `done` (all 4 `trashcan.test.ts` scenarios + missing-parent/wasActive pass) |
| `W2-4` | Hosts apply history & post-apply command history (with `history_limit` pruning) | `src/main/actions/hosts/getHistoryList.ts`, `deleteHistory.ts`, `src/main/actions/cmd/*` | `cases.jsonl` diff replay | `done` (`HostsHistoryService` + `CommandHistoryService` pruning/ordering tests pass) |
| `W2-5` | Import / export (local JSON file, remote URL, v3 migration format) | `src/main/actions/migrate/*` | `cases.jsonl` round-trip parity | `done` (v3/v4/v5 import/export, URL fetcher, non-destructive errors pass) |

## Wave 3 — Hosts Aggregation, Remote Refresh, System Apply & HTTP API

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W3-1` | Active hosts aggregation across local, remote, group (`include`), and folder nodes | `src/main/actions/list/getContentOfList.ts`, `src/main/actions/hosts/getContent.ts` | `cases.jsonl` byte-for-byte output diff | `done` (local/remote/group/folder/cycle/dedup tests pass) |
| `W3-2` | System hosts read/write (`append` vs `overwrite` markers), Linux `pkexec` elevation, post-apply shell command | `v4.3.0:src/main/actions/hosts/setSystemHosts.ts`, `bde063b2:src-tauri/src/hosts_apply/elevation.rs`, `v4.3.0:src/main/actions/cmd/tryToRun.ts` | `cases.jsonl` (`setSystemHosts.test.ts`) + isolated temp hosts file test | `done` (`append`/`overwrite`, CRLF, `pkexec` fallback, 200-cap cmd runner pass) |
| `W3-3` | Remote hosts HTTP fetch (with optional proxy config) and interval cron refresh scheduler | `src/main/actions/hosts/refresh.ts`, `src/main/libs/request.ts`, `src/main/libs/cron.ts` | Local mock HTTP server differential tests | `done` (loopback HTTP/proxy/`file://` + `RefreshScheduler` tests pass) |
| `W3-4` | Local HTTP API server on port `50761` (`GET /`, `/remote-test`, `/api/list`, `/api/toggle`, local-only toggle) | `src/main/http/*` | `cases.jsonl` HTTP replay (`test/main/http.test.ts`) | `done` (all `v4.3.0:http.test.ts` routes, toggle, bind-error, stop tests pass) |

## Wave 4 — Desktop Shell, Main UI, Editor & Find

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W4-1` | Main window shell (GTK `FlMethodChannel` window service, `ChangeNotifier` + `InheritedNotifier` state scope), themes (`light`/`dark`/`system`), split layout (resizable left panel, top bar, status bar) | `src/main/main.ts`, `src/renderer/pages/index.tsx`, `TopBar/`, `StatusBar.tsx` | Widget tests + `verify-switchhosts` live screenshot/state | `done` (`flutter analyze` 0 issues, 0 escapes, `w4a-proof` live `app-shell` verified: `97.2 MB` PSS / `52.1 MB` Private_Dirty / `23.8 MB` bundle) |
| `W4-2` | Left panel hosts tree (drag/reorder, toggle switches, folder modes, system hosts item, trashcan drawer) | `src/renderer/components/LeftPanel/`, `List/`, `Tree/`, `SwitchButton.tsx` | Widget tests + `verify-switchhosts` | `done` (shell + tree + folder single/multiple + trashcan widget tests pass, `227/227` 2x randomized) |
| `W4-3` | Hosts editor & read-only viewer (`re_editor` + Wave 1 `hosts_highlight.dart` `spanBuilder`, line numbers, comment toggle, save/apply) | `src/renderer/components/Editor/HostsEditor.tsx`, `HostsViewer.tsx` | Widget tests + `verify-switchhosts` (on-disk write check) | `done` (Wave 1 `tokenizeHostsLine` `spanBuilder` without `re_highlight`, `w4a-proof` live `local-hosts` screenshot + disk apply verified) |
| `W4-4` | Edit Hosts Info modal (local, remote, group transfer selector, folder mode) & write-mode dialog | `EditHostsInfo.tsx`, `Transfer.tsx`, `SetWriteMode.tsx` | Widget tests + `verify-switchhosts` | `done` (`EditHostsInfoDialog`, `HostsTransferSelector`, `SetWriteModeDialog`, `flutter analyze` 0 issues, `w4b-proof-verified` live verified) |
| `W4-5` | Global Find & Replace panel/window + find/replace history | `src/main/ui/find.ts`, `src/renderer/pages/find.tsx`, `src/main/actions/find/*` | Widget tests + `verify-switchhosts` | `done` (`FindReplaceService` + 20-item history + `FindReplaceDialog`, `256/256` randomized tests, live Replace All + auto-refreshing Group preview verified) |

## Wave 5 — Tray, Preferences, History, Import/Export & Full Parity Verification

| Unit | Scope | `v4.3.0` Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W5-1` | Linux system tray (native GTK `libayatana-appindicator3` `FlMethodChannel` service), menu/mini-window toggle, `hide_at_launch`, tray title | `src/main/ui/tray/*`, `src/renderer/pages/tray.tsx` | `verify-switchhosts` live tray + window toggle check | `done` (native `libayatana-appindicator3` `switchhosts/tray` channel + `MethodChannelAppTrayService` + `app_tray_service_test` pass, `--release` compiles cleanly) |
| `W5-2` | Preferences tabs (`General`, `Commands`, `Proxy`, `Advanced`), History drawer, About & Update check | `src/renderer/components/Pref/`, `History.tsx`, `About/`, `UpdateDialog.tsx` | Widget tests + `verify-switchhosts` | `done` (`PreferencesDialog` 4 tabs + backup import/export, `HistoryDrawerDialog`, `SwitchHostsAboutDialog`, `263/263` 2x randomized tests pass) |
| `W5-3` | End-to-end Phase 1 parity sweep across every mapped feature in `verify-switchhosts` | All `v4.3.0` features | 100% `cases.jsonl` + 100% `verify-switchhosts/features/` green | `done` (`w5-phase1-sweep`: `flutter analyze` 0 issues, 0 escapes, `263/263` tests, 4/4 live journeys `app-shell`/`local-hosts`/`groups-and-folders`/`http-api-and-tray` visually verified, `24.7 MB` bundle) |

## Wave 6 — 4-Way Benchmark & Phase 2 Flutter Optimization

| Unit | Scope | Reference | Verification Layer | Status |
| --- | --- | --- | --- | --- |
| `W6-1` | Automated Linux benchmark harness (`PSS/RSS`, cold boot, idle/large-hosts RAM, bundle size) run on `v4.3.0` Electron, `v5.0.0-beta.22` Tauri, and Flutter Phase 1 | `ADR-007` | Reproducible JSON + Markdown report in `port/benchmarks/` | `done` (3-way baseline in `port/benchmarks/REPORT.md`: Idle PSS `430.1 MB` Electron / `283.9 MB` Tauri / `171.3 MB` Flutter P1; Private_Dirty `206.9` / `185.8` / `60.1 MB`; Cold boot `883.2` / `252.4` / `264.2 ms`; 50k `/api/list` `20/20` verified across all 3) |
| `W6-2` | Phase 2 idiomatic Flutter/Dart refactor & optimizations (Effective Dart lint suite, runtime profiling first, `O(N)` find, single-pass normalize, `Isolate.run` offload, `CodeLines` identity check, repaint boundaries, `Content-Length` + cached HTTP API list, `--split-debug-info`) | Profile + `W6-1` baseline | Re-run 100% `cases.jsonl` + `verify-switchhosts` + `W6-1` benchmark | `done` (Effective Dart 0 issues, 0 escapes, `266/266` 2x randomized tests, 4/4 live `w6-phase2-sweep` visually verified; `Private_Dirty` `57.0 MB` idle / `66.5 MB` 50k, `libapp.so` `5.7 MB`, bundle `23.3 MB` / `9.5 MB` gz; 50k find `798ms->46ms` & 50k-hit `>10s->90ms`, dedup `188ms->52ms`, warm `/api/list` `9.36ms->2.90ms`; `lib/src/data/` semantics unchanged) |
