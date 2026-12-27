#!/usr/bin/env python3
"""Reproducible Linux desktop benchmark harness for SwitchHosts ports (ADR-007).

Measures full process-tree memory (PSS, RSS, Private_Dirty from
/proc/<pid>/smaps_rollup), cold boot time to Hyprland mapped window, large
50k-line dataset footprint + HTTP API latency, and on-disk bundle sizes across:
  1. SwitchHosts v4.3.0 (Electron 39.5.1)
  2. SwitchHosts v5.0.0-beta.22 (Tauri 2, exact 1:1 port of v4.3.0)
  3. Flutter Phase 1 (--release AOT, 1:1 port of v4.3.0)
  4. Flutter Phase 2 (--release AOT, idiomatic + optimized)
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import platform
import shutil
import signal
import statistics
import subprocess
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Callable

REPO_ROOT: Path = Path(__file__).resolve().parents[2]
BENCH_DIR: Path = Path(__file__).resolve().parent
FLUTTER_BUNDLE_DIR: Path = (
    REPO_ROOT / "flutter_app" / "build" / "linux" / "x64" / "release" / "bundle"
)
UPSTREAM_BINS_ROOT: Path = Path("/tmp/swh-bench-bins")
HTTP_API_PORT: int = 50761
LARGE_LINE_COUNT: int = 50_000
LARGE_HOST_COUNT: int = 20


@dataclasses.dataclass(frozen=True)
class TargetSpec:
    """Configuration for one benchmarked SwitchHosts binary."""

    key: str
    label: str
    runtime: str
    command: tuple[str, ...]
    bundle_dir: Path
    storage_format: str
    compressed_archive: Path | None = None
    core_binary_path: Path | None = None
    supports_env_isolation: bool = False


@dataclasses.dataclass(frozen=True)
class ProcessSample:
    """Memory sample for a single OS process from /proc/<pid>/smaps_rollup."""

    pid: int
    comm: str
    pss_kb: int
    rss_kb: int
    private_dirty_kb: int


@dataclasses.dataclass(frozen=True)
class RunSample:
    """Single cold-launch benchmark run result."""

    cold_boot_ms: float
    process_count: int
    pss_kb: int
    rss_kb: int
    private_dirty_kb: int
    processes: list[ProcessSample]
    api_list_count: int | None = None
    api_list_latency_ms: float | None = None


@dataclasses.dataclass(frozen=True)
class ProfileSummary:
    """Aggregated statistics across N cold runs for one dataset profile."""

    runs: int
    cold_boot_median_ms: float
    cold_boot_min_ms: float
    cold_boot_max_ms: float
    pss_median_kb: int
    rss_median_kb: int
    private_dirty_median_kb: int
    process_count_median: int
    api_list_count: int | None
    api_list_latency_median_ms: float | None
    representative_processes: list[dict[str, object]]
    raw_runs: list[dict[str, object]]


@dataclasses.dataclass(frozen=True)
class BundleMetrics:
    """On-disk size metrics for one release target."""

    uncompressed_bytes: int
    compressed_bytes: int
    core_binary_bytes: int | None


def _dir_size_bytes(path: Path) -> int:
    total: int = 0
    for root, _dirs, files in os.walk(path):
        root_path = Path(root)
        for name in files:
            fpath = root_path / name
            try:
                if not fpath.is_symlink():
                    total += fpath.stat().st_size
            except OSError:
                continue
    return total


def _measure_bundle(spec: TargetSpec) -> BundleMetrics:
    uncompressed: int = _dir_size_bytes(spec.bundle_dir)
    if spec.compressed_archive is not None and spec.compressed_archive.is_file():
        compressed: int = spec.compressed_archive.stat().st_size
    else:
        with tempfile.NamedTemporaryFile(suffix=".tar.gz", delete=False) as tmp:
            tmp_path = Path(tmp.name)
        try:
            with tarfile.open(tmp_path, "w:gz") as tar:
                tar.add(spec.bundle_dir, arcname=spec.bundle_dir.name)
            compressed = tmp_path.stat().st_size
        finally:
            tmp_path.unlink(missing_ok=True)

    core_bytes: int | None = None
    if spec.core_binary_path is not None and spec.core_binary_path.is_file():
        core_bytes = spec.core_binary_path.stat().st_size

    return BundleMetrics(
        uncompressed_bytes=uncompressed,
        compressed_bytes=compressed,
        core_binary_bytes=core_bytes,
    )


def _get_process_tree_pids(root_pid: int) -> list[int]:
    seen: list[int] = []
    seen_set: set[int] = set()
    stack: list[int] = [root_pid]
    while stack:
        pid = stack.pop()
        if pid in seen_set:
            continue
        seen_set.add(pid)
        seen.append(pid)
        task_dir = Path(f"/proc/{pid}/task")
        if not task_dir.is_dir():
            continue
        try:
            tids = list(task_dir.iterdir())
        except OSError:
            continue
        for tid_dir in tids:
            children_file = tid_dir / "children"
            try:
                content = children_file.read_text(encoding="utf-8")
            except OSError:
                continue
            for token in content.split():
                try:
                    stack.append(int(token))
                except ValueError:
                    continue
    return seen


def _read_process_sample(pid: int) -> ProcessSample:
    pss_kb: int = 0
    rss_kb: int = 0
    private_dirty_kb: int = 0
    comm: str = "?"
    try:
        comm = Path(f"/proc/{pid}/comm").read_text(encoding="utf-8").strip()
    except OSError:
        pass
    try:
        for line in Path(f"/proc/{pid}/smaps_rollup").read_text(
            encoding="utf-8"
        ).splitlines():
            if line.startswith("Pss:"):
                pss_kb = int(line.split()[1])
            elif line.startswith("Rss:"):
                rss_kb = int(line.split()[1])
            elif line.startswith("Private_Dirty:"):
                private_dirty_kb = int(line.split()[1])
    except OSError:
        pass
    return ProcessSample(
        pid=pid,
        comm=comm,
        pss_kb=pss_kb,
        rss_kb=rss_kb,
        private_dirty_kb=private_dirty_kb,
    )


def _hyprland_mapped_pids() -> set[int]:
    try:
        raw = subprocess.check_output(
            ["hyprctl", "clients", "-j"],
            text=True,
            stderr=subprocess.DEVNULL,
        )
        clients = json.loads(raw)
        if not isinstance(clients, list):
            return set()
        out: set[int] = set()
        for client in clients:
            if isinstance(client, dict):
                pid = client.get("pid")
                if isinstance(pid, int):
                    out.add(pid)
        return out
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return set()


def _generate_large_hosts_content(line_count: int) -> str:
    lines: list[str] = ["# Large benchmark hosts profile"]
    for idx in range(1, line_count):
        octet3 = (idx // 250) % 250
        octet4 = (idx % 250) + 1
        lines.append(f"0.0.{octet3}.{octet4} bench-{idx:05d}.example.invalid")
    return "\n".join(lines) + "\n"


def _seed_v5_json_dir(data_dir: Path, large: bool) -> None:
    entries_dir = data_dir / "entries"
    internal_dir = data_dir / "internal"
    histories_dir = internal_dir / "histories"
    entries_dir.mkdir(parents=True, exist_ok=True)
    histories_dir.mkdir(parents=True, exist_ok=True)

    root_items: list[dict[str, object]] = []
    if not large:
        root_items.append({"id": "local_1", "title": "Bench Local", "on": False})
        (entries_dir / "local_1.hosts").write_text(
            "127.0.0.1 bench.local\n127.0.0.2 api.bench.local\n",
            encoding="utf-8",
        )
    else:
        large_content = _generate_large_hosts_content(LARGE_LINE_COUNT)
        for idx in range(1, LARGE_HOST_COUNT + 1):
            host_id = f"bench_{idx:02d}"
            title = "Large 50k Hosts" if idx == 1 else f"Profile {idx:02d}"
            root_items.append({"id": host_id, "title": title, "on": False})
            body = (
                large_content
                if idx == 1
                else f"127.0.0.{idx} service-{idx:02d}.bench.local\n"
            )
            (entries_dir / f"{host_id}.hosts").write_text(body, encoding="utf-8")

    manifest: dict[str, object] = {
        "format": "switchhosts.manifest",
        "schemaVersion": 1,
        "version": [4, 3, 0, 6137],
        "root": root_items,
    }
    (data_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8"
    )
    (data_dir / "trashcan.json").write_text(
        json.dumps(
            {
                "format": "switchhosts.trashcan",
                "schemaVersion": 1,
                "items": [],
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    config: dict[str, object] = {
        "format": "switchhosts.config",
        "schemaVersion": 1,
        "left_panel_show": True,
        "left_panel_width": 270,
        "use_system_window_frame": False,
        "write_mode": "append",
        "history_limit": 50,
        "locale": "en",
        "theme": "light",
        "choice_mode": 2,
        "show_title_on_tray": False,
        "hide_at_launch": False,
        "send_usage_data": False,
        "cmd_after_hosts_apply": "",
        "remove_duplicate_records": False,
        "hide_dock_icon": False,
        "use_proxy": False,
        "proxy_protocol": "http",
        "proxy_host": "",
        "proxy_port": 0,
        "http_api_on": large,
        "http_api_only_local": True,
        "tray_mini_window": True,
        "multi_chose_folder_switch_all": False,
        "auto_download_update": False,
        "env": "PROD",
    }
    (internal_dir / "config.json").write_text(
        json.dumps(config, indent=2), encoding="utf-8"
    )


def _seed_potdb_dir(data_dir: Path, large: bool) -> None:
    list_dir = data_dir / "data" / "list"
    hosts_col_dir = data_dir / "data" / "collection" / "hosts"
    cfg_dir = data_dir / "config" / "dict"
    list_dir.mkdir(parents=True, exist_ok=True)
    hosts_col_dir.mkdir(parents=True, exist_ok=True)
    cfg_dir.mkdir(parents=True, exist_ok=True)

    tree_items: list[dict[str, object]] = []
    if not large:
        tree_items.append({"id": "local_1", "title": "Bench Local", "on": False})
        (hosts_col_dir / "local_1.json").write_text(
            json.dumps(
                {
                    "id": "local_1",
                    "content": "127.0.0.1 bench.local\n127.0.0.2 api.bench.local\n",
                }
            ),
            encoding="utf-8",
        )
    else:
        large_content = _generate_large_hosts_content(LARGE_LINE_COUNT)
        for idx in range(1, LARGE_HOST_COUNT + 1):
            host_id = f"bench_{idx:02d}"
            title = "Large 50k Hosts" if idx == 1 else f"Profile {idx:02d}"
            tree_items.append({"id": host_id, "title": title, "on": False})
            body = (
                large_content
                if idx == 1
                else f"127.0.0.{idx} service-{idx:02d}.bench.local\n"
            )
            (hosts_col_dir / f"{host_id}.json").write_text(
                json.dumps({"id": host_id, "content": body}),
                encoding="utf-8",
            )

    (list_dir / "tree.json").write_text(
        json.dumps(tree_items), encoding="utf-8"
    )
    (list_dir / "trashcan.json").write_text("[]", encoding="utf-8")
    (cfg_dir / "cfg.json").write_text(
        json.dumps(
            {
                "left_panel_show": True,
                "left_panel_width": 270,
                "write_mode": "append",
                "history_limit": 50,
                "locale": "en",
                "theme": "light",
                "choice_mode": 2,
                "show_title_on_tray": False,
                "hide_at_launch": False,
                "send_usage_data": False,
                "http_api_on": large,
                "http_api_only_local": True,
                "auto_download_update": False,
            }
        ),
        encoding="utf-8",
    )


SEEDERS: dict[str, Callable[[Path, bool], None]] = {
    "potdb": _seed_potdb_dir,
    "v5json": _seed_v5_json_dir,
}


def _probe_http_api_list(timeout_s: float = 4.0) -> tuple[int | None, float | None]:
    deadline = time.monotonic() + timeout_s
    url = f"http://127.0.0.1:{HTTP_API_PORT}/api/list"
    while time.monotonic() < deadline:
        t0 = time.monotonic()
        try:
            with urllib.request.urlopen(url, timeout=1.0) as resp:
                if resp.status == 200:
                    payload = json.loads(resp.read().decode("utf-8"))
                    elapsed_ms = (time.monotonic() - t0) * 1000.0
                    if isinstance(payload, dict) and isinstance(
                        payload.get("data"), list
                    ):
                        return len(payload["data"]), elapsed_ms
        except (OSError, urllib.error.URLError, json.JSONDecodeError):
            time.sleep(0.1)
    return None, None


def _run_single_trial(
    spec: TargetSpec,
    *,
    large: bool,
    settle_seconds: float,
) -> RunSample:
    tmp_home = Path(tempfile.mkdtemp(prefix=f"swh_bench_{spec.key}_"))
    data_dir = tmp_home / ".SwitchHosts"
    data_dir.mkdir(parents=True, exist_ok=True)

    seeder = SEEDERS[spec.storage_format]
    seeder(data_dir, large)

    env: dict[str, str] = os.environ.copy()
    env["HOME"] = str(tmp_home)
    env["XDG_CONFIG_HOME"] = str(tmp_home / ".config")
    env["XDG_DATA_HOME"] = str(tmp_home / ".local" / "share")
    env["XDG_CACHE_HOME"] = str(tmp_home / ".cache")
    if spec.supports_env_isolation:
        temp_hosts = tmp_home / "system_hosts"
        temp_hosts.write_text("127.0.0.1 localhost\n", encoding="utf-8")
        env["SWITCHHOSTS_DATA_DIR"] = str(data_dir)
        env["SWITCHHOSTS_SYSTEM_HOSTS_PATH"] = str(temp_hosts)

    proc: subprocess.Popen[bytes] | None = None
    try:
        t0 = time.monotonic()
        proc = subprocess.Popen(
            list(spec.command),
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )

        mapped_ms: float | None = None
        wait_deadline = t0 + 15.0
        while time.monotonic() < wait_deadline:
            if proc.poll() is not None:
                raise RuntimeError(
                    f"{spec.key} exited prematurely with code {proc.returncode}"
                )
            tree_pids = set(_get_process_tree_pids(proc.pid))
            mapped = _hyprland_mapped_pids()
            if tree_pids & mapped:
                mapped_ms = (time.monotonic() - t0) * 1000.0
                break
            time.sleep(0.02)

        if mapped_ms is None:
            raise RuntimeError(f"{spec.key} did not map a window within 15s")

        api_count: int | None = None
        api_latency_ms: float | None = None
        if large:
            api_count, api_latency_ms = _probe_http_api_list(timeout_s=5.0)

        time.sleep(settle_seconds)

        pids = _get_process_tree_pids(proc.pid)
        samples: list[ProcessSample] = [_read_process_sample(pid) for pid in pids]
        samples.sort(key=lambda s: s.pss_kb, reverse=True)

        return RunSample(
            cold_boot_ms=round(mapped_ms, 1),
            process_count=len(samples),
            pss_kb=sum(s.pss_kb for s in samples),
            rss_kb=sum(s.rss_kb for s in samples),
            private_dirty_kb=sum(s.private_dirty_kb for s in samples),
            processes=samples,
            api_list_count=api_count,
            api_list_latency_ms=(
                round(api_latency_ms, 2) if api_latency_ms is not None else None
            ),
        )
    finally:
        if proc is not None:
            try:
                os.killpg(proc.pid, signal.SIGTERM)
                proc.wait(timeout=3.0)
            except (OSError, subprocess.TimeoutExpired):
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                    proc.wait(timeout=2.0)
                except (OSError, subprocess.TimeoutExpired):
                    pass
        shutil.rmtree(tmp_home, ignore_errors=True)
        time.sleep(0.4)


def _summarize_profile(runs: list[RunSample]) -> ProfileSummary:
    boots = [r.cold_boot_ms for r in runs]
    pss_vals = [r.pss_kb for r in runs]
    rss_vals = [r.rss_kb for r in runs]
    pd_vals = [r.private_dirty_kb for r in runs]
    proc_counts = [r.process_count for r in runs]
    api_latencies = [
        r.api_list_latency_ms for r in runs if r.api_list_latency_ms is not None
    ]
    api_counts = [r.api_list_count for r in runs if r.api_list_count is not None]

    median_pss = int(statistics.median(pss_vals))
    rep_run = min(runs, key=lambda r: abs(r.pss_kb - median_pss))

    return ProfileSummary(
        runs=len(runs),
        cold_boot_median_ms=round(float(statistics.median(boots)), 1),
        cold_boot_min_ms=round(min(boots), 1),
        cold_boot_max_ms=round(max(boots), 1),
        pss_median_kb=median_pss,
        rss_median_kb=int(statistics.median(rss_vals)),
        private_dirty_median_kb=int(statistics.median(pd_vals)),
        process_count_median=int(statistics.median(proc_counts)),
        api_list_count=api_counts[-1] if api_counts else None,
        api_list_latency_median_ms=(
            round(float(statistics.median(api_latencies)), 2)
            if api_latencies
            else None
        ),
        representative_processes=[
            dataclasses.asdict(p) for p in rep_run.processes
        ],
        raw_runs=[
            {
                "cold_boot_ms": r.cold_boot_ms,
                "process_count": r.process_count,
                "pss_kb": r.pss_kb,
                "rss_kb": r.rss_kb,
                "private_dirty_kb": r.private_dirty_kb,
                "api_list_count": r.api_list_count,
                "api_list_latency_ms": r.api_list_latency_ms,
            }
            for r in runs
        ],
    )


def _build_target_catalog() -> dict[str, TargetSpec]:
    v430_dir = UPSTREAM_BINS_ROOT / "v430"
    v5b22_dir = UPSTREAM_BINS_ROOT / "v5beta22"
    return {
        "electron": TargetSpec(
            key="electron",
            label="SwitchHosts v4.3.0 (Electron)",
            runtime="Electron 39.5.1 + React 19 + PotDb",
            command=(str(v430_dir / "squashfs-root" / "switchhosts"), "--no-sandbox"),
            bundle_dir=v430_dir / "squashfs-root",
            storage_format="potdb",
            compressed_archive=v430_dir / "SwitchHosts-v4.3.0.6139-linux-x86_64.AppImage",
            core_binary_path=v430_dir / "squashfs-root" / "switchhosts",
        ),
        "tauri": TargetSpec(
            key="tauri",
            label="SwitchHosts v5.0.0-beta.22 (Tauri 2)",
            runtime="Tauri 2 + WebKitGTK 4.1 + React 19 (1:1 port of v4.3.0)",
            command=(str(v5b22_dir / "squashfs-root" / "AppRun"),),
            bundle_dir=v5b22_dir / "squashfs-root",
            storage_format="v5json",
            compressed_archive=v5b22_dir / "SwitchHosts-5.0.0-beta.22-linux-amd64.AppImage",
            core_binary_path=v5b22_dir / "squashfs-root" / "usr" / "bin" / "switchhosts",
        ),
        "flutter-p1": TargetSpec(
            key="flutter-p1",
            label="SwitchHosts Flutter Phase 1",
            runtime="Flutter 3.50.4 / Dart 3.14.4 AOT (--release, 1:1 port of v4.3.0)",
            command=(str(FLUTTER_BUNDLE_DIR / "switchhosts_flutter"),),
            bundle_dir=FLUTTER_BUNDLE_DIR,
            storage_format="v5json",
            core_binary_path=FLUTTER_BUNDLE_DIR / "lib" / "libapp.so",
            supports_env_isolation=True,
        ),
        "flutter-p2": TargetSpec(
            key="flutter-p2",
            label="SwitchHosts Flutter Phase 2",
            runtime="Flutter 3.50.4 / Dart 3.14.4 AOT (--release, idiomatic + optimized)",
            command=(str(FLUTTER_BUNDLE_DIR / "switchhosts_flutter"),),
            bundle_dir=FLUTTER_BUNDLE_DIR,
            storage_format="v5json",
            core_binary_path=FLUTTER_BUNDLE_DIR / "lib" / "libapp.so",
            supports_env_isolation=True,
        ),
    }


def _fmt_mb_from_kb(kb: int) -> str:
    return f"{kb / 1024.0:.1f} MB"


def _fmt_mb_from_bytes(size_bytes: int) -> str:
    return f"{size_bytes / (1024.0 * 1024.0):.1f} MB"


def _render_markdown_report(payload: dict[str, object]) -> str:
    host = payload["host"]
    targets = payload["targets"]
    assert isinstance(host, dict)
    assert isinstance(targets, list)

    lines: list[str] = [
        "# SwitchHosts Linux Desktop Benchmark Report",
        "",
        "Measured on identical Linux `x86_64` hardware and seeded datasets (`ADR-007`).",
        "All memory figures sum `/proc/<pid>/smaps_rollup` across the **entire process tree**",
        "(including Chromium GPU/renderer/utility processes for Electron and `WebKitWebProcess` / `WebKitNetworkProcess` for Tauri).",
        "",
        f"- **Host:** `{host['os']}` · kernel `{host['kernel']}` · CPU `{host['cpu']}`",
        f"- **Measured at:** `{payload['timestamp_utc']}`",
        f"- **Methodology:** Cold launch to Hyprland mapped window (`N={payload['idle_runs']}` idle runs, `N={payload['large_runs']}` 50k-line runs, `{payload['settle_seconds']}s` post-map settle).",
        "",
        "## Idle Profile (1 Local Host, Steady State)",
        "",
        "| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | Total RSS |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]

    for entry in targets:
        assert isinstance(entry, dict)
        idle = entry["idle"]
        assert isinstance(idle, dict)
        lines.append(
            f"| {entry['label']} | {idle['process_count_median']} | "
            f"{idle['cold_boot_median_ms']} ms | "
            f"{_fmt_mb_from_kb(int(idle['pss_median_kb']))} | "
            f"{_fmt_mb_from_kb(int(idle['private_dirty_median_kb']))} | "
            f"{_fmt_mb_from_kb(int(idle['rss_median_kb']))} |"
        )

    lines.extend([
        "",
        "## Large Dataset Profile (20 Hosts incl. 50,000-Line Entry + Local HTTP API)",
        "",
        "| Target | Processes | Cold Boot (median) | Total PSS | Total Private_Dirty | `/api/list` Verified |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ])

    for entry in targets:
        assert isinstance(entry, dict)
        large = entry["large_50k"]
        assert isinstance(large, dict)
        api_cell = (
            f"{large['api_list_count']} hosts ({large['api_list_latency_median_ms']} ms)"
            if large["api_list_count"] is not None
            else "n/a"
        )
        lines.append(
            f"| {entry['label']} | {large['process_count_median']} | "
            f"{large['cold_boot_median_ms']} ms | "
            f"{_fmt_mb_from_kb(int(large['pss_median_kb']))} | "
            f"{_fmt_mb_from_kb(int(large['private_dirty_median_kb']))} | "
            f"{api_cell} |"
        )

    lines.extend([
        "",
        "## On-Disk Footprint",
        "",
        "| Target | Extracted Bundle | Compressed Dist | Core Binary / `libapp.so` |",
        "| --- | ---: | ---: | ---: |",
    ])

    for entry in targets:
        assert isinstance(entry, dict)
        bundle = entry["bundle"]
        assert isinstance(bundle, dict)
        core = (
            _fmt_mb_from_bytes(int(bundle["core_binary_bytes"]))
            if bundle["core_binary_bytes"] is not None
            else "n/a"
        )
        lines.append(
            f"| {entry['label']} | "
            f"{_fmt_mb_from_bytes(int(bundle['uncompressed_bytes']))} | "
            f"{_fmt_mb_from_bytes(int(bundle['compressed_bytes']))} | "
            f"{core} |"
        )

    lines.extend([
        "",
        "> **Fairness note on Tauri on-disk size:** The Tauri Linux AppImage bundles WebKitGTK/GTK libraries (`236.2 MB` extracted / `73.5 MB` compressed), while the `.deb`/`.rpm` system-WebKitGTK binary (`usr/bin/switchhosts`) is `8.8 MB` on disk and dynamically links the host's WebKitGTK runtime.",
        "",
        "## Representative Idle Process Trees",
        "",
    ])

    for entry in targets:
        assert isinstance(entry, dict)
        idle = entry["idle"]
        assert isinstance(idle, dict)
        procs = idle["representative_processes"]
        assert isinstance(procs, list)
        parts: list[str] = [
            f"`{p['comm']}` ({_fmt_mb_from_kb(int(p['pss_kb']))} PSS / {_fmt_mb_from_kb(int(p['private_dirty_kb']))} Private_Dirty)"
            for p in procs
            if isinstance(p, dict)
        ]
        lines.append(f"- **{entry['label']}:** " + ", ".join(parts))

    lines.append("")
    return "\n".join(lines)


def _read_cpu_model() -> str:
    try:
        for line in Path("/proc/cpuinfo").read_text(encoding="utf-8").splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return platform.processor() or "unknown"


def main() -> int:
    parser = argparse.ArgumentParser(description="Run SwitchHosts Linux benchmarks.")
    parser.add_argument(
        "--targets",
        default="electron,tauri,flutter-p1",
        help="Comma-separated target keys (electron,tauri,flutter-p1,flutter-p2).",
    )
    parser.add_argument("--idle-runs", type=int, default=5)
    parser.add_argument("--large-runs", type=int, default=3)
    parser.add_argument("--settle-seconds", type=float, default=3.0)
    parser.add_argument(
        "--json-out",
        type=Path,
        default=BENCH_DIR / "results.json",
    )
    parser.add_argument(
        "--md-out",
        type=Path,
        default=BENCH_DIR / "REPORT.md",
    )
    parser.add_argument(
        "--merge-existing",
        action="store_true",
        help="Merge/replace evaluated targets into existing --json-out.",
    )
    args = parser.parse_args()

    catalog = _build_target_catalog()
    requested_keys: list[str] = [
        k.strip() for k in str(args.targets).split(",") if k.strip()
    ]
    for key in requested_keys:
        if key not in catalog:
            raise SystemExit(f"Unknown target key: {key}")

    existing_by_key: dict[str, dict[str, object]] = {}
    if args.merge_existing and args.json_out.is_file():
        prev = json.loads(args.json_out.read_text(encoding="utf-8"))
        for item in prev.get("targets", []):
            if isinstance(item, dict) and isinstance(item.get("key"), str):
                existing_by_key[item["key"]] = item

    for key in requested_keys:
        spec = catalog[key]
        print(f"=== Benchmarking {spec.label} ===", flush=True)
        bundle = _measure_bundle(spec)
        idle_samples: list[RunSample] = []
        for idx in range(1, args.idle_runs + 1):
            sample = _run_single_trial(
                spec, large=False, settle_seconds=args.settle_seconds
            )
            idle_samples.append(sample)
            print(
                f"  [idle {idx}/{args.idle_runs}] boot={sample.cold_boot_ms}ms "
                f"procs={sample.process_count} pss={_fmt_mb_from_kb(sample.pss_kb)} "
                f"pd={_fmt_mb_from_kb(sample.private_dirty_kb)}",
                flush=True,
            )

        large_samples: list[RunSample] = []
        for idx in range(1, args.large_runs + 1):
            sample = _run_single_trial(
                spec, large=True, settle_seconds=args.settle_seconds
            )
            large_samples.append(sample)
            print(
                f"  [50k  {idx}/{args.large_runs}] boot={sample.cold_boot_ms}ms "
                f"procs={sample.process_count} pss={_fmt_mb_from_kb(sample.pss_kb)} "
                f"pd={_fmt_mb_from_kb(sample.private_dirty_kb)} "
                f"api_hosts={sample.api_list_count} ({sample.api_list_latency_ms}ms)",
                flush=True,
            )

        existing_by_key[key] = {
            "key": spec.key,
            "label": spec.label,
            "runtime": spec.runtime,
            "bundle": dataclasses.asdict(bundle),
            "idle": dataclasses.asdict(_summarize_profile(idle_samples)),
            "large_50k": dataclasses.asdict(_summarize_profile(large_samples)),
        }

    ordered_keys = ["electron", "tauri", "flutter-p1", "flutter-p2"]
    ordered_targets: list[dict[str, object]] = [
        existing_by_key[k] for k in ordered_keys if k in existing_by_key
    ]

    payload: dict[str, object] = {
        "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "host": {
            "os": f"{platform.system()} {platform.machine()}",
            "kernel": platform.release(),
            "cpu": _read_cpu_model(),
        },
        "idle_runs": args.idle_runs,
        "large_runs": args.large_runs,
        "settle_seconds": args.settle_seconds,
        "targets": ordered_targets,
    }

    args.json_out.parent.mkdir(parents=True, exist_ok=True)
    args.json_out.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    args.md_out.write_text(_render_markdown_report(payload), encoding="utf-8")
    print(f"Wrote {args.json_out} and {args.md_out}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
