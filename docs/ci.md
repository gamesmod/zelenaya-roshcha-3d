# CI (Actions)

Краткая политика репозитория. Аудит slim-release — в Project store
`docs/ci-and-auto-pr.md`. GeoJSON PR CI — store `docs/geojson-pr-ci.md`.

## Workflows

| Файл | Когда | Назначение |
|------|--------|------------|
| `.github/workflows/geojson-buildings.yml` | `pull_request`, `workflow_dispatch` | Python-only: schema/boundary/package, drift sync, OSM writeback dry-run |
| `.github/workflows/release.yml` | тег `v*` / `workflow_dispatch` / изменение `.github/web-build-request.txt` в `main` | Экспорт Windows, Linux и Web; при изменении файла-триггера — только Web без публикации |

Авто-draft PR Action **не** используется (агенты / Cursor открывают PR сами).

**Не** запускаем Godot на каждый PR — экономия Actions minutes.
GeoJSON job: `ubuntu-latest`, timeout 10 мин, concurrency + `cancel-in-progress`.

## GeoJSON PR checks

```bash
python3 scripts/validate_buildings_geojson.py --check-drift
python3 scripts/osm_writeback.py --dry-run \
  --from-geojson data/buildings.geojson \
  --fail-on-fillable-gaps \
  --write-changeset-draft data/area_updates.writeback-draft.json
```

Live OSM `--push` в CI не выполняется; без credentials скрипт должен завершаться
кодом 2.

## Правила

- Release: последняя стабильная совместимая версия Godot, зафиксированная для воспроизводимости в `.github/workflows/release.yml`; обновлять после проверки совместимости. MCP не требуется. `use-dotnet: false`, `cache: true`, concurrency +
  `cancel-in-progress`; без лишнего Godot на PR.
- Codespaces / `.devcontainer` не заводим.
- Первичные паспорта — online Runet (`mkdbase.ru`); `data/houses_passport.json` — кэш.

## Проверочная Web-сборка

Изменить `.github/web-build-request.txt` в `main`, чтобы запустить только Web-экспорт. Артефакт `ZelenayaRoshcha3D-web` содержит ZIP с HTML, JS, WASM и PCK. Распаковать ZIP и из его каталога выполнить `python -m http.server 8000`, затем открыть `http://localhost:8000/` в браузере. Не запускать HTML через file://. Web использует Compatibility и однопоточный шаблон; настольный рендерер не меняется. Успешный экспорт не заменяет браузерный тест. Публикация сайта не настроена.
