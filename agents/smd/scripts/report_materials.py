#!/usr/bin/env python3
"""Генерация отчётов покрытия материалов и рекомендуемого tiling.

Пишет reports/materials-coverage.json (сколько объектов получили полный набор
профилей) и reports/materials-tiling.json (tiling под типовые размеры домов).
Код 2 при отсутствии входных файлов.
"""

import argparse
import json
import sys
from pathlib import Path


def load_json(path: Path, what: str):
    if not path.is_file():
        print(f"Ошибка: входной файл не найден ({what}): {path}", file=sys.stderr)
        sys.exit(2)
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"Ошибка: файл {what} не является валидным JSON: {path}: {exc}", file=sys.stderr)
        sys.exit(2)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--resolved", default="agents/smd/reports/resolved-materials.json")
    parser.add_argument("--profiles", default="agents/smd/config/materials-profiles.json")
    parser.add_argument("--buildings", default="data/buildings.geojson")
    parser.add_argument("--coverage", default="agents/smd/reports/materials-coverage.json")
    parser.add_argument("--tiling", default="agents/smd/reports/materials-tiling.json")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[3]
    resolved = load_json(root / args.resolved, "результат сопоставления")
    profiles = load_json(root / args.profiles, "профили материалов")["profiles"]
    buildings = load_json(root / args.buildings, "реестр зданий")

    features = buildings.get("features", [])
    full = sum(
        1 for r in resolved
        if isinstance(r, dict) and r.get("surfaces")
        and all(s.get("profile") and not s.get("fallback") for s in r["surfaces"])
    )
    coverage = {
        "total_buildings": len(features),
        "fully_resolved": full,
        "coverage_ratio": round(full / len(features), 4) if features else 0.0,
    }

    tiling = {}
    for feature in features:
        props = feature.get("properties") or {}
        levels = props.get("building_levels") or props.get("levels") or 1
        height = props.get("height_m") or props.get("height") or 3.0 * levels
        for surface in ("wall", "roof"):
            raw = props.get(f"{surface}_material")
            if not raw:
                continue
            key = f"{surface}:{raw}"
            base = profiles.get("plaster_fallback" if surface == "wall" else "metal_sheet_grey", {}).get("tiling", 2.0)
            tiling[key] = {
                "recommended_tiling_m": round(base * max(1.0, height / 6.0), 2),
                "typical_height_m": height,
            }

    for out_path, payload in ((args.coverage, coverage), (args.tiling, tiling)):
        path = root / out_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Записано: {path}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
