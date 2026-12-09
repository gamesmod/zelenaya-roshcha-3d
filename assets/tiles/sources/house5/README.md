# House 5 — Yandex sat research

Спутниковые мозаики вокруг панорамной точки №43 / дома 5.

| File | Zoom | Size | Center |
|---|---|---|---|
| `house5_sat_z18.jpg` | 18 | 1280×1280 | 57.556441, 38.336786 |
| `house5_sat_z19.jpg` | 19 | 1024×1024 | same |

Fetch (как `scripts/sat_mosaic.py` / `yandex_maps_mcp.satellite_image`):

- URL `https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0&x={x}&y={y}&z={z}&lang=ru_RU`
- Header `Referer: https://yandex.ru/maps/`
- **No API key**

License: © Яндекс — см. `licenses/yandex-satellite.md`. Не выдавать за CC0; атрибуция как в HUD/README.

Наблюдения (дворы / заборы / тропы / хозпостройки): `houses/house-05/mapping.json` → `surroundings` и store `docs/house5-mansard-pano.md`.
