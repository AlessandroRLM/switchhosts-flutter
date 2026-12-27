# Local hosts

Local hosts lets a user create a local hosts entry, edit its rules in the editor, toggle it on and off, and verify the aggregated result is written to the isolated system hosts target and persisted across restarts.

## Sub-features

- `local-create` creates a new local hosts item from the add button and persists it to disk.
- `local-edit` edits hosts content with syntax highlighting and comment toggling.
- `local-toggle` switches a local hosts entry on and writes active rules to `SWITCHHOSTS_SYSTEM_HOSTS_PATH`.
- `local-persist` reloads the saved title, content, and toggle state after relaunch.

## How to get to it (user POV)

- Click the add (`+`) button in the top bar or left panel to open the Add Hosts modal.
- Select a local hosts entry in the left panel to edit its content in the main editor.
- Click the toggle switch on the entry row in the left panel.

## Driving it with control-switchhosts

Preconditions:

- `W4-2`, `W4-3`, and `W4-4` are implemented at the repository root (`lib/`).
- Isolated `SWITCHHOSTS_DATA_DIR` and `SWITCHHOSTS_SYSTEM_HOSTS_PATH` are initialized by `launch`.

- **Create & edit entry.** Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh drive --run-id <id> --feature local-hosts`. Creates `Dev Local`, types `127.0.0.1 dev.local`, and toggles it on.
- **Verify side effects.** Read `SWITCHHOSTS_SYSTEM_HOSTS_PATH` and `SWITCHHOSTS_DATA_DIR` on disk; confirm `127.0.0.1 dev.local` is written inside SwitchHosts managed markers.
- **Proof.** Inspect `port/evidence/<id>/local-hosts/screen.png` showing `Dev Local` enabled and `dev.local` rendered in the editor.

## Gotchas

- **Unmet precondition (Wave 0):** Local hosts UI and storage (`W2-1`–`W4-4`) are not implemented yet; `drive --feature local-hosts` fails loudly until those units land. Do not weaken or mock this journey.
- Never run against real `/etc/hosts`; always verify `SWITCHHOSTS_SYSTEM_HOSTS_PATH` points inside `/tmp/swh-verify-<id>/`.
