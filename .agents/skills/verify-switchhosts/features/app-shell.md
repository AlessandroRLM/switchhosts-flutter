# App shell

App shell launches the compiled SwitchHosts Linux desktop window cleanly from an empty isolated data directory, renders the two-pane layout, and exposes live process memory metrics.

## Sub-features

- `shell-launch` starts the release binary with isolated `SWITCHHOSTS_DATA_DIR` and `SWITCHHOSTS_SYSTEM_HOSTS_PATH`.
- `shell-doctor` confirms PID ownership, binary path, and mapped native Linux window.
- `shell-render` renders the left sidebar (`SwitchHosts`, `System Hosts`) and main content pane.
- `shell-metrics` captures live process `pss_kb`, `rss_kb`, `private_dirty_kb`, and release `bundle_kb`.

## How to get to it (user POV)

- Launch the SwitchHosts desktop application binary on Linux.

## Driving it with control-switchhosts

Preconditions:

- Release bundle exists at `flutter_app/build/linux/x64/release/bundle/switchhosts_flutter` (built automatically by `launch` if missing).
- No active run shares the chosen `--run-id`.

- **Launch isolated app.** Start the release binary. Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh launch --run-id <id>`. Prints `READY run_id=<id> pid=<pid> window=mapped`.
- **Health check.** Verify the running instance. Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh doctor --run-id <id>`. Prints `DOCTOR OK` with `exe=.../switchhosts_flutter`, `window=mapped`, and non-zero `pss_kb` / `rss_kb`.
- **Capture metrics.** Record process memory and bundle size. Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh metrics --run-id <id>`. Writes `port/evidence/<id>/metrics.json`.
- **Drive and screenshot live UI.** Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh drive --run-id <id> --feature app-shell`. Integration test verifies `Key('left_panel')`, `Key('main_panel')`, `SwitchHosts`, `System Hosts`, and `SwitchHosts Flutter Shell Ready`, and writes `port/evidence/<id>/app-shell/screen.png` and `drive.log`.
- **Teardown and proof check.** Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh cleanup --run-id <id>`. Confirms the tracked PID exits, `/tmp/swh-verify-<id>` is removed, and `port/evidence/<id>/app-shell/screen.png` + `metrics.json` still exist.

## Gotchas

- `drive` compiles and runs the Linux `integration_test` target directly, so it opens a brief transient test window separate from the `launch` release process; always run `launch` + `doctor` + `metrics` for true `--release` AOT memory numbers, never from `integration_test` debug/profile runs.
- Visually inspect `port/evidence/<id>/app-shell/screen.png` after capture to confirm font rendering and layout are not blank or clipped.
