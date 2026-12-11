#!/usr/bin/env python3
"""Генерация отчётов покрытия материалов и tiling по назначенным профилям.

Пишет materials-coverage.json и materials-tiling.json. Ключи отчёта tiling имеют
формат "<building_id>:<surface>", чтобы отдельно проверять каждое здание.
Код выхода: 1 — некорректные назначения/профили; 2 — отсутствующие или неверные входные файлы.
"""

import argparse
import json
import math
import re
import sys
from pathlib import Path
from typing import Any

NUMBER_RE = re.compile(r"^\s*([-+]?(?:\d+(?:\.\d*)?|\.\d+))\s*(?:m|м)?\s*$", re.IGNORECASE)


def load_json(path: Path, what: str):
    if not path.is_file():
        print(f"Ошибка: входной файл не найден ({what}): {path}", file=sys.stderr)
        raise SystemExit(2)
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as exc:
        print(f"Ошибка: файл {what} не удалось прочитать: {path}: {exc}", file=sys.stderr)
        raise SystemExit(2)


def canonical(value: Any) -> str | None:
    if value is None:
        return None
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def resolver_house(props: dict) -> Any:
    """Повторяет выбор house из resolve_materials.py для совместимости."""
    return props.get("passport_house") or props.get("addr") or props.get("building_id")


def positive_number(value: Any, label: str) -> float:
    if isinstance(value, bool):
        raise ValueError(f"{label}: ожидалось положительное число, получено {value!r}")
    if isinstance(value, (int, float)):
        number = float(value)
    elif isinstance(value, str):
        match = NUMBER_RE.fullmatch(value)
        if not match:
            raise ValueError(f"{label}: нечисловое значение {value!r}")
        number = float(match.group(1))
    else:
        raise ValueError(f"{label}: ожидалось положительное число, получено {value!r}")
    if not math.isfinite(number) or number <= 0:
        raise ValueError(f"{label}: значение должно быть конечным и больше нуля, получено {value!r}")
    return number


def building_height_m(props: dict, building_id: str) -> float:
    for key in ("height_m", "height"):
        value = props.get(key)
        if value not in (None, "", 0, 0.0):
            return positive_number(value, f"building_id={building_id}.{key}")
    levels = props.get("building_levels") or props.get("levels") or 1
    return 3.0 * positive_number(levels, f"building_id={building_id}.building_levels")


def resolved_indexes(resolved: list) -> tuple[dict[str, dict], dict[str, list[dict]]]:
    by_id: dict[str, dict] = {}
    by_house: dict[str, list[dict]] = {}
    for row in resolved:
        if not isinstance(row, dict) or row.get("source") != "buildings.geojson":
            continue
        building_id = row.get("building_id")
        if building_id not in (None, ""):
            key = str(building_id)
            if key in by_id:
                raise ValueError(f"Повторяется building_id={key!r} в resolved-файле")
            by_id[key] = row
        house_key = canonical(row.get("house"))
        if house_key is not None:
            by_house.setdefault(house_key, []).append(row)
    return by_id, by_house


def match_resolved(feature: dict, props: dict, building_id: str,
                   by_id: dict[str, dict], by_house: dict[str, list[dict]]) -> dict:
    row = by_id.get(building_id)
    if row is not None:
        return row

    house_key = canonical(resolver_house(props))
    matches = by_house.get(house_key, []) if house_key is not None else []
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise ValueError(f"building_id={building_id}: неоднозначное совпадение house в resolver ({len(matches)} записей)")
    raise ValueError(f"building_id={building_id}: нет записи source=buildings.geojson в resolver")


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
    profiles_data = load_json(root / args.profiles, "профили материалов")
    buildings = load_json(root / args.buildings, "реестр зданий")

    if not isinstance(resolved, list):
        print("Ошибка: результат сопоставления должен быть массивом записей", file=sys.stderr)
        return 2
    profiles = profiles_data.get("profiles") if isinstance(profiles_data, dict) else None
    features = buildings.get("features") if isinstance(buildings, dict) else None
    if not isinstance(profiles, dict) or not isinstance(features, list):
        print("Ошибка: проверьте структуру profiles и features во входных JSON-файлах", file=sys.stderr)
        return 2

    full = sum(
        1 for row in resolved
        if isinstance(row, dict) and row.get("surfaces")
        and all(surface.get("profile") and not surface.get("fallback") for surface in row["surfaces"])
    )
    coverage = {
        "total_buildings": len(features),
        "fully_resolved": full,
        "coverage_ratio": round(full / len(features), 4) if features else 0.0,
    }

    try:
        by_id, by_house = resolved_indexes(resolved)
        tiling = {}
        for index, feature in enumerate(features, start=1):
            if not isinstance(feature, dict):
                raise ValueError(f"feature #{index}: ожидался объект GeoJSON")
            props = feature.get("properties") or {}
            if not isinstance(props, dict):
                raise ValueError(f"feature #{index}: properties должен быть объектом")
            raw_id = props.get("building_id") or feature.get("id")
            if raw_id in (None, ""):
                raise ValueError(f"feature #{index}: отсутствует building_id и feature.id")
            building_id = str(raw_id)
            assignment = match_resolved(feature, props, building_id, by_id, by_house)
            surfaces = assignment.get("surfaces")
            if not isinstance(surfaces, list):
                raise ValueError(f"building_id={building_id}: в resolver отсутствует массив surfaces")

            height = building_height_m(props, building_id)
            seen_surfaces = set()
            for surface_assignment in surfaces:
                if not isinstance(surface_assignment, dict):
                    continue
                surface = surface_assignment.get("surface")
                if surface not in ("wall", "roof"):
                    continue
                if surface in seen_surfaces:
                    raise ValueError(f"building_id={building_id}: повторное назначение поверхности {surface}")
                seen_surfaces.add(surface)

                profile_name = surface_assignment.get("profile")
                if not profile_name:
                    continue
                profile = profiles.get(profile_name)
                if not isinstance(profile, dict):
                    raise ValueError(f"building_id={building_id}:{surface}: неизвестный профиль {profile_name!r}")
                base_tiling = positive_number(profile.get("tiling"), f"profile {profile_name}.tiling")
                recommended = round(base_tiling * max(1.0, height / 6.0), 2)
                tiling[f"{building_id}:{surface}"] = {
                    "profile": profile_name,
                    "profile_status": profile.get("status", "unknown"),
                    "fallback": bool(surface_assignment.get("fallback", False)),
                    "raw_material": surface_assignment.get("raw_value"),
                    "base_tiling": base_tiling,
                    "recommended_tiling_m": recommended,
                    "typical_height_m": height,
                }
    except ValueError as exc:
        print(f"Ошибка: {exc}", file=sys.stderr)
        return 1

    for out_path, payload in ((args.coverage, coverage), (args.tiling, tiling)):
        path = root / out_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"Записано: {path}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
