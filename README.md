# Зелёная Роща: Пасхальный отпор

**Атмосферный трёхмерный экшен от первого лица** с реалистичным окружением, эстетикой постсоветской глубинки, напряжённой атмосферой, исследованием мира, физическим взаимодействием с объектами и элементами чёрного юмора в реальном посёлке **Зелёная Роща** (Угличский
муниципальный округ, Ярославская область). Герой ходит по посёлку с теннисной
ракеткой в руках и отбивает ею пасхальные яйца, которые кидают в него местные
жители. Цель — достоверное воссоздание реального посёлка в форме личной некоммерческой игры. Приоритет: реалистичное окружение, повторное использование готовых моделей, PBR-материалов и скелетных анимаций. Целевые платформы — Windows, Android и Web; их работоспособность проверяется отдельно.

![Игра: старт на главной улице](docs/verify/game_start.png)

## Принципы проекта

- Географическая достоверность: исходная выгрузка OpenStreetMap в утверждённом полигоне [`data/world_boundary.geojson`](data/world_boundary.geojson), AABB около 520 × 394 м. Координаты и границы не меняются. Сверяем геометрию и объекты с Яндекс Картами, панорамами и доступными официальными источниками; дополняем только атрибуты и сведения внутри области. Различаем реальные объекты и игровые элементы.
- Целевая архитектура: единый GeoJSON-реестр цифровых паспортов объектов с составным естественным первичным ключом на основе внешних идентификаторов OSM и ГАР (без отдельного UUID). Паспорт объединяет геометрию, адрес, характеристики, ссылки на панорамы, источники и статус сверки, историю и параметры 3D/геймплея; правила идентификации, миграции ключа и допустимого OSM writeback — [AGENTS.md, §5.1](AGENTS.md). Реализация и миграция существующих слоёв ещё предстоят.
- Готовые реалистичные ассеты предпочтительнее процедурных заглушек: здания, транспорт, уличная инфраструктура, растения, люди, одежда, текстуры и звуки. Искать не только CC0, но и пригодные для личного проекта ресурсы; фиксировать происхождение и условия использования.
- Исходные модели, материалы, текстуры, скелеты и анимации независимы от движка: glTF/GLB, PNG/TIFF, исходники Blender, BVH/FBX для обмена анимацией. Сцены Godot и настройки импорта — производные. Возможные альтернативные движки (OpenXRay, Unreal Engine) оцениваются отдельно.
- Скелетная анимация: ходьба, бег, поворот, замах, бросок, удержание корзины и реакция на попадание; единый профиль ретаргетинга, IK и проверка контактов ног и рук.
- Озвучка и звуковая среда (целевые требования): естественная русская речь NPC разных возрастов, синхронизация с мимикой и событиями, пространственное 3D-аудио, звуки шагов, природы и игровых действий. Исходники WAV и игровые OGG/WAV независимы от движка; воспроизведение офлайн, субтитры и отдельные настройки громкости.
- Репозиторий приватный; публикация игры и монетизация не планируются. MIT относится к собственному коду; сторонние материалы учитываются отдельно.

## Что внутри

- **Механика**: ЛКМ — удар ракеткой; яйцо в радиусе 2,1 м от точки удара
  отбивается и летит в сторону прицела (автонаведение на метателя в секторе ±7°)
  со скоростью 48 м/с; попавшее в жителя яйцо обезвреживает его.
- **Волны**: 5 волн по 3–7 метателей (25 всего), интервал броска падает с 3,8 до
  2,0 с. Очки: отбитие 10 + комбо×2 (+15 за отбитие у самой камеры), метатель
  150 + 25×волна, волна 250 + 50×волна (+200 без единого попадания), победа +500.
- **NPC**: высокодетализированные модели жителей населенного пункта;
  в левой руке корзинка с пасхальными яйцами, правой рукой замахиваются и бросают.
  Бросают только при прямой видимости; при выборе точек спавна приоритет у тех,
  откуда игрока видно.
- **Локация**: посёлок собран из `data/area.osm` (дома, дороги, вода, лес,
  зелёные зоны) в полигоне `data/world_boundary.geojson` (~520 × 394 м AABB) —
  река ∩ панорамы; карта не расширяется. Использовать реальные параметры объектов для создания карты местности и выбора текстур для поверхности
  Детализация: реальная местность, применять высокоделатилизованные модели из открытых ассетов.
  (только OSM/паспорт/панорама — без выдуманных), плюс 9000 пучков травы.
- **HUD**: здоровье, счёт, комбо, номер волны и число метателей, прицел,
  подсказки управления, вспышки урона, меню, пауза и финальные экраны.
- **Графика**: Forward+, объёмное небо на официальном шейдере Godot
  ([docs/sky_volumetric.md](docs/sky_volumetric.md)), процедурные фасады
  (кирпичный дом 5), шейдеры и прочие технологии приводящие к реалистичности окружаюшего мира.
Скриншоты: [метатель с корзинкой](docs/verify/game_npc.png),
[яйцо в полёте](docs/verify/game_egg_flight.png),
[пауза](docs/verify/game_pause.png), [меню](docs/verify/game_menu.png).

## Запуск

Нужна **последняя стабильная совместимая версия Godot** (Forward+) и соответствующие официальные export templates. Версия, выбранная и проверенная для конкретного релиза, фиксируется в `.github/workflows/release.yml`; обновляется после проверки совместимости, а не при каждой сборке. MCP, Node.js и AI-агенты не требуются для запуска и экспорта игры. Для интерактивной отладки существует отдельная инструкция: [docs/debug-mcp.md](docs/debug-mcp.md).

```bash
godot --path .                 # обычный запуск
godot --path . -- --offline    # без сети (кэш тайлов уже в user://)
```

Управление: WASD — ходьба, мышь — обзор, ЛКМ — удар ракеткой, Shift — бег,
Пробел — прыжок, Esc — пауза.

### Кэш тайлов и подложка

```bash
python3 scripts/fetch_tiles.py            # тайлы + ground_cache
python3 scripts/fetch_tiles.py --verify   # сверка bbox с Overpass
python3 scripts/fetch_tiles.py --check    # extent_m против docs/bbox.md, допуск 0,5 м
```

Скрипт читает bbox из `project.godot`, URL — из `docs/network.md`; ничего не
захардкожено. `tile_cache/` и `ground_cache/` — генерируемые, в git не входят.

### Экспорт

Локальная сборка и GitHub Actions используют одну версию Godot, один `project.godot`, одни `export_presets.cfg` и одинаковые команды импорта/экспорта без модификации проекта перед сборкой. В Windows PowerShell из корня проекта (Godot в PATH):

```powershell
New-Item -ItemType Directory -Force releases | Out-Null
godot --headless --path . --import
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
godot --headless --path . --export-release "Windows Desktop" releases/ZelenayaRoshcha3D.exe
if ($LASTEXITCODE -ne 0) { throw 'Godot export failed' }
```

Экспорт на Linux / CI (после успешного импорта):

```bash
godot --headless --path . --export-release "Windows Desktop" releases/ZelenayaRoshcha3D.exe
godot --headless --path . --export-release "Linux" releases/ZelenayaRoshcha3D.x86_64
```

`export_presets.cfg`: Windows x86_64 (console off) и Linux x86_64, встроенный PCK,
включены `data/*.osm`, `ground_cache/*.png`, `tile_cache/*.jpg`. Android и Web — целевые платформы, но их рабочие экспорты ещё не подтверждены. Проверка сборки на устройстве обязательна.

## Offline pipeline → 3D (без сети на bake)

Пакет данных: [docs/data-package.md](docs/data-package.md). Core-слой зданий —
`data/buildings.geojson` (= `data/core.geojson`): высоты, этажи, крыша/стены,
адрес, `osm_tags` для внешних тулов. Контур — `data/world_boundary.geojson`
(иначе AABB `[world]`).

**Первичные источники атрибутов МКД — online Runet** (не локальные JSON):

- Паспорта: [mkdbase.ru / п. Зелёная Роща](https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/)
  (агрегатор ГИС ЖКХ + «Реформа ЖКХ»); карточки под
  `…/ul-bez-nazvaniya/…`. Кэш: `data/houses_passport.json`
  (`scripts/fetch_passports.py`).
- Панорамы Яндекса: `api-maps.yandex.ru` / `pano.maps.yandex.net` → кэш `data/pano/`.

Пересборка core и проверка (CI на каждый PR, без Godot):

```bash
python3 scripts/sync_buildings_geojson.py --no-overpass
python3 scripts/validate_buildings_geojson.py --check-drift
python3 scripts/osm_writeback.py --dry-run --fail-on-fillable-gaps \
  --from-geojson data/buildings.geojson
```

Внешний bake (инструменты локально в `vendor/`, сеть на convert **запрещена**):

1. **OSM2World** — `vendor/geodata/zelenaya.osm` → `baked/osm2world/*.glb` (`--lod`).
2. **GDAL + dem2mesh** — `vendor/dem/zelenaya_utm37n.tif` → terrain PLY/GLB.
3. **BlenderGIS** — local GeoTIFF DEM + local OSM XML → glTF (без Get Elevation).
4. **Blosm** — только `source=file` + local `.osm`; terrain/satellite download **не** использовать.

Подробные команды — Project store `docs/offline-osm-3d-tools.md`.

## Правила для агентов

Канонический файл правил — корневой **[AGENTS.md](AGENTS.md)** (геймплей,
граница посёлка, геоданные, GeoJSON, OSM writeback, offline 3D, ассеты,
слияние PR). Не дублировать его в `.cursor/rules`, `CLAUDE.md` и т.п. —
только ссылаться.

| Инструмент | Как подхватывает `AGENTS.md` |
|---|---|
| **Cursor** | Читает корневой `AGENTS.md` как portable project instructions (тот же файл, что и у Codex). Вложенные `AGENTS.md` в подпапках применяются к своему дереву; более специфичный файл имеет приоритет. Отдельные `.cursor/rules/*.mdc` в этом репозитории **не используются** как второй канон. |
| **Codex** | При старте сессии собирает цепочку: глобальный `~/.codex/AGENTS.md` (или `AGENTS.override.md`), затем от корня git вниз до cwd — по одному файлу на каталог (`AGENTS.override.md` → `AGENTS.md`). Ближе к cwd — сильнее. Лимит по умолчанию ~32 KiB суммарно. |
| **OpenCode** | Предпочитает `AGENTS.md` (при отсутствии — fallback `CLAUDE.md`). Грузит глобальный `~/.config/opencode/AGENTS.md` и проектные файлы от workspace к корню; вложенные подхватываются при обходе дерева. Доп. пути можно перечислить в `opencode.json(c)` → `instructions`, но канон проекта остаётся корневой `AGENTS.md`. |

Итог: править правила агентов только в `AGENTS.md`, затем убедиться, что сессия
инструмента перечитала файл (новый чат / перезапуск).

## Документация

- [AGENTS.md](AGENTS.md) — portable project rules для Cursor / Codex / OpenCode.
- [docs/data-package.md](docs/data-package.md) — состав офлайн-пакета, schema, primary URLs.
- [docs/ci.md](docs/ci.md) — Actions: GeoJSON PR + release.
- [docs/bbox.md](docs/bbox.md) — object_bbox, data_bbox, формула, extent, сверка.
- [docs/tags.md](docs/tags.md) — теги OSM → слои, ширины, высоты, цвета, адреса.
- [docs/architecture.md](docs/architecture.md) — автозагрузки, поток данных, чанки, LOD, тайлы.
- [docs/network.md](docs/network.md) — единственный список сетевых доменов до первого запроса.
- [docs/step0/notes.md](docs/step0/notes.md) — разведка Overpass/Яндекса.
- [docs/pano.md](docs/pano.md) — панорамы Яндекса: конвейер, 13 точек заказчика, фасад дома 5.
- [docs/yandex_maps_connector.md](docs/yandex_maps_connector.md) — MCP-коннектор Яндекс.Карт: геокодер, статические карты, спутник, панорамы.
- [docs/passports.md](docs/passports.md) — домовые паспорта 22 МКД (кэш Runet).
- [docs/atmosphere.md](docs/atmosphere.md) — туман, освещение и постобработка для реалистичной постсоветской глубинки: пресеты, экранный шейдер, тестовый стенд.
- [docs/sky_volumetric.md](docs/sky_volumetric.md) — объёмное небо на официальном шейдере Godot: облака, параметры, замеры FPS, запасной режим.
- [docs/verify/](docs/verify/) — курируемые игровые и атмосферные скриншоты (тяжёлые
  спутниковые/панорамные дампы в публичный tree не входят).

### Спутник и панорамы

Исследовательские дампы (`docs/pano_cloud/`, тур `docs/verify/tour/`, спутниковые
мозаики) **не публикуются** в git: условия Яндекс.Карт и размер клона. Скрипты
`scripts/scan_panoramas.py`, `scripts/pano_tour.py`, `scripts/sat_mosaic.py`,
`scripts/pano_map.py` остаются для локальной регенерации при наличии ключей
(`YANDEX_MAPS_API_KEY` / `YANDEX_STATIC_API_KEY`, см. `.env.example`). В игре
используется вырезанный фасад `data/pano/house5_facade.png` с атрибуцией © Яндекс.

## Лицензии и данные

- **Данные OSM** — © OpenStreetMap contributors, лицензия **ODbL 1.0**
  ([текст](LICENSES/ODbL-1.0.txt), [copyright](https://www.openstreetmap.org/copyright)).
  Атрибуция в HUD и в этом README.
- **Тайлы Яндекс.Карт** — © Яндекс, используются как спутниковая подложка по условиям
  Яндекс.Карт ([условия](https://yandex.ru/legal/maps_termsofuse/)); только для этого
  проекта, без перепродажи и перекраски. Атрибуция «© Яндекс» в HUD и README.
- **Шрифты DejaVu** — лицензия DejaVu (см. [fonts/LICENSE-DejaVu.txt](fonts/LICENSE-DejaVu.txt)).
- **Код проекта** — MIT (см. [LICENSE](LICENSE)).
- Референс паттернов: **построено по образцу RodZill4/godot-openstreetmap, лицензия MIT**
  (код не копировался, см. [LICENSES/MIT-godot-openstreetmap.txt](LICENSES/MIT-godot-openstreetmap.txt)).

## Структура

```
project.godot, export_presets.cfg, icon.svg
data/area.osm                 выгрузка Overpass, 1,16 МБ
scripts/                      WorldConfig, OSMReader, TagTable, FeatureBuilder,
                              World, TileService, VillageDetail, RoshchaSky,
                              Main, Game, Player, Racket, Thrower, Egg, HUDGame,
                              fetch_tiles.py
shaders/facade.gdshader
scenes/main.tscn
docs/                         network, bbox, tags, architecture, verify/, step0/,
                              DEV_NOTES.md
fonts/                        DejaVuSans + Bold + лицензия
web/                          loading.html, icon.svg
releases/                     Windows/Linux-бинарники (локально; GitHub Releases)
```

## Статус

- Игра «Пасхальный отпор» реализована: FPS-контроллер, теннисная ракетка, NPC-
  метатели, отбивание яиц с автонаведением, 5 волн, счёт/комбо/здоровье,
  меню, пауза и финальные экраны.
- Мир: полигон река∩панорамы (`world_boundary.geojson`, AABB ~520 × 394 м), посёлок из `data/area.osm`;
  детализация — деревья, кусты, заборы, подъезды, огороды, сараи, фонари,
  лавочки, клумбы, MLC-props из `data/props.geojson`, 9000 пучков травы
  (без выдуманных: пасхальный стол / колодец / машины).
- Проверено: headless-прогон без ошибок; оконные запуски на GTX 1060 — около
  55 fps при 2560×1369 с объёмными облаками 128×72.
- Скриншоты игры — `docs/verify/game_*.png` (старт, удар, метатель, полёт яйца,
  поражение, волна, пауза, поражение игрока, меню).
- Приватный репозиторий: https://github.com/gamesmod/zelenaya-roshcha-3d
