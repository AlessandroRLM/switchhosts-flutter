#!/usr/bin/env python3
"""Generate Flutter-branded editorial SVG and PNG charts from benchmark data."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path
from typing import TypedDict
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


type MemorySpec = tuple[str, str, str, bool]
type BootSpec = tuple[str, str, bool]
type ComputeRow = tuple[str, str, float, str, str, str]


class LocaleCopy(TypedDict):
    output_subdir: str
    mem_title_a11y: str
    mem_desc_a11y: str
    mem_eyebrow: str
    mem_title: str
    mem_subtitle: str
    mem_pill_top: str
    mem_pill_bottom: str
    mem_specs: list[MemorySpec]
    mem_legend_pss: str
    mem_legend_pd: str
    mem_legend_focal: str
    boot_title_a11y: str
    boot_desc_a11y: str
    boot_eyebrow: str
    boot_title: str
    boot_subtitle: str
    boot_left_panel: str
    boot_right_panel: str
    boot_specs: list[BootSpec]
    boot_dist_suffix: str
    boot_footnote: str
    p2_title_a11y: str
    p2_desc_a11y: str
    p2_eyebrow: str
    p2_title: str
    p2_subtitle: str
    p2_col_before_after: str
    p2_col_speedup: str
    p2_rows: list[ComputeRow]
    p2_legend_base: str
    p2_legend_opt: str


LOCALES: dict[str, LocaleCopy] = {
    "en": {
        "output_subdir": "",
        "mem_title_a11y": "SwitchHosts Idle RAM Across Full Process Tree",
        "mem_desc_a11y": (
            "Horizontal grouped bar chart comparing Total PSS and Private_Dirty "
            "memory across Electron v4.3.0, Tauri 2 v5.0.0-beta.22, Flutter Phase 1, "
            "and Flutter Phase 2 on Linux x86_64."
        ),
        "mem_eyebrow": "FULL PROCESS-TREE MEMORY · LINUX X86_64",
        "mem_title": "Idle RAM across all spawned processes",
        "mem_subtitle": "Sum of /proc/<pid>/smaps_rollup (N=5 median, 3.0s settle · lower is better)",
        "mem_pill_top": "-72% Private_Dirty vs Electron",
        "mem_pill_bottom": "-69% Private_Dirty vs Tauri 2",
        "mem_specs": [
            ("electron", "Electron v4.3.0", "8 processes", False),
            ("tauri", "Tauri 2 v5.0.0-beta.22", "3 processes (incl. WebKitGTK)", False),
            ("flutter-p1", "Flutter Phase 1 (1:1)", "1 process · AOT release", False),
            ("flutter-p2", "Flutter Phase 2 (Opt)", "1 process · AOT + split-debug", True),
        ],
        "mem_legend_pss": "Total PSS (proportional shared + private)",
        "mem_legend_pd": "Private_Dirty (unique unshared RAM)",
        "mem_legend_focal": "Flutter Phase 2 (focal)",
        "boot_title_a11y": "Cold Boot Latency and Extracted Bundle Size",
        "boot_desc_a11y": (
            "Two-panel horizontal bar chart comparing cold boot time to mapped "
            "window and extracted Linux bundle size across Electron, Tauri 2, "
            "and Flutter."
        ),
        "boot_eyebrow": "STARTUP & DISTRIBUTION FOOTPRINT · LINUX X86_64",
        "boot_title": "Cold boot latency and on-disk bundle size",
        "boot_subtitle": "Median cold boot to Hyprland mapped window (N=5) and extracted release bundle (lower is better)",
        "boot_left_panel": "Cold boot to mapped window (ms)",
        "boot_right_panel": "Extracted Linux bundle (MB)",
        "boot_specs": [
            ("electron", "Electron v4.3.0", False),
            ("tauri", "Tauri 2 beta.22", False),
            ("flutter-p1", "Flutter Phase 1", False),
            ("flutter-p2", "Flutter Phase 2", True),
        ],
        "boot_dist_suffix": "dist",
        "boot_footnote": (
            "Fairness note: Tauri AppImage bundles WebKitGTK (236.2 MB / 73.5 MB compressed); "
            "its system-WebKit .deb binary is 8.8 MB. Flutter Phase 2 libapp.so is 5.7 MB."
        ),
        "p2_title_a11y": "Phase 2 Latency vs Phase 1 Baseline",
        "p2_desc_a11y": (
            "Horizontal paired bar chart showing Phase 2 latency as a percentage "
            "of the Phase 1 baseline across six profiled Dart AOT and live HTTP "
            "workloads, with exact millisecond values and speedup multipliers."
        ),
        "p2_eyebrow": "PROFILE-DRIVEN OPTIMIZATION · DART AOT 50,000-LINE WORKLOAD",
        "p2_title": "How much time Phase 2 cut per workload",
        "p2_subtitle": "Each row scales Phase 1 = 100% baseline · shorter blue bar means faster · lib/src/data/ untouched",
        "p2_col_before_after": "PHASE 1 → PHASE 2",
        "p2_col_speedup": "SPEEDUP",
        "p2_rows": [
            ("Global Find · 49,999 hits", "O(N×M) → O(N) + Isolate.run", 0.9, ">10,000 ms", "90 ms", ">110×"),
            ("Global Find · 100 hits (50k)", "O(N) scan + Isolate.run", 5.8, "798 ms", "46 ms", "17.3×"),
            ("Normalize dedup (50k lines)", "Single-pass scanner", 27.7, "188 ms", "52 ms", "3.6×"),
            ("Warm /api/list (live app)", "Content-Length + cached list", 31.0, "9.4 ms", "2.9 ms", "3.2×"),
            ("Aggregate + dedup (50k lines)", "Off-thread via Isolate.run", 37.0, "211 ms", "78 ms", "2.7×"),
            ("Tokenize syntax (50k lines)", "Fast leading-char scan", 88.0, "50 ms", "44 ms", "1.14×"),
        ],
        "p2_legend_base": "Phase 1 baseline (100%)",
        "p2_legend_opt": "Phase 2 time remaining (lower is faster)",
    },
    "es": {
        "output_subdir": "es",
        "mem_title_a11y": "RAM en idle de SwitchHosts en todo el process tree",
        "mem_desc_a11y": (
            "Gráfica de barras horizontales comparando Total PSS y Private_Dirty "
            "entre Electron v4.3.0, Tauri 2 v5.0.0-beta.22, Flutter Fase 1 y "
            "Flutter Fase 2 en Linux x86_64."
        ),
        "mem_eyebrow": "MEMORIA DEL PROCESS TREE COMPLETO · LINUX X86_64",
        "mem_title": "RAM en idle sumando todos los procesos",
        "mem_subtitle": "Suma de /proc/<pid>/smaps_rollup (mediana N=5, espera de 3.0 s · menor es mejor)",
        "mem_pill_top": "-72% Private_Dirty vs Electron",
        "mem_pill_bottom": "-69% Private_Dirty vs Tauri 2",
        "mem_specs": [
            ("electron", "Electron v4.3.0", "8 procesos", False),
            ("tauri", "Tauri 2 v5.0.0-beta.22", "3 procesos (incl. WebKitGTK)", False),
            ("flutter-p1", "Flutter Fase 1 (1:1)", "1 proceso · AOT release", False),
            ("flutter-p2", "Flutter Fase 2 (Opt)", "1 proceso · AOT + split-debug", True),
        ],
        "mem_legend_pss": "Total PSS (compartida proporcional + privada)",
        "mem_legend_pd": "Private_Dirty (RAM privada exclusiva)",
        "mem_legend_focal": "Flutter Fase 2 (referencia)",
        "boot_title_a11y": "Latencia de cold boot y tamaño del bundle extraído",
        "boot_desc_a11y": (
            "Gráfica horizontal de dos paneles comparando el tiempo de cold boot "
            "hasta ventana mapeada y el tamaño del bundle Linux extraído entre "
            "Electron, Tauri 2 y Flutter."
        ),
        "boot_eyebrow": "ARRANQUE Y TAMAÑO DE DISTRIBUCIÓN · LINUX X86_64",
        "boot_title": "Latencia de cold boot y tamaño del bundle en disco",
        "boot_subtitle": "Mediana de cold boot hasta ventana mapeada en Hyprland (N=5) y bundle release extraído (menor es mejor)",
        "boot_left_panel": "Cold boot hasta ventana mapeada (ms)",
        "boot_right_panel": "Bundle Linux extraído (MB)",
        "boot_specs": [
            ("electron", "Electron v4.3.0", False),
            ("tauri", "Tauri 2 beta.22", False),
            ("flutter-p1", "Flutter Fase 1", False),
            ("flutter-p2", "Flutter Fase 2", True),
        ],
        "boot_dist_suffix": "compr.",
        "boot_footnote": (
            "Nota: el AppImage de Tauri incluye WebKitGTK (236.2 MB / 73.5 MB comprimido); "
            "su binario .deb con WebKit del sistema pesa 8.8 MB. libapp.so de Flutter Fase 2 pesa 5.7 MB."
        ),
        "p2_title_a11y": "Latencia de Fase 2 frente a la línea base de Fase 1",
        "p2_desc_a11y": (
            "Gráfica de barras horizontales pareadas mostrando la latencia de Fase 2 "
            "como porcentaje de Fase 1 en seis cargas perfiladas de Dart AOT y HTTP "
            "local, con valores en milisegundos y factor de aceleración."
        ),
        "p2_eyebrow": "OPTIMIZACIÓN CON PROFILING · DART AOT EN 50,000 LÍNEAS",
        "p2_title": "Reducción de tiempo en Fase 2 por carga de trabajo",
        "p2_subtitle": "Cada fila toma Fase 1 = 100% base · barra azul más corta es más rápida · lib/src/data/ sin cambios",
        "p2_col_before_after": "FASE 1 → FASE 2",
        "p2_col_speedup": "MEJORA",
        "p2_rows": [
            ("Búsqueda global · 49,999 hits", "O(N×M) → O(N) + Isolate.run", 0.9, ">10,000 ms", "90 ms", ">110×"),
            ("Búsqueda global · 100 hits", "Recorrido O(N) + Isolate.run", 5.8, "798 ms", "46 ms", "17.3×"),
            ("Normalizar y deduplicar (50k)", "Recorrido de paso único", 27.7, "188 ms", "52 ms", "3.6×"),
            ("/api/list en caliente (app)", "Content-Length + lista caché", 31.0, "9.4 ms", "2.9 ms", "3.2×"),
            ("Agregar + deduplicar (50k)", "Fuera del hilo UI (Isolate.run)", 37.0, "211 ms", "78 ms", "2.7×"),
            ("Tokenizar sintaxis (50k)", "Escaneo rápido de inicio", 88.0, "50 ms", "44 ms", "1.14×"),
        ],
        "p2_legend_base": "Línea base Fase 1 (100%)",
        "p2_legend_opt": "Tiempo restante en Fase 2 (menor es más rápido)",
    },
}


def _load_targets() -> dict[str, dict[str, object]]:
    payload: object = json.loads(RESULTS_PATH.read_text(encoding="utf-8"))
    assert isinstance(payload, dict)
    targets: object = payload["targets"]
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


def _build_memory_chart(
    targets: dict[str, dict[str, object]],
    copy: LocaleCopy,
) -> str:
    width, height = 1000, 520
    rows: list[tuple[str, str, float, float, bool]] = []
    for key, label, sub, is_focal in copy["mem_specs"]:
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
            title=copy["mem_title_a11y"],
            desc=copy["mem_desc_a11y"],
        ),
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'{escape(copy["mem_eyebrow"])}</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">{escape(copy["mem_title"])}</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">{escape(copy["mem_subtitle"])}</text>\n',
        f'  <rect x="692" y="28" width="272" height="48" rx="6" '
        f'fill="{ACCENT_FILL}" stroke="{ACCENT}" stroke-width="1"/>\n',
        f'  <text x="708" y="49" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="700">{escape(copy["mem_pill_top"])}</text>\n',
        f'  <text x="708" y="66" fill="{INK}" font-family="{FONT_MONO}" '
        f'font-size="11">{escape(copy["mem_pill_bottom"])}</text>\n',
    ]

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
        if is_focal:
            parts.append(
                f'  <rect x="24" y="{ry - 10}" width="{width - 48}" height="68" '
                f'rx="6" fill="rgba(5,83,177,0.05)" stroke="rgba(5,83,177,0.18)" '
                f'stroke-width="1"/>\n'
            )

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

    parts.extend([
        f'  <line x1="36" y1="466" x2="{width - 36}" y2="466" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="36" y="482" width="14" height="12" rx="2" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n',
        f'  <text x="58" y="492" fill="{MUTED}" font-family="{FONT_SANS}" font-size="12">{escape(copy["mem_legend_pss"])}</text>\n',
        f'  <rect x="360" y="482" width="14" height="12" rx="2" fill="{PRIVATE_FILL}" stroke="{PRIVATE_STROKE}" stroke-width="1"/>\n',
        f'  <text x="382" y="492" fill="{MUTED}" font-family="{FONT_SANS}" font-size="12">{escape(copy["mem_legend_pd"])}</text>\n',
        f'  <rect x="650" y="482" width="14" height="12" rx="2" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n',
        f'  <text x="672" y="492" fill="{ACCENT}" font-family="{FONT_SANS}" font-size="12" font-weight="600">{escape(copy["mem_legend_focal"])}</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def _build_boot_and_bundle_chart(
    targets: dict[str, dict[str, object]],
    copy: LocaleCopy,
) -> str:
    width, height = 1000, 460
    specs = copy["boot_specs"]

    parts: list[str] = [
        _svg_header(
            slug="boot-and-bundle",
            width=width,
            height=height,
            title=copy["boot_title_a11y"],
            desc=copy["boot_desc_a11y"],
        ),
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'{escape(copy["boot_eyebrow"])}</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">{escape(copy["boot_title"])}</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">{escape(copy["boot_subtitle"])}</text>\n',
        f'  <rect x="36" y="108" width="448" height="292" rx="6" fill="{PAPER_2}" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="516" y="108" width="448" height="292" rx="6" fill="{PAPER_2}" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <text x="56" y="136" fill="{INK}" font-family="{FONT_SANS}" font-size="14" font-weight="700">{escape(copy["boot_left_panel"])}</text>\n',
        f'  <text x="536" y="136" fill="{INK}" font-family="{FONT_SANS}" font-size="14" font-weight="700">{escape(copy["boot_right_panel"])}</text>\n',
    ]

    row_ys = [170, 226, 282, 338]
    bar_h = 26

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

    rx0, rx1 = 656, 882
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

    dist_suffix = copy["boot_dist_suffix"]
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
            f'font-size="9.5">({comp_mb:.1f} MB {escape(dist_suffix)})</text>\n'
        )

    parts.extend([
        f'  <text x="36" y="432" fill="{MUTED}" font-family="{FONT_SANS}" font-size="11.2">'
        f'{escape(copy["boot_footnote"])}</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def _build_phase2_compute_chart(copy: LocaleCopy) -> str:
    width, height = 1000, 520
    rows = copy["p2_rows"]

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
            title=copy["p2_title_a11y"],
            desc=copy["p2_desc_a11y"],
        ),
        f'  <text x="36" y="36" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="11" font-weight="600" letter-spacing="1.8">'
        f'{escape(copy["p2_eyebrow"])}</text>\n',
        f'  <text x="36" y="66" fill="{INK}" font-family="{FONT_SANS}" '
        f'font-size="24" font-weight="700">{escape(copy["p2_title"])}</text>\n',
        f'  <text x="36" y="88" fill="{MUTED}" font-family="{FONT_SANS}" '
        f'font-size="13">{escape(copy["p2_subtitle"])}</text>\n',
        f'  <text x="756" y="114" fill="{SOFT}" font-family="{FONT_MONO}" '
        f'font-size="10" font-weight="600" letter-spacing="0.8">{escape(copy["p2_col_before_after"])}</text>\n',
        f'  <text x="960" y="114" fill="{ACCENT}" font-family="{FONT_MONO}" '
        f'font-size="10" font-weight="700" letter-spacing="0.8" text-anchor="end">{escape(copy["p2_col_speedup"])}</text>\n',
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

        parts.append(
            f'  <rect x="{x_left}" y="{ry}" width="{plot_w}" height="{bar_h}" '
            f'rx="3" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n'
        )

        p2_y = ry + bar_h + bar_gap
        p2_w = max(5, round((p2_pct / 100.0) * plot_w))
        parts.append(
            f'  <rect x="{x_left}" y="{p2_y}" width="{p2_w}" height="{bar_h}" '
            f'rx="3" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n'
        )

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

        parts.append(
            f'  <text x="756" y="{ry + 22}" fill="{MUTED}" '
            f'font-family="{FONT_MONO}" font-size="11" xml:space="preserve">'
            f'{escape(p1_ms)} → <tspan fill="{ACCENT}" font-weight="700">{escape(p2_ms)}</tspan></text>\n'
        )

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

    parts.extend([
        f'  <line x1="36" y1="480" x2="{width - 36}" y2="480" stroke="{RULE}" stroke-width="1"/>\n',
        f'  <rect x="36" y="492" width="14" height="11" rx="2" fill="{MUTED_FILL}" stroke="{MUTED_STROKE}" stroke-width="1"/>\n',
        f'  <text x="58" y="502" fill="{MUTED}" font-family="{FONT_SANS}" font-size="11.5">{escape(copy["p2_legend_base"])}</text>\n',
        f'  <rect x="252" y="492" width="14" height="11" rx="2" fill="{ACCENT}" stroke="{INK}" stroke-width="1"/>\n',
        f'  <text x="274" y="502" fill="{ACCENT}" font-family="{FONT_SANS}" font-size="11.5" font-weight="600">{escape(copy["p2_legend_opt"])}</text>\n',
        "</svg>\n",
    ])
    return "".join(parts)


def main() -> int:
    targets = _load_targets()

    for locale, copy in LOCALES.items():
        out_dir = CHARTS_DIR / copy["output_subdir"] if copy["output_subdir"] else CHARTS_DIR
        out_dir.mkdir(parents=True, exist_ok=True)

        outputs: list[tuple[str, str]] = [
            ("memory-footprint", _build_memory_chart(targets, copy)),
            ("boot-and-bundle", _build_boot_and_bundle_chart(targets, copy)),
            ("phase2-compute", _build_phase2_compute_chart(copy)),
        ]
        for slug, svg_text in outputs:
            svg_path = out_dir / f"{slug}.svg"
            png_path = out_dir / f"{slug}.png"
            svg_path.write_text(svg_text, encoding="utf-8")
            subprocess.run(
                ["rsvg-convert", "--zoom=2", str(svg_path), "-o", str(png_path)],
                check=True,
            )
            print(f"[{locale}] Wrote {svg_path.relative_to(BENCH_DIR)} and {png_path.relative_to(BENCH_DIR)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
