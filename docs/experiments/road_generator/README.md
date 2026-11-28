# Эксперимент: Godot Road Generator

Дата: 28.11.2026.

Статус: **удалён из `main`** по решению заказчика. Эксперимент сохранён
тегом `experiment/road-generator` (вершина `49679da`, включая коммит
`fe0cb0b` с демо и зондами). В `main` плагина и зависимых от него
инструментов нет.

## Что это было

- Источник: <https://github.com/TheDuckCow/godot-road-generator>
- Версия: 0.9.5, MIT, Moo-Ack! Productions.
- Назначение: процедурные ленты дорог с полосами, обочинами, жёлобом,
  разметкой, перекрёстками и runtime-API `RoadManager` → `RoadContainer` →
  `RoadPoint`.
- Плагин был добавлен коммитом `42962c5` и включён в `project.godot`.

## Что показала проверка

Headless-прогон `tools/road_probe.tscn` на Godot 4.7.2:

```text
PROBE: Street points=60 segs=59 meshes=59 verts=3552
PROBE: ParkingPad points=2 segs=1 meshes=1 verts=87
PROBE: road_ms=529.2 pad_ms=1.8 frame_ms=58.4
```

Совместимость подтверждена, но генерация улицы из 60 точек занимает около
0,53 с; каждый сегмент — отдельный `MeshInstance3D`/draw call. Для игры
это заметная цена, а готового моста «локальный OSM → Road Generator» нет.

## Почему удалён

- Игра не использовала плагин: ссылок в `scripts/` и `scenes/` не было.
- AGENTS.md разрешает только служебный `addons/godot_mcp_toolkit`.
- 124 файла и 6,12 МБ стороннего кода плюс включённый editor-plugin.
- Дороги посёлка уже строятся процедурно из `data/area.osm` в `world.gd`.

`tools/road_probe.*`, `tools/road_demo.*` и `docs/verify/road_demo.png`
удалены из `main` вместе с плагином. `tools/perf_chunks.*` оставлен: он
не зависит от Road Generator и измеряет чанки мира.

## Как посмотреть эксперимент

```powershell
git show experiment/road-generator:addons/road-generator/README.md
git show experiment/road-generator:tools/road_probe.gd
git show experiment/road-generator:tools/road_demo.gd
```

Если эксперимент понадобится снова, делать его в отдельной ветке от тега,
а не возвращать плагин в `main` без явного исключения в AGENTS.md.
