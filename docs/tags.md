# Теги OSM → слои, геометрия и материалы

Единая таблица — `scripts/TagTable.gd`. Никаких других таблиц тегов в проекте нет:
`OSMReader`, `FeatureBuilder`, `World` и этот документ описывают одно и то же.

## Слои

| Слой (`World.layers`) | Теги OSM | Геометрия | Высота Y | Материал |
|---|---|---|---|---|
| `buildings` | `building`, `building:part` | стены + крыша, holes через `Geometry2D.clip_polygons` | 0,05 … 0,05 + h | фасадный шейдер / крыша |
| `roads` | `highway` | лента по осевой, ширина из таблицы | +0,05 | серый / разметка |
| `water` | `natural=water/reservoir/basin/river/stream/canal/ditch`, `waterway=*`, `landuse=reservoir/basin` | полигон / лента водотока | −0,30 | синий, берега темнее |
| `forest` | `natural=wood/scrub/grassland/wetland` | полигон, RDP-упрощение | +0,015 | зелёный |
| `green` | `landuse=forest/meadow/grass/farmland/allotments/cemetery/industrial/commercial/garages/residential`, `leisure=*` | полигон | +0,020 | по landuse |
| `markers` | `amenity=*`, `shop=*` | MultiMesh (столбик + сфера) | 0 | по amenity/shop |
| `labels` | `highway` + `name`, `place=village` | Label3D на 2,5 м | 2,5 | белый текст |

Пустые чанки не создаются: `_build_*_chunk` возвращается, если у меша 0 поверхностей.

## Здания

- Высота: `height` (2,5–40 м), иначе `building:levels` (по умолчанию 2) × 3 м;
  дефолт — **6 м** (`BUILDING_DEFAULT_HEIGHT`).
- Цвет: `building:colour` / `building:color` (HTML-цвет), иначе палитра из 9 цветов
  по хэшу адреса; базовый дефолт — **#C0C0C0**.
- Фасад: `shaders/facade.gdshader` — цвет из вершинного `COLOR`, тёмный цоколь
  (первые 0,6 м), окна с шагом этажа (UV 3 м), шум ±2 %; панорамы Яндекса отключены
  (рабочий endpoint не подтверждён), поэтому путь всегда процедурный.
- Крыша: цвет стены, затемнённый на 28 %; клик — `StaticBody3D` +
  `ConcavePolygonShape3D`, слой коллизии 2.

## Дороги

| `highway` | Ширина, м | Стиль | Осевая |
|---|---:|---|---|
| motorway | 8,0 | major | да, 0,12 м, штрих 6 / разрыв 4 м |
| trunk | 7,5 | major | да |
| primary | 7,0 | major | да |
| secondary | 6,0 | major | да |
| tertiary | 5,0 | major | да |
| residential / living_street / unclassified | 3,5 | residential | да |
| service | 3,0 | service | нет |
| track | 3,0 | track | нет |
| footway / path / steps | 1,2 | footway/path/steps | пунктир |
| cycleway | 1,5 | footway | пунктир |
| pedestrian | 3,0 | footway | пунктир |
| road | 4,0 | residential | да |

Цвета: major `#4a4e52`, residential `#5b5e61`, service `#6a6c6d`, track `#8a7a62`,
footway `#b9b09c`, path `#a99a80`, steps `#c2b8a5`. Разметка — отдельная геометрия
(не текстура): 0,12 м, штрих 6 м / разрыв 4 м, цвет `#e8e4d8`.

## Вода, лес, зелёные зоны

- Вода: `#4a90a8`; река `#3f7f9e`; водохранилище `#3e7f95`; уровень −0,30 м;
  берег — полоса 0,8 м на 0,06 м выше воды.
- Лес: wood `#3e6b45`, scrub `#5f7d4b`, grassland `#7d9a5a`, wetland `#5e7f6c`.
- Зелёные зоны: residential `#b9b08f`, industrial `#8f8d84`, commercial `#a99c86`,
  garages `#9b968a`, cemetery `#7c8c72`, farmland `#b6ad72`, allotments `#9aa86a`,
  meadow/grass `#8fa36a`, forest `#3e6b45`.

## Адреса и маркеры

Адрес (`TagTable.address_info`): `addr:street`, `addr:place`, `addr:housenumber`,
`name`; этажность (`building:levels`, дефолт 2) и высота; `has_address` — есть любой
из `addr:*`. Клик по зданию показывает карточку: улица/место + номер, тип, этажи,
высота; если адреса нет — «Нет адреса в OSM».

Маркеры: `amenity=fuel/hospital` — `#d95f4b`, school/college/university — `#e8c56a`,
place_of_worship — `#b58ac9`, parking/police — `#5b8fb9`, cafe — `#b9825a`,
atm — `#5fae86`, supermarket/convenience — `#e9a23b`, alcohol — `#b05a7a`,
car_repair — `#7a8a99`. Маркер — столбик + сфера; дальше 200 м — один крест на группу.

## Логика выбора слоя

`TagTable.layer_for(tags)` проверяет в порядке: `building`/`building:part` → `roads`
(`highway`) → вода (`natural`/`waterway`/`landuse`) → лес (`natural`) → зелёные зоны
(`landuse`/`leisure`) → маркеры (`amenity`/`shop`). Первое совпадение выигрывает;
один объект не попадает в два слоя.
