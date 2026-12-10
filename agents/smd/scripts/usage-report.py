#!/usr/bin/env python3
"""Отчёт по токенам и экономии оркестрации.

Читает reports/usage-events.jsonl, считает суммарные токены и стоимость,
долю fallback и экономию относительно варианта «все задачи на premium».
Код 2 при отсутствии файла событий.
"""

import argparse
import json
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--events", default="agents/smd/reports/usage-events.jsonl")
    parser.add_argument("--config", default="agents/smd/config/orchestration.json")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[3]
    events_path = root / args.events
    if not events_path.is_file():
        print(f"Ошибка: файл событий не найден: {events_path}", file=sys.stderr)
        sys.exit(2)
    config = json.loads((root / args.config).read_text(encoding="utf-8"))

    by_id = {p["id"]: p for p in config["providers"]}
    premium = by_id.get("premium")
    if not premium:
        print("Ошибка: в конфиге нет провайдера 'premium' для расчёта экономии", file=sys.stderr)
        sys.exit(2)

    events = [json.loads(line) for line in events_path.read_text(encoding="utf-8").splitlines() if line.strip()]
    total_in = sum(e["input_tokens"] for e in events)
    total_out = sum(e["output_tokens"] for e in events)
    total_cost = sum(e["estimated_cost"] for e in events)
    fallbacks = sum(1 for e in events if e.get("fallback_used"))
    premium_cost = sum(
        (e["input_tokens"] / 1000) * premium["cost_per_1k_input"]
        + (e["output_tokens"] / 1000) * premium["cost_per_1k_output"]
        for e in events
    )
    savings = premium_cost - total_cost

    report = {
        "events": len(events),
        "input_tokens": total_in,
        "output_tokens": total_out,
        "total_cost_usd": round(total_cost, 6),
        "fallback_share": round(fallbacks / len(events), 4) if events else 0.0,
        "all_premium_cost_usd": round(premium_cost, 6),
        "savings_vs_premium_usd": round(savings, 6),
        "savings_percent": round(100 * savings / premium_cost, 2) if premium_cost else 0.0,
    }
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
