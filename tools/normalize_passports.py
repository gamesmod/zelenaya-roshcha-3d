#!/usr/bin/env python3
"""Приведение JSON-паспортов к исходному стилю репозитория.

Стиль совпадает с data/houses_passport.json из HEAD байт-в-байт:
  * отступ в 1 пробел, разделитель "ключ": значение (один пробел после двоеточия);
  * UTF-8 без BOM, переводы строк LF;
  * без завершающего перевода строки.

Порядок ключей и значения не меняются — скрипт только переформатирует файл.

Использование (из корня репозитория):
  python tools/normalize_passports.py                     # проверка + diff
  python tools/normalize_passports.py --check             # код 1, если файл не в стиле
  python tools/normalize_passports.py --apply             # перезаписать файл
  python tools/normalize_passports.py --verify-base HEAD  # ещё и сверить значения с HEAD

Путь к файлу можно передать позиционным аргументом (по умолчанию
data/houses_passport.json).
"""

from __future__ import annotations

import argparse
import difflib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_PATH = ROOT / "data" / "houses_passport.json"
# Ключи, которых заведомо не было в исходном файле: --verify-base их не считает ошибкой.
DEFAULT_ALLOW_NEW = ("floors_above", "floors_underground")


def load(path: Path) -> tuple[object, str]:
    """Читает JSON, допуская BOM (utf-8-sig); возвращает данные и исходный текст."""
    text = path.read_text(encoding="utf-8-sig")
    return json.loads(text), text


def dump(data: object) -> bytes:
    """Сериализует данные в каноническом стиле репозитория."""
    return json.dumps(data, indent=1, ensure_ascii=False).encode("utf-8")


def base_values(rev: str, path: Path) -> object:
    """Достаёт JSON из указанной ревизии git (путь считается от корня репозитория)."""
    rel = path.resolve().relative_to(ROOT).as_posix()
    res = subprocess.run(
        ["git", "show", f"{rev}:{rel}"],
        cwd=ROOT, capture_output=True, check=True,
    )
    return json.loads(res.stdout.decode("utf-8"))


def verify_values(data: object, base: object, allow_new: tuple[str, ...]) -> list[str]:
    """Сверяет значения с базовой ревизией: расхождения — это ошибки."""
    problems: list[str] = []
    if not isinstance(data, list) or not isinstance(base, list):
        return ["ожидался массив записей"] if data != base else []
    if len(data) != len(base):
        problems.append(f"число записей: {len(data)} != {len(base)}")
    for i, (cur, ref) in enumerate(zip(data, base)):
        if not isinstance(cur, dict) or not isinstance(ref, dict):
            problems.append(f"[{i}] запись не является объектом")
            continue
        house = cur.get("house", "?")
        for key, ref_value in ref.items():
            if key not in cur:
                problems.append(f"[{i}] дом {house}: пропал ключ {key!r}")
            elif cur[key] != ref_value or type(cur[key]) is not type(ref_value):
                problems.append(
                    f"[{i}] дом {house}: {key!r} = {cur[key]!r} "
                    f"({type(cur[key]).__name__}), а в базе {ref_value!r} "
                    f"({type(ref_value).__name__})"
                )
        for key in cur:
            if key not in ref and key not in allow_new:
                problems.append(f"[{i}] дом {house}: лишний ключ {key!r}")
    return problems


def print_diff(old_text: str, new_text: str, limit: int) -> None:
    diff = list(
        difflib.unified_diff(
            old_text.splitlines(), new_text.splitlines(),
            fromfile="текущий", tofile="канонический", lineterm="", n=2,
        )
    )
    if not diff:
        return
    shown = diff[:limit]
    print("\n".join(shown))
    if len(diff) > limit:
        print(f"... показаны первые {limit} строк из {len(diff)}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("file", nargs="?", default=str(DEFAULT_PATH), help="путь к JSON-файлу")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="только проверить стиль (код 1 при расхождении)")
    mode.add_argument("--apply", action="store_true", help="перезаписать файл в каноническом стиле")
    parser.add_argument("--verify-base", metavar="REV", help="сверить значения с JSON из ревизии git")
    parser.add_argument(
        "--allow-new", default=",".join(DEFAULT_ALLOW_NEW),
        help="ключи через запятую, которых может не быть в базовой ревизии",
    )
    parser.add_argument("--diff-lines", type=int, default=40, help="сколько строк diff показывать")
    args = parser.parse_args()

    path = Path(args.file)
    if not path.is_absolute():
        path = (Path.cwd() / path).resolve()
    if not path.is_file():
        print(f"файл не найден: {path}", file=sys.stderr)
        return 2

    data, old_text = load(path)
    new_bytes = dump(data)

    if args.verify_base:
        allow_new = tuple(k.strip() for k in args.allow_new.split(",") if k.strip())
        problems = verify_values(data, base_values(args.verify_base, path), allow_new)
        if problems:
            print(f"сверка с {args.verify_base} не пройдена ({len(problems)}):", file=sys.stderr)
            for p in problems:
                print("  " + p, file=sys.stderr)
            return 2
        print(f"сверка с {args.verify_base}: значения совпадают")

    changed = path.read_bytes() != new_bytes
    if not changed:
        print(f"{path.name}: уже в каноническом стиле")
        return 0

    if args.check:
        print(f"{path.name}: формат не канонический (4 пробела/CRLF/BOM или лишние пробелы)")
        return 1

    if args.apply:
        path.write_bytes(new_bytes)
        print(f"{path.name}: переформатирован ({len(new_bytes)} байт)")
        return 0

    print(f"{path.name}: формат не канонический, показан diff (--apply для записи):")
    print_diff(old_text, new_bytes.decode("utf-8"), args.diff_lines)
    return 1


if __name__ == "__main__":
    sys.exit(main())
