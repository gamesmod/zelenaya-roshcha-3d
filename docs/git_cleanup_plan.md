# План очистки `.gitignore` и разбора WIP параллельного агента

Срез: **2026-11-28, ~11:09 MSK**. Ветка: `main...origin/main` — локальные коммиты
запушены, расхождения с `origin/main` нет. Параллельный агент активно работает,
поэтому статус ниже — снимок, а не гарантия неизменности.

> **Обновление на 11:11.** Параллельный агент закоммитил OSM-обновление и небо
> (`78e6aac`, `88b54ef`, `0dc5ddc`) и уже запушил последний коммит: ветка снова
> `main...origin/main`. Сразу после этого начался новый прогон: изменены 15
> отслеживаемых скриншотов (`atmosphere_*`, `game_*`, `yandex_frame_*`),
> `scripts/main.gd`, `player.gd`, `village_detail.gd`, `tools/shot_frame.gd`;
> появились `docs/pano_tour/unmatched*`, `scripts/pano_unmatched.py`,
> `scripts/pano_buildings_map.py`. `data/area_updated.osm` ошибочно
> отслеживается. Это движущаяся цель: перед выполнением плана перепроверьте
> `git status`. Принципы плана от этого не меняются.

> **Обновление на 11:23.** По решению заказчика `road-generator` удалён из
> `main`. Эксперимент сохранён тегом `experiment/road-generator` (вершина
> `49679da`, включая `fe0cb0b` с демо и зондами). Удалены 124 файла плагина,
> `tools/road_probe.*`, `tools/road_demo.*` и `docs/verify/road_demo.png`;
> `tools/perf_chunks.*` оставлен. Плагин убран из `project.godot`, правило
> `addons/road-generator/` добавлено в `.gitignore`.

## 1. Что произошло с момента прошлого отчёта

Параллельный агент оформил и запушил серию коммитов:

| Коммит | Содержание | Замечания |
|---|---|---|
| `42962c5` | дорожный генератор, объёмное небо, `.gitignore`, `.gitattributes`, скрипты, инструменты, скриншоты | Самый крупный коммит; смешаны разные темы. `addons/road-generator` — третья сторона |
| `20ede4b` | актуализация сравнения панорам, игровые скриншоты, новые границы мира | Рамка уменьшена до 805×1203 м по `bounded_by` Яндекса |
| `4d288b8` | `data/bounds_yandex.json`, чистка фасадов, фильтр `_in_frame` | Удалены 7 фасадов из `docs/pano_tour/facades` |
| `1679eb8` | новый `game_start.png` | — |
| `1d9111a` | кадры поражения, полёта яйца, NPC, волн; `docs/bbox.md` | — |
| `dd8bcbe` | небо 96×64, границы 805×1203 м | 96×64 по таблице даёт ~47 FPS — ниже цели 60 |
| `fc97f4f` | свежий `bench.png` | Скриншот перезаписывается при каждом замере |
| `1e144ba` | проверка новой рамки Яндекса, `tools/shot_frame.*`, `tools/new_coords.py` | `shot_frame.gd` пишет прямо в `docs/verify` |
| `78e6aac` | финальный `bench.png` | — |
| `88b54ef` | OSM-обновление, `area_updated.osm`, небо, `village_detail`, `tools/village_origin.py` | `area_updated.osm` закоммичен, хотя это сгенерированная копия |
| `0dc5ddc` | координаты посёлка, `world_config.gd`, `game.gd`, `player.gd`, `shot_frame.gd`, `docs/sky_volumetric.md` | Был запушен после среза; на 11:11 ветка синхронизирована |

Ключевые содержательные изменения:

- **Границы мира** переведены на прямоугольник Яндекс.Геокодера:
  `57.546781…57.557589` широты и `38.328535…38.342019` долготы, запас `padding_m=0`.
  Это **не расширение**, а сужение рамки; старые объекты за рамкой теперь
  отфильтровываются в `world.gd` (`_in_frame`). Решение зафиксировано в
  `data/bounds_yandex.json` и `docs/bbox.md`.
- **Небо** переведено на 96×64 шага облаков. По таблице `docs/sky_volumetric.md`
  это ~47 FPS на GTX 1060 при 2560×1369; 64×40 даёт ~70 FPS. Это осознанный
  размен качества на скорость, но он конфликтует с целью 60 FPS.
- **Дорожный генератор** `addons/road-generator` (MIT, v0.9.5) добавлен в проект
  и включён в `project.godot`. Поиск по `scripts/`, `scenes/`, `tools/` показывает,
  что он используется **только** в `tools/road_probe.gd`; игровые скрипты и сцены
  его не используют. При этом AGENTS.md разрешает только служебный
  `addons/godot_mcp_toolkit`.
- **`.gitignore`** переработан: добавлены `/android/`, `addons/godot_mcp_toolkit/`,
  `.manus/`, `data/pano/tiles0/`, `__pycache__/`, `*.pyc`, `headless_*.txt`,
  `docs/verify/debug_sky.png`, `docs/verify/sky_steps_*.png`,
  `docs/pano_tour/index_part.json`; правила сгруппированы по смыслу.
  **Опасная версия с удалёнными правилами не попала в историю.**
- **`.gitattributes`** добавлен: `* text=auto eol=lf`. Это полезно, но при
  `git add` появляются предупреждения о CRLF в панорамных `.md`/`.json`.

### 1.1. `road-generator`: текущий статус и решение

**Статус на 11:18:**

- 124 файла, 6,12 МБ, MIT, версия 0.9.5 (Moo-Ack! Productions), добавлен
  коммитом `42962c5`.
- Включён в `project.godot` в `[editor_plugins]` вместе с MCP toolkit.
- В игровых скриптах и сценах ссылок нет. Плагин используют только
  инструменты: `tools/road_probe.gd` (3 отслеживаемых файла) и новые
  `tools/road_demo.gd/.tscn` + `docs/verify/road_demo.png` (пока untracked).
- Headless-проверка `godot --headless --path . tools/road_probe.tscn` на
  Godot 4.7.2 прошла: `PROBE: Street points=60 segs=59 meshes=59 verts=3552`,
  `road_ms=529.2`, `pad_ms=1.8`, `frame_ms=58.4`. Совместимость есть, но
  генерация 60 точек занимает ~0,53 с — для рантайма игры это заметно.
- AGENTS.md: «Без сторонних плагинов, кроме служебного
  `addons/godot_mcp_toolkit`». Текущее использование — нарушение.

**Вывод (выполнен):** в `main` плагин не нужен. Он не участвовал в игре,
добавлял 6,12 МБ и 124 файла стороннего кода, а также включал editor-plugin.
**Плагин удалён из main, эксперимент сохранён отдельно:**

1. Сохранить ветку/тег `experiment/road-generator` или патч
   `docs/experiments/road_generator.patch` со ссылкой на upstream
   `https://github.com/TheDuckCow/godot-road-generator`, версией 0.9.5 и
   результатами `road_probe`.
2. В main: `git rm -r addons/road-generator`, убрать
   `res://addons/road-generator/plugin.cfg` из `[editor_plugins]` в
   `project.godot`.
3. Удалить/архивировать `tools/road_probe.*`, `tools/road_demo.*`,
   `docs/verify/road_demo.png`. `tools/perf_chunks.*` оставить — он не
   зависит от плагина и полезен для замеров мира.
4. Добавить `addons/road-generator/` в `.gitignore`, чтобы плагин случайно
   не вернулся.
5. Коммит: `Чистка: убрать экспериментальный road-generator`.

**Выполнено на 11:23:** тег `experiment/road-generator` создан; удалены
124 файла `addons/road-generator`, `tools/road_probe.*`, `tools/road_demo.*`
и `docs/verify/road_demo.png`; `project.godot` оставляет только MCP toolkit;
`addons/road-generator/` добавлен в `.gitignore`; сохранён
`docs/experiments/road_generator/README.md`; `tools/perf_chunks.*` не тронут.
Удаление фиксируется коммитом `Чистка: убрать экспериментальный road-generator`.

История всё равно останется с 6,12 МБ плагина; полная очистка истории —
отдельное решение с force-push, не делать без согласования.

**Критерий «игра реально использует» (а не только инструменты):**

1. В `scenes/main.tscn` или в сцене, которую игра инстанцирует, есть узлы
   `RoadManager`, `RoadContainer`, `RoadPoint` или `RoadLane`.
2. Runtime-скрипты игры (`scripts/main.gd`, `scripts/world.gd`,
   `scripts/game.gd`, `scripts/player.gd`) ссылаются на классы плагина.
3. Отключение плагина ломает игровую сцену или дороги, а не только
   `tools/road_probe`/`tools/road_demo`.
4. Headless-запуск именно игры (без `tools/road_*`) проходит и строит
   дороги; при удалении плагина появляется ошибка или пропадают дороги.
5. Плагин не нужен только для разового замера или демонстрации.

Проверка:

```powershell
git grep -n -E 'RoadManager|RoadContainer|RoadPoint|RoadLane|road-generator' -- ':!addons/road-generator' ':!tools/road_probe.gd' ':!tools/road_demo.gd'
godot --headless --path . --quit-after 60 -- --offline
```

**Сейчас критерий не выполнен:** runtime-ссылок ноль, а `road_probe` и
`road_demo` — инструменты, не игра. Они доказывают работоспособность
плагина, но не его участие в игре.

**Если заказчик решит оставить:** добавить явное исключение в AGENTS.md,
атрибуцию MIT/автора/версии в README и оставить плагин только если игра
реально начнёт его использовать. Иначе это балласт и нарушение правил.

## 2. Текущие незакоммиченные файлы

### 2.1. Актуальный срез на 11:10

| Файл | Размер | Класс | Предлагаемое действие |
|---|---:|---|---|
| `docs/verify/atmosphere_overcast.png` | ~1,3 МБ | сгенерированный скриншот атмосферы | Решить, осознанное это обновление доки или побочный результат теста; если побочный — `git checkout --` и вывод в `tmp/` (шаг 4) |
| `docs/git_cleanup_plan.md` | ~20 КБ | этот план | Закоммитить отдельно после ревью |
| 15 скриншотов `docs/verify` | десятки МБ | сгенерированы новым прогоном | Не коммитить автоматически; оставить канонические, остальные вернуть/перенаправить в `tmp/` |
| `docs/pano_tour/unmatched*`, `scripts/pano_unmatched.py`, `scripts/pano_buildings_map.py`, `docs/verify/yandex_frame_north_edge.png` | новые | новый pano-WIP | Скрипты и отчёты — кандидаты на отдельный коммит; кадры — по политике `docs/verify` vs `tmp/` |

`data/area_updated.osm` уже **закоммичен** в `88b54ef` (15 763 строки,
1,19 МБ), хотя это сгенерированная копия. Рекомендуется `git rm --cached`
и правило в `.gitignore` (шаг 1). Остальные OSM-файлы
(`area_updates.osmChange`, `building_observations.json`,
`osm_update_report.md`, `osm_updates.csv`, `osm_update_heights.py`) тоже уже
в `88b54ef`; отдельный коммит для них не нужен. `scripts/main.gd`,
`scripts/sky_volumetric.gd` и `docs/verify/bench.png` вошли в
`88b54ef`/`0dc5ddc`.

### 2.2. Что было в первом срезе (до 88b54ef)

До коммитов `88b54ef`/`0dc5ddc` в рабочем дереве были OSM-скрипт, наблюдения,
`osmChange`, отчёт, CSV, `area_updated.osm`, `main.gd`, `sky_volumetric.gd` и
`bench.png`. Содержание OSM-обновления: **8 зданий, 44 правки тегов**; порог
уверенности `medium`, паспортный запас включён. Дом 18: паспорт 3 этажа,
панорама 4; дом 32: OSM 2 этажа, панорама 3 — оба вынесены в предупреждения.
Скрипт по умолчанию не меняет `data/area.osm`, а готовит `area_updated.osm` и
`area_updates.osmChange` для проверки в JOSM; `--in-place` делает резервную
копию `data/area.osm.bak`.

## 3. Аудит текущего `.gitignore`

Текущая версия уже хорошая: она покрывает Godot-кэш, локальный MCP-аддон,
сборочные каталоги, кэши тайлов/земли, временные файлы, логи, `__pycache__`,
импорты сайта и известные диагностические снимки. `git ls-files | git
check-ignore --stdin` не находит отслеживаемых файлов, которые попадают под
игнор.

Чего не хватает:

1. **Промежуточные OSM-файлы** — `data/area_updated.osm` уже закоммичен в
   `88b54ef`, хотя это полная сгенерированная копия выгрузки с правками.
   Нужен `git rm --cached` + правило игнора. `data/area.osm.bak` (резервная
   копия при `--in-place`) ещё не существует, но правило нужно на будущее.
   Источник истины — `data/area.osm` и `*.osmChange`.
2. **Политика для генерируемых скриншотов** — `.gitignore` не должен игнорировать
   `docs/verify/*.png`, если это курируемая галерея. Но инструменты
   (`main.gd::_save_shot`, `tools/shot_frame.gd`, `tools/atmosphere_test.gd`,
   `tools/shot.gd`) пишут прямо в `res://docs/verify`, поэтому каждый прогон
   пачкает отслеживаемые файлы. Это не лечится `.gitignore`: нужно менять
   путь вывода.
3. **`docs/verify/bench.png`** — отслеживается и перезаписывается каждым
   бенчмарком. Документация `docs/sky_volumetric.md` на него ссылается.
   Варианты: (а) оставить канонический кадр, но писать оперативные замеры в
   `tmp/verify/`; (б) снять с отслеживания и игнорировать, обновив ссылку в
   доке. Рекомендуется (а).
4. **`docs/verify/yandex_frame_*.png`** — новые отслеживаемые кадры,
   `tools/shot_frame.gd` перезаписывает их при каждом запуске. Та же развилка:
   курируемые кадры — в `docs/verify`, оперативные — в `tmp/verify/`.
5. **`data/area_updated.osm`** — 1,19 МБ, дублирует `data/area.osm`;
   уже закоммичен, снять с отслеживания (см. п. 1).
6. **`addons/road-generator/`** — если решено удалить плагин, его нужно не
   просто игнорировать, а удалить из индекса и из `project.godot`, затем
   добавить в `.gitignore`, чтобы он не вернулся. Если оставить — добавить
   исключение в AGENTS.md и атрибуцию MIT/автора.
7. **Детерминированность генераторов** — `osm_update_report.md` содержит
   `datetime.now()`, поэтому перезапуск скрипта меняет отчёт даже без изменения
   данных. Аналогично `pano_compare.py` перегенерирует `compare.md` и
   `compare_textures.jpg`. Это источник будущего «шума» в `git status`.

## 4. Предлагаемое изменение `.gitignore`

Минимальный патч (добавить в секцию «Generated caches and temporary data»):

```diff
 # Generated caches and temporary data
 tile_cache/
 ground_cache/
 tmp/
 data/pano/tiles0/
 tools/village_dump.txt
 __pycache__/
 *.pyc
+
+# OSM update intermediates (source: data/area.osm + *.osmChange)
+data/area_updated.osm
+data/area.osm.bak
```

Если команда решит не хранить оперативные кадры в `docs/verify`, после
`git rm --cached` добавить:

```diff
+# Optional: only after these files are removed from tracking
+# docs/verify/bench.png
+# docs/verify/yandex_frame_*.png
```

Не добавлять эти правила, пока файлы отслеживаются: `.gitignore` не
перестаёт отслеживать уже добавленные файлы, а только скрывает новые.

## 5. Пошаговый план очистки

### Шаг 0. Зафиксировать состояние и не мешать параллельному агенту

```powershell
git status --short --branch
git log --oneline -10
```

Убедиться, что нет активных запусков `osm_update_heights.py` / Godot, и что
параллельный агент не пишет файлы прямо сейчас. Тяжёлые операции (`git add`,
`--renormalize`) делать после его очередного коммита, а не во время записи.

На 11:11 ветка снова `main...origin/main`: коммит `0dc5ddc` уже запушен.
Но параллельный агент сразу начал новый прогон — дождитесь паузы, прежде
чем делать `git add`/`--renormalize`.

### Шаг 1. Добавить игнор промежуточных OSM-файлов

```powershell
git rm --cached data/area_updated.osm
# вписать два правила из раздела 4
git add .gitignore
git commit -m "Git: игнорировать промежуточные OSM-файлы, снять area_updated.osm"
git push origin main
```

Проверка:

```powershell
git check-ignore -v data/area_updated.osm data/area.osm.bak
git status --porcelain
```

`data/area_updated.osm` останется на диске, но исчезнет из индекса и статуса;
`data/area.osm.bak` будет игнорироваться. `data/area_updates.osmChange`
останется отслеживаемым. Файл останется в истории `88b54ef`; если нужна
полная очистка истории — это отдельное решение с force-push, не делать
без согласования.

### Шаг 2. Проверить уже закоммиченное OSM-обновление

```powershell
git show --stat 88b54ef
git show 88b54ef -- data/area_updates.osmChange docs/pano_tour/osm_update_report.md
```

Все перечисленные OSM-файлы уже в `88b54ef`; `area_updated.osm` из индекса
убирается шагом 1. Если после проверки нужны правки — сделать их отдельным
коммитом. Если нужно обновить **локальную** карту,
сначала проверить `osmChange`, затем осознанно выполнить
`python scripts/osm_update_heights.py --in-place` и закоммитить уже
`data/area.osm` (а не `area_updated.osm`); `.bak` останется игнорируемым.

### Шаг 3. Проверить опцию `--sky-radiance`

```powershell
git show 88b54ef -- scripts/main.gd scripts/sky_volumetric.gd
git show 0dc5ddc -- docs/sky_volumetric.md
```

Опция уже закоммичена; проверить, что `docs/sky_volumetric.md` описывает
`--sky-radiance=128` и цену 128-й радианс-карты. Если описание неполное —
добавить отдельным docs-коммитом. `docs/verify/bench.png` уже в `0dc5ddc`;
регулярные замеры всё равно нужно перенаправить в `tmp/verify/` (шаг 4).

### Шаг 4. Развести оперативные и курируемые скриншоты

Это не правка `.gitignore`, а небольшая правка инструментов:

- В `main.gd` добавить `_shot_dir` (по умолчанию `res://tmp/verify`) и
  разбор `--shot-dir=...`; `_save_shot()` пишет в `_shot_dir`.
- Флаг `--docs-shots` переключает `_shot_dir` на `res://docs/verify` для
  осознанного обновления документации.
- То же для `tools/shot_frame.gd`, `tools/atmosphere_test.gd`, `tools/shot.gd`.
- `tmp/` уже игнорируется; `tmp/verify/` можно не добавлять отдельно.
- Добавить `docs/verify/README.md` со списком курируемых изображений и
  командами их перегенерации.

После этого рядовой `--bench` или `--shots` не должен пачкать `git status`.

### Шаг 5. Убрать `road-generator` из main, сохранив эксперимент — выполнено

**Выполнено 28.11.2026:** создан тег `experiment/road-generator`; плагин и
зависимые инструменты удалены из `main`; `perf_chunks` оставлен. Ниже —
исходный план и фактически выполненные команды.

Плагин MIT v0.9.5, 124 файла, используется только `tools/road_probe.gd`;
игровые сцены и скрипты — нет. AGENTS.md разрешает только
`addons/godot_mcp_toolkit`. Варианты:

- **Оставить**: добавить в AGENTS.md явное исключение для дорожного
  эксперимента, атрибуцию MIT/автора в README, оставить плагин в
  `project.godot`. Тогда `.gitignore` его не трогает.
- **Удалить (рекомендуется, если эксперимент не нужен игре)**:

```powershell
# Сначала сохранить эксперимент в ветке/патче, затем:
git rm -r addons/road-generator
# убрать res://addons/road-generator/plugin.cfg из project.godot [editor_plugins]
git rm tools/road_probe.gd tools/road_probe.gd.uid tools/road_probe.tscn
# tools/road_demo.* и docs/verify/road_demo.png — удалить или перенести
# в ветку experiment/road-generator; tools/perf_chunks.* оставить
# добавить addons/road-generator/ в .gitignore
git commit -m "Чистка: убрать экспериментальный road-generator"
```

Правило `addons/road-generator/` добавлено в `.gitignore`, чтобы плагин
случайно не вернулся. Решение согласовано с заказчиком 28.11.2026; оно
затрагивает правило AGENTS.md и 124 файла истории.

### Шаг 6. Сделать отчёты детерминированными

- В `scripts/osm_update_heights.py` заменить `datetime.now()` в
  `markdown_report()` на дату из `building_observations.json` (`updated`) или
  на аргумент `--date`; иначе каждый запуск меняет отчёт.
- В `scripts/pano_compare.py` добавить `--check` (сравнить результат с
  текущими файлами и выйти с кодом 1 при расхождении) или не перезаписывать
  файлы, если содержимое не изменилось.
- Это уменьшит диффы `osm_update_report.md`, `compare.md`,
  `compare_textures.jpg` при повторных прогонах.

### Шаг 7. Нормализовать переводы строк

Делать **после** всех содержательных коммитов, отдельным коммитом:

```powershell
git add --renormalize .
git status --short
git diff --cached --stat
git commit -m "Нормализация переводов строк по .gitattributes"
```

Проверить, что в диффе только ожидаемые переводы строк, а не случайные
изменения контента. После коммита `git status` должен стать чище, а
предупреждения CRLF при `git add` — исчезнуть.

### Шаг 8. Проверка

```powershell
git status --porcelain
git check-ignore -v data/area_updated.osm data/area.osm.bak tmp/verify/test.png
git clean -ndX          # только предпросмотр!
godot --headless --path . --quit-after 60 -- --offline
godot --path . -- --offline --bench
git status --porcelain  # после бенчмарка должно быть пусто, если вывод в tmp
```

**Никогда не запускать `git clean -fdx`** в этом репозитории: под игнор
попадают `.godot/`, `tile_cache/`, `ground_cache/`, `data/pano/tiles0/`,
`addons/godot_mcp_toolkit/`, `.manus-logs/` и другие локальные данные, нужные
для офлайн-работы и MCP. Только `git clean -nd` / `-ndX` с ручной проверкой.

## 6. Критерии готовности

- `git status --porcelain` пуст после обычного прогона игры/бенчмарка.
- `.gitignore` содержит правила для `data/area_updated.osm` и
  `data/area.osm.bak`; `data/area_updated.osm` снят с отслеживания
  (`git ls-files data/area_updated.osm` пуст); `area_updates.osmChange`,
  наблюдения, отчёт, CSV и скрипт — отслеживаются.
- `git ls-files | git check-ignore --stdin` пуст: нет отслеживаемых файлов,
  которые одновременно попадают под игнор.
- `docs/verify` содержит только курируемые изображения; оперативные кадры
  идут в `tmp/verify/`.
- Решение по `road-generator` зафиксировано: плагин удалён из `main`,
  эксперимент сохранён тегом `experiment/road-generator`; сторонних
  плагинов без явного разрешения нет.
- `.gitattributes` нормализация выполнена одним отдельным коммитом; сборка
  headless проходит без ошибок.

## 7. Приоритеты

1. **Сейчас**: шаг 1 (снять `area_updated.osm` с отслеживания + игнор) и
   проверка шагов 2–3 (OSM-обновление и `--sky-radiance` уже закоммичены) —
   они убирают текущий грязный статус.
2. **Ближайшее**: шаг 4 (вывод скриншотов в `tmp/`) — предотвращает
   повторение проблемы.
3. **Выполнено 28.11.2026**: шаг 5 (`road-generator`) — плагин удалён из
   `main`, эксперимент сохранён тегом.
4. **Технический долг**: шаги 6–7 (детерминированность, EOL) — можно
   сделать отдельными небольшими коммитами.
