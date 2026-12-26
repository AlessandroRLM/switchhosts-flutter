---
name: verify-switchhosts
description: "Trigger: verify SwitchHosts, run Flutter desktop verification, capture SwitchHosts proof screenshots, check live binary. Drives and verifies the compiled SwitchHosts Linux desktop app."
license: Apache-2.0
metadata:
  author: "AlessandroRLM"
  version: "0.1"
---

# Verify SwitchHosts (Linux Desktop)

Drives the compiled SwitchHosts Flutter Linux desktop app (`flutter_app/build/linux/x64/release/bundle/switchhosts_flutter`) and Flutter Linux `integration_test` journeys with isolated data directories and temp hosts files, capturing PNG screenshots, logs, and `/proc/<pid>/smaps_rollup` metrics.

## Surface & Isolation

- **Primary surface:** Native Linux desktop GUI (`switchhosts_flutter`, Wayland/Hyprland & X11).
- **Secondary surface:** Local HTTP API on `127.0.0.1:50761` (once `W3-4` lands).
- **Isolation:** Every run uses a unique `--run-id <id>`, isolated `SWITCHHOSTS_DATA_DIR=/tmp/swh-verify-<id>/data`, and isolated `SWITCHHOSTS_SYSTEM_HOSTS_PATH=/tmp/swh-verify-<id>/system_hosts`. Never mutate `/etc/hosts` or the user's real SwitchHosts directory. Refuses to double-launch an active `--run-id`.

## Launch

Ensure the Linux release bundle exists (builds automatically if missing) and start an isolated instance:

```bash
.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh launch --run-id <id>
```

Ready means `READY run_id=<id> pid=<pid> window=mapped data_dir=...` (the process is alive, `/proc/<pid>/smaps_rollup` is readable, and on Hyprland `hyprctl clients -j` reports the mapped window).

## Doctor

Run this read-only check before trusting any running instance:

```bash
.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh doctor --run-id <id>
```

Verifies the tracked PID is alive, `/proc/<pid>/exe` matches the built `switchhosts_flutter` binary, isolated scratch files exist, the native window is mapped, and prints current `pss_kb` and `rss_kb`.

## Drive

Read [features/README.md](features/README.md) and the matching feature file first, then run the live Flutter Linux journey:

```bash
.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh drive --run-id <id> --feature app-shell
```

Prefer stable `Key(...)` and `Semantics` handles inside `flutter_app/integration_test/`. Never drive via raw screen coordinates.

## Evidence

Proof artifacts are written to `port/evidence/<run-id>/` (outside `/tmp/swh-verify-<id>/` so cleanup never deletes them):

- `port/evidence/<run-id>/<feature>/screen.png` — PNG captured directly from Flutter's rendered `RenderRepaintBoundary`.
- `port/evidence/<run-id>/<feature>/drive.log` — exact `flutter test -d linux` command output.
- `port/evidence/<run-id>/metrics.json` — captured via `control-switchhosts.sh metrics --run-id <id>` (`pss_kb`, `rss_kb`, `private_dirty_kb`, `bundle_kb`).

Proof standards:
- Exercise real user paths, never internal setters or mocked backends.
- Verify on-disk side effects (`SWITCHHOSTS_DATA_DIR`, `SWITCHHOSTS_SYSTEM_HOSTS_PATH`) alongside visible screenshots.
- Visually inspect captured `screen.png` before marking a UI feature verified.

## Cleanup

Tear down only the PID started by this run and remove `/tmp/swh-verify-<id>/` while preserving `port/evidence/<run-id>/`:

```bash
.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh cleanup --run-id <id>
```

Never kill by process name (`pkill`/`killall`). After cleanup, confirm `port/evidence/<run-id>/` still holds the proof artifacts.

## Helpers

- Executable harness: `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh` (`launch`, `doctor`, `metrics`, `drive`, `cleanup`).
- Feature map: [features/README.md](features/README.md).
