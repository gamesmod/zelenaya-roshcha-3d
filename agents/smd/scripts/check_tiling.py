#!/usr/bin/env python3
"""Проверяет tiling-отчёт для каждого здания и поверхности в GeoJSON.

Ожидаемый формат materials-tiling.json использует ключи
"<building_id>:<surface>" и поля profile, recommended_tiling_m,
base_tiling и typical_height_m. Формула совпадает с report_materials.py:
profile.tiling * max(1.0, height_m / 6.0), округлённое до 2 знаков.

Код выхода: 0 — ошибок нет; 1 — ошибки проверки; 2 — ошибка входных данных.
"""

import argparse
import json
import math
import re
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[3]
NUMBER_RE = re.compile(r"^\s*([-+]?(?:\d+(?:\.\d*)?|\.\d+))\s*(?:m|м)?\s*$", re.IGNORECASE)


def load_json(path: Path, label: str) -> Any:
    if not path.is_file():
        print(f"Ошибка: не найден {label}: {path}", file=sys.stderr)
        raise SystemExit(2)
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as exc:
        print(f"Ошибка: не удалось прочитать {label} {path}: {exc}", file=sys.stderr)
        raise SystemExit(2)


def canonical(value: Any) -> str | None:
    if value is None:
        return None
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def get_resolver_house(props: dict) -> Any:
    """Повторяет выбор house из resolve_materials.py для совместимости."""
    return props.get("passport_house") or props.get("addr") or props.get("building_id")


def parse_positive_number(value: Any, label: str) -> float:
    if isinstance(value, bool):
        raise ValueError(f"{label}: логическое значение не является числом")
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


def building_height(props: dict, label: str) -> float:
    for key in ("height_m", "height"):
        value = props.get(key)
        if value not in (None, ""):
            return parse_positive_number(value, f"{label}.{key}")

    levels_value = props.get("building_levels") or props.get("levels") or 1
    levels = parse_positive_number(levels_value, f"{label}.building_levels")
    return 3.0 * levels


def index_resolved(resolved: list, errors: list[str]) -> tuple[dict[str, dict], dict[str, list[dict]]]:
    by_id: dict[str, dict] = {}
    by_house: dict[str, list[dict]] = {}
    for row in resolved:
        if not isinstance(row, dict) or row.get("source") != "buildings.geojson":
            continue
        building_id = row.get("building_id")
        if building_id not in (None, ""):
            key = str(building_id)
            if key in by_id:
                errors.append(f"Дубликат building_id={key!r} в resolved-materials.json")
            by_id[key] = row
        house_key = canonical(row.get("house"))
        if house_key is not None:
            by_house.setdefault(house_key, []).append(row)
    return by_id, by_house


def find_assignment(
    feature: dict,
    props: dict,
    building_id: str,
    by_id: dict[str, dict],
    by_house: dict[str, list[dict]],
) -> tuple[dict | None, str | None]:
    row = by_id.get(building_id)
    if row is not None:
        return row, None

    house_key = canonical(get_resolver_house(props))
    matches = by_house.get(house_key, []) if house_key is not None else []
    if len(matches) == 1:
        return matches[0], None
    if len(matches) > 1:
        return None, f"неоднозначная связь с resolver по адресу/house ({len(matches)} совпадения)"
    return None, "нет записи source=buildings.geojson в resolved-materials.json"


def compare_number(actual: Any, expected: float, tolerance: float, label: str, errors: list[str]) -> None:
    if isinstance(actual, bool) or not isinstance(actual, (int, float)) or not math.isfinite(float(actual)):
        errors.append(f"{label}: ожидалось число {expected:.2f}, получено {actual!r}")
        return
    if not math.isclose(float(actual), expected, rel_tol=0.0, abs_tol=tolerance):
        errors.append(f"{label}: ожидалось {expected:.2f}, получено {float(actual):.2f} (допуск ±{tolerance:g})")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--buildings", default="data/buildings.geojson", help="GeoJSON зданий")
    parser.add_argument("--resolved", default="agents/smd/reports/resolved-materials.json", help="результат resolve_materials.py")
    parser.add_argument("--profiles", default="agents/smd/config/materials-profiles.json", help="каталог профилей")
    parser.add_argument("--tiling", default="agents/smd/reports/materials-tiling.json", help="отчёт, который проверяется")
    parser.add_argument("--tolerance", type=float, default=0.01, help="допуск для числовых полей, по умолчанию 0.01")
    parser.add_argument("--strict-unmapped", action="store_true", help="считать здания/поверхности без профиля ошибкой")
    args = parser.parse_args()

    if args.tolerance < 0 or not math.isfinite(args.tolerance):
        print("Ошибка: --tolerance должен быть конечным и неотрицательным", file=sys.stderr)
        return 2

    buildings_data = load_json(ROOT / args.buildings, "GeoJSON зданий")
    resolved = load_json(ROOT / args.resolved, "результат сопоставления")
    profiles_data = load_json(ROOT / args.profiles, "профили материалов")
    tiling_report = load_json(ROOT / args.tiling, "отчёт tiling")

    if not isinstance(buildings_data, dict) or not isinstance(buildings_data.get("features"), list):
        print("Ошибка: GeoJSON должен содержать массив features", file=sys.stderr)
        return 2
    if not isinstance(resolved, list):
        print("Ошибка: resolved-файл должен содержать массив записей", file=sys.stderr)
        return 2
    profiles = profiles_data.get("profiles") if isinstance(profiles_data, dict) else None
    if not isinstance(profiles, dict):
        print("Ошибка: файл профилей должен содержать объект profiles", file=sys.stderr)
        return 2
    if not isinstance(tiling_report, dict):
        print("Ошибка: tiling-отчёт должен быть JSON-объектом", file=sys.stderr)
        return 2

    errors: list[str] = []
    warnings: list[str] = []
    by_id, by_house = index_resolved(resolved, errors)
    checked_surfaces = 0
    skipped_surfaces = 0
    features = buildings_data["features"]

    for index, feature in enumerate(features, start=1):
        if not isinstance(feature, dict):
            errors.append(f"feature #{index}: ожидался объект GeoJSON")
            continue
        props = feature.get("properties") or {}
        if not isinstance(props, dict):
            errors.append(f"feature #{index}: properties должен быть объектом")
            continue
        raw_id = props.get("building_id") or feature.get("id")
        if raw_id in (None, ""):
            errors.append(f"feature #{index}: нет properties.building_id и feature.id")
            continue
        building_id = str(raw_id)
        label = f"building_id={building_id}"

        assignment, link_error = find_assignment(feature, props, building_id, by_id, by_house)
        if link_error:
            errors.append(f"{label}: {link_error}")
            continue
        assert assignment is not None
        assignments = assignment.get("surfaces")
        if not isinstance(assignments, list):
            errors.append(f"{label}: в resolver нет массива surfaces")
            continue
        by_surface = {
            row.get("surface"): row
            for row in assignments
            if isinstance(row, dict) and row.get("surface") in ("wall", "roof")
        }

        try:
            height = building_height(props, label)
        except ValueError as exc:
            errors.append(str(exc))
            continue

        for surface in ("wall", "roof"):
            assignment_surface = by_surface.get(surface)
            profile_name = assignment_surface.get("profile") if assignment_surface else None
            if not profile_name:
                skipped_surfaces += 1
                message = f"{label}:{surface}: нет назначенного профиля"
                if args.strict_unmapped:
                    errors.append(message)
                else:
                    warnings.append(message)
                continue

            profile = profiles.get(profile_name)
            if not isinstance(profile, dict):
                errors.append(f"{label}:{surface}: неизвестный профиль {profile_name!r}")
                continue
            try:
                base_tiling = parse_positive_number(profile.get("tiling"), f"profile {profile_name}.tiling")
            except ValueError as exc:
                errors.append(str(exc))
                continue

            expected = round(base_tiling * max(1.0, height / 6.0), 2)
            report_key = f"{building_id}:{surface}"
            actual = tiling_report.get(report_key)
            if not isinstance(actual, dict):
                errors.append(f"{label}:{surface}: отсутствует объект отчёта по ключу {report_key!r}")
                continue

            entry_label = f"materials-tiling[{report_key}]"
            if actual.get("profile") != profile_name:
                errors.append(f"{entry_label}.profile: ожидался {profile_name!r}, получен {actual.get('profile')!r}")
            if "profile_status" in actual and actual["profile_status"] != profile.get("status", "unknown"):
                errors.append(
                    f"{entry_label}.profile_status: ожидался {profile.get('status', 'unknown')!r}, "
                    f"получен {actual['profile_status']!r}"
                )
            if "fallback" in actual and bool(actual["fallback"]) != bool(assignment_surface.get("fallback", False)):
                errors.append(f"{entry_label}.fallback не совпадает с назначением resolver")

            compare_number(actual.get("recommended_tiling_m"), expected, args.tolerance,
                          f"{entry_label}.recommended_tiling_m", errors)
            if "base_tiling" in actual:
                compare_number(actual["base_tiling"], base_tiling, args.tolerance,
                              f"{entry_label}.base_tiling", errors)
            if "typical_height_m" in actual:
                compare_number(actual["typical_height_m"], height, args.tolerance,
                              f"{entry_label}.typical_height_m", errors)
            checked_surfaces += 1

    if tiling_report and all(key.startswith(("wall:", "roof:")) for key in tiling_report):
        errors.append(
            "tiling-отчёт использует старые ключи surface:material; для проверки каждого здания "
            "нужны ключи <building_id>:<surface> и повторная генерация отчёта"
        )

    if warnings:
        print(f"Предупреждения: {len(warnings)} поверхностей без профиля")
        for message in warnings[:20]:
            print(f"  - {message}")
        if len(warnings) > 20:
            print(f"  … и ещё {len(warnings) - 20}")

    if errors:
        print(f"ОШИБКА: {len(errors)} несоответствий; проверено поверхностей: {checked_surfaces}; без профиля: {skipped_surfaces}")
        for message in errors[:50]:
            print(f"  - {message}")
        if len(errors) > 50:
            print(f"  … и ещё {len(errors) - 50}")
        return 1

    print(
        f"OK: зданий {len(features)}, tiling проверен для {checked_surfaces} поверхностей; "
        f"без назначенного профиля: {skipped_surfaces}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
