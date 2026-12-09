# GeoJSON building sync — Зелёная Роща

Единый слой зданий для 3D-пайплайна: контуры OSM + атрибуты из **рунет
кадастра/паспортов** (primary) и публичной картографии (secondary) →
`data/buildings.geojson`. Локальные JSON/OSM/pano — **кэш**.

Пилот может идти только из закоммиченного кэша; закрытие новых пробелов —
по primary/secondary policy в `AGENTS.md` (§4–§6). Overpass read — без ключа;
Yandex geocode/static — только с ключами владельца (не выдумывать).

Связанные документы: `docs/data-package.md`, `docs/passports.md`,
`docs/discrepancies.md`, `docs/pano.md`, `docs/osm_writeback.md`,
`docs/osm_building_tags.md`, `docs/ci.md`,
`scripts/fetch_passports.py`, `scripts/sync_buildings_geojson.py`,
`scripts/validate_buildings_geojson.py`, `scripts/osm_writeback.py`.

---

## 1. Цель

1. Читать здания из `data/area.osm` (и при необходимости Overpass по bbox `[world]`).
2. Находить пробелы: footprint, height, roof type/material, wall material.
3. Дополнять: **сначала** рунет primary (mkdbase / ГИС ЖКХ / Реформа / ЕГРН),
   затем secondary cartography (OSM, Yandex, Google, …) для оставшихся gaps.
4. Писать единый GeoJSON FeatureCollection с атрибутами и **тегом источника**.
5. Помечать неразрешённые пробелы флагами `gap_*` / `gaps[]`.

Скрипт: `scripts/sync_buildings_geojson.py` → `data/buildings.geojson`.

---

## 2. Источники и приоритет

**Конфликт: кадастр/паспорт (primary) побеждает** картографию.

Геометрия footprint: OSM / Overpass (cartography), если primary не даёт контур.

### Primary (рунет) + кэш

| Приоритет | Источник | Онлайн / кэш | Что даёт |
|---:|---|---|---|
| 0 | Caller / special case | код (`SPECIAL_CASES`) | Жёсткие правки (дом 5) |
| 1 | ГИС ЖКХ via **mkdbase.ru** | https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/ (+ house URLs); кэш `data/houses_passport.json` | floors_above, walls, addr, year, cadastre… |
| 1b | Реформа ЖКХ (alt) | те же карточки mkdbase (`*_alt`) | альтернативные этажность/площадь |
| 1c | ЕГРН (**kadbase.ru**) | сверка в `docs/discrepancies.md` | этажность/площадь/кадастр |

### Secondary (публичная картография) — только оставшиеся gaps

| Приоритет | Источник | Доступ | Что даёт |
|---:|---|---|---|
| 2 | Yandex panoramas / obs | кэш `data/pano/*`; live pano **без** API key (Referer); geocode/static **нужны** `YANDEX_MAPS_API_KEY` / `YANDEX_STATIC_API_KEY` | levels, height, materials, colours, facade |
| 3 | OSM tags / Overpass | `data/area.osm` / overpass — **без ключа** | footprint, levels, height, roof:*, material, addr |
| 4 | Google Maps | визуально; programmatic key **не задан** | визуальная сверка levels/roof |
| 5 | Step0 cache | `docs/step0/buildings_ring.json` | запасной ring/tags |
| 5b | Прочая публичная картография | URL в `sources[]` | точечные gaps |

### Bbox

Только `project.godot` → `[world]`:

```
min_lat=57.546781  min_lon=38.328535
max_lat=57.557589  max_lon=38.342019
```

Здания с центроидом вне рамки отбрасываются (как `_in_frame` в `world.gd`).

### Overpass (опционально)

```
[out:json][timeout:60];
(
  way["building"](57.546781,38.328535,57.557589,38.342019);
  relation["building"](57.546781,38.328535,57.557589,38.342019);
);
out body;
>;
out skel qt;
```

Пилот по умолчанию: `--no-overpass` (только файлы в git).

---

## 3. Feature Collection schema

```json
{
  "type": "FeatureCollection",
  "name": "zelenaya-roshcha-buildings",
  "crs": { "type": "name", "properties": { "name": "EPSG:4326" } },
  "generated": "ISO-8601",
  "bbox": [min_lon, min_lat, max_lon, max_lat],
  "generator": "sync_buildings_geojson.py",
  "features": [ /* Feature */ ]
}
```

### Feature

| Поле | Тип | Описание |
|---|---|---|
| `type` | `"Feature"` | |
| `id` | string/number | = `building_id` (OSM way id) |
| `geometry` | `Polygon` \| `null` | Кольцо `[lon, lat]` (замкнутое). `null` → `gap_footprint` |
| `properties` | object | см. ниже |

### `properties` (минимум)

| Свойство | Тип | Описание |
|---|---|---|
| `building_id` | string | OSM way id (напр. `"738456821"`) |
| `osm_type` | string | `"way"` (пилот; relations — позже) |
| `building` | string \| null | OSM `building` value (`yes`, `apartments`, …) |
| `building_use` | string \| null | OSM `building:use` |
| `height_m` | number \| null | OSM `height` |
| `min_height_m` | number \| null | OSM `min_height` |
| `levels` | number \| null | OSM `building:levels` (надземные / floors_above) |
| `levels_underground` | number \| null | OSM `building:levels:underground` |
| `building_min_level` | number \| null | OSM `building:min_level` |
| `flats` | number \| null | OSM `building:flats` |
| `roof_type` | string \| null | OSM `roof:shape` (wiki values only) |
| `roof_material` | string \| null | OSM `roof:material` |
| `roof_colour` | string \| null | OSM `roof:colour` |
| `roof_levels` | number \| null | OSM `roof:levels` |
| `roof_height_m` | number \| null | OSM `roof:height` |
| `roof_orientation` | string \| null | OSM `roof:orientation` (`along`/`across`) |
| `roof_direction` | string \| null | OSM `roof:direction` |
| `roof_angle` | number \| null | OSM `roof:angle` |
| `wall_material` | string \| null | OSM `building:material` |
| `wall_material_ru` | string \| null | «Кирпич» из паспорта (не OSM) |
| `building_colour` | string \| null | OSM `building:colour` |
| `name` | string \| null | OSM `name` |
| `start_date` | string \| null | OSM `start_date` ← passport year |
| `architect` | string \| null | OSM `architect` |
| `ref` | string \| null | OSM `ref` |
| `image` | string \| null | OSM `image` (публичный URL) |
| `wikimedia_commons` | string \| null | OSM `wikimedia_commons` |
| `osm_tags` | object | Exact canonical OSM key→value for writeback (allowlist in `docs/osm_building_tags.md`) |
| `cadastre` | string \| null | **GeoJSON-only** (ЕГРН); не писать выдуманный OSM-ключ |
| `entrances` | number \| null | **GeoJSON-only** count from passport |
| `facade_ref` | string \| null | Путь фасада (project) |
| `panorama_ref` | string \| null | oid панорамы |
| `source` | string | Главный источник |
| `sources` | string[] | Все источники |
| `addr` | object \| null | `{ housenumber, place, street, city, suburb, postcode, country, full, housename, unit, floor, label }` → `addr:*` |
| `passport_house` | string \| null | Ключ паспорта |
| `confidence` | string \| null | `high` / `medium` / `low` |
| `note` | string \| null | OSM `note` / свободная заметка |
| `gap_*` / `gaps[]` / `unresolved` | | По каждому применимому каноническому полю после опроса источников |

`geometry` — всегда GeoJSON `Polygon` coordinates `[[[lon,lat],…]]` (внешнее кольцо против часовой / как в OSM). Дыры multipolygon в пилоте не собираются.

---

## 4. Workflow

```
┌─────────────────┐     ┌──────────────────────┐
│ data/area.osm   │────▶│ parse buildings      │
│ (+ Overpass?)   │     │ filter by [world] bbox│
└─────────────────┘     └──────────┬───────────┘
                                   │ detect gaps
                                   ▼
              PRIMARY Runet (mkdbase / ГИС ЖКХ / Реформа / kadbase)
              └─ refresh cache houses_passport.json when needed
                                   │ remaining gaps
                                   ▼
              SECONDARY: Yandex / OSM / Google / step0 cache / …
              conflict → keep cadastral; tag all in sources[]
                                   ▼
                        SPECIAL_CASES → gap_* → buildings.geojson
                                   ▼
                        dry-run / OAuth writeback (§10)
```

### Шаги агента / скрипта

1. **Monitor/read** — парсинг `area.osm`; опционально `--overpass` для сверки.
2. **Detect gaps** — height / levels / roof_* / wall_material / addr / facade.
3. **Primary** — рунет кадастр/паспорта (live или кэш); см. `AGENTS.md` §4.
4. **Secondary** — только оставшиеся gaps: Yandex pano/maps, OSM tags, Google visual, step0.
5. **Tag** — `source` + `sources[]` (кадастр побеждает при конфликте).
6. **Store** — FeatureCollection EPSG:4326.
7. **Flag** — `unresolved=true` + `gaps[]`; сводка `gap_counts`.
8. **Writeback** — §10; без токена только dry-run + auth URL.

### Команды

```bash
# пилот только из git
python3 scripts/sync_buildings_geojson.py

# с опциональным Overpass (без ключей)
python3 scripts/sync_buildings_geojson.py --overpass

# другой выход
python3 scripts/sync_buildings_geojson.py -o data/buildings.geojson
```

---

## 5. Правила слияния полей

| Поле | Порядок |
|---|---|
| `geometry` | OSM way nodes → (step0 geometry если OSM ring битый) |
| `levels` | special → **passport/ГИС** `floors_above` → yandex obs.levels → OSM `building:levels` → google visual |
| `height_m` | special → passport-derived → obs.height → levels×3.0 → OSM `height` |
| `roof_type` | special → yandex/google visual → OSM `roof:shape` → (иначе gap) |
| `roof_material` | special → obs → OSM `roof:material` |
| `wall_material` | special → **passport.walls** → obs → OSM |
| `addr` | **passport/mkdbase** → OSM addr:* → obs → special |
| `facade_ref` | special / известные файлы по way → null |
| `panorama_ref` | obs-linked oid / docs/pano.md table → nearest within 60 m |

При любом споре паспорт/ГИС/ЕГРН **не** перетирается Yandex/Google/OSM.

Маппинг материалов паспорта → канон: `Кирпич`→`brick`, пусто→null.

Высота по этажам: **3.0 м / этаж** (как `TagTable.FLOOR_HEIGHT`), если нет явной `height`.

Для домов 12/15/19 паспорт `floors` включает подвал — брать `floors_above` (`docs/discrepancies.md`).

---

## 6. Special case: дом 5 (way `738456821`)

| Поле | Значение | Основание |
|---|---|---|
| `building_id` | `"738456821"` | OSM |
| `addr.housenumber` | `"5"` | caller + world.gd / village_addresses |
| `addr.place` | `"посёлок Зелёная Роща"` | |
| `levels` | `3` | passport + observation |
| `height_m` | `9.0` | observation / 3×3 |
| `roof_type` | `"mansard"` | caller + pano 2026-12-09: крутые зелёные скаты; дормеры/эркер — белый сайдинг |
| `roof_material` | `"metal_tile"` | **caller**: железная черепица |
| `roof_material_ru` | `"железная черепица"` | |
| `wall_material` | `"brick"` | obs + passport |
| `wall_material_ru` | `"Кирпич"` | passport |
| `building_colour` | `"#D9C9A5"` | observation |
| `roof_colour` | `"#3F7F5F"` | observation |
| `facade_ref` | `"data/pano/house5_facade.png"` | committed texture |
| `panorama_ref` | `"1302429661_653696860_23_1747309610"` | docs/pano.md №2 (фасад дома 5) |
| `source` | `"special_case"` | |
| `sources` | включает `special_case`, `observation`, `passport`, `osm`, `pano` | |

OSM сейчас: `roof:material=metal` без `roof:shape`. Special case **перекрывает** материал на `metal_tile` и задаёт `mansard`.

---

## 7. Gap flags — семантика

| Flag | Условие `true` |
|---|---|
| `gap_footprint` | geometry отсутствует или < 4 уникальных вершин |
| `gap_height` | `height_m` is null |
| `gap_levels` | `levels` is null |
| `gap_roof_type` | `roof_type` is null |
| `gap_roof_material` | `roof_material` is null |
| `gap_wall_material` | `wall_material` is null |
| `gap_addr` | нет `addr.housenumber` |
| `gap_facade` | нет `facade_ref` (ожидаемо для большинства) |
| `gap_panorama` | нет `panorama_ref` |

`gaps` — машинный список коротких имён: `footprint`, `height`, `levels`, `roof_type`, `roof_material`, `wall_material`, `addr`, `facade`, `panorama`.

Для отчётов пилота: `facade`/`panorama` gaps **информативные** (массово unresolved); критичные для 3D-меша — `footprint`, `height`/`levels`, `roof_*`, `wall_material`.

---

## 8. Атрибуция

- Контуры и базовые теги: © OpenStreetMap contributors, ODbL 1.0.
- Панорамы / фасады / спутник: © Яндекс.
- Паспорта / кадастр: mkdbase.ru (агрегатор ГИС ЖКХ + «Реформа ЖКХ»), сверки ЕГРН/kadbase — см. `docs/passports.md`, `docs/discrepancies.md`.
- Google Maps — только как secondary visual; © Google.

Не коммитить секреты. Ключи **не выдумывать**:
- Overpass / OSM read / Yandex pano+sat (Referer) — без ключа;
- `YANDEX_MAPS_API_KEY`, `YANDEX_STATIC_API_KEY` — для geocode/static;
- OSM write — OAuth2 `.osm_token` (см. `docs/osm_writeback.md`).

---

## 9. Статус пилота

- [x] Schema + workflow (этот файл).
- [x] Draft `scripts/sync_buildings_geojson.py`.
- [x] Special case дом 5.
- [x] Выход `data/buildings.geojson` из committed data.
- [x] Project policy (`AGENTS.md` §4–§6): Runet primary, cartography secondary.
- [x] `scripts/osm_writeback.py` — OAuth2 authorize/exchange, `.osm_token`, dry-run / conditional push.
- [ ] Live OSM push (~20 ways) — только когда `.osm_token` уже есть у владельца.
- [ ] Relation multipolygon buildings.
- [ ] Автопривязка фасадов ко всем МКД (после assets-пайплайна).
- [x] CI-проверка: `.github/workflows/geojson-buildings.yml` + schema/boundary/drift/fillable gaps (`docs/ci.md`).

---

## 10. OSM writeback (API, не только Overpass)

Overpass / `area.osm` — **чтение**. Закрытие пробелов в публичном OSM —
**запись** через Editing API 0.6 + **OAuth2**. Details: `docs/osm_writeback.md`,
policy `AGENTS.md` §6.

### Когда писать обратно

| Пишем в OSM | Не пишем |
|---|---|
| Gap закрыт из **primary** Runet и/или secondary с тегом в `sources[]` | Поля всё ещё в `gaps[]` / `unresolved` |
| Tag-only на существующих ways | Новая геометрия без ревью |
| Кадастр победил при конфликте | Выдуманные теги / секреты |

### Команды

```bash
# dry-run + (если нет токена) точные browser-шаги и authorize URL
python3 scripts/osm_writeback.py --osmchange data/area_updates.osmChange

# обмен code → .osm_token (токен не печатается)
python3 scripts/osm_writeback.py --exchange-code 'PASTE_CODE'

# live push ~20 ways — ТОЛЬКО если .osm_token уже есть
python3 scripts/osm_writeback.py --push --osmchange data/area_updates.osmChange
```

Подготовка osmChange: `python3 scripts/osm_update_heights.py`.

### Auth

- Scopes: `write_api` `read_prefs`; token file **`.osm_token`** (gitignored).
- Yandex keys **не** используются для OSM write; нужны только для secondary geocode/static.
- На среде агента без `.osm_token` — push запрещён (exit 2) после dry-run + auth URL.
