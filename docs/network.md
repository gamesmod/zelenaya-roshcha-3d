# Сетевые адреса проекта

Правило: до первого запроса к новому домену он должен быть записан здесь. Игра в рантайме обращается только к тайловому серверу Яндекса; остальные адреса — этап сборки и Шаг 0.

## Рантайм (игра)

- Тайлы спутника Яндекса: `https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0&x={x}&y={y}&z={z}&lang=ru_RU`
  - Проверено 2026-11-28: HTTP 200, `image/jpeg`, 256×256; стандартная схема Web Mercator x/y/z.
  - Резервный хост (не используется): `https://sat01.maps.yandex.net/tiles?...` — 200.
  - Атрибуция: «© Яндекс». Тайлы не перекрашивать и не раздавать отдельно; кэш — только для офлайн-просмотра этого проекта.
- Панорамы (метаданные): `https://api-maps.yandex.ru/services/panoramas/1.x/?l=stv&lang=ru_RU&oid=<id>&origin=userAction&provider=streetview` — JSON, 200 без куки.
- Панорамы (тайлы): `https://pano.maps.yandex.net/<imageId>/<level>.<x>.<y>` — JPEG 256×256, 200 с заголовком `Referer: https://yandex.ru/maps/`; без Referer — 403. Уровень 0 — полотно 17664×6222.
- Фасад дома 5 (`data/pano/house5_facade.png`) вырезан из панорамы `1302429661_653696860_23_1747309610`; скрипты `scripts/fetch_pano.py` и `scripts/pano_view.py` кэшируют полотно в `/tmp` и не входят в поставку.

## Шаг 0 и сборка

- Паспорта МКД (primary Runet): `https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/` и карточки под `…/ul-bez-nazvaniya/…` — `scripts/fetch_passports.py` → кэш `data/houses_passport.json`.
- Overpass (рабочее зеркало): `https://overpass.openstreetmap.fr/api/interpreter` — 200, срез данных 2026-11-28.
- Overpass (основной, недоступен из песочницы): `https://overpass-api.de/api/interpreter` — 406.
- Overpass (не использовать): `https://overpass.osm.ch/api/interpreter` — пустая/устаревшая база.
- Скачивание тайлов: тот же `core-sat.maps.yandex.net`.
- Референс-репозиторий и проверка лицензии: `https://github.com/RodZill4/godot-openstreetmap` — код не копируется.
- Шаблоны экспорта Godot 4.3.3: `https://github.com/godotengine/godot/releases/...`, `https://objects.githubusercontent.com/...` — только этап сборки.

- Скачивание CC0 персонажей/моделей: `https://mint.gg/free-3d-models/…` (GLB samples; CC0).
- OpenGameArt (CC0/CC-BY assets): `https://opengameart.org/…` — только этап сборки ассетов.

## Не использовать

Nominatim, Google, Bing, Mapbox, OpenTopoMap и любые другие тайловые серверы — только перечисленные выше адреса.
