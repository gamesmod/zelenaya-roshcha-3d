# Архитектура Zelenaya Roshcha 3D

Godot 4.3 (Forward+ на desktop, gl_compatibility на web), только GDScript, ноль плагинов.
Сцена `scenes/main.tscn` содержит один узел `Main`; мир строится из OSM во время загрузки.

## Автозагрузки

1. **WorldConfig** — единственный источник bbox. Читает `[world]/bbox/*` из
   `project.godot`, проверяет `origin/mode="web_mercator"`, считает `extent_m` и
   `project_scale = cos(center_lat)`. Печатает строку самопроверки:
   `WorldConfig: bbox ... | ~520 x 394 м AABB + point-in-polygon | origin web_mercator`.
   При отсутствии ключей `valid=false`, `project()` возвращает `Vector2.ZERO`,
   HUD показывает «bbox не сконфигурирован».
2. **TileService** — тайлы Яндекса, кэш `user://tiles/<sha256("sat:z:x:y")>.jpg`,
   проверка `WorldConfig.valid`, офлайн-режим (`--offline`), копирование
   `res://tile_cache/` в `user://` при первом запуске, очередь и счётчик для HUD.
   Тайлы — EPSG:3395; формула та же, что в `fetch_tiles.py`.

## Поток данных

```
data/area.osm
   └─ OSMReader.gd   потоковый парсер (строки, без DOM):
        nodes/ways/relations, мультиполигоны (Волга, лес, промзоны)
   └─ TagTable.gd    тег → слой/ширина/высота/цвет/адрес
   └─ FeatureBuilder.gd  SurfaceTool → ArrayMesh:
        здания (стены + крыши + holes), дороги-ленты + осевая/пунктир,
        вода (−0,3 м) + берега, лес/зоны (RDP), маркеры, боксы LOD
   └─ World.gd       чанки 256 м, 4×5 = 20 (рамка — границы Яндекса, 805×1203 м); слои; LOD; клик; подписи
   └─ CameraRig.gd   SpringArm3D + Camera3D: WASD, колесо, ПКМ, F11
   └─ HUD.gd         загрузка, слои, карточка адреса, атрибуция, счётчик тайлов
```

`World.build()` — корутина: стадии `OSM`, `здания`, `дороги`, `вода`, `лес/зоны`,
`чанки`, `маркеры/подписи`; прогресс идёт в HUD. Headless-сборка на 4.3 занимает
около 2 с; чанки строятся по 3 за кадр.

## Чанки и слои

- Чанк 256×256 м, `nx=12`, `ny=11`, `origin=(-1536,-1408)` — центр рамки в (0,0).
- Одна `MeshInstance3D` на слой на чанк: `Ground_x_y`, `Roads_x_y`,
  `BuildingsDetail_x_y`, `BuildingsBox_x_y`, `Water_x_y`, `Forest_x_y`, `Green_x_y`.
  Пустые чанки не создаются (проверка `get_surface_count()==0`).
- Земля: одна текстура `ground_cache/chunk_x_y.png` 258×258 на чанк (1 px поля),
  UV 1…257, поэтому шов между чанками не читается. Центр (радиус 700 м) — z17
  (1 м/px), периферия — z16 (2 м/px).
- Клик: `PhysicsRayQueryParameters3D` по слою коллизии 2, `StaticBody3D` с
  `ConcavePolygonShape3D`; карточка адреса из `TagTable.address_info`.
- Подписи: `Label3D` улиц и «Зелёная Роща» на 2,5 м; маркеры — MultiMesh
  (столбик + сфера), дальше 200 м — крест на группу.

## LOD

Порог 400 м от фокуса: ближе — детальный меш с фасадами, дальше — бокс без окон.
Фасадный шейдер: окна, цоколь, шум ±2 %; панорамы Яндекса отключены (endpoint
`pano.maps.yandex.net` не подтверждён, 403), поэтому материал всегда процедурный.

## Тайлы и офлайн

- URL: `https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0&x={x}&y={y}&z={z}&lang=ru_RU`
  (HTTP 200, JPEG 256×256, проверено 2026-11-28); домены — в `docs/network.md`.
- z14–16 — вся область, z17 — только центр (радиус 700 м).
- Первый запуск: `TileService` копирует `res://tile_cache/` в `user://tiles/`;
  дальше игра открывается без сети. `--offline` отключает запросы полностью.
- `scripts/fetch_tiles.py` читает bbox из `project.godot`, URL — из `docs/network.md`,
  скачивает тайлы, собирает `ground_cache/` и проверяет extent (`--check`) и
  Overpass (`--verify`).

## Управление

| Клавиша | Действие |
|---|---|
| WASD | движение фокуса |
| Shift | быстрее |
| Колесо | масштаб |
| ПКМ + мышь | поворот |
| ЛКМ | адрес здания |
| L | меню слоёв |
| F11 | полный экран |

## Сборка и экспорт

- Godot 4.3-stable (ARM64-редактор в песочнице), шаблоны экспорта 4.3.stable.
- `export_presets.cfg`: Windows Desktop (x86_64, console off) и Linux (x86_64),
  `embed_pck=true`, `include_filter` — `data/*.osm`, `ground_cache/*.png`,
  `tile_cache/*.jpg` (сырые файлы читаются через `FileAccess`/`Image.load`).
- `releases/` — два бинарника; исходники и кэш — в репозитории/архиве.

## Производительность

Цель ТЗ — 60 FPS на GPU уровня GTX 1060 при обзоре всего посёлка, 45 FPS в центре
на зуме 16. В песочнице проверяется headless-сборка (2 с) и корректность мешей;
нативная проверка FPS — на машине с GPU. Число зданий 350, дорог 315 участков,
воды 48, леса 155, зон 137, маркеров 29 — все в 132 чанках.


## Панорамные фасады
Дом 5 (OSM way 738456821, «посёлок Зелёная Роща, 5») получает реальную текстуру стены из
панорамы Яндекс.Карт: `data/pano/house5_facade.png` (1024×938, кирпич с окнами).
`facade.gdshader` в режиме `panorama_enabled` подменяет процедурные окна текстурой;
`world.gd` строит для дома отдельный меш с зелёной крышей и коллайдером адреса.
UV: `panorama_uv = (0, 0, 0.12, 0.30)` — повтор фасада примерно через 8 м по стене,
текстура включена с `repeat_enable`. Остальные дома — процедурные, по ТЗ.
