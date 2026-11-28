# Обновление высот и тегов OSM по панорамному туру

Сборка: 28.11.2026 11:09. Панорамы: © Яндекс. Данные OSM: © OpenStreetMap contributors, ODbL 1.0. Паспорта: ГИС ЖКХ.

## Параметры запуска

- Порог уверенности: **medium**.
- Паспортный запас: **включён**.
- Изменённых зданий: **8**; правок тегов: **44**.

## Изменения

| Way | Адрес | Источник | Точка | Дистанция | Было → стало | Уверенность | Примечание |
|---|---|---|---|---|---|---|---|
| 738456821 | 5 | панорама | [43](points/43.jpg) | 5 м | `building:levels`: — → **3**<br>`height`: — → **9**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | 3-эт. кирпичный дом, зелёная металлическая крыша; панорамная текстура house5_facade.png |
| 738456823 | 9 | панорама | [40](points/40.jpg) | 9 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick** | high | 4 жилых этажа + подвал, серый силикатный кирпич, оранжевые ромбы; паспорт 4 этажа совпадает |
| 738456830 | 17 | панорама | [15](points/15.jpg) | 28 м | `building:levels`: — → **4**<br>`height`: — → **12**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | 4 жилых этажа, розово-кирпичный, зелёная крыша, арочный вход и пандус; паспорт 4 этажа |
| 738456827 | 18 | панорама | [16](points/16.jpg) | 3 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **13**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | панорама: 4 жилых этажа + цоколь, розовый кирпич, зелёная крыша; паспорт 3 этажа — занижен |
| 738456828 | 18А | панорама | [19](points/19.jpg) | 7 м | `building:levels`: — → **3**<br>`building:levels:underground`: — → **1**<br>`height`: — → **9**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick** | medium | 3 этажа + подвал, розово-кирпичный с серой плиткой; фасад частично виден |
| 738456829 | 19 | панорама | [28](points/28.jpg) | 28 м | `building:levels`: — → **4**<br>`building:levels:underground`: — → **1**<br>`height`: — → **12**<br>`building:colour`: — → **#C97F7F**<br>`building:material`: — → **brick**<br>`roof:colour`: — → **#3F7F5F**<br>`roof:material`: — → **metal** | high | 4 жилых этажа + подвал, розово-кирпичный, зелёная крыша; паспорт 4 этажа + подвал |
| 1380232724 | 27 | панорама | [22](points/22.jpg) | 72 м | `building:levels`: — → **2**<br>`height`: — → **6**<br>`building:colour`: — → **#D9C9A5**<br>`building:material`: — → **brick** | high | 2-эт. бежевый кирпичный дом с оранжевыми наличниками; паспорт 2 этажа |
| 1380232727 | 32 | панорама | [22](points/22.jpg) | 89 м | `building:levels`: 2 → **3**<br>`height`: — → **9**<br>`building:colour`: — → **#B9B9B1**<br>`building:material`: — → **brick** | medium | фасад показывает 3 ряда окон; в OSM стоит 2 этажа — нужна проверка по месту |

## Предупреждения

- way 738456827 (дом 18): паспорт 3 эт., панорама 4 эт. — применено наблюдение
- way 1380232727 (дом 32): OSM levels=2, панорама 3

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
