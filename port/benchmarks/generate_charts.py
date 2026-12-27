#!/usr/bin/env python3
"""Generate Flutter-branded editorial SVG and PNG charts from benchmark data."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path
from xml.sax.saxutils import escape

BENCH_DIR: Path = Path(__file__).resolve().parent
RESULTS_PATH: Path = BENCH_DIR / "results.json"
CHARTS_DIR: Path = BENCH_DIR / "charts"

# Flutter editorial light palette (all text/mark contrasts verified >= 4.5:1 / 3:1)
PAPER: str = "#f8fafc"
PAPER_2: str = "#f1f5f9"
INK: str = "#0f172a"
MUTED: str = "#475569"
SOFT: str = "#64748b"
RULE: str = "rgba(15,23,42,0.10)"
RULE_AXIS: str = "rgba(15,23,42,0.28)"
CONNECTOR: str = "rgba(15,23,42,0.55)"
ACCENT: str = "#0553b1"  # Flutter deep blue (7.04:1 on #f8fafc)
ACCENT_FILL: str = "#dbeafe"  # Flutter sky tint
ACCENT_SECONDARY: str = "#027dfd"  # Flutter bright blue
MUTED_FILL: str = "#e2e8f0"
MUTED_STROKE: str = "#64748b"
PRIVATE_FILL: str = "#cbd5e1"
PRIVATE_STROKE: str = "#475569"

FONT_SANS: str = (
    "'Adwaita Sans', 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
)
FONT_MONO: str = "'Adwaita Mono', ui-monospace, 'SFMono-Regular', Menlo, monospace"


def _load_targets() -> dict[str, dict[str, object]]:
    payload = json.loads(RESULTS_PATH.read_text(encoding="utf-8"))
    targets = payload["targets"]
    assert isinstance(targets, list)
    out: dict[str, dict[str, object]] = {}
    for entry in targets:
        assert isinstance(entry, dict)
        key = str(entry["key"])
        out[key] = entry
    return out


def _kb_to_mb(kb: float) -> float:
    return kb / 1024.0


def _bytes_to_mb(size_bytes: float) -> float:
    return size_bytes / (1024.0 * 1024.0)


def _svg_header(
    slug: str,
    width: int,
    height: int,
    title: str,
    desc: str,
) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" '
        f'width="{width}" height="{height}" role="img" '
        f'aria-labelledby="{slug}-title {slug}-desc">\n'
        f'  <title id="{slug}-title">{escape(title)}</title>\n'
        f'  <desc id="{slug}-desc">{escape(desc)}</desc>\n'
        f'  <rect x="0" y="0" width="{width}" height="{height}" rx="8" '
        f'fill="{PAPER}" stroke="{RULE}" stroke-width="1"/>\n'
    )


def _build_memory_chart(targets: dict[str, dict[str, object]]) -> str:
    width, height = 1000, 520
    rows: list[tuple[str, str, float, float, bool]] = []
    specs: list[tuple[str, str, str, bool]] = [
        ("electron", "Electron v4.3.0", "8 processes", False),
        ("tauri", "Tauri 2 v5.0.0-beta.22", "3 processes (incl. WebKitGTK)", False),
        ("flutter-p1", "Flutter Phase 1 (1:1)", "1 process · AOT release", False),
        ("flutter-p2", "Flutter Phase 2 (Opt)", "1 process · AOT + split-debug", True),
    ]
    for key, label, sub, is_focal in specs:
        idle = targets[key]["idle"]
        assert isinstance(idle, dict)
        pss = _kb_to_mb(float(idle["pss_median_kb"]))
        pd = _kb_to_mb(float(idle["private_dirty_median_kb"]))
        rows.append((label, sub, pss, pd, is_focal))

    x_left = 248
    x_right = 884
    plot_w = x_right - x_left
    domain_max = 460.0

    def x_for(mb: float) -> int:
        return round(x_left + (mb / domain_max) * plot_w)

    parts: list[str] = [
        _svg_header(
            slug="memory-footprint",
            width=width,
            height=height,
            title="SwitchHosts Idle RAM Across Full Process Tree",
            desc=(
                "Horizontal grouped bar chart comparing Total PSS and Private_Dirty "
                "memory across Electron v4.3.0, Tauri 2 v5.0.0-beta.22, Flutter Phase 1, "
                "and Flutter Phase 2 on Linux x86_64."
            ),
        ),
        # Eyebrow & Title
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'FULL PROCESS-TREE MEMORY · LINUX X86_64</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">Idle RAM across all spawned processes</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">Sum of /proc/&lt;pid&gt;/smaps_rollup (N=5 median, 3.0s settle · lower is better)</text>\n',
        # Focal callout pill top-right
        f'  <rect x="692" y="28" width="272" height="48" rx="6" '
        f'fill="{ACCENT_FILL}" stroke="{ACCENT}" stroke-width="1"/>\n',
        f'  <text x="708" y="49" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="700">-72% Private_Dirty vs Electron</text>\n',
        f'  <text x="708" y="66" fill="{INK}" font-family="{FONT_MONO}" '
        f'font-size="11">-69% Private_Dirty vs Tauri 2</text>\n',
    ]

    # Gridlines & axis
    y_top = 116
    y_bottom = 428
    ticks = [0, 100, 200, 300, 400]
    for tick in ticks:
        tx = x_for(float(tick))
        stroke = RULE_AXIS if tick == 0 else RULE
        sw = "1.2" if tick == 0 else "1"
        parts.append(
            f'  <line x1="{tx}" y1="{y_top}" x2="{tx}" y2="{y_bottom}" '
            f'stroke="{stroke}" stroke-width="{sw}"/>\n'
        )
        parts.append(
            f'  <text x="{tx}" y="{y_bottom + 20}" fill="{SOFT}" '
            f'font-family="{FONT_MONO}" font-size="11" text-anchor="middle">'
            f'{tick} MB</text>\n'
        )

    row_starts = [132, 208, 284, 360]
    bar_h = 22
    bar_gap = 6
    for (label, sub, pss, pd, is_focal), ry in zip(rows, row_starts):
        # Row highlight band for focal
        if is_focal:
            parts.append(
                f'  <rect x="24" y="{ry - 10}" width="{width - 48}" height="68" '
                f'rx="6" fill="rgba(5,83,177,0.05)" stroke="rgba(5,83,177,0.18)" '
                f'stroke-width="1"/>\n'
            )

        # Row labels
        label_color = ACCENT if is_focal else INK
        parts.append(
            f'  <text x="{x_left - 16}" y="{ry + 20}" fill="{label_color}" '
            f'font-family="{FONT_SANS}" font-size="14" font-weight="700" '
            f'text-anchor="end">{escape(label)}</text>\n'
        )
        parts.append(
            f'  <text x="{x_left - 16}" y="{ry + 38}" fill="{SOFT}" '
            f'font-family="{FONT_MONO}" font-size="10.5" '
            f'text-anchor="end">{escape(sub)}</text>\n'
        )

        # Upper bar: Total PSS
        pss_w = max(2, x_for(pss) - x_left)
        pss_fill = ACCENT_FILL if is_focal else MUTED_FILL
        pss_stroke = ACCENT if is_focal else MUTED_STROKE
        parts.append(
            f'  <rect x="{x_left}" y="{ry}" width="{pss_w}" height="{bar_h}" '
            f'rx="3" fill="{pss_fill}" stroke="{pss_stroke}" stroke-width="1.2"/>\n'
        )
        parts.append(
            f'  <text x="{x_left + pss_w + 8}" y="{ry + 15}" '
            f'fill="{ACCENT if is_focal else MUTED}" font-family="{FONT_MONO}" '
            f'font-size="11.5" font-weight="600">{pss:.1f} MB PSS</text>\n'
        )

        # Lower bar: Private_Dirty
        pd_y = ry + bar_h + bar_gap
        pd_w = max(2, x_for(pd) - x_left)
        pd_fill = ACCENT if is_focal else PRIVATE_FILL
        pd_stroke = INK if is_focal else PRIVATE_STROKE
        parts.append(
            f'  <rect x="{x_left}" y="{pd_y}" width="{pd_w}" height="{bar_h}" '
            f'rx="3" fill="{pd_fill}" stroke="{pd_stroke}" stroke-width="1.2"/>\n'
        )
        parts.append(
            f'  <text x="{x_left + pd_w + 8}" y="{pd_y + 15}" '
            f'fill="{ACCENT if is_focal else INK}" font-family="{FONT_MONO}" '
            f'font-size="11.5" font-weight="700">{pd:.1f} MB Private_Dirty</text>\n'
        )

    # Bottom legend strip
    parts.extend([
        f'  <line x1="36" y1="466" x2="{width - 36}" y2="466" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="36" y="482" width="14" height="12" rx="2" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n',
        f'  <text x="58" y="492" fill="{MUTED}" font-family="{FONT_SANS}" font-size="12">Total PSS (proportional shared + private)</text>\n',
        f'  <rect x="320" y="482" width="14" height="12" rx="2" fill="{PRIVATE_FILL}" stroke="{PRIVATE_STROKE}" stroke-width="1"/>\n',
        f'  <text x="342" y="492" fill="{MUTED}" font-family="{FONT_SANS}" font-size="12">Private_Dirty (unique unshared RAM)</text>\n',
        f'  <rect x="590" y="482" width="14" height="12" rx="2" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n',
        f'  <text x="612" y="492" fill="{ACCENT}" font-family="{FONT_SANS}" font-size="12" font-weight="600">Flutter Phase 2 (focal)</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def _build_boot_and_bundle_chart(targets: dict[str, dict[str, object]]) -> str:
    width, height = 1000, 460
    specs: list[tuple[str, str, bool]] = [
        ("electron", "Electron v4.3.0", False),
        ("tauri", "Tauri 2 beta.22", False),
        ("flutter-p1", "Flutter Phase 1", False),
        ("flutter-p2", "Flutter Phase 2", True),
    ]

    parts: list[str] = [
        _svg_header(
            slug="boot-and-bundle",
            width=width,
            height=height,
            title="Cold Boot Latency and Extracted Bundle Size",
            desc=(
                "Two-panel horizontal bar chart comparing cold boot time to mapped "
                "window and extracted Linux bundle size across Electron, Tauri 2, "
                "and Flutter."
            ),
        ),
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'STARTUP &amp; DISTRIBUTION FOOTPRINT · LINUX X86_64</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">Cold boot latency and on-disk bundle size</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">Median cold boot to Hyprland mapped window (N=5) and extracted release bundle (lower is better)</text>\n',
    ]

    # Panel dividers
    parts.extend([
        f'  <rect x="36" y="108" width="448" height="292" rx="6" fill="{PAPER_2}" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="516" y="108" width="448" height="292" rx="6" fill="{PAPER_2}" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <text x="56" y="136" fill="{INK}" font-family="{FONT_SANS}" font-size="14" font-weight="700">Cold boot to mapped window (ms)</text>\n',
        f'  <text x="536" y="136" fill="{INK}" font-family="{FONT_SANS}" font-size="14" font-weight="700">Extracted Linux bundle (MB)</text>\n',
    ])

    row_ys = [170, 226, 282, 338]
    bar_h = 26

    # Left panel: Cold boot (0..960 ms)
    lx0, lx1 = 176, 420
    lmax = 960.0
    for tick in [0, 300, 600, 900]:
        tx = round(lx0 + (tick / lmax) * (lx1 - lx0))
        parts.append(
            f'  <line x1="{tx}" y1="154" x2="{tx}" y2="372" '
            f'stroke="{RULE_AXIS if tick == 0 else RULE}" stroke-width="1"/>\n'
        )
        parts.append(
            f'  <text x="{tx}" y="388" fill="{SOFT}" font-family="{FONT_MONO}" '
            f'font-size="10" text-anchor="middle">{tick}</text>\n'
        )

    for (key, label, is_focal), ry in zip(specs, row_ys):
        idle = targets[key]["idle"]
        assert isinstance(idle, dict)
        boot_ms = float(idle["cold_boot_median_ms"])
        bw = max(2, round((boot_ms / lmax) * (lx1 - lx0)))
        parts.append(
            f'  <text x="{lx0 - 12}" y="{ry + 17}" fill="{ACCENT if is_focal else INK}" '
            f'font-family="{FONT_SANS}" font-size="12.5" font-weight="600" '
            f'text-anchor="end">{escape(label)}</text>\n'
        )
        parts.append(
            f'  <rect x="{lx0}" y="{ry}" width="{bw}" height="{bar_h}" rx="3" '
            f'fill="{ACCENT if is_focal else MUTED_FILL}" '
            f'stroke="{INK if is_focal else MUTED_STROKE}" stroke-width="1.2"/>\n'
        )
        parts.append(
            f'  <text x="{lx0 + bw + 8}" y="{ry + 17}" '
            f'fill="{ACCENT if is_focal else MUTED}" font-family="{FONT_MONO}" '
            f'font-size="11" font-weight="700">{boot_ms:.0f} ms</text>\n'
        )

    # Right panel: Bundle size (0..320 MB)
    rx0, rx1 = 656, 888
    rmax = 320.0
    for tick in [0, 100, 200, 300]:
        tx = round(rx0 + (tick / rmax) * (rx1 - rx0))
        parts.append(
            f'  <line x1="{tx}" y1="154" x2="{tx}" y2="372" '
            f'stroke="{RULE_AXIS if tick == 0 else RULE}" stroke-width="1"/>\n'
        )
        parts.append(
            f'  <text x="{tx}" y="388" fill="{SOFT}" font-family="{FONT_MONO}" '
            f'font-size="10" text-anchor="middle">{tick}</text>\n'
        )

    for (key, label, is_focal), ry in zip(specs, row_ys):
        bundle = targets[key]["bundle"]
        assert isinstance(bundle, dict)
        uncomp_mb = _bytes_to_mb(float(bundle["uncompressed_bytes"]))
        comp_mb = _bytes_to_mb(float(bundle["compressed_bytes"]))
        bw = max(4, round((uncomp_mb / rmax) * (rx1 - rx0)))
        parts.append(
            f'  <text x="{rx0 - 12}" y="{ry + 17}" fill="{ACCENT if is_focal else INK}" '
            f'font-family="{FONT_SANS}" font-size="12.5" font-weight="600" '
            f'text-anchor="end">{escape(label)}</text>\n'
        )
        parts.append(
            f'  <rect x="{rx0}" y="{ry}" width="{bw}" height="{bar_h}" rx="3" '
            f'fill="{ACCENT if is_focal else MUTED_FILL}" '
            f'stroke="{INK if is_focal else MUTED_STROKE}" stroke-width="1.2"/>\n'
        )
        parts.append(
            f'  <text x="{rx0 + bw + 8}" y="{ry + 12}" '
            f'fill="{ACCENT if is_focal else INK}" font-family="{FONT_MONO}" '
            f'font-size="11" font-weight="700">{uncomp_mb:.1f} MB</text>\n'
        )
        parts.append(
            f'  <text x="{rx0 + bw + 8}" y="{ry + 25}" '
            f'fill="{SOFT}" font-family="{FONT_MONO}" '
            f'font-size="9.5">({comp_mb:.1f} MB dist)</text>\n'
        )

    # Bottom fairness footnote
    parts.extend([
        f'  <text x="36" y="432" fill="{MUTED}" font-family="{FONT_SANS}" font-size="11.5">'
        f'Fairness note: Tauri AppImage bundles WebKitGTK (236.2 MB / 73.5 MB compressed); '
        f'its system-WebKit .deb binary is 8.8 MB. Flutter Phase 2 libapp.so is 5.7 MB.</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def _build_phase2_compute_chart() -> str:
    width, height = 1000, 520
    # Ordered by speedup magnitude (largest improvement first).
    # Each row compares Phase 2 time as a percentage of Phase 1 (100% baseline)
    # so workloads across 3 ms..10,000 ms read cleanly at a single glance.
    rows: list[tuple[str, str, float, str, str, str]] = [
        (
            "Global Find · 49,999 hits",
            "O(N×M) → O(N) + Isolate.run",
            0.9,
            ">10,000 ms",
            "90 ms",
            ">110×",
        ),
        (
            "Global Find · 100 hits (50k)",
            "O(N) scan + Isolate.run",
            5.8,
            "798 ms",
            "46 ms",
            "17.3×",
        ),
        (
            "Normalize dedup (50k lines)",
            "Single-pass scanner",
            27.7,
            "188 ms",
            "52 ms",
            "3.6×",
        ),
        (
            "Warm /api/list (live app)",
            "Content-Length + cached list",
            31.0,
            "9.4 ms",
            "2.9 ms",
            "3.2×",
        ),
        (
            "Aggregate + dedup (50k lines)",
            "Off-thread via Isolate.run",
            37.0,
            "211 ms",
            "78 ms",
            "2.7×",
        ),
        (
            "Tokenize syntax (50k lines)",
            "Fast leading-char scan",
            88.0,
            "50 ms",
            "44 ms",
            "1.14×",
        ),
    ]

    x_left = 256
    x_right = 736
    plot_w = x_right - x_left

    def x_for_pct(pct: float) -> int:
        return round(x_left + (pct / 100.0) * plot_w)

    parts: list[str] = [
        _svg_header(
            slug="phase2-compute",
            width=width,
            height=height,
            title="Phase 2 Latency vs Phase 1 Baseline",
            desc=(
                "Horizontal paired bar chart showing Phase 2 latency as a percentage "
                "of the Phase 1 baseline across six profiled Dart AOT and live HTTP "
                "workloads, with exact millisecond values and speedup multipliers."
            ),
        ),
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'PROFILE-DRIVEN OPTIMIZATION · DART AOT 50,000-LINE WORKLOAD</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">How much time Phase 2 cut per workload</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">Each row scales Phase 1 = 100% baseline · shorter blue bar means faster · lib/src/data/ untouched</text>\n',
        # Column headers for right-hand exact table
        f'  <text x="756" y="114" fill="{SOFT}" font-family="{FONT_MONO}" '
        f'font-size="10" font-weight="600" letter-spacing="0.8">PHASE 1 → PHASE 2</text>\n',
        f'  <text x="960" y="114" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="10" font-weight="700" letter-spacing="0.8" text-anchor="end">SPEEDUP</text>\n',
    ]

    y_top = 124
    y_bottom = 450
    for tick in [0, 25, 50, 75, 100]:
        tx = x_for_pct(float(tick))
        stroke = RULE_AXIS if tick in (0, 100) else RULE
        dash = ' stroke-dasharray="3,3"' if tick == 100 else ""
        parts.append(
            f'  <line x1="{tx}" y1="{y_top}" x2="{tx}" y2="{y_bottom}" '
            f'stroke="{stroke}" stroke-width="1"{dash}/>\n'
        )
        parts.append(
            f'  <text x="{tx}" y="{y_bottom + 18}" fill="{SOFT}" '
            f'font-family="{FONT_MONO}" font-size="10.5" text-anchor="middle">'
            f'{tick}%</text>\n'
        )

    row_starts = [136, 188, 240, 292, 344, 396]
    bar_h = 15
    bar_gap = 4
    for (label, sub, p2_pct, p1_ms, p2_ms, speedup), ry in zip(rows, row_starts):
        # Row title + technique subtitle
        parts.append(
            f'  <text x="{x_left - 16}" y="{ry + 14}" fill="{INK}" '
            f'font-family="{FONT_SANS}" font-size="13" font-weight="700" '
            f'text-anchor="end">{escape(label)}</text>\n'
        )
        parts.append(
            f'  <text x="{x_left - 16}" y="{ry + 30}" fill="{SOFT}" '
            f'font-family="{FONT_MONO}" font-size="10" '
            f'text-anchor="end">{escape(sub)}</text>\n'
        )

        # Upper bar: Phase 1 baseline (100%)
        parts.append(
            f'  <rect x="{x_left}" y="{ry}" width="{plot_w}" height="{bar_h}" '
            f'rx="3" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n'
        )

        # Lower bar: Phase 2 remaining percentage
        p2_y = ry + bar_h + bar_gap
        p2_w = max(5, round((p2_pct / 100.0) * plot_w))
        parts.append(
            f'  <rect x="{x_left}" y="{p2_y}" width="{p2_w}" height="{bar_h}" '
            f'rx="3" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n'
        )

        # Percentage label beside Phase 2 bar (inside bar if wide, outside if narrow)
        pct_label = "<1%" if p2_pct < 1.0 else f"{round(p2_pct)}%"
        if p2_w >= 48:
            parts.append(
                f'  <text x="{x_left + p2_w - 6}" y="{p2_y + 11.5}" fill="#ffffff" '
                f'font-family="{FONT_MONO}" font-size="10" font-weight="700" '
                f'text-anchor="end">{escape(pct_label)}</text>\n'
            )
        else:
            parts.append(
                f'  <text x="{x_left + p2_w + 6}" y="{p2_y + 11.5}" fill="{ACCENT}" '
                f'font-family="{FONT_MONO}" font-size="10" font-weight="700">'
                f'{escape(pct_label)}</text>\n'
            )

        # Exact ms before -> after readout
        parts.append(
            f'  <text x="756" y="{ry + 22}" fill="{MUTED}" '
            f'font-family="{FONT_MONO}" font-size="11" xml:space="preserve">'
            f'{escape(p1_ms)} → <tspan fill="{ACCENT}" font-weight="700">{escape(p2_ms)}</tspan></text>\n'
        )

        # Crisp speedup pill on right edge
        is_big = speedup.startswith(">") or speedup.startswith("17")
        pill_fill = ACCENT if is_big else ACCENT_FILL
        pill_text = "#ffffff" if is_big else ACCENT
        parts.append(
            f'  <rect x="902" y="{ry + 6}" width="62" height="24" rx="4" '
            f'fill="{pill_fill}" stroke="{ACCENT}" stroke-width="1"/>\n'
        )
        parts.append(
            f'  <text x="933" y="{ry + 22}" fill="{pill_text}" '
            f'font-family="{FONT_MONO}" font-size="11.5" font-weight="700" '
            f'text-anchor="middle">{escape(speedup)}</text>\n'
        )

    # Bottom legend
    parts.extend([
        f'  <line x1="36" y1="480" x2="{width - 36}" y2="480" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="36" y="492" width="14" height="11" rx="2" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n',
        f'  <text x="58" y="502" fill="{MUTED}" font-family="{FONT_SANS}" font-size="11.5">Phase 1 baseline (100%)</text>\n',
        f'  <rect x="232" y="492" width="14" height="11" rx="2" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n',
        f'  <text x="254" y="502" fill="{ACCENT}" font-family="{FONT_SANS}" font-size="11.5" font-weight="600">Phase 2 time remaining (lower is faster)</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def main() -> int:
    CHARTS_DIR.mkdir(parents=True, exist_ok=True)
    targets = _load_targets()

    outputs: list[tuple[str, str]] = [
        ("memory-footprint", _build_memory_chart(targets)),
        ("boot-and-bundle", _build_boot_and_bundle_chart(targets)),
        ("phase2-compute", _build_phase2_compute_chart()),
    ]
    for slug, svg_text in outputs:
        svg_path = CHARTS_DIR / f"{slug}.svg"
        png_path = CHARTS_DIR / f"{slug}.png"
        svg_path.write_text(svg_text, encoding="utf-8")
        subprocess.run(
            ["rsvg-convert", "--zoom=2", str(svg_path), "-o", str(png_path)],
            check=True,
        )
        print(f"Wrote {svg_path.name} and {png_path.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
