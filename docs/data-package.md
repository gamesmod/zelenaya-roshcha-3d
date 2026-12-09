# Data package — офлайн-набор для 3D

Единый пакет геоданных посёлка Зелёная Роща для Godot (`world.gd`) и внешних
тулов (OSM2World, GDAL/dem2mesh, BlenderGIS, Blosm file-mode).

## Состав

| Путь | Роль | Обязателен в git |
|---|---|---|
| `data/core.geojson` | Алиас core-слоя зданий (= `buildings.geojson`) | да (пишет sync) |
| `data/buildings.geojson` | FeatureCollection зданий + атрибуты + gap_* | да |
| `data/world_boundary.geojson` | Рабочий контур (ручей ∩ панорамы); иначе AABB `[world]` | да |
| `data/area.osm` | OSM XML footprints + теги | да |
| `data/houses_passport.json` | **Кэш** домовых паспортов МКД | да |
| `data/pano/panoramas.json` | Индекс панорам (oid, lat/lon) | да |
| `data/pano/building_observations.json` | Наблюдения по фасадам/этажам | да |
| `data/pano/house5_facade.png` | Фасад дома 5 | да |
| `docs/step0/buildings_ring.json` | Исторический Overpass dump | да |
| `vendor/dem/*.tif` \| `*.hgt` | Локальный DEM (Copernicus и т.п.) | нет (вендор) |
| `vendor/dem/README.md` | Куда класть DEM | да |
| `vendor/geodata/zelenaya.osm` | Обрезка OSM по bbox (опц., osmium) | нет |

Историческая рамка проекта (значения ниже — прежняя выгрузка, не текущий игровой полигон). В целевой архитектуре граница берётся из `data/world_boundary.geojson` и может расширяться по решению владельца; параметры `[world]` должны быть производными. См. [world-pipeline.md](world-pipeline.md):

```
min_lon=38.328535  min_lat=57.546781
max_lon=38.342019  max_lat=57.557589
```

## Primary sources = online Runet; local files = cache

| Приоритет | Онлайн (primary) | Локальный кэш |
|---|---|---|
| Паспорта / кадастр МКД | [mkdbase.ru — п. Зелёная Роща](https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/) (агрегатор **ГИС ЖКХ** + **Реформа ЖКХ**) | `data/houses_passport.json` |
| Карточки домов | `https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/ul-bez-nazvaniya/…` | то же + `docs/passports.md` |
| Панорамы | `https://api-maps.yandex.ru/services/panoramas/1.x/…`, тайлы `https://pano.maps.yandex.net/…` | `data/pano/*` |
| Footprints | Overpass / OSM API (чтение) | `data/area.osm` |

Обновить кэш паспортов:

```bash
python3 scripts/fetch_passports.py
```

Пересобрать core GeoJSON (без сети):

```bash
python3 scripts/sync_buildings_geojson.py --no-overpass
```

## Schema (кратко)

Каждый Feature: `building_id`, `height_m`/`height`, `levels`, `roof_type`/`roof_shape`,
`roof_material`, `wall_material`, `building`/`building_use`/`use`, `facade_ref`,
`panorama_ref`, `addr`, `source`/`sources`, `osm_tags`, `gap_*`/`gaps`, `geometry`.
Полная таблица — `docs/geojson-building-sync.md`.

Атрибуты подобраны так, чтобы OSM2World / BlenderGIS / Blosm читали
`osm_tags` (`building`, `building:levels`, `height`, `roof:shape`,
`roof:material`, `building:material`, `addr:*`) без дополнительной конвертации.

## CI

`.github/workflows/geojson-buildings.yml` на каждый PR:

1. `validate_buildings_geojson.py --check-drift` — schema, geometry, boundary, package, docs;
2. `osm_writeback.py --dry-run --fail-on-fillable-gaps` — черновик writeback, **без** live push.
