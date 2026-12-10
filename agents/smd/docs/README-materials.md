# Агент smd — сопоставление материалов

Автономный агент домена «материалы зданий»: связывает значения из
`data/houses_passport.json` (поле `walls`) и `data/buildings.geojson`
(`wall_material`, `wall_material_ru`, `roof_material`, `roof_material_ru`,
цвета) с PBR-профилями из `assets/textures/materials/`.

## Состав

```
.codex/agents/smd.toml                 # агент (Codex)
agents/smd/
  config/
    materials-profiles.json            # PBR-профили материалов
    materials-aliases.json             # нормализация входных значений
    materials-mapping.json             # правила сопоставления
  scripts/
    resolve_materials.py               # основное сопоставление
    validate_materials.py              # валидация профилей и покрытия
    report_materials.py                # отчёты покрытия и tiling
  reports/                             # генерируется скриптами, в .gitignore
  docs/
    README-materials.md                # этот файл
    LICENSES.md                        # допустимые и запрещённые лицензии
    ATTRIBUTION.md                     # шаблон атрибуции
```

## Запуск

Из корня репозитория:

```bash
python3 agents/smd/scripts/resolve_materials.py
python3 agents/smd/scripts/validate_materials.py
python3 agents/smd/scripts/report_materials.py
```

Пути входных файлов можно переопределить аргументами CLI
(`--passports`, `--buildings`, `--aliases`, `--mapping`, `--out` и т.д.).
При отсутствии или невалидности входного файла скрипт завершается с кодом 2.

## Как добавить профиль

1. Создать каталог ассетов `assets/textures/materials/<тип>/<ключ>/` с картами.
2. Добавить запись в `config/materials-profiles.json`
   (`status: "active"`, если ассеты уже лежат в репозитории, иначе `"planned"`).
3. При необходимости добавить алиасы в `config/materials-aliases.json`.
4. Добавить правило в `config/materials-mapping.json` с приоритетом
   (индивидуальная корректировка > специфичное правило > общее > fallback).
6. Прогнать `validate_materials.py` — активные профили обязаны ссылаться на
   существующие файлы.

## Как читать отчёты

- `reports/resolved-materials.json` — назначение профиля каждому дому/поверхности.
- `reports/unmapped-materials.json` — объекты без точного сопоставления (fallback).
- `reports/materials-coverage.json` — доля зданий с полным набором профилей.
- `reports/materials-tiling.json` — рекомендуемый tiling под высоту домов.
