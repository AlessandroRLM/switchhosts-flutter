# HTTP API and tray

HTTP API and tray expose quick hosts listing and toggling without focusing the main editor window, via `http://127.0.0.1:50761` and the Linux system tray menu/mini-window.

## Sub-features

- `api-health` returns `Hello SwitchHosts!` on `GET /`.
- `api-list` returns JSON hosts list on `GET /api/list`.
- `api-toggle` toggles a host by `id` on `GET /api/toggle?id=<id>` and applies changes to `SWITCHHOSTS_SYSTEM_HOSTS_PATH`.
- `tray-toggle` hides/restores the main window and toggles hosts from the Linux system tray.

## How to get to it (user POV)

- Enable `HTTP API` in Preferences -> Advanced, then call `http://127.0.0.1:50761/api/list` and `/api/toggle?id=<id>`.
- Click the SwitchHosts Linux system tray icon to open the tray menu or mini-window.

## Driving it with control-switchhosts

Preconditions:

- `W3-4` (HTTP API) and `W5-1` (Linux tray) are implemented at the repository root (`lib/`).
- Isolated instance is launched with `http_api_on: true` and no other process bound to port `50761`.

- **HTTP endpoints.** Query `curl -fsS http://127.0.0.1:50761/`, `/api/list`, and `/api/toggle?id=<id>`. Verify status `200`, response JSON, and updated `SWITCHHOSTS_SYSTEM_HOSTS_PATH`.
- **Tray check.** Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh drive --run-id <id> --feature http-api-and-tray`.
- **Proof.** Capture HTTP transcripts, updated hosts file diff, and `port/evidence/<id>/http-api-and-tray/screen.png`.

## Gotchas

- **Unmet precondition (Wave 0):** HTTP API (`W3-4`) and Linux tray (`W5-1`) are not implemented yet.
- Port `50761` is fixed by `v4.3.0` (`src/common/constants.ts`); only one HTTP-API-enabled instance can bind `127.0.0.1:50761` at a time.
