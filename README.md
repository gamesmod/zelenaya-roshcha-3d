# Зелёная Роща: Пасхальный отпор

[![Release CI](https://github.com/gamesmod/zelenaya-roshcha-3d/actions/workflows/release.yml/badge.svg)](https://github.com/gamesmod/zelenaya-roshcha-3d/actions/workflows/release.yml)
[![GeoJSON CI](https://github.com/gamesmod/zelenaya-roshcha-3d/actions/workflows/geojson-buildings.yml/badge.svg)](https://github.com/gamesmod/zelenaya-roshcha-3d/actions/workflows/geojson-buildings.yml)
![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Платформы](https://img.shields.io/badge/%D0%BF%D0%BB%D0%B0%D1%82%D1%84%D0%BE%D1%80%D0%BC%D1%8B-Windows%20%7C%20Linux%20%7C%20Android%20%7C%20Web-5272C0?logoColor=white)
![Лицензия](https://img.shields.io/badge/%D0%BB%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-%D0%BA%D0%BE%D0%B4%20MIT%20%C2%B7%20%D0%B4%D0%B0%D0%BD%D0%BD%D1%8B%D0%B5%20ODbL-green)
![Язык](https://img.shields.io/badge/%D1%8F%D0%B7%D1%8B%D0%BA-%D1%80%D1%83%D1%81%D1%81%D0%BA%D0%B8%D0%B9-blue)

**Атмосферный трёхмерный экшен от первого лица** с реалистичным окружением, эстетикой постсоветской глубинки, напряжённой атмосферой, исследованием мира, физическим взаимодействием с объектами и элементами чёрного юмора в реальном посёлке **Зелёная Роща** (Угличский
муниципальный округ, Ярославская область). Герой ходит по посёлку с теннисной
ракеткой в руках и отбивает ею пасхальные яйца, которые кидают в него местные
жители. Цель — достоверное воссоздание реального посёлка в форме игры. Приоритет: реалистичное окружение, повторное использование готовых моделей, PBR-материалов и скелетных анимаций. Целевые платформы — Windows, Linux, Android и Web; их работоспособность проверяется отдельно.

![Игра: старт на главной улице](docs/verify/game_start.png)

## Принципы проекта

- Географическая достоверность: исходная выгрузка OpenStreetMap в утверждённом полигоне [`data/world_boundary.geojson`](data/world_boundary.geojson), AABB около 520 × 394 м. Полигон — вход генератора. На текущем этапе его координаты остаются неизменными; расширение возможно в будущем только по решению владельца. Сверяем геометрию и объекты с Яндекс Картами, панорамами и доступными официальными источниками; при расширении загружаем и сверяем новые объекты, сохраняя существующие паспорта. Различаем реальные объекты и игровые элементы.
- Целевая архитектура: единый GeoJSON-реестр цифровых паспортов объектов, исходно сформированный из выгрузки OpenStreetMap и затем обогащаемый атрибутами с составным естественным первичным ключом на основе внешних идентификаторов OSM и ГАР (без отдельного UUID). Паспорт объединяет геометрию, адрес, характеристики, ссылки на панорамы, источники и статус сверки, историю и параметры 3D/геймплея; правила идентификации, миграции ключа и допустимого OSM writeback — [AGENTS.md, §5.1](AGENTS.md). Реализация и миграция существующих слоёв ещё предстоят. Перспектива — универсальный генератор 3D-миров на основе геоданных, прежде всего для центральной России; текущая локация — пилот.
- Реалистичные ассеты, независимые от движка исходники, скелетная анимация и естественная русская озвучка. Полные требования и правила выбора ресурсов — [AGENTS.md](AGENTS.md).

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
  река ∩ панорамы; детализация по подтверждённым сведениям об объектах, плюс 9000 пучков травы.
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
godot --headless --path . --export-release "Android" releases/ZelenayaRoshcha3D.apk
```

`export_presets.cfg`: Windows x86_64 и Linux x86_64 (console off), Linux ARM64 (тестовый), Web (Compatibility, однопоточный), Android (arm64 + arm32, APK без подписи), встроенный PCK,
включены `data/*.osm`, `ground_cache/*.png`, `tile_cache/*.jpg`. Android-сборка проходит в CI (артефакт `ZelenayaRoshcha3D-android`); экспорт на Android требует Android SDK (`ANDROID_HOME`) и Java 17. Проверка сборки на устройстве обязательна.

## Offline pipeline → 3D (без сети на bake)

Целевая схема: граница GeoJSON → единый реестр объектов → Blender → нейтральный пакет GLB/glTF + манифест → адаптер движка. Godot не является источником геоданных. Blender используется для подготовки мира, но не нужен для обычного экспорта готовой игры. Кандидаты GIS-плагинов и правила расширения — [docs/world-pipeline.md](docs/world-pipeline.md).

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

Подробные команды — [docs/world-pipeline.md](docs/world-pipeline.md).

## Правила для агентов

Единый нормативный файл — [AGENTS.md](AGENTS.md). Язык проекта и общения — русский. Остальные README и технические документы служат справочниками; отдельные копии правил для разных агентов не ведутся.

## Документация

- [docs/asset-generation.md](docs/asset-generation.md) — обязательные паспорта, справочник ассетов, визуальная сверка, персонажи, голоса и выбор доступных провайдеров.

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
  спутниковые/панорамные дампы не входят в Git).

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
  Яндекс.Карт ([условия](https://yandex.ru/legal/maps_termsofuse/)). Атрибуция «© Яндекс» в HUD и README.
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
releases/                     Windows/Linux-бинарники, Android-APK, Web-сборка (локально; GitHub Releases)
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
  55 fps при 2560×1369 с объёмными облаками 128×72. Android-сборка (APK)
  собирается в CI, артефакт `ZelenayaRoshcha3D-android`; проверка на
  устройстве — отдельно.
- Скриншоты игры — `docs/verify/game_*.png` (старт, удар, метатель, полёт яйца,
  поражение, волна, пауза, поражение игрока, меню).
- Репозиторий: https://github.com/gamesmod/zelenaya-roshcha-3d
