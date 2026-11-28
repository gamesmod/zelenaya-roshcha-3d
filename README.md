# Зелёная Роща 3D

Офлайн 3D-визуализация посёлка **Зелёная Роща** (Угличский муниципальный округ,
Ярославская область) на Godot 4.7: OSM-геометрия, спутниковая подложка Яндекса,
слои, адреса по клику. Без плагинов, только GDScript; после первого запуска игра
открывается без сети.

![3D-вид посёлка](docs/verify/screenshot_3d.png)

![OSM-обзор: граница посёлка и рамка +1200 м](docs/verify/overview_osm.png)

## Демонстрация

[Видео 63 с, 1600×900, H.264](docs/verify/demo.mp4) — запуск без сети, облёт посёлка,
карточки трёх зданий (дом 5, дома 9 и 18А), переключение слоёв, движение по карте.

Бинарники Windows/Linux и архив исходников — в
[релизе v0.0.1](https://github.com/gamesmod/zelenaya-roshcha-3d/releases/tag/v0.0.1).

## Что внутри

- **350 зданий** в рамке +1200 м; в границе `place=village` — **25** (24 `building=yes`
  + 1 `apartments`), в 500 м от границы — 81. 116 зданий с номером дома.
- 315 участков дорог (residential 3,5 м, осевая 0,12 м, штрих 6/4 м; footway пунктиром),
  48 участков воды (Волга, пруды), 155 лесных и 137 зелёных полигонов, 29 маркеров.
- Чанки 256 м (12×11 = 132), один `MeshInstance3D` на слой на чанк; пустые чанки
  не создаются. LOD: ближе 400 м — фасады с окнами, дальше — боксы.
- Клик по зданию — адрес из OSM (`addr:street/place` + `addr:housenumber`), тип,
  этажи, высота. Маркеры `amenity`/`shop`, подписи улиц, атрибуция «© Яндекс» и
  «© OpenStreetMap contributors».
- **Домовые паспорта ГИС ЖКХ**: 22 МКД посёлка (год, этажность, число квартир,
  площадь, стены, износ, кадастровый номер) — `data/houses_passport.json`,
  таблица [docs/passports.md](docs/passports.md). Этажность паспорта важнее OSM:
  дом 5 — три этажа (9 м), см. [docs/verify/house5_passport.png](docs/verify/house5_passport.png).
  Внутри контура посёлка здания без `addr:place` получают адрес «посёлок Зелёная Роща».
- Спутниковая подложка: тайлы Яндекса в EPSG:3395, z14–16 на всю область, z17 —
  центр (радиус 700 м); кэш `user://tiles/<sha256>.jpg`, первый запуск копирует
  `res://tile_cache/`. `--offline` отключает сеть полностью.
- Фасады процедурные: цвет из `building:colour` (дефолт #C0C0C0), цоколь, окна с
  шагом этажа, шум ±2 %. Дом 5 (OSM way 738456821) получает реальный фасад из
  панорамы Яндекс.Карт: `data/pano/house5_facade.png` (кирпич, окна, зелёная
  мансарда), режим `panorama_enabled` в `facade.gdshader`; источник — панорама
  `1302429661_653696860_23_1747309610`, см. `docs/pano.md`.

## Запуск

Нужен **Godot 4.7.2** (Forward+). Проект объявляет `config/features=4.7`.

```bash
godot --path .                 # обычный запуск
godot --path . -- --offline    # без сети (кэш тайлов уже в user://)
```

Управление: WASD — движение, Shift — быстрее, колесо — масштаб, ПКМ — поворот,
ЛКМ — адрес здания, **L** — слои, **F11** — полный экран.

### MCP Toolkit (для агента/автоматизации, необязательно)

Папка `addons/godot_mcp_toolkit/` в репозиторий **не входит** (`.gitignore`): это
сторонний аддон [NPGameDev/godot-mcp-toolkit](https://github.com/NPGameDev/godot-mcp-toolkit).
`project.godot` уже содержит его автозагрузку `MCPRuntimeServer` и включает плагин,
поэтому в свежем клоне без аддона Godot пишет ошибку загрузки автозагрузки — игра
запускается, но агент не сможет управлять рантаймом. Установка:

1. Скачать релиз **v1.1.2** (`godot-mcp-toolkit.zip`) со страницы
   [Releases](https://github.com/NPGameDev/godot-mcp-toolkit/releases) и распаковать
   так, чтобы получился `addons/godot_mcp_toolkit/plugin.cfg` (в архиве папка
   `addons/` уже на верхнем уровне).
2. Открыть проект в Godot 4.7.2: плагин включён в `project.godot`; если нет —
   **Project → Project Settings → Plugins → Godot MCP Toolkit → Enable**.
3. Поставить stdio-мост: `npm install -g @npgamedev/godot-mcp-server@1.1.2`.
4. Подключить сервер в MCP-клиенте (Manus-коннектор или `.mcp.json`):

   ```json
   {
     "mcpServers": {
       "godot-mcp-toolkit": {
         "command": "node",
         "args": ["C:/Users/<user>/AppData/Roaming/npm/node_modules/@npgamedev/godot-mcp-server/dist/index.js"],
         "env": {
           "GODOT_MCP_PROJECT_PATH": "W:/DEV/git/GitHub/gamesmod/zelenaya-roshcha-3d",
           "GODOT_PATH": "R:/app/godot472/Godot_v4.7.2-stable_win64_console.exe"
         }
       }
     }
   }
   ```

   `GODOT_PATH` — консольная сборка Godot (для `--headless`/экспорта), путь без
   пробелов на Windows надёжнее.
5. Запустить редактор с проектом: плагин слушает порты 6550–6560, игра — 6570–6585.
   Проверка: `scene_get_tree` и `project_get_settings` в MCP-клиенте.

Без аддона проект работает как обычное приложение: удалите строку `MCPRuntimeServer`
из `[autoload]` и `res://addons/godot_mcp_toolkit/plugin.cfg` из `[editor_plugins]`
в `project.godot`.

### Кэш тайлов и подложка

```bash
python3 scripts/fetch_tiles.py            # тайлы + ground_cache
python3 scripts/fetch_tiles.py --verify   # сверка bbox с Overpass
python3 scripts/fetch_tiles.py --check    # extent_m против docs/bbox.md, допуск 0,5 м
```

Скрипт читает bbox из `project.godot`, URL — из `docs/network.md`; ничего не
захардкожено. `tile_cache/` и `ground_cache/` — генерируемые, в git не входят.

### Экспорт

```bash
godot --headless --path . --export-release "Windows Desktop" releases/ZelenayaRoshcha3D.exe
godot --headless --path . --export-release "Linux" releases/ZelenayaRoshcha3D.x86_64
```

`export_presets.cfg`: Windows x86_64 (console off) и Linux x86_64, встроенный PCK,
включены `data/*.osm`, `ground_cache/*.png`, `tile_cache/*.jpg`. Готовые сборки —
в [releases](https://github.com/gamesmod/zelenaya-roshcha-3d/releases).

## Документация

- [docs/bbox.md](docs/bbox.md) — object_bbox, data_bbox, формула, extent, сверка.
- [docs/tags.md](docs/tags.md) — теги OSM → слои, ширины, высоты, цвета, адреса.
- [docs/architecture.md](docs/architecture.md) — автозагрузки, поток данных, чанки, LOD, тайлы.
- [docs/network.md](docs/network.md) — единственный список сетевых доменов до первого запроса.
- [docs/step0/notes.md](docs/step0/notes.md) — разведка Overpass/Яндекса.
- [docs/pano.md](docs/pano.md) — панорамы Яндекса: конвейер, 13 точек заказчика, фасад дома 5.
- [docs/yandex_maps_connector.md](docs/yandex_maps_connector.md) — MCP-коннектор Яндекс.Карт: геокодер, статические карты, спутник, панорамы.
- [docs/passports.md](docs/passports.md) — домовые паспорта 22 МКД.
- [docs/atmosphere.md](docs/atmosphere.md) — туман, освещение и постобработка в стиле STALKER и Half-Life: пресеты, экранный шейдер, тестовый стенд.
- [docs/sky_volumetric.md](docs/sky_volumetric.md) — объёмное небо на официальном шейдере Godot: облака, параметры, замеры FPS, запасной режим.
- [docs/verify/](docs/verify/) — карта OSM, 3D-скриншоты, спутниковый мозаик и тур по панорамам.

### Спутник и панорамы

![Спутниковый мозаик z17 с контуром посёлка](docs/verify/satellite_z17.jpg)

![Карта съёмки: 45 точек панорам в контуре](docs/verify/pano_map.jpg)

Тур по панорамам: `scripts/scan_panoramas.py` нашёл **45 панорам** внутри контура
(сетка 25 м + дороги, 10 потоков), `scripts/pano_tour.py` скачал полотна уровня 3
(1792×623) и отрендерил по 4 направления на точку (0/90/180/270°) — 180 видов в
[docs/verify/tour/](docs/verify/tour/), обзорные листы
[tour_sheet_1](docs/verify/tour_sheet_1.jpg), [2](docs/verify/tour_sheet_2.jpg),
[3](docs/verify/tour_sheet_3.jpg). Горизонт определяется автоматически по перепаду
яркости «небо → земля».

Спутниковый мозаик z17: `scripts/sat_mosaic.py` (30 тайлов Яндекс.Карт в EPSG:3395,
жёлтый контур `way 15215439`, подпись, север, атрибуция), карта съёмки —
`scripts/pano_map.py`.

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
                              World, CameraRig, HUD, Main, TileService, fetch_tiles.py
shaders/facade.gdshader
scenes/main.tscn
docs/                         network, bbox, tags, architecture, verify/, step0/
fonts/                        DejaVuSans + Bold + лицензия
web/                          loading.html, icon.svg
releases/                     Windows/Linux-бинарники (локально; GitHub Releases)
```

## Статус

- Шаг 0 пройден: Overpass отвечает, object_bbox сверен, `verified=2026-11-28`;
  рамка +1200 м, extent 2987,21 × 2752,04 м, отклонение 0,01 × 0,04 м.
- Этапы 1–7 реализованы: каркас, OSM-геометрия, подложка, слои, LOD, адреса, HUD.
- Headless-сборка релиза v0.0.1 на Godot 4.3: 350 зданий, 315 дорог, 48 воды, 155 леса, 137 зон,
  29 маркеров, 132 чанка — без ошибок; ~2 с.
- Экспорт Windows/Linux из релиза v0.0.1 собран на 4.3-stable; проверка «машина без Godot и без сети» —
  запуск бинарника с `--offline`.
- Демо-видео 63 с записано под Xvfb (`ffmpeg -f x11grab`), сценарий — в фоновом
  скрипте; титры и финал — `docs/verify/demo.mp4`.
- Панорамы: 13 точек заказчика в кэше, фасад дома 5 — реальная текстура; очередь
  `scripts/pano_queue.py` продолжает забирать новые ссылки. В контуре найдено
  45 панорам, собран тур из 180 видов.
- Домовые паспорта: 22 МКД из ГИС ЖКХ/«Реформы ЖКХ», этажность подставлена в
  модель (дом 5 — 3 этажа), в карточке адреса — год, квартиры, площадь, кадастр.
- Публичный репозиторий: https://github.com/gamesmod/zelenaya-roshcha-3d
- Не проверено в песочнице: реальный FPS на GPU уровня GTX 1060 (нет GPU).
