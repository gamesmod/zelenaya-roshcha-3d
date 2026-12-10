# СМД (smd) — Модуль Данных

Автономный агент сопоставления материалов зданий проекта `zelenaya-roshcha-3d`.
Нейтральный формат: содержимое папки `agents/smd/` можно скопировать в любой
раннер, чат или оркестратор без изменений.

## Как запустить в любом окружении

1. Передай содержимое `prompt.md` как системную инструкцию.
2. Укажи рабочую директорию `agents/smd/`.
3. Для пакетных операций запускай скрипты из корня репозитория:

```bash
python3 agents/smd/scripts/resolve_materials.py
python3 agents/smd/scripts/validate_materials.py
python3 agents/smd/scripts/report_materials.py
python3 agents/smd/scripts/route-task.py --task-type validate --text "проверить JSON"
python3 agents/smd/scripts/usage-report.py
```

Все скрипты принимают пути через аргументы CLI, завершаются с кодом 2 при
отсутствии входного файла, используют только стандартную библиотеку Python.

## Что внутри

```
agents/smd/
  manifest.yaml            # метаданные агента (имя, домен, входы/выходы, ограничения)
  prompt.md                # роль и инструкции — основной файл, вставляется как системная инструкция
  README.md                # этот файл
  config/
    materials-profiles.json  # PBR-профили (status: active — ассеты в репо, planned — запланированы)
    materials-aliases.json   # нормализация значений материалов
    materials-mapping.json   # правила сопоставления с приоритетами
    orchestration.json       # провайдеры, модели, уровни сложности, правила маршрутизации
  scripts/
    resolve_materials.py     # сопоставление паспортов и GeoJSON с профилями
    validate_materials.py    # валидация ассетов, диапазонов, покрытия
    report_materials.py      # отчёты покрытия и tiling
    route-task.py            # классификатор задачи и выбор модели
    usage-report.py          # отчёт по токенам и экономии
  docs/
    LICENSES.md            # допустимые и запрещённые лицензии
    ATTRIBUTION.md         # шаблон атрибуции CC-BY
  reports/                 # генерируется скриптами, в .gitignore
    usage-events.jsonl
```

## Как добавить первый профиль

1. Создать каталог `assets/textures/materials/<тип>/<ключ>/` с картами и `material.json`.
2. Добавить запись в `config/materials-profiles.json` (`status: "active"`, если файлы
   уже в репозитории, иначе `"planned"`).
3. Добавить алиасы в `config/materials-aliases.json` и правило в `config/materials-mapping.json`.
4. Прогнать `validate_materials.py` — активные профили обязаны ссылаться на существующие файлы.

## Как работает оркестрация

- `config/orchestration.json` задаёт уровни сложности (trivial/simple/medium/complex),
  провайдеров с моделями на уровень, `fallback_order` и правила маршрутизации.
- `route-task.py` классифицирует задачу по типу и оценке токенов (`len(text)/4`),
  выбирает самую дешёвую модель, покрывающую уровень, с учётом правил
  (секреты → только локально; validate/report/format → локально; plan/review → premium).
- Каждое решение пишется в `reports/usage-events.jsonl` (timestamp, level, provider,
  model, токены, стоимость, fallback_used).
- `usage-report.py` агрегирует события: суммарные токены, стоимость, долю fallback
  и экономию относительно варианта «все задачи на premium-модели».

### Как добавить провайдера

Добавить запись в `providers` (с `models` по уровням и тарифами) и включить id в
`fallback_order`. Если в окружении есть готовый внешний роутер — задать его в
`external_router`, и оркестратор будет делегировать ему выбор модели.

## Проверка оркестрации

```bash
python3 agents/smd/scripts/route-task.py --task-type validate --text "проверить JSON"   # → local
python3 agents/smd/scripts/route-task.py --task-type resolve --text "сопоставить материалы домов"
python3 agents/smd/scripts/route-task.py --task-type plan --text "архитектура пайплайна"  # → premium
python3 agents/smd/scripts/route-task.py --task-type plan --text "секретный ключ" --has-secrets  # → local
python3 agents/smd/scripts/usage-report.py
```
