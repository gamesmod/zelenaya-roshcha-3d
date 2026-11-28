# bbox, проекция и сверка (Шаг 0)

Дата: 2026-11-28. Объект: посёлок **Зелёная Роща**, Угличский муниципальный округ, Ярославская область.

## Объект

| Параметр | Значение |
|---|---|
| OSM way | `15215439` (`place=village`, `name=Зелёная Роща`, 13 узлов) |
| OSM node | `148930277` (57.5566903, 38.3360887, `place=village`) |
| object_bbox (way) | `57.5543053, 38.3313153, 57.5574271, 38.3412551` |
| Центр объекта | 57.5558662, 38.3362852 |
| Площадь полигона | 119 166,45 м² (0,119 км²) |
| Точка Яндекс.Карт | 57.555860, 38.335434 (на 51 м западнее центра рамки) |
| Overpass | `https://overpass.openstreetmap.fr/api/interpreter`, timestamp 2026-11-28T01:06Z |
| verified | `2026-11-28` (Overpass; запас S/W/N/E ≥ 1200 м) |

Границы-отношения `place=village` в OSM нет; граница посёлка — замкнутый way 15215439
(внутри relation 16159115, `landuse=residential`). Зданий внутри границы — **25**
(24 `building=yes` + 1 `apartments`), в 500 м от границы — 81, во всей рамке — 350.

## Рамка данных

Правило: **object_bbox + padding 1200 м по всем сторонам**. Четыре числа живут только
в `project.godot`, секция `[world]`; скрипты читают их через `WorldConfig`, своих
констант bbox нет. `scripts/fetch_tiles.py` читает те же четыре числа регуляркой.

```ini
[world]

bbox/min_lat=57.543505
bbox/min_lon=38.311275
bbox/max_lat=57.568227
bbox/max_lon=38.361295
bbox/center_lat=57.555866
bbox/center_lon=38.336285
bbox/padding_m=1200.0
origin/mode="web_mercator"
```

| Параметр | Значение |
|---|---|
| data_bbox | `57.543505, 38.311275, 57.568227, 38.361295` |
| center | 57.555866, 38.336285 |
| padding_m | 1200,0 |
| extent_m (В–З × С–Ю) | **2987,21 × 2752,04 м** |
| project_scale | cos(57.555866°) = **0,536477** |
| Чанк | 256 м |
| Сетка | nx = 12, ny = 11 (132 чанка) |
| origin сцены | (−1536, −1408) м — центр рамки в (0, 0) |
| engine_extent_m | **2987,2 × 2752,0** |
| deviation (fetch_tiles.py --check) | **0,01 × 0,04 м** (допуск 0,5 м) |

```
engine_extent_m = 2987.2 x 2752.0
```

`extent_m` считается той же формулой, что в `WorldConfig`:

```
extent.x = (max_lon − min_lon) · (2πR / 360) · cos(center_lat)
extent.y = (max_lat − min_lat) · (2πR / 360)
R = 6378137,0 м
```

## Проекция сцены

Web Mercator (EPSG:3857, сфера R = 6378137):

```
mx = R · lon_rad
my = R · ln(tan(π/4 + lat_rad/2))
local = (mx − mx_center, my − my_center) · cos(center_lat)
```

`local.x` — восток, `local.y` — север, метры. В 3D: `x = local.x`, `z = −local.y`,
`y` — высота. Такой масштаб делает локальные метры наземными: ширина дороги 3,5 м,
высота этажа 3 м и `extent_m` совпадают с реальностью. Плоскость рельефа — 0,0;
дороги/дворы +0,05 м; вода −0,3 м.

## Тайлы

Тайлы Яндекса — **EPSG:3395** (эллиптический Меркатор), не 3857. Долгота в обеих
сетках линейна, широта пересчитывается через эллипсоид WGS84 (e = 0,0818191908426).
Именно это исправление убрало сдвиг подложки примерно на 19 км к северу.
`scripts/fetch_tiles.py` и `TileService.latlon_to_tile()` используют одну и ту же
формулу; `--check` сверяет `extent_m` с `engine_extent_m` из этого файла.

## Как проверить

```bash
python3 scripts/fetch_tiles.py --verify   # Overpass: object_bbox и запас ≥ padding_m
python3 scripts/fetch_tiles.py --check --skip-download --skip-ground  # extent_m против engine_extent_m, допуск 0,5 м
```
