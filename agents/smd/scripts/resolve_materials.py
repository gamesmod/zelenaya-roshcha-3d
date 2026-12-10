#!/usr/bin/env python3
"""Сопоставление материалов домов из паспортов и GeoJSON-реестра с PBR-профилями.

Читает входные данные, нормализует значения через алиасы, применяет правила
маппинга и пишет resolved-назначения plus список несопоставленных объектов.
При отсутствии или невалидности входного файла — понятное сообщение и код 2.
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


def normalize(value, aliases: dict) -> str:
    if value is None:
        return "unknown"
    key = str(value).strip().lower()
    return aliases.get(key, "unknown" if not key else key)


def colour_hint(hex_colour) -> str:
    if not hex_colour or not isinstance(hex_colour, str):
        return ""
    h = hex_colour.lstrip("#")
    if len(h) != 6:
        return ""
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    if g > r and g > b:
        return "green"
    if r > 180 and g < 160 and b < 160:
        return "red"
    if r > 200 and g > 190 and b > 160:
        return "beige"
    return ""


def pick_profile(surface: str, norm: str, hint: str, rules: list) -> dict | None:
    candidates = [
        r for r in rules
        if r.get("surface") == surface
        and r["condition"].get(f"{surface}_material_norm") == norm
    ]
    for rule in candidates:
        cond_hint = rule["condition"].get("colour_hint")
        if cond_hint and cond_hint != hint:
            continue
        return rule
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--passports", default="data/houses_passport.json")
    parser.add_argument("--buildings", default="data/buildings.geojson")
    parser.add_argument("--aliases", default="agents/smd/config/materials-aliases.json")
    parser.add_argument("--mapping", default="agents/smd/config/materials-mapping.json")
    parser.add_argument("--out", default="agents/smd/reports/resolved-materials.json")
    parser.add_argument("--unmapped", default="agents/smd/reports/unmapped-materials.json")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[3]
    passports = load_json(root / args.passports, "паспорта домов")
    buildings = load_json(root / args.buildings, "реестр зданий")
    aliases = load_json(root / args.aliases, "алиасы материалов")
    mapping = load_json(root / args.mapping, "правила маппинга")
    rules = mapping["rules"]

    resolved = []
    unmapped = []

    for house in passports:
        norm = normalize(house.get("walls"), aliases.get("wall", {}))
        rule = pick_profile("wall", norm, "", rules)
        entry = {
            "house": house.get("house"),
            "address": house.get("address"),
            "source": "passport.walls",
            "raw_value": house.get("walls"),
            "normalized": norm,
            "wall_profile": rule["profile"] if rule else None,
            "fallback": bool(rule and rule.get("fallback")) if rule else True,
        }
        resolved.append(entry)
        if not rule or rule.get("fallback"):
            unmapped.append(entry)

    for feature in buildings.get("features", []):
        props = feature.get("properties") or {}
        house = props.get("passport_house") or props.get("addr") or props.get("building_id")
        entries = []
        for surface, raw_key, ru_key, colour_key in (
            ("wall", "wall_material", "wall_material_ru", "building_colour"),
            ("roof", "roof_material", "roof_material_ru", "roof_colour"),
        ):
            raw = props.get(raw_key) or props.get(ru_key)
            norm = normalize(raw, aliases.get(surface, {}))
            rule = pick_profile(surface, norm, colour_hint(props.get(colour_key)), rules)
            entries.append({
                "surface": surface,
                "raw_value": raw,
                "normalized": norm,
                "profile": rule["profile"] if rule else None,
                "fallback": bool(rule and rule.get("fallback")) if rule else True,
            })
            if not rule or rule.get("fallback"):
                unmapped.append({"house": house, "source": f"buildings.geojson.{raw_key}", **entries[-1]})
        resolved.append({"house": house, "source": "buildings.geojson", "surfaces": entries})

    for out_path in (args.out, args.unmapped):
        path = root / out_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(resolved if out_path == args.out else unmapped, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Записано: {path} ({len(resolved if out_path == args.out else unmapped)} записей)")

    return 0


if __name__ == "__main__":
    sys.exit(main())
