# Панорамы Яндекса

Пользовательские точки (панорамы, по которым прошёл заказчик):

- `1302430501_653697454_23_1602334489` — 38.336927, 57.556387 — дом 5 («Зелёная Роща, 5»), направление 341.5°; уровень 0 — 17664×6222, imageId `wEz70M1nDlAX`.
- `1302429661_653696860_23_1747309610` — 38.336786, 57.556441 — направление 9.9°, imageId `KdZftqHwigp8`; из этой панорамы вырезан фасад дома 5.
- `1302427398_653696482_23_1747309614` — 38.336407, 57.556475 — направление 76.8°, imageId `la19ZOf3ybVv`.

Endpoint метаданных: `https://api-maps.yandex.ru/services/panoramas/1.x/?l=stv&lang=ru_RU&oid=<id>&origin=userAction&provider=streetview` — JSON 200 без куки.

Тайлы: `https://pano.maps.yandex.net/<imageId>/<level>.<x>.<y>` — JPEG 256×256; 200 при `Referer: https://yandex.ru/maps/` (без него 403).

Уровни: 0 — 17664×6222 (69×25), 1 — 7168×2524 (28×10), 2 — 3584×1262, 3 — 1792×631, 4 — 512×180.

Текстура дома 5: `data/pano/house5_facade.png` (1024×663) из полотна `data/pano/house5_equirect.png` (4864×2816), в шейдере `facade.gdshader` — режим `panorama_enabled`.
