#!/usr/bin/env python3
"""Gera e atualiza automaticamente PROJECT_MAP.md a partir do código-fonte real."""

from __future__ import annotations

import datetime as dt
import pathlib
import re
from collections import defaultdict

ROOT = pathlib.Path(__file__).resolve().parents[4]
OUTPUT = ROOT / "PROJECT_MAP.md"

CLASS_RE = re.compile(r"^\s*(?:abstract\s+|base\s+|final\s+|sealed\s+)?class\s+([A-Z]\w*)", re.M)
ENUM_RE = re.compile(r"^\s*enum\s+([A-Z]\w*)", re.M)
WINDOW_FN_RE = re.compile(r"window\.([a-zA-Z0-9_]+)\s*=\s*function")


def count_lines(path: pathlib.Path) -> int:
    try:
        return sum(1 for _ in path.open("r", encoding="utf-8", errors="ignore"))
    except OSError:
        return 0


def extract_dart_symbols(path: pathlib.Path) -> tuple[list[str], list[str]]:
    text = path.read_text(encoding="utf-8", errors="ignore")
    classes = [c for c in CLASS_RE.findall(text) if not c.startswith("_")]
    enums = [e for e in ENUM_RE.findall(text) if not e.startswith("_")]
    return classes, enums


def extract_enum_values(path: pathlib.Path, enum_name: str) -> list[str]:
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    m = re.search(rf"enum\s+{re.escape(enum_name)}\s*\{{([^}}]+)\}}", text, re.S)
    if not m:
        return []
    body = re.sub(r"//.*", "", m.group(1))
    return [v.strip() for v in body.split(",") if v.strip()]


def extract_flight_maps(path: pathlib.Path) -> list[tuple[str, str, str]]:
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    pattern = re.compile(
        r"return\s+FlightMap\(\s*\n\s*id:\s*'([^']+)',\s*\n\s*name:\s*'([^']+)',.*?radiusMeters:\s*([0-9.]+)",
        re.S,
    )
    results = []
    seen = set()
    for mid, name, radius in pattern.findall(text):
        if mid not in seen:
            seen.add(mid)
            results.append((mid, name, f"{float(radius):.0f}m"))
    return results


def extract_radios(path: pathlib.Path) -> list[tuple[str, str, str]]:
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    pattern = re.compile(
        r"id:\s*'([^']+)',\s*\n\s*name:\s*'([^']+)',.*?baseRangeM:\s*([0-9.]+),\s*\n\s*rangeStepM:\s*([0-9.]+),\s*\n\s*maxUpgradeLevel:\s*(\d+)",
        re.S,
    )
    radios = []
    for rid, name, base_r, step_r, max_lvl in pattern.findall(text):
        b = float(base_r)
        s = float(step_r)
        mx = b + (int(max_lvl) - 1) * s
        radios.append((rid, name, f"{b:.0f}m → {mx:.0f}m"))
    return radios


def extract_scene3d_api(path: pathlib.Path) -> list[str]:
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    return sorted(set(WINDOW_FN_RE.findall(text)))


def group_lib_files(lib_dir: pathlib.Path) -> dict[str, list[pathlib.Path]]:
    groups: dict[str, list[pathlib.Path]] = defaultdict(list)
    for p in sorted(lib_dir.rglob("*.dart")):
        rel = p.relative_to(lib_dir)
        group = rel.parts[0] if len(rel.parts) > 1 else "root"
        groups[group].append(p)
    return dict(sorted(groups.items()))


def build_markdown() -> str:
    now = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    lib_files = sorted((ROOT / "lib").rglob("*.dart"))
    test_files = sorted((ROOT / "test").rglob("*_test.dart"))
    workflow_files = sorted((ROOT / ".github" / "workflows").glob("*.yml"))
    scene_path = ROOT / "assets" / "scene3d" / "index.html"

    total_lib_lines = sum(count_lines(p) for p in lib_files)
    total_test_lines = sum(count_lines(p) for p in test_files)
    scene_lines = count_lines(scene_path) if scene_path.exists() else 0

    maps = extract_flight_maps(ROOT / "lib" / "models" / "flight_map.dart")
    obstacles = extract_enum_values(ROOT / "lib" / "models" / "world_obstacle.dart", "ObstacleType")
    mission_kinds = extract_enum_values(ROOT / "lib" / "simulation" / "mission_manager.dart", "MissionKind")
    checkpoint_actions = extract_enum_values(ROOT / "lib" / "simulation" / "mission_manager.dart", "CheckpointAction")
    radios = extract_radios(ROOT / "lib" / "models" / "radio.dart")
    scene_fns = extract_scene3d_api(scene_path)

    lines: list[str] = [
        "# Mapeamento do Projeto — Drone Simulator",
        "",
        f"> Gerado automaticamente pela skill `project-map-sync` em **{now}**.",
        "> Para atualizar após mudanças no código, execute: `python3 .agents/skills/project-map-sync/scripts/update_project_map.py`",
        "",
        "## Visão Geral Quantitativa",
        "",
        "| Métrica | Valor |",
        "|---|---:|",
        f"| Arquivos Dart em `lib/` | {len(lib_files)} ({total_lib_lines:,} linhas) |",
        f"| Cena 3D (`assets/scene3d/index.html`) | {scene_lines:,} linhas |",
        f"| Arquivos de teste em `test/` | {len(test_files)} ({total_test_lines:,} linhas) |",
        f"| Mapas jogáveis (`FlightMap`) | {len(maps)} |",
        f"| Tipos de missão (`MissionKind`) | {len(mission_kinds)} |",
        f"| Modelos de rádio (`RadioCatalog`) | {len(radios)} |",
        f"| Workflows CI/CD | {len(workflow_files)} |",
        "",
        "---",
        "",
        "## Domínio de Gameplay (Extraído do Código)",
        "",
        "### Mapas Disponíveis (`lib/models/flight_map.dart`)",
        "",
        "| ID | Nome | Raio |",
        "|---|---|---:|",
    ]
    for mid, name, radius in maps:
        lines.append(f"| `{mid}` | {name} | {radius} |")

    lines += [
        "",
        "### Rádios & Progressão de Alcance (`lib/models/radio.dart`)",
        "",
        "| ID | Modelo | Alcance (Nv1 → Máx) |",
        "|---|---|---:|",
    ]
    for rid, name, rng in radios:
        lines.append(f"| `{rid}` | {name} | {rng} |")

    lines += [
        "",
        "### Missões, Ações e Obstáculos",
        "",
        f"- **`MissionKind`:** {', '.join(f'`{m}`' for m in mission_kinds)}",
        f"- **`CheckpointAction`:** {', '.join(f'`{a}`' for a in checkpoint_actions)}",
        f"- **`ObstacleType`:** {', '.join(f'`{o}`' for o in obstacles)}",
        "",
        "---",
        "",
        "## Arquitetura de Código (`lib/`)",
        "",
    ]

    for group, paths in group_lib_files(ROOT / "lib").items():
        title = "Raiz (`lib/`)" if group == "root" else f"`lib/{group}/`"
        lines += [
            f"### {title}",
            "",
            "| Arquivo | Linhas | Classes / Enums Públicos |",
            "|---|---:|---|",
        ]
        for p in paths:
            rel = p.relative_to(ROOT).as_posix()
            n_lines = count_lines(p)
            classes, enums = extract_dart_symbols(p)
            symbols = [f"`{c}`" for c in classes] + [f"`enum {e}`" for e in enums]
            sym_text = ", ".join(symbols[:10])
            if len(symbols) > 10:
                sym_text += f" *(+{len(symbols) - 10})*"
            lines.append(f"| [`{rel}`]({rel}) | {n_lines} | {sym_text or '—'} |")
        lines.append("")

    lines += [
        "---",
        "",
        "## Cena 3D, Catálogo OTA & CI/CD",
        "",
        f"- **Cena 3D:** [`assets/scene3d/index.html`](assets/scene3d/index.html) ({scene_lines} linhas)",
        f"  - Bridge JS (`window.*`): {', '.join(f'`{fn}`' for fn in scene_fns) if scene_fns else '—'}",
        "- **Catálogo OTA:** [`catalog/workshop_catalog.json`](catalog/workshop_catalog.json)",
    ]
    for wf in workflow_files:
        rel = wf.relative_to(ROOT).as_posix()
        lines.append(f"- **Workflow CI:** [`{rel}`]({rel})")

    lines += [
        "",
        "---",
        "",
        "## Suíte de Testes (`test/`)",
        "",
        "| Arquivo de Teste | Linhas |",
        "|---|---:|",
    ]
    for tf in test_files:
        rel = tf.relative_to(ROOT).as_posix()
        lines.append(f"| [`{rel}`]({rel}) | {count_lines(tf)} |")

    lines.append("")
    return "\n".join(lines)


def main() -> None:
    content = build_markdown()
    OUTPUT.write_text(content, encoding="utf-8")
    print(f"PROJECT_MAP.md atualizado ({len(content.splitlines())} linhas).")


if __name__ == "__main__":
    main()
