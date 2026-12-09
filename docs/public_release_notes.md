# Публичный релиз: очистка и история

Срез: Europe/Moscow, 2026-12-09. История **не переписывалась**.

## Что сделано в дереве `main` (через PR)

1. Сняты с отслеживания тяжёлые / redistribution-risky ассеты:
   - весь `docs/pano_cloud/` (~140 МиБ, производные панорам/спутника Яндекса);
   - тур и мозаики в `docs/verify/` (`tour/`, `pano/`, `yandex_frame_*`,
     `satellite_*`, `pano_map.jpg`, `tour_sheet_*`, крупные `map_*` / `spot_*`,
     `demo.mp4`, `bench.png` и т.п.);
   - `docs/step0/q2.json`;
   - промежуточные `data/area_updated.osm`, `data/area.osm.bak`.
2. Оставлены курируемые скриншоты игры/атмосферы в `docs/verify/game_*.png`,
   `atmosphere_*`, `overview_osm.png`, `screenshot_3d.png`.
3. Игровой фасад `data/pano/house5_facade.png` сохранён (нужен рантайму) с
   атрибуцией © Яндекс в README/HUD.
4. `data/houses_passport.json`: убраны `cadastre`, `residents`, `url`,
   `area_living`; адрес анонимизирован до «п. Зелёная Роща, д. N».
5. Удалены корневые UUID-файлы-указатели на `tmp\yandex_key{6,7}.txt`.
6. `.mcp.json` / README: локальные пути `W:/DEV/...` заменены на `.` / плейсхолдеры.
7. `.gitignore`: `.env`, `.env.*`, ключи, OSM intermediates, research dumps.
8. Добавлен `.env.example` (пустые имена переменных).

## Скан секретов (значения)

Повторный скан дерева и `git log` / `git grep` по шаблонам присвоения
`YANDEX_*`, `api_key`, типичным именам файлов ключей:

- **Значений API-ключей в истории не найдено.**
- В истории остаётся коммит `022d14c` (`tmp`), где лежали только **пути**
  `tmp\yandex_key6.txt` / `tmp\yandex_key7.txt` (не содержимое ключей).
- Файлы `.env` / `yandex_key*` как блобы в истории **не находились**.

Рекомендация: если локальные `tmp/yandex_key*.txt` когда-либо покидали машину —
**ротировать** ключи Яндекса независимо от git.

## Если понадобится вычистить историю (не делалось)

История по-прежнему содержит удалённые бинарники (~540 МиБ pack) и коммит с
путями к ключам. Чтобы убрать их из **всех** клонов после публикации:

```bash
# Вариант A: git filter-repo (предпочтительно)
pip install git-filter-repo
git filter-repo --invert-paths \
  --path docs/pano_cloud/ \
  --path-glob 'docs/verify/tour/**' \
  --path 99eb7994-748c-490c-8515-5acf64fc0218 \
  --path aff7fd34-58ac-40fb-92cf-cb903dd76037
# затем force-push всех веток/тегов (ломает форки)

# Вариант B: BFG Repo-Cleaner
# java -jar bfg.jar --delete-folders pano_cloud --delete-files 'yandex_key*.txt'
# git reflog expire --expire=now --all && git gc --prune=now --aggressive
```

Либо опубликовать **новый** репозиторий со squash/orphan-экспортом текущего
дерева без полной private-истории. Этот релиз **не** выполняет rewrite.
