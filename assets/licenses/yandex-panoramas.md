# © Яндекс — панорамы и фасады

- Источник: Яндекс.Карты / Street View API (панорамный тур посёлка).
- Канон данных: `data/pano/panoramas.json`, `data/pano/playable_panoramas.geojson`,
  `data/pano/house5_facade.png`, `docs/pano.md`.
- Постоянное хранилище equirect (игровой полигон, ~48 шт.): `assets/panoramas/equirect/`
  (имена `{lon}_{lat}_{oid}.jpg`, Git LFS). Манифест GeoJSON — обычный файл, не LFS.
- В `assets/`: equirect, references и координатный индекс для слоя сцены.
- Использование: приватный non-commercial проект; сохранять атрибуцию в HUD и README.
- Не перелицензировать как CC0.
