# Курируемые скриншоты (`docs/verify/`)

Эта папка — каноническая галерея: отсюда не должны появляться новые файлы при
рядовом прогоне инструментов. По умолчанию все инструменты сохраняют кадры в
`tmp/verify/` (папка игнорируется, `tmp/` в `.gitignore`); чтобы осознанно
обновить галерею, добавьте флаг `--docs-shots` (или задайте свой каталог через
`--shot-dir=res://путь`).

## Команды перегенерации

```bash
# Игровые кадры: godot --path . -- --shots --docs-shots
# Бенчмарк:     godot --path . -- --bench --docs-shots
# Атмосфера:    godot --path . tools/atmosphere_test.tscn -- --docs-shots
# Рамка мира:   godot --path . tools/shot_frame.tscn -- --docs-shots
# Общие виды:   godot --path . tools/shot.tscn -- --docs-shots
```

Рядовой прогон без `--docs-shots` пишет в `tmp/verify/` и не пачкает `git status`.

## Текущие курируемые файлы

- Игровой цикл (`scripts/main.gd --shots`): `game_start.png`, `game_swing.png`,
  `game_npc.png`, `game_egg_flight.png`, `game_defeat.png`, `game_wave.png`,
  `game_wave2.png`, `game_pause.png`, `game_over.png`, `game_menu.png`,
  `game_sky.png` (`--sky-shot`); бенчмарк — `bench.png` (`--bench`).
- Атмосфера (`tools/atmosphere_test.gd`): `atmosphere_overcast.png`,
  `atmosphere_sunset.png`, `atmosphere_night.png` (+ исторические `.jpg`).
- Карты и обзор: `world_boundary_river_pano.png`, `overview_osm.png`
  (`make_overview.py`), `screenshot_3d.png`, `atmosphere_grid.jpg`,
  `atmosphere_hl2.*`, `atmosphere_palette.png`.
