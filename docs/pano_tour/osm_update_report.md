# Обновление высот и тегов OSM по панорамному туру

Сборка: 09.12.2026 20:03. Панорамы: © Яндекс. Данные OSM: © OpenStreetMap contributors, ODbL 1.0. Паспорта: ГИС ЖКХ.

## Параметры запуска

- Порог уверенности: **medium**.
- Паспортный запас: **включён**.
- Изменённых зданий: **20**; правок тегов: **124**.

## Изменения

| Way | Адрес | Источник | Точка | Дистанция | Было → стало | Уверенность | Примечание |
|---|---|---|---|---|---|---|---|
| 738456821 | 5 | панорама | [43](points/43.jpg) | 5 м | `building:levels`: — → **3**<br>`height`: — → **9**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal**<br>`addr:housenumber`: — → **5**<br>`addr:place`: — → **посёлок Зелёная Роща** | high | 3-эт. кирпичный дом, зелёная металлическая крыша; панорамная текстура house5_facade.png |
| 738456823 | 9 | панорама | [40](points/40.jpg) | 9 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick** | high | 4 жилых этажа + подвал, серый силикатный кирпич, оранжевые ромбы; паспорт 4 этажа совпадает |
| 738456830 | 17 | панорама | [15](points/15.jpg) | 28 м | `building:levels`: — → **4**<br>`height`: — → **12**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | 4 жилых этажа, розово-кирпичный, зелёная крыша, арочный вход и пандус; паспорт 4 этажа |
| 738456827 | 18 | панорама | [16](points/16.jpg) | 3 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **13**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | панорама: 4 жилых этажа + цоколь, розовый кирпич, зелёная крыша; паспорт 3 этажа — занижен |
| 738456828 | 18А | панорама | [19](points/19.jpg) | 7 м | `building:levels`: — → **3**<br>`building:levels:underground`: — → **1**<br>`height`: — → **9**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick** | medium | 3 этажа + подвал, розово-кирпичный с серой плиткой; фасад частично виден |
| 738456829 | 19 | панорама | [28](points/28.jpg) | 28 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | 4 жилых этажа + подвал, розово-кирпичный, зелёная крыша; паспорт 4 этажа + подвал |
| 1380232724 | 27 | панорама | [22](points/22.jpg) | 72 м | `building:levels`: — → **2**<br>`height`: — → **6**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick** | high | 2-эт. бежевый кирпичный дом с оранжевыми наличниками; паспорт 2 этажа |
| 1380232727 | 32 | панорама | [22](points/22.jpg) | 89 м | `building:levels`: 2 → **3**<br>`height`: — → **9**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick** | medium | фасад показывает 3 ряда окон; в OSM стоит 2 этажа — нужна проверка по месту |
| 738456825 | 13 | панорама | [41](points/41.jpg) | 57 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | чёрная надпись «13» на стене; 4 жилых этажа + цоколь, серый силикат, оранжевые ромбы, зелёная крыша; паспорт 13 (4 эт. + подвал, 2 подъезда) совпадает |
| 738456826 | 16 | панорама | [32](points/32.jpg) | 53 м | `building:levels`: — → **4**<br>`height`: — → **12**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#5A4A42**<br>`roof:material`: — → **metal**<br>`addr:housenumber`: — → **16**<br>`addr:place`: — → **посёлок Зелёная Роща** | high | синяя табличка «16» и объявление «подъезд №2 кв 17–32»: 16 квартир на подъезд → 4 этажа; 3 подъезда, серый силикат, оранжевые ромбы; паспорта дома 16 нет |
| 738456820 | — | панорама | [55](points/55.jpg) | 59 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#4A4A4A**<br>`roof:material`: — → **metal** | medium | 4 жилых этажа + цоколь (5 рядов окон), 2 подъезда, серый силикат, оранжевые наличники/ромбы, тёмно-серая крыша; прямого номера нет — вероятно дом 12 или 15 |
| 738456824 | — | панорама | [45](points/45.jpg) | 14 м | `building:levels`: — → **2**<br>`height`: — → **6**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#6B7F6B**<br>`roof:material`: — → **metal** | medium | 2-эт. общественное/торговое здание: большие витрины, зелёные панели, металлический козырёк, парковка; табличка не читается, в паспортах МКД нет |
| 108120488 | 5А | панорама | [48](points/48.jpg) | 30 м | `building:levels`: — → **2**<br>`height`: — → **6**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#5A5A5A**<br>`roof:material`: — → **metal** | medium | 2-эт. магазин: бежевый кирпич с оранжевыми полосами, оранжевая дверь, зелёная вывеска «8–21», каменное крыльцо |
| 738456822 | 8А | панорама | [28](points/28.jpg) | 122 м | `building:levels`: — → **2**<br>`height`: — → **7**<br>`building:colour`: — → **#D0D0C8**<br>`building:material`: — → **plaster**<br>`roof:colour`: — → **#6A6A6A**<br>`roof:material`: — → **metal** | medium | светлое 2-эт. здание за деревьями, перед ним детская площадка; вероятно детсад/школа/клуб; фасад с 122 м не читается |
| 1380232720 | — | панорама | [44](points/44.jpg) | 43 м | `building:levels`: — → **2**<br>`height`: — → **6.5**<br>`building:colour`: — → **#E8E0D0**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#8A8A8A**<br>`roof:material`: — → **metal** | medium | 2-эт. белый кирпич с красными арочными наличниками и ромбами, серый вальмовый roof, центральный dormer, 4 окна на этаж |
| 1380232721 | — | панорама | [49](points/49.jpg) | 46 м | `building:levels`: — → **2**<br>`height`: — → **6.5**<br>`building:colour`: — → **#E8E0D0**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#8A8A8A**<br>`roof:material`: — → **metal** | medium | пара к 720: 2-эт. светлый дом, серый вальмовый roof, небольшой dormer, 2 окна на этаж |
| 1380232723 | — | панорама | [22](points/22.jpg) | 101 м | `building:levels`: — → **1**<br>`height`: — → **4**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#6B4A3A**<br>`roof:material`: — → **metal** | medium | 1,5-эт. бежевый дом с коричневой крышей и двумя трубами; перед ним зелёный сарай/гараж |
| 738463416 | — | панорама | [50](points/50.jpg) | 30 м | `building:levels`: — → **1**<br>`height`: — → **3.5**<br>`building:colour`: — → **#E8E0D0**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#8B4A3A**<br>`roof:material`: — → **metal** | medium | 1-эт. белый кирпичный дом, красные угловые вставки, красная металлическая крыша, чердачный фронтон, палисадник, знак «дети» |
| 738463417 | — | панорама | [52](points/52.jpg) | 79 м | `building:levels`: — → **1**<br>`height`: — → **4**<br>`building:colour`: — → **#D0D0C8**<br>`building:material`: — → **wood**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | medium | 1,5-эт. серый дом, зелёная металлическая крыша, чердачное окно, спутниковая тарелка, зелёный забор |
| 738463418 | — | панорама | [52](points/52.jpg) | 51 м | `building:levels`: — → **1**<br>`height`: — → **4**<br>`building:colour`: — → **#D0D0C8**<br>`building:material`: — → **wood**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | medium | пара к 417: 1,5-эт. серый дом, зелёная крыша, чердачное окно, красное кирпичное крыльцо |

## Предупреждения

- way 738456827 (дом 18): паспорт 3 эт., панорама 4 эт. — применено наблюдение
- way 1380232727 (дом 32): OSM levels=2, панорама 3
- way 738456820: в objects.json точка 55, сектор 150° здание не найдено
- way 738456822: в objects.json точка 28, сектор 300° здание не найдено

## Как применить

1. Откройте `data/area_updates.osmChange` в JOSM.
2. Проверьте каждое здание и при необходимости поправьте теги.
3. Перед загрузкой обновите данные участка (конфликт версий).
4. Загрузите изменения с комментарием вида «Уточнение этажности и высоты зданий по панорамам».

Для локальной игры: `python scripts/osm_update_heights.py --in-place` обновит `data/area.osm` (резервная копия — `data/area.osm.bak`).

## Файлы

- `data/area_updated.osm` — обновлённая выгрузка.
- `data/area_updates.osmChange` — изменения для JOSM.
- `docs/pano_tour/osm_updates.csv` — таблица правок.
## Результат загрузки в OSM

Changeset [193068055](https://www.openstreetmap.org/changeset/193068055) пользователя `gamesmod` включает 20 изменённых ways. Он создан 9 декабря 2026 года в 16:14:46 UTC и закрыт в 16:14:47 UTC. [1]

Серверный diff совпадает с подготовленным `data/area_updates_current.osmChange` по всем 20 ways, наборам тегов и ссылкам на узлы. Версии ways увеличились на единицу; геометрия не изменилась. [2] В way 738456821 записано `addr:place=посёлок Зелёная Роща`; в way 738456826 — `addr:housenumber=16` и тот же `addr:place`.

Changeset был создан примерно за 20 секунд до подтверждения пользователя, что номер 16 — физическая табличка. По имеющимся данным нельзя установить, каким именно действием отправили пакет; повторной загрузки не выполняли.

У changeset отсутствуют теги `comment` и `source`. Changeset закрыт, поэтому его теги нельзя обновить через API; задним числом метаданные не добавлялись. [3] Локальный `data/area.osm` не изменялся.

## Источники

[1]: https://api.openstreetmap.org/api/0.6/changeset/193068055 "Метаданные changeset 193068055"
[2]: https://api.openstreetmap.org/api/0.6/changeset/193068055/download "Серверный diff changeset 193068055"
[3]: https://wiki.openstreetmap.org/wiki/API_v0.6 "Документация OpenStreetMap API v0.6"
