# SwitchHosts `v4.3.0` Behavioral Oracle

Golden input/output traces recorded directly from frozen git tag `v4.3.0` by running [port/tools/record_v430.ts](../tools/record_v430.ts).

## Record Schema (`cases.jsonl`)

One JSON object per line:

```json
{"id":"parse_simple","unit":"W1-2","fn":"parseLine","args":["127.0.0.1 localhost"],"status":"ok","output":{"ip":"127.0.0.1","domains":["localhost"],"comment":""}}
```

Errors record `"status": "error"` with `"error": {"name": "...", "message": "..."}`.

## Re-Recording & Determinism Rule

```bash
bun port/tools/record_v430.ts
bun port/tools/record_v430.ts --unit W1-2
```

Every case runs twice against unmodified `v4.3.0` sources extracted to a temporary directory. Any mismatch between Run 1 and Run 2 aborts recording instead of emitting flaky fixtures.
