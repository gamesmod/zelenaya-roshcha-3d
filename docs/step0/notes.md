# Рабочие заметки проекта (не финальная документация)

Дата: 2026-11-28. Проект: Godot 4.3-совместимый `Zelenaya Roshcha 3D`, каталог `/home/ubuntu/roshcha3d`,
Manus Webdev project `wdp_9026085b708534b8c9342704`, canonical remote `origin` (Cloudflare Manus), branch `main`,
initial scaffold commit `ebec0d8`. GitHub CLI авторизован как `gamesmod` (GH_TOKEN), git user `gamesmod`,
email `28856985+gamesmod@users.noreply.github.com`; новый удалённый репозиторий ещё не создан.

## Overpass / bbox

- `overpass-api.de` из песочницы отдаёт HTTP 406 nginx (даже с User-Agent/Accept).
- `overpass.osm.ch` отвечает 200, но база пустая/устаревшая (`timestamp_osm_base=118786`), объекта нет.
- Рабочий сервер: `https://overpass.openstreetmap.fr/api/interpreter` (Overpass 0.7.62.7, timestamp 2026-11-28T01:06Z).
- Объект: node 148930277, 57.5566903, 38.3360887, `place=village`, `name=Зелёная Роща`.
  Замкнутый way 15215439 (13 узлов, outer relation 16159115 `landuse=residential, residential=rural`),
  bbox way: 57.5543053, 38.3313153, 57.5574271, 38.3412551. Relation-границы с `place=village` нет.
- data_bbox зданий в 300 м от границы way: 57.551547, 38.332267, 57.556949, 38.346152.
- Итоговая рамка по правилу «граница объекта + padding 1200 м»:
  min_lat=57.543505, min_lon=38.311275, max_lat=57.568227, max_lon=38.361295,
  center=57.555866, 38.336285, padding_m=1200.0.
  extent по формуле WorldConfig ≈ 2985 м (В–З) × 2752 м (С–Ю).
- `data/area.osm` выгружен через `https://overpass.openstreetmap.fr/api/map?bbox=38.311275,57.543505,38.361295,57.568227`,
  1 162 744 байт, 5128 узлов, 620 путей, 16 relations.
  Состав: 350 building, 138 highway, 35 natural (22 wood, 11 water, 2 wetland), 8 waterway,
  48 landuse (15 industrial, 19 residential, 4 reservoir, 3 garages, 3 allotments, 1 farmland, 1 grass, 1 cemetery, 1 commercial),
  2 leisure, 7 amenity, 15 shop nodes, 116 addr:housenumber.
  Адреса: Рыбинское шоссе 33, Северная улица 28, ул. Зины Золотовой 6, ул. Возрождение 3, ул. Старостина 2,
  Сиреневая улица 2, addr:place 42 (Золоторучье 28, Зелёная Роща 6 и др.).
- relations: 10 multipolygon (Волга 299943, лес 11798506 с inner, industrial/commercial 6 шт., residential 16159115),
  5 route, 1 waterway. Нужно собирать мультиполигоны для воды/леса/промзон.

## Яндекс

- Рабочий шаблон тайлов (проверен 2026-11-28, HTTP 200, JPEG 256×256):
  `https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0&x={x}&y={y}&z={z}&lang=ru_RU`
- `https://sat01.maps.yandex.net/tiles?...` тоже 200; стандартная Web Mercator схема x/y/z.
  Наложение OSM-контуров на мозаику z=16 подтвердило совпадение крыш и геометрии.
- `https://pano.maps.yandex.net/` отдаёт 403; рабочий endpoint панорам не подтверждён.
  Фасады делать процедурными, панорамный путь оставить отключённым/задокументированным как unconfirmed.
- Атрибуция «© Яндекс» в HUD и README; тайлы не перекрашивать; кэш не коммитить в публичный репозиторий
  (tile_cache/ и ground_cache/ в .gitignore; они нужны только для сборки/архива).

## Окружение

- Godot: `/usr/local/bin/godot`, версия 4.7.2.stable; проект объявляет features 4.3, код писать 4.3-совместимым.
- Export templates: только Web 4.7.2 (`web_nothreads_debug.zip`, `web_nothreads_release.zip`) в
  `/home/ubuntu/.local/share/godot/export_templates/4.7.2.stable/`. Windows/Linux шаблонов нет;
  нужно скачать 4.3.3 editor+templates или собрать desktop позже и явно указать версию тулчейна.
- Manus game runtime: `/home/ubuntu/.manus-addons/manus-webdev-sha-4848395502c25b81/runtime/game-dev`.
  Preview: `npm run preview:build`, `npm run dev`; PORT=3000 HOST=0.0.0.0.
- Шаблонные assets удалены; шрифты DejaVuSans.ttf + Bold скопированы в `fonts/`, лицензия в
  `fonts/LICENSE-DejaVu.txt` (поддерживают кириллицу).
- `.gitignore` пока шаблонный, нужно обновить.

## Уже созданные файлы

- `project.godot`: ТЗ-содержимое, WorldConfig→TileService, сверенный bbox, icon.svg, web=gl_compatibility.
- `icon.svg` (тематическая изометрическая иконка: дома, река, лес, пин) и `web/icon.svg`.
- `scripts/world_config.gd`: код «Файла 3»; единственное отличие — `deg_to_rad`/`rad_to_deg` сделаны static,
  иначе static `latlon_to_mercator`/`unproject` не компилируются.
- `scripts/TagTable.gd`: таблица слоёв/ширин/высот/цветов/маркеров, адреса, `describe()` для docs/tags.md.
- `scripts/OSMReader.gd`: потоковый парсер, узлы/пути/отношения, сборка колец мультиполигонов.

## План дальнейшей реализации

1. `scripts/FeatureBuilder.gd`: здания (стены+крыша, holes через Geometry2D.clip_polygons), дороги-ленты
   (residential 3.5 м + осевая 0.12 м, штрих 6/4 м; footway пунктир), вода/лес/landuse полигоны, маркеры.
2. `scripts/tile_service.gd`: autoload, проверяет WorldConfig.valid, читает tile_url из docs/network.md,
   user://tiles/<sha256("sat:z:x:y")>.jpg, копирует res://tile_cache/ в user:// при первом запуске,
   Thread-пул 4 на desktop, HTTPRequest на Web, очередь/кэш ≤200, сигналы для HUD.
3. Python `tools/fetch_tiles.py`: bbox из project.godot, tile_url из docs/network.md, z=14–17,
   скачивает tile_cache/z/x/y.jpg, печатает extent_m (та же формула, допуск 0.5 м), генерирует
   ground_cache/chunk_x_y.png 258×258 (1 px border) + index.json; чанки 256 м, nx=12, ny=11, origin в центре.
4. `scripts/World.gd`: чанки Ground/Roads/Buildings/Water/Markers, леса/landuse, MultiMesh маркеров,
   Label3D улиц и «Зелёная Роща», LOD по фокусу экрана (16 — окна, 15 — без окон, >400 м — бокс,
   маркеры >200 м — крест на группу), StaticBody3D + ConcavePolygonShape3D для точного клика.
5. `scripts/CameraRig.gd`: SpringArm3D + Camera3D, WASD/колесо/ПКМ, F11, фокус-точка, clamp по bbox.
6. `scripts/HUD.gd`: русский интерфейс, DejaVu, панель адреса, атрибуция, меню слоёв, счётчик тайлов,
   загрузочный/ошибочный оверлей, «bbox не сконфигурирован: Шаг 0 не пройден» при invalid.
7. `scripts/Main.gd`, `scenes/main.tscn`, shaders/facade.gdshader (окна, цоколь, шум 2%),
   `web/loading.html` с иконкой и русским текстом.
8. docs: network.md (домены/endpoint/остановка), bbox.md (запросы/расчёт/verified), tags.md (генератор),
   architecture.md, verify/ скриншоты; README с лицензиями и статусом.
9. test/map_check.gd + game-verification.json, native screenshots через xvfb/Godot, видео 60–90 с.
10. export_presets.cfg Web/Windows/Linux; сборка Web через npm run preview:build; desktop — 4.3.3
    (скачать) или 4.7.2 (если шаблоны достанем); releases/ + README.
11. Git: коммиты по этапам `<этап>: <что сделано>`; создать публичный GitHub repo `zelenaya-roshcha-3d`
    под gamesmod, добавить remote `github`, push main. Manus origin оставить.
12. Проверка RodZill4/godot-openstreetmap LICENSE (если MIT — строка в README).
