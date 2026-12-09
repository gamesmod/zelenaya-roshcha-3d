#!/usr/bin/env python3
"""Скачивает паспорта МКД п. Зелёная Роща с mkdbase.ru (данные ГИС ЖКХ и
Реформы ЖКХ) и сохраняет data/houses_passport.json + docs/passports.md.

В карточках mkdbase у одного поля бывает два значения — из ГИС ЖКХ и из
«Реформы ЖКХ». Приоритет отдаётся ГИС ЖКХ, альтернатива сохраняется в
поле *_alt.
"""
import json, re, time, urllib.request, concurrent.futures
from html.parser import HTMLParser

BASE = "https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/ul-bez-nazvaniya/"
SLUGS = [
    "152613-obl-yaroslavskaya-r-n-uglichskij-p-zelenaya-roscha-d-%s/" % h
    for h in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12",
              "13", "15", "17", "18", "18a", "19", "27"]
] + [
    "obl-yaroslavskaya-r-n-uglichskij-p-zelenaya-roscha-d-17/",
    "obl-yaroslavskaya-r-n-uglichskij-p-zelenaya-roscha-d-18-liter-a/",
    "obl-yaroslavskaya-r-n-uglichskij-p-zelenaya-roscha-d-18-liter-b/",
]

SRC = {"gos-usl-icon": "ГИС ЖКХ", "gkh-usl-icon": "Реформа ЖКХ"}


class Fields(HTMLParser):
    """Пары «название поля → список значений с источником» из list__field."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.fields = []
        self._field = None
        self._depth = 0
        self._cur = None          # 'name' | 'value'
        self._items = []          # [{'text':..,'src':..}]
        self._in_item = 0
        self._item = None

    def handle_starttag(self, tag, attrs):
        if tag == "div":
            cls = (dict(attrs).get("class") or "").strip()
            if self._field is None:
                if cls == "list__field":
                    self._field = {"name": "", "value": "", "items": []}
                    self._depth = 1
                    self._cur = None
                    self._items = []
                    self._in_item = 0
            else:
                self._depth += 1
                if "list__field__name" in cls:
                    self._cur = "name"
                elif "list__field__value" in cls:
                    self._cur = "value"
                elif "ll__item" in cls and self._cur == "value":
                    self._in_item += 1
                    self._item = {"text": "", "src": ""}
        elif tag == "span" and self._field is not None and self._item is not None:
            title = dict(attrs).get("title") or ""
            for k, v in SRC.items():
                if k in title:
                    self._item["src"] = v

    def handle_endtag(self, tag):
        if tag != "div" or self._field is None:
            return
        if self._in_item and self._item is not None:
            # закрытие div'а элемента ll__item
            self._in_item -= 1
            self._items.append(self._item)
            self._item = None
        self._depth -= 1
        if self._depth == 0:
            self._field["items"] = self._items
            if self._items:
                self._field["value"] = " ".join(i["text"].strip() for i in self._items)
            self.fields.append(self._field)
            self._field = None
            self._cur = None

    def handle_data(self, data):
        if self._field is None or not self._cur:
            return
        if self._cur == "name":
            self._field["name"] += data
        elif self._item is not None:
            self._item["text"] += data
        elif self._cur == "value":
            self._field["value"] += data


def clean(s):
    return re.sub(r"\s+", " ", s or "").strip()


def pick(fields, *names):
    """Значение из ГИС ЖКХ (или единственное), альтернатива — отдельно."""
    for n in names:
        f = fields.get(n)
        if not f:
            continue
        items = [i for i in f["items"] if clean(i["text"])]
        if not items:
            # одиночное значение без элементов ll__item (обычно ГИС ЖКХ)
            v = clean(f["value"])
            if v and v not in ("0", "0,00", "0.00"):
                return v, ""
            continue
        if not items:
            continue
        gis = [i for i in items if i["src"] == "ГИС ЖКХ"]
        other = [i for i in items if i["src"] != "ГИС ЖКХ"]
        main = (gis or other)[0]
        rest = [i for i in (other or gis) if i is not main]
        alt = rest[0] if rest else None
        val = clean(main["text"])
        if val in ("0", "0,00", "0.00", ""):
            val = ""
        altv = clean(alt["text"]) if alt else ""
        if altv in ("0", "0,00", "0.00"):
            altv = ""
        return val, altv
    return "", ""


def num(s):
    m = re.match(r"^(\d+(?:[.,]\d+)?)", s or "")
    return float(m.group(1).replace(",", ".")) if m else None


def addr_from_slug(slug):
    m = re.search(r"d-(18)-liter-([ab])", slug)
    if m:
        return "18 лит. %s" % m.group(2).upper()
    m = re.search(r"d-(\d+)([a-z]?)/", slug)
    if m:
        return m.group(1) + m.group(2).upper()
    return slug


def fetch(slug):
    url = BASE + slug
    page = None
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            page = urllib.request.urlopen(req, timeout=90).read().decode("utf-8", "replace")
            break
        except Exception:
            if attempt == 3:
                raise
            time.sleep(2 + attempt * 3)
    p = Fields()
    p.feed(page)
    fields = {}
    for f in p.fields:
        k = clean(f["name"]).replace(":", "")
        if not k:
            continue
        if k not in fields:
            fields[k] = f
            continue
        # на странице бывает несколько блоков с одним названием (пустой и
        # заполненный) — объединяем значения, пустые блоки пропускаем
        cur = fields[k]
        cur["items"] += [i for i in f["items"] if clean(i["text"])]
        if clean(f["value"]):
            cur["value"] = (clean(cur["value"]) + " " + clean(f["value"])).strip()

    def g(*names):
        return pick(fields, *names)

    year, year_alt = g("Год ввода в эксплуатацию")
    yb, yb_alt = g("Год постройки")
    fl, fl_alt = g("Наибольшее количество этажей", "Этажность")
    und, und_alt = g("Количество подземных этажей")
    rooms, rooms_alt = g("Общее количество помещений")
    ent, ent_alt = g("Количество подъездов")
    lift, lift_alt = g("Количество лифтов")
    at, at_alt = g("Общая площадь дома")
    al, al_alt = g("Площадь жилых помещений")
    walls, walls_alt = g("Материал несущих стен")
    series, series_alt = g("Серия, тип постройки здания")
    heat, heat_alt = g("Тип системы отопления")
    wear, wear_alt = g("Общий износ здания")
    cad, cad_alt = g("Кадастровый номер дома")
    res, res_alt = g("Количество проживающих")
    addr, addr_alt = g("Адрес дома", "Адрес")

    floors = num(fl)
    floors_alt = num(fl_alt)
    underground = num(und)
    above = floors
    if floors is not None and floors_alt is not None and floors_alt == floors - 1.0:
        # ГИС ЖКХ посчитала цокольный (подземный) этаж в «наибольшем
        # количестве этажей», «Реформа ЖКХ» даёт число надземных этажей.
        # Для домов 1, 9, 10, 11, 13, 18 такого расхождения нет: там ГИС
        # и ЕГРН показывают надземные этажи, а подвал указан отдельно.
        above = floors_alt

    # Один год: постройка → ввод → те же поля из alt-источника. year_built_alt не храним.
    return {
        "house": addr_from_slug(slug),
        "url": url,
        "address": addr or addr_alt,
        "year_built": yb or year or yb_alt or year_alt,
        "floors": floors,
        "floors_alt": floors_alt,
        "floors_underground": underground,
        "floors_above": above,
        "rooms": num(rooms),
        "rooms_alt": num(rooms_alt),
        "entrances": num(ent),
        "elevators": num(lift),
        "area_total": num(at),
        "area_total_alt": num(at_alt),
        "area_living": num(al),
        "walls": walls or walls_alt,
        "series": series or series_alt or None,
        "heating": heat or heat_alt or None,
        "wear": num(wear),
        "cadastre": cad or None,
        "residents": num(res),
    }


def sort_key(r):
    m = re.match(r"(\d+)(.*)", r["house"])
    return (int(m.group(1)), m.group(2)) if m else (999, r["house"])


# Поля, которые не кладём в публичный houses_passport.json.
_SENSITIVE = ("cadastre", "residents", "url", "area_living")


def public_row(r: dict) -> dict:
    out = {k: v for k, v in r.items() if k not in _SENSITIVE}
    house = str(out.get("house", "")).strip()
    if house:
        out["address"] = f"п. Зелёная Роща, д. {house}"
    return out


with concurrent.futures.ThreadPoolExecutor(4) as ex:
    rows = list(ex.map(fetch, SLUGS))
rows.sort(key=sort_key)
public_rows = [public_row(r) for r in rows]
json.dump(public_rows, open("data/houses_passport.json", "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)


def f2(v):
    if v is None:
        return "—"
    return ("%.1f" % v).rstrip("0").rstrip(".")


with open("docs/passports.md", "w", encoding="utf-8") as f:
    f.write("# Домовые паспорта п. Зелёная Роща\n\n")
    f.write("Источник: реестр МКД [mkdbase.ru](https://mkdbase.ru/mkd/76-yaroslavskaya/"
            "p-zelenaya-roscha/) — агрегатор данных ГИС ЖКХ и «Реформы ЖКХ», "
            "выгрузка 28.11.2026. В посёлке 22 МКД, общая площадь 27 402 м², "
            "жилая 17 710 м². При расхождении источников приоритет у ГИС ЖКХ; "
            "второе значение — в скобках.\n\n")
    f.write("| Дом | Год | Этажей | Подз. | Помещ. | Подъездов | Общая, м² | Жилая, м² | Стены | Износ, % |\n")
    f.write("|---|---|---|---|---|---|---|---|---|---|\n")
    for r in rows:
        fl = f2(r["floors"])
        if r["floors_alt"]:
            fl += " (%s)" % f2(r["floors_alt"])
        at = f2(r["area_total"])
        if r["area_total_alt"]:
            at += " (%s)" % f2(r["area_total_alt"])
        f.write("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n" % (
            r["house"], r["year_built"] or "—", fl, f2(r["floors_underground"]),
            f2(r["rooms"]), f2(r["entrances"]), at, f2(r["area_living"]),
            r["walls"] or "—", f2(r["wear"])))
    f.write("\nОбозначения: `5 (4)` — «наибольшее количество этажей» по ГИС "
            "ЖКХ (5) и по «Реформе ЖКХ» (4); столбец «Подз.» — число "
            "подземных этажей. У домов 12, 15 и 19 ГИС включает цокольный "
            "этаж в общее число (5 = 4 надземных + 1 подземный), у остальных "
            "домов подземный этаж указан отдельно и в этажность не входит. "
            "`1725.8 (2352.5)` — площадь по ГИС ЖКХ (жилые помещения) и по "
            "«Реформе ЖКХ» (жилые + нежилые). Высота здания в 3D-модели "
            "считается по надземным этажам (`floors_above`), по 3 м на этаж. "
            "Подробный разбор — в `docs/discrepancies.md`.\n")
    f.write("\nСтруктурные карточки для игры (этажность, площади, стены; без "
            "кадастра, числа проживающих и прямых URL реестра) — в "
            "`data/houses_passport.json`.\n")
print("OK", len(rows), "houses")
