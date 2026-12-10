# DEM (локальный рельеф)

Сюда кладётся **заранее скачанный** GeoTIFF / SRTM `.hgt` для офлайн-бейка
террейна (GDAL, dem2mesh, BlenderGIS). CI по умолчанию **не** требует бинарный
DEM — только этот README.

Рекомендуемые имена после клипа к рамке `[world]`:

- `zelenaya_utm37n.tif` — UTM 37N, метры
- `glo30_raw.tif` / `*.hgt` — сырой вход до `gdalwarp`

См. корневой README (секция offline pipeline) и
[docs/world-pipeline.md](../../docs/world-pipeline.md). Сеть на этапе bake запрещена.
