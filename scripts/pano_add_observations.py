#!/usr/bin/env python3
"""Добавляет в building_observations.json наблюдения по оставшимся зданиям.

Наблюдения сняты с широких ракурсов панорам и спутника z19; низкая
уверенность (дома 33–35, 718/719) сюда не попадает — они остаются в
docs/pano_tour/unmatched_buildings.md. Скрипт идемпотентен: уже известные
way пропускаются.

Пример:
  python scripts/pano_add_observations.py
"""
import json
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PATH = ROOT / "data" / "pano" / "building_observations.json"

NEW = [
    {
        "way": "738456825", "addr": "13", "point": 41, "view": "041_150.jpg",
        "confidence": "high", "levels": 4, "underground": 1, "height": 12.0,
        "tags": {"building:colour": "#B9B9B1", "building:material": "brick",
                 "roof:colour": "#3F7F5F", "roof:material": "metal"},
        "note": "чёрная надпись «13» на стене; 4 жилых этажа + цоколь, "
                "серый силикат, оранжевые ромбы, зелёная крыша; паспорт 13 "
                "(4 эт. + подвал, 2 подъезда) совпадает",
    },
    {
        "way": "738456826", "addr": "16", "point": 32, "view": "032_180.jpg",
        "confidence": "high", "levels": 4, "underground": 0, "height": 12.0,
        "tags": {"building:colour": "#B9B9B1", "building:material": "brick",
                 "roof:colour": "#5A4A42", "roof:material": "metal"},
        "note": "синяя табличка «16» и объявление «подъезд №2 кв 17–32»: "
                "16 квартир на подъезд → 4 этажа; 3 подъезда, серый силикат, "
                "оранжевые ромбы; паспорта дома 16 нет",
    },
    {
        "way": "738456820", "addr": "", "point": 55, "view": "055_150.jpg",
        "confidence": "medium", "levels": 4, "underground": 1, "height": 12.0,
        "tags": {"building:colour": "#B9B9B1", "building:material": "brick",
                 "roof:colour": "#4A4A4A", "roof:material": "metal"},
        "note": "4 жилых этажа + цоколь (5 рядов окон), 2 подъезда, серый "
                "силикат, оранжевые наличники/ромбы, тёмно-серая крыша; "
                "прямого номера нет — вероятно дом 12 или 15",
    },
    {
        "way": "738456824", "addr": "", "point": 45, "view": "045_180.jpg",
        "confidence": "medium", "levels": 2, "underground": 0, "height": 6.0,
        "tags": {"building:colour": "#D9C9A5", "building:material": "brick",
                 "roof:colour": "#6B7F6B", "roof:material": "metal"},
        "note": "2-эт. общественное/торговое здание: большие витрины, зелёные "
                "панели, металлический козырёк, парковка; табличка не "
                "читается, в паспортах МКД нет",
    },
    {
        "way": "108120488", "addr": "5А", "point": 48, "view": "048_000.jpg",
        "confidence": "medium", "levels": 2, "underground": 0, "height": 6.0,
        "tags": {"building:colour": "#D9C9A5", "building:material": "brick",
                 "roof:colour": "#5A5A5A", "roof:material": "metal"},
        "note": "2-эт. магазин: бежевый кирпич с оранжевыми полосами, "
                "оранжевая дверь, зелёная вывеска «8–21», каменное крыльцо",
    },
    {
        "way": "738456822", "addr": "8А", "point": 28, "view": "028_300.jpg",
        "confidence": "medium", "levels": 2, "underground": 0, "height": 7.0,
        "tags": {"building:colour": "#D0D0C8", "building:material": "plaster",
                 "roof:colour": "#6A6A6A", "roof:material": "metal"},
        "note": "светлое 2-эт. здание за деревьями, перед ним детская "
                "площадка; вероятно детсад/школа/клуб; фасад с 122 м не "
                "читается",
    },
    {
        "way": "1380232720", "addr": "", "point": 44, "view": "044_180.jpg",
        "confidence": "medium", "levels": 2, "underground": 0, "height": 6.5,
        "tags": {"building:colour": "#E8E0D0", "building:material": "brick",
                 "roof:colour": "#8A8A8A", "roof:material": "metal"},
        "note": "2-эт. белый кирпич с красными арочными наличниками и ромбами, "
                "серый вальмовый roof, центральный dormer, 4 окна на этаж",
    },
    {
        "way": "1380232721", "addr": "", "point": 49, "view": "049_180.jpg",
        "confidence": "medium", "levels": 2, "underground": 0, "height": 6.5,
        "tags": {"building:colour": "#E8E0D0", "building:material": "brick",
                 "roof:colour": "#8A8A8A", "roof:material": "metal"},
        "note": "пара к 720: 2-эт. светлый дом, серый вальмовый roof, "
                "небольшой dormer, 2 окна на этаж",
    },
    {
        "way": "1380232723", "addr": "", "point": 22, "view": "022_120.jpg",
        "confidence": "medium", "levels": 1, "underground": 0, "height": 4.0,
        "tags": {"building:colour": "#D9C9A5", "building:material": "brick",
                 "roof:colour": "#6B4A3A", "roof:material": "metal"},
        "note": "1,5-эт. бежевый дом с коричневой крышей и двумя трубами; "
                "перед ним зелёный сарай/гараж",
    },
    {
        "way": "738463416", "addr": "", "point": 50, "view": "050_300.jpg",
        "confidence": "medium", "levels": 1, "underground": 0, "height": 3.5,
        "tags": {"building:colour": "#E8E0D0", "building:material": "brick",
                 "roof:colour": "#8B4A3A", "roof:material": "metal"},
        "note": "1-эт. белый кирпичный дом, красные угловые вставки, красная "
                "металлическая крыша, чердачный фронтон, палисадник, знак «дети»",
    },
    {
        "way": "738463417", "addr": "", "point": 52, "view": "052_270.jpg",
        "confidence": "medium", "levels": 1, "underground": 0, "height": 4.0,
        "tags": {"building:colour": "#D0D0C8", "building:material": "wood",
                 "roof:colour": "#3F7F5F", "roof:material": "metal"},
        "note": "1,5-эт. серый дом, зелёная металлическая крыша, чердачное "
                "окно, спутниковая тарелка, зелёный забор",
    },
    {
        "way": "738463418", "addr": "", "point": 52, "view": "052_300.jpg",
        "confidence": "medium", "levels": 1, "underground": 0, "height": 4.0,
        "tags": {"building:colour": "#D0D0C8", "building:material": "wood",
                 "roof:colour": "#3F7F5F", "roof:material": "metal"},
        "note": "пара к 417: 1,5-эт. серый дом, зелёная крыша, чердачное окно, "
                "красное кирпичное крыльцо",
    },
]


def main():
    data = json.loads(PATH.read_text(encoding="utf-8"))
    obs = data.setdefault("observations", [])
    known = {str(o.get("way")) for o in obs}
    added = 0
    for item in NEW:
        if item["way"] in known:
            continue
        obs.append(item)
        known.add(item["way"])
        added += 1
    data["updated"] = datetime.now().strftime("%Y-%m-%d")
    PATH.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n",
                    encoding="utf-8")
    print(f"добавлено {added}, всего {len(obs)}")


if __name__ == "__main__":
    main()
