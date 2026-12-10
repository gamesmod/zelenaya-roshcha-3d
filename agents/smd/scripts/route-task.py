#!/usr/bin/env python3
"""Классификатор задачи и выбор модели по правилам orchestration.json.

Принимает описание задачи (тип, текст или входной файл, наличие секретов),
определяет уровень сложности, выбирает самую дешёвую подходящую модель с
учётом fallback_order, пишет событие в reports/usage-events.jsonl и
возвращает JSON { provider, model, level, reason }.
Задачи с секретами маршрутизируются только на локальные модели.
"""

import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

LEVELS = ["trivial", "simple", "medium", "complex"]

TYPE_LEVEL = {
    "validate": "simple", "report": "simple", "format": "trivial",
    "resolve": "medium", "map": "medium", "patch": "medium",
    "plan": "complex", "review": "complex", "architect": "complex",
}


def load_json(path: Path, what: str):
    if not path.is_file():
        print(f"Ошибка: входной файл не найден ({what}): {path}", file=sys.stderr)
        sys.exit(2)
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"Ошибка: файл {what} не является валидным JSON: {path}: {exc}", file=sys.stderr)
        sys.exit(2)


def classify(task_type: str, text: str, levels: dict) -> tuple[str, str]:
    level = TYPE_LEVEL.get(task_type, "simple")
    reason = f"тип задачи '{task_type}' → уровень {level}"
    tokens = max(1, len(text) // 4)
    while level != "complex" and tokens > levels[level]["max_tokens"]:
        level = LEVELS[LEVELS.index(level) + 1]
        reason = f"оценка {tokens} токенов превышает лимит уровня → {level}"
    return level, reason


def pick_provider(level: str, has_secrets: bool, config: dict) -> tuple[dict, str, bool]:
    by_id = {p["id"]: p for p in config["providers"]}
    order = config["fallback_order"]
    if has_secrets:
        local = by_id.get("local")
        if not local:
            print("Ошибка: задача с секретами, а локального провайдера нет в конфиге", file=sys.stderr)
            sys.exit(3)
        local_levels = [lv for lv in reversed(LEVELS) if lv in local.get("models", {})]
        if not local_levels:
            print("Ошибка: задача с секретами, а у локального провайдера нет моделей", file=sys.stderr)
            sys.exit(3)
        capped = local_levels[0]
        return local, capped, LEVELS.index(capped) < LEVELS.index(level)
    for pid in order:
        provider = by_id.get(pid)
        if provider and level in provider.get("models", {}):
            return provider, level, pid != order[0]
    print(f"Ошибка: ни один провайдер из fallback_order не покрывает уровень {level}", file=sys.stderr)
    sys.exit(3)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--task-type", required=True, help="validate|report|format|resolve|map|patch|plan|review|architect")
    parser.add_argument("--text", default="", help="текст задачи для оценки токенов")
    parser.add_argument("--input-file", help="файл с текстом задачи (вместо --text)")
    parser.add_argument("--has-secrets", action="store_true", help="в задаче есть секреты — только локальная модель")
    parser.add_argument("--config", default="agents/smd/config/orchestration.json")
    parser.add_argument("--events", default="agents/smd/reports/usage-events.jsonl")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[3]
    config = load_json(root / args.config, "конфиг оркестрации")

    text = args.text
    if args.input_file:
        path = root / args.input_file
        if not path.is_file():
            print(f"Ошибка: входной файл не найден: {path}", file=sys.stderr)
            sys.exit(2)
        text = path.read_text(encoding="utf-8")

    level, reason = classify(args.task_type, text, config["levels"])
    if args.has_secrets:
        reason = "в задаче есть секреты → только локальная модель; " + reason
    provider, level, fallback_used = pick_provider(level, args.has_secrets, config)
    model = provider["models"][level]

    input_tokens = max(1, len(text) // 4)
    output_tokens = min(config["levels"][level]["max_tokens"], max(50, input_tokens))
    cost = (input_tokens / 1000) * provider["cost_per_1k_input"] + (output_tokens / 1000) * provider["cost_per_1k_output"]

    event = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "task_type": args.task_type,
        "level": level,
        "provider": provider["id"],
        "model": model,
        "input_tokens": input_tokens,
        "output_tokens": output_tokens,
        "estimated_cost": round(cost, 6),
        "fallback_used": fallback_used,
    }
    events_path = root / args.events
    events_path.parent.mkdir(parents=True, exist_ok=True)
    with events_path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(event, ensure_ascii=False) + "\n")

    print(json.dumps({"provider": provider["id"], "model": model, "level": level, "reason": reason}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
