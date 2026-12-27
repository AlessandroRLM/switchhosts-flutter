# Groups and folders

Groups and folders let a user organize hosts entries into nested folders with single-choice or multi-choice rules, combine multiple entries via a group's `include` list, and preview/apply the combined output.

## Sub-features

- `folder-single` enforces mutually exclusive sibling toggles when `folder_mode == 1` (or inherited default).
- `folder-multi-all` switches all non-single descendant entries when `multi_chose_folder_switch_all` is enabled.
- `group-aggregate` composes read-only combined content from every included entry ID in order.

## How to get to it (user POV)

- Create a folder or group from the Add Hosts modal and configure its choice mode or included entries.
- Toggle entries inside the left panel tree and select a group to inspect its aggregated preview.

## Driving it with control-switchhosts

Preconditions:

- `W3-1`, `W4-2`, and `W4-4` are implemented at the repository root (`lib/`).
- Isolated `SWITCHHOSTS_DATA_DIR` contains seeded local items, a single-choice folder, and a group.

- **Toggle & verify.** Run `.agents/skills/verify-switchhosts/scripts/control-switchhosts.sh drive --run-id <id> --feature groups-and-folders`. Exercises single-choice mutual exclusion and group aggregation preview.
- **Verify side effects.** Confirm `SWITCHHOSTS_SYSTEM_HOSTS_PATH` matches `v4.3.0` aggregation output byte-for-byte.
- **Proof.** Inspect `port/evidence/<id>/groups-and-folders/screen.png` and `drive.log`.

## Gotchas

- **Unmet precondition (Wave 0):** Tree UI and group aggregation (`W3-1`, `W4-2`, `W4-4`) are not implemented yet; `drive --feature groups-and-folders` fails loudly until those units land.
- A group's included members stay aggregated when the group is enabled even if an individual member's own switch is off (verify against `v4.3.0` oracle).
