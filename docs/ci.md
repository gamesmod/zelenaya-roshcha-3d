# CI (Actions)

Краткая политика репозитория. Аудит slim-release — в Project store
`docs/ci-and-auto-pr.md`. GeoJSON PR CI — store `docs/geojson-pr-ci.md`.

## Workflows

| Файл | Когда | Назначение |
|------|--------|------------|
<<<<<<< HEAD
| `.github/workflows/geojson-buildings.yml` | `pull_request`, `workflow_dispatch` | Python-only: schema/boundary/package, drift sync, OSM writeback dry-run |
| `.github/workflows/release.yml` | тег `v*` / `workflow_dispatch` | Экспорт Windows+Linux и GitHub Release |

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

- Release: Godot **4.7.2**, без лишнего Godot на PR.
=======
| `.github/workflows/release.yml` | тег `v*` / `workflow_dispatch` | Экспорт Windows+Linux и GitHub Release |

**Единственный** активный workflow в `.github/workflows/` — `release.yml`.
Авто-draft PR Action **не** используется (агенты / Cursor открывают PR сами).

**Не** запускаем тяжёлый Godot CI на каждый push/PR — это главный рычаг экономии
Actions minutes при многих agent-ветках.

## Правила

- Release: Godot **4.7.2**, `use-dotnet: false`, `cache: true`, concurrency +
  `cancel-in-progress`.
>>>>>>> d15b9c2 (ci: drop auto-draft-pr workflow; keep slimmed release only)
- Codespaces / `.devcontainer` не заводим.
- Первичные паспорта — online Runet (`mkdbase.ru`); `data/houses_passport.json` — кэш.
