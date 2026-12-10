#!/usr/bin/env python3
"""Валидация профилей материалов и их сопоставлений.

Проверяет: профили ссылаются на существующие ассеты; roughness/metalness
в допустимых диапазонах; для металлических поверхностей metalness > 0.5,
для кирпича < 0.1; все обязательные поля входных данных покрыты.
Код выхода 1 при любой ошибке валидации, 2 при отсутствии входных файлов.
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
    parser.add_argument("--profiles", default="agents/smd/config/materials-profiles.json")
    parser.add_argument("--resolved", default="agents/smd/reports/resolved-materials.json")
    parser.add_argument("--passports", default="data/houses_passport.json")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[3]
    profiles = load_json(root / args.profiles, "профили материалов")["profiles"]
    resolved = load_json(root / args.resolved, "результат сопоставления")
    passports = load_json(root / args.passports, "паспорта домов")

    errors = []
    warnings = []

    for name, profile in profiles.items():
        planned = profile.get("status") == "planned"
        for map_name, rel_path in profile.get("assets", {}).items():
            if not (root / rel_path).is_file():
                msg = f"Профиль {name}: ассет не найден: {rel_path} ({map_name})"
                if planned:
                    warnings.append(msg + " [профиль запланирован]")
                else:
                    errors.append(msg)
        rough = profile.get("roughness_range")
        if rough and not (0.0 <= rough[0] <= rough[1] <= 1.0):
            errors.append(f"Профиль {name}: некорректный roughness_range {rough}")
        metal = profile.get("metalness_range")
        if metal and not (0.0 <= metal[0] <= metal[1] <= 1.0):
            errors.append(f"Профиль {name}: некорректный metalness_range {metal}")
        if profile["type"] == "roof" and metal and metal[0] <= 0.5:
            errors.append(f"Профиль {name}: металлическая крыша должна иметь metalness > 0.5")
        if "brick" in name and metal and metal[1] >= 0.1:
            errors.append(f"Профиль {name}: кирпич должен иметь metalness < 0.1")

    covered = sum(1 for r in resolved if isinstance(r, dict) and r.get("wall_profile"))
    total = len(passports)
    if covered < total:
        warnings.append(f"Покрытие стен по паспортам: {covered}/{total}")

    for w in warnings:
        print(f"Предупреждение: {w}")
    if errors:
        for e in errors:
            print(f"Ошибка валидации: {e}", file=sys.stderr)
        return 1
    print(f"Валидация пройдена: профилей {len(profiles)}, предупреждений {len(warnings)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
