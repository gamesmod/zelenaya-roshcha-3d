## Краткое описание / Short summary (RU)

<!-- 1–3 предложения: что изменилось и зачем -->

## Short summary (EN)

<!-- 1–3 sentences: what changed and why -->

## Core GeoJSON schema (buildings / `data/core.geojson`)

Обязательные `properties` Feature (см. `docs/data-package.md`, store `docs/geojson-building-sync.md`):

| Поле | Назначение |
|---|---|
| `building_id` | OSM way id |
| `height_m` / `height` | высота, м (алиас для BlenderGIS) |
| `levels` / `building_levels` | надземные этажи |
| `roof_type` / `roof_shape` | тип крыши (`roof:shape`) |
| `roof_material` | материал крыши |
| `wall_material` | материал стен |
| `building` / `building_use` / `use` | класс/use для OSM2World / Blosm |
| `facade_ref` / `panorama_ref` | фасад / oid панорамы |
| `addr` | `{ place, street, housenumber, label }` |
| `source` / `sources` | главный и все источники |
| `osm_tags` | готовые OSM-теги для тулов |
| `gap_*` / `gaps` / `unresolved` | пробелы |
| `geometry` | Polygon `[lon,lat]` или null + `gap_footprint` |

Координаты — внутри `data/world_boundary.geojson` (иначе AABB `[world]`).

## Primary sources (online Runet; local = cache)

Первичные источники атрибутов МКД — **онлайн Runet** (кадастр / паспорта).
Файлы в репо — **кэш** выгрузки, не первоисточник:

| Источник | URL / вход |
|---|---|
| Реестр МКД mkdbase.ru (агрегатор ГИС ЖКХ + «Реформа ЖКХ») | https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/ |
| Карточки домов (пример) | https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/ul-bez-nazvaniya/ |
| Кэш паспортов | `data/houses_passport.json` ← `scripts/fetch_passports.py` |
| Кэш панорам / наблюдений | `data/pano/*` (Яндекс: `api-maps.yandex.ru`, `pano.maps.yandex.net`) |
| Step0 dump | `docs/step0/buildings_ring.json` (исторический Overpass) |

Обновление кэша паспортов: `python3 scripts/fetch_passports.py`.

## OSM writeback / auth

- Dry-run: `python3 scripts/osm_writeback.py --dry-run --from-geojson data/buildings.geojson`
- Live push **только** с credentials и явным `--push` (CI **не** пушит).
- Env (имена): `OSM_OAUTH_ACCESS_TOKEN` (+ опц. `OSM_OAUTH_CLIENT_ID` / `OSM_OAUTH_CLIENT_SECRET`) или `OSM_USER`+`OSM_PASS`; опц. `OSM_API_URL`.
- Пути поиска секретов (без значений): `~/.osmrc`, `~/.config/osm/`, repo `.env` / `.env.local`, Cursor secrets — в этой среде обычно **отсутствуют**.

## Проверка / Verification

- [ ] `python3 scripts/validate_buildings_geojson.py --check-drift`
- [ ] `python3 scripts/osm_writeback.py --dry-run --fail-on-fillable-gaps --from-geojson data/buildings.geojson`
- [ ] При необходимости: `godot --headless --path .` без ошибок
