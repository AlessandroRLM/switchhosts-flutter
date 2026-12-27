# SwitchHosts Port Rules

Read this file before starting any unit. Append one concise rule whenever a human review or verification run uncovers a behavioral nuance or correction.

## Standing Port Rules

1. **Oracle before code:** For every headless unit, record `v4.3.0` golden inputs/outputs into `port/oracle/<unit>/cases.jsonl` before implementing the Dart port.
2. **Zero diffs before moving on:** A headless unit is complete only when `dart analyze` reports zero diagnostics and 100% of its `cases.jsonl` replay passes.
3. **Preserve `v4.3.0` behavior in Phase 1:** Do not silently alter edge cases, formatting, or error outputs during Phase 1; record intentional differences here only after explicit user approval.
4. **Never mutate real host files in verification:** Automated tests and `verify-switchhosts` must always run with isolated `SWITCHHOSTS_DATA_DIR` and `SWITCHHOSTS_SYSTEM_HOSTS_PATH`.
5. **Apply both language and framework skills:** Every `.dart` file follows `.agents/skills/dart-best-practices/SKILL.md` and `.agents/skills/flutter-best-practices/SKILL.md`.
6. **Verify live binary, not mocks:** UI feature verification drives the compiled Flutter Linux app and asserts both visible UI state and persisted on-disk side effects.
7. **Benchmark `--release` only:** Never record RAM, cold-boot, or size numbers from Debug JIT runs.

## Unit-Specific Corrections

1. **Minimal dependencies (W4A):** Keep third-party packages limited to `material_ui` and `re_editor`. Use Flutter built-ins (`ChangeNotifier` + `SwitchHostsScope` + `SwitchHostsSelector`, `MethodChannel`) for app state and Linux GTK window/tray integration (`linux/runner/`), and wire `re_editor` `spanBuilder` directly to Wave 1 `tokenizeHostsLine` instead of `re_highlight`.
2. **Race-free atomic writes (W4A):** `atomicWriteString` writes to a unique per-call `.tmp` sibling (`<path>.<pid>.<seq>.tmp`) so concurrent config/content saves never collide on rename while `cleanupTmpFiles()` still sweeps any `.tmp` leftovers.
3. **FakeAsync widget test I/O discipline (W4A):** In `flutter_test` widget tests that touch isolated temp files, use synchronous `existsSync()`/`deleteSync(recursive: true)` inside `addTearDown`, alternate `tester.pump(...)` with `tester.runAsync(...)` when polling async file writes started from UI taps, and set desktop viewport size (`1200x800`, `devicePixelRatio = 1.0`) when exercising toolbar actions.
4. **Nested scrollables & directory listing (W4B):** Set `primary: false` on nested vertical scrollables inside dialogs so they do not share `PrimaryScrollController`; use `listSync(followLinks: false)` for bounded local metadata directories (`histories/`, `.tmp` sweeps) so `flutter_test` FakeAsync never stalls on `Directory.list()` streams.
