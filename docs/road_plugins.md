# Дороги: Road Generator и OSM-импортёры

Дата: 2026-11-28. Задача: асфальтовые дороги и парковки у домов, желательно
напрямую из `data/area.osm`, без ручной расстановки точек в редакторе.

## 1. Godot Road Generator (TheDuckCow)

- Источник: https://github.com/TheDuckCow/godot-road-generator
- Магазин: https://store.godotengine.org/asset/theduckcow/road-generator/
- Версия: 0.9.5 (2026-10-13), MIT, Godot 4.4+ (в магазине отмечена совместимость
  с 4.7.2).
- Установлен: `addons/road-generator/` из официального пакета Asset Store,
  плагин включён в `project.godot` → `[editor_plugins]`.
- Что умеет: процедурные ленты дорог с полосами, обочинами, жёлобом, разметкой,
  перекрёстками (`RoadIntersection`), бордюрами, коллизией, AI-полосами и
  декорациями вдоль краёв. Есть runtime-API: `RoadManager` → `RoadContainer` →
  `RoadPoint`, соединение через `connect_roadpoint()`, пересборка
  `rebuild_segments(true)`.
- Чего не умеет: импорт OSM «из коробки»; парковка — это не полигон, а широкая
  короткая лента (карман/подъезд). Перекрёстки надо создавать отдельными
  `RoadIntersection`, автоматической топологии из OSM нет.

### Замеры (Godot 4.7.2, headless)

| Сценарий | Результат |
|---|---|
| 60 RoadPoint, шаг 6 м, 2 полосы по 1,75 м | 59 сегментов, 59 мешей, 3552 вершины, ~0,53 с |
| Парковочный карман 5×8 м | 1 сегмент, 87 вершин, ~1,8 мс |
| 1 сегмент в среднем | ~0,9 мс |

Выводы для интеграции:
- На карту из ~80 участков дорог (текущая рамка 805×1203 м) уйдёт порядка
  0,3–0,6 с и несколько сотен MeshInstance3D. Для одного раза при загрузке
  приемлемо, но каждый сегмент — отдельный draw call, нужен LOD/батчинг.
- Обязательно задавать `prior_mag`/`next_mag` ≈ шаг/3: дефолтные 5 м на коротких
  OSM-сегментах дают вырожденную кривую и ошибки `Curve3D: Zero length interval`.
- Дефолтный `gutter_profile = Vector2(2.0, -0.5)` — это 2-метровый жёлоб глубиной
  0,5 м; для сельской улицы ставить `(0.3, -0.04)` или `(0, 0)`.
- Соединять точки только `connect_roadpoint()`: ручная запись
  `prior_pt_init`/`next_pt_init` в цикле создаёт self-сегменты нулевой длины.
- `RoadContainer.density = 2.0` даёт достаточную гладкость при шаге 6–8 м.

## 2. Godot Groundwork (Geo-Jagaimo)

- https://github.com/Geo-Jagaimo/godot-groundwork — MIT, Godot 4.4+, чистый
  GDScript, редакторный плагин (`addons/groundwork/`).
- Выбираешь область на карте в доке, отмечаешь Buildings / Roads / Water —
  плагин тянет данные из Overpass API и строит сцену: террейн с LOD и
  коллизией, здания, дороги-ленты по классам `highway=*`, вода.
- Дороги — обычные ribbon-меши с шириной по типу, без полос/бордюров; парковок
  и перекрёстков нет.
- Есть runtime-загрузчик `GwTerrainLoader`, кэш тайлов, атрибуция ODbL.
- Минусы для нас: работает через Overpass (нужна сеть), тянет собственный
  террейн/снимки и дублирует наш `world.gd`; локальный `data/area.osm` не
  использует. В Asset Store не опубликован (на 2026-11-28).

## 3. OpenStreetMap Racer (egore)

- https://github.com/egore/openstreetmap-racer — Godot 4, динамическая загрузка
  OSM в 3D: `osm_parser.gd`, `osm_way_builder.gd` (дороги-ленты с шириной по
  классу), тайловый менеджер, здания, трафик по графу дорог.
- **Лицензии нет** (GitHub API: `license: null`) — код нельзя копировать в
  проект. Можно использовать только как архитектурную справку.

## 4. Прочие

- **RodZill4/godot-openstreetmap** — MIT, 236★, 3D-сцены из OSM, последний push
  2024-06; проект Godot 3, не плагин для 4.x.
- **Frataj/3D-OSM-GODOT** — MIT, 39★, Godot-проект (3.x), данные из векторных
  тайлов через `pka/godot-geo-tile-loader`; дороги — чёрные линии.
- **pka/godot-geo-tile-loader** — GDExtension на Rust для Mapbox Vector Tiles,
  Godot 4; это загрузчик тайлов, а не импортёр `.osm`; нужны собранные бинарники.
- **coderbloke/godot-osm** — Nominatim/Overpass-клиенты и 2D-карта, без 3D-дорог,
  лицензии нет.
- **Kinny09/World-Map-Importer** — Overpass → Godot save-файл, без лицензии.
- Godot Asset Library API (`filter=osm`) и Asset Store (`openstreetmap`) —
  готового плагина «OSM → дороги» не найдено.

## 5. Решение

Готового совместимого плагина «локальный `.osm` → дороги Road Generator» нет.
Поэтому делаем свой мост: `OSMReader` (уже есть в проекте) → `RoadContainer` /
`RoadPoint` Road Generator. Это даёт:
- асфальтовые дороги с бордюром/жёлобом и разметкой вместо плоских лент;
- парковочные карманы у домов как короткие широкие контейнеры;
- офлайн-работу без Overpass и без сторонних лицензий;
- сохранение текущей OSM-рамки и атрибуции.

Road Generator остаётся установленным как геометрическое ядро; Groundwork и
racer — только источники идей, их код в проект не включается.
