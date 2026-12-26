# SwitchHosts verification map

This directory is the maintained source for verifying the user-facing behavior of SwitchHosts Flutter against `v4.3.0`. Read this index before driving the app, then follow the matching feature file.

## Baseline preconditions

- Use a unique `--run-id <id>` per run so `SWITCHHOSTS_DATA_DIR=/tmp/swh-verify-<id>/data` and `SWITCHHOSTS_SYSTEM_HOSTS_PATH=/tmp/swh-verify-<id>/system_hosts` stay isolated.
- Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh launch --run-id <id>`.
- Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh doctor --run-id <id>` and confirm `DOCTOR OK` with `window=mapped` (on Hyprland) and matching binary path.
- Never drive an instance that was not started by this verification run.

## Driving conventions

- Start every recipe from the baseline isolated state unless preconditions specify seed fixtures.
- Prefer stable Flutter `Key(...)` and `Semantics` handles over coordinates or tab order.
- Treat commands as literal; keep quoted labels and flags unchanged.
- Capture both visible screenshots (`screen.png`) and on-disk side effects (`SWITCHHOSTS_DATA_DIR`, `SWITCHHOSTS_SYSTEM_HOSTS_PATH`).
- Run `cleanup --run-id <id>` after every run (even failed runs) and verify `port/evidence/<id>/` survives teardown.

## Proof and skip reporting

- UI proof requires a rendered PNG screenshot (`port/evidence/<id>/<feature>/screen.png`) visually inspected for expected identity and state, plus `drive.log`.
- Mutation proof requires reading back persisted files on disk after the UI action.
- If a feature's preconditions or widgets are not ported yet, report the exact unmet precondition in `Gotchas` — never weaken a journey to make it pass.

## Feature entry contract

Each feature file starts with an H1 title and one summary paragraph, followed by four H2 sections in this order:
1. `Sub-features`
2. `How to get to it (user POV)`
3. `Driving it with control-switchhosts`
4. `Gotchas`

## Features

- [App shell](./app-shell.md) — Linux release launch, two-pane layout, process metrics, and live screenshot capture.
- [Local hosts](./local-hosts.md) — create, edit, toggle, persist, and apply local hosts entries.
- [Groups and folders](./groups-and-folders.md) — folder choice modes (single/multi) and group composition.
- [HTTP API and tray](./http-api-and-tray.md) — local `127.0.0.1:50761` HTTP API endpoints and Linux system tray switching.
