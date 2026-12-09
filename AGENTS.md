# AGENTS.md — portable project rules

**Canonical location.** This file is the single source of project rules for
coding agents. Do **not** duplicate these rules into tool-specific files
(`.cursor/rules/*.mdc`, `CLAUDE.md`, `.github/copilot-instructions.md`, nested
copies). Tool-specific config may only *point* here. README содержит краткое описание и команды запуска/сборки; специализированные документы содержат факты, схемы, паспорта, процедуры и результаты проверок. Нормативные требования для агентов централизованы здесь. README в каталогах ассетов — паспорта и справочники, а не независимые политики. При расхождении актуальные правила определяет AGENTS.md; фактические условия лицензий источников сохраняются в лицензионных документах.

Any agent working on this repository must follow the rules below.

---

## 1. Project

**Atmospheric first-person 3D action (FPS)** with realistic surroundings, post-Soviet rural aesthetics, tension, exploration, physical object interaction and elements of black humour, in the real village **Зелёная Роща** (Uglich municipal
district, Yaroslavl Oblast). The player walks the village holding a **tennis
racket** and **returns Easter eggs** thrown by **NPC villagers**.

Current engine: **Godot** (Forward+; release version recorded in `.github/workflows/release.yml`), language **GDScript**. Target platforms: Windows, Android and Web. Asset sources are engine-independent. Android and Web exports must be validated, not assumed working. Repo root is the
Godot project; entry scene `scenes/main.tscn`.

**Язык проекта — русский.** Все ответы владельцу, обсуждения, требования, документация, инструкции агентам, комментарии к коду, сообщения коммитов и PR, отчёты и интерфейс оформляются на русском языке. Имена API, стандартные технические термины, идентификаторы схем и исходные цитаты сохраняются в оригинале там, где это необходимо для совместимости. При редактировании старой документации постепенно переводить её на русский без изменения смысла.

---

## 2. Easter FPS gameplay

1. Genre — first-person FPS. Camera = player eyes; racket hands visible.
2. Player walks the location on foot with a tennis racket.
3. Map NPCs throw **Easter eggs** at the player.
4. Core loop — return flying eggs with the racket (**LMB**). A returned egg
   flies toward the aim / back at the thrower.
5. Initial location — village Зелёная Роща. The world can be extended by an explicit, versioned update to the input boundary (§3); do not invent real-world objects.
6. Location must stay detailed: houses, roads, fences, vegetation, street props,
   village atmosphere.
7. Game systems already expected: waves, score/combo/health HUD, pause/menu/end
   screens (`scripts/game.gd`, `scripts/hud_game.gd`, `scripts/player.gd`,
   `scripts/racket.gd`, `scripts/thrower.gd`, `scripts/egg.gd`).
8. Typed villagers (woman/man/child/elderly) when present:
   scenes in `scenes/characters/`, profiles in
   `scripts/characters/character_types.gd`, dialog/egg rules in
   `data/npc_dialog.json`. **Egg type follows the player's dialog reply tag**,
   not a pure random roll. Children: racket-deflectable, **0** damage always.
   Elderly: fewer spawns; say «Христос воскресе» — only «Воистину воскресе»
   (`paschal_correct`) → no throw / non-damaging; «Здравствуйте» /
   rude (`wrong_hello` / `rude`) → **rotten egg, 50 HP**. Men/women: kind/neutral
   → normal (~12); rude → rotten 50. Optional: Easter speech bubbles, **kulich**
   heal pickups, house **passport** via entrance signs — festive tone, no
   profanity. See `docs/character-types.md`.

Do not replace the Easter egg / racket fantasy with unrelated combat genres.

---

## 3. Граница мира — входной параметр

- Канонический вход — полигон WGS84 (GeoJSON, lon/lat) `data/world_boundary.geojson`, Feature со слоем `world_boundary`. Текущая территория — Зелёная Роща, AABB около 520 × 394 м.
- На текущем этапе границы Зелёной Рощи зафиксированы: не менять их в рамках разработки. В будущем разрешается осознанно расширять или изменять полигон только по отдельному решению владельца. Размеры и координаты не зашивать в генератор. AABB, центр, параметры тайлов, чанков и настройки движка вычислять из утверждённой границы; `project.godot` в целевой архитектуре — производное представление.
- При расширении получать OSM и другие разрешённые данные для новой области, сверять с картами, панорамами и реестрами, обновлять единый GeoJSON-реестр и пересобирать затронутые чанки. Сохранять ключи существующих объектов и стабильную опорную точку/CRS; не пересоздавать паспорта и не терять ручные улучшения.
- Проверять валидность полигона, покрытие источниками, корректность клиппинга геометрии, отсутствие дублей, совместимость с сохранёнными объектами и регрессии на стыках чанков. Без отдельного решения владельца текущий полигон не менять.
- До миграции сохранять синхронизацию текущих параметров `project.godot` с полигоном. Исторические координаты и измерения — `docs/bbox.md`.

---

## 4. Geodata — primary, cache, secondary

### Priority

```
primary (Runet cadastral / passport)  >  local cache of primary  >  secondary cartography
```

On conflict, **cadastral / passport wins**. Record disagreements; do not invent
values.

### Primary (online Runet)

Use live Russian cadastral / housing-passport sites. Do not fabricate fields.

| Source | Role |
|---|---|
| **mkdbase.ru** (МКД aggregator) | Village index + per-house cards |
| **ГИС ЖКХ** (via mkdbase) | Authoritative when mkdbase shows two values |
| **Реформа ЖКХ** (via mkdbase) | Alternate values kept as `*_alt` |
| **ЕГРН / kadbase.ru** | Cadastre cross-check |

Typical fields: floors / floors_above / underground, walls, year, area, address,
cadastre id, entrances, wear.

Village index used by this project:

- https://mkdbase.ru/mkd/76-yaroslavskaya/p-zelenaya-roscha/
- Street/house cards under the same tree; see `docs/passports.md`,
  `docs/discrepancies.md`.

Refresh cache with `python3 scripts/fetch_passports.py` when closing new gaps.

### Local cache (not primary)

| Path | Holds |
|---|---|
| `data/houses_passport.json` | Passport dump |
| `docs/passports.md` | Human table from the dump |
| `docs/step0/` | Historical Overpass rings/tags |
| `data/pano/` | Yandex panorama observations / façades |
| `data/area.osm` | OSM snapshot |

Agents may read cache for speed; when filling **new** gaps, re-query primary
(or re-run fetchers) if cache is stale or missing the object.

### Secondary (public cartography) — remaining gaps only

| Source | Notes |
|---|---|
| **OpenStreetMap** + Overpass | Footprint, existing tags; also writeback target. Read needs no key. |
| **Yandex Maps** | Geocode/static need owner keys; panorama/sat tiles used with Maps Referer need no project key. |
| **Google Maps** | Visual secondary only unless the owner adds a key. |
| Other public maps | Document URL in `sources[]`. |

Never invent API keys or print secrets. Env names only when documenting setup:
`YANDEX_MAPS_API_KEY`, `YANDEX_STATIC_API_KEY`, OSM OAuth vars (see §6).

Attribution: © OpenStreetMap contributors (ODbL 1.0); © Яндекс for Yandex
tiles/panoramas — keep in HUD and README.

Network allow-list before first request: `docs/network.md`.

---

## 5. GeoJSON buildings

Goal: one building layer for the 3D pipeline —
OSM footprints + primary/secondary attributes → `data/buildings.geojson`
(FeatureCollection, EPSG:4326).

When sync/validate scripts exist (`scripts/sync_buildings_geojson.py`,
`scripts/validate_buildings_geojson.py`), use them; otherwise keep the schema
stable when editing GeoJSON by hand.

### Required feature tagging

Each feature `properties` must carry:

| Field | Meaning |
|---|---|
| `source` | Highest-precedence source that supplied attributes |
| `sources` | All sources that contributed ≥1 field |
| `passport_house` | Cache key when passport used (if any) |
| `gap_*` / `gaps[]` / `unresolved` | Still empty after primary+secondary |

Suggested source tokens: `gis_jkh`, `reforma_gkh`, `mkdbase`, `egrn_kadbase`,
`passport_cache`, `yandex_pano`, `yandex_geocode`, `yandex_sat`, `google_maps`,
`osm`, `step0_cache`, `special_case`.

Core property names (aliases allowed where noted in validators): `building_id`,
`height_m` / `height`, `levels` / `building_levels`, `levels_underground`,
`roof_type` / `roof_shape`, `roof_material`, `wall_material`, colours,
`facade_ref`, `panorama_ref`, `addr`, `osm_tags`, gap flags.

Drop features whose centroid lies outside the playable boundary (§3).
Do not invent fillable attributes — leave gaps flagged.

---

### 5.1. Целевая архитектура: единый GeoJSON-реестр объектов

- Исходный набор объектов выгружается из OpenStreetMap в границах утверждённого полигона `data/world_boundary.geojson` (слой `world_boundary`, AABB приблизительно 520 × 394 м). Границы задаются входным GeoJSON и могут расширяться по §3. Сверять объекты с Яндекс Картами, панорамами и доступными первичными источниками; обогащать атрибуты внутри существующей области.
- Целевой единый канонический файл `data/world.geojson` (предлагаемое имя для миграции, ещё не реализовано) — GeoJSON FeatureCollection цифровых паспортов всех реальных объектов (здания, дороги, вода, растительность, инфраструктура и др.), исходно сформированная из экспорта OpenStreetMap по входному полигону. Граница `data/world_boundary.geojson` является параметром выгрузки, а не вторым реестром объектов. Исходную выгрузку OSM сохранять как снимок источника; мастер-файл обогащать сведениями ГАР, паспортов и результатами сверки. При повторном импорте и расширении выполнять инкрементальное слияние (upsert), сохранять ручные атрибуты, историю и ключи, фиксировать конфликты и удалённые объекты, не перезаписывать мастер-файл сырой выгрузкой. Существующие слои зданий, OSM XML, кэши и файлы движка сохраняются до проверенной миграции; в целевой модели они являются источниками или производными представлениями, а не независимыми мастер-копиями.
- Корневой первичный ключ (PK) — составной естественный ключ из внешних идентификаторов, без отдельного внутреннего UUID. Для исходного объекта OSM: `(osm_type, osm_id, gar_objectguid)`; тип OSM (node/way/relation) обязателен, ID хранить без потери точности. GAR OBJECTGUID — при подтверждённой связи; хранить также доступный OBJECTID и официальный адрес. Для объектов без ГАР в сериализованном PK использовать явный маркер отсутствия вместо выдуманного GUID. Если есть только подтверждённый ГАР, использовать явно типизированный ключ ГАР; объекты без подтверждённых внешних идентификаторов держать на стадии сверки. Проверять уникальность ключа и отсутствие дублирования по внешним ID. Связи 1:N между источниками хранить отдельно от ключа, не размножая паспорт без основания.
- При изменении состава PK (например, найден GUID ГАР или изменился ID OSM) выполнять согласованную миграцию ссылок, сохранять прежний ключ и историю сопоставления; не создавать новый паспорт того же объекта. Все модели, фотографии, наблюдения и игровые параметры связывать с этим PK, а не с адресом или координатами.
- Паспорт объекта содержит геометрию WGS84, внешние идентификаторы, официальный адрес (если применимо), назначение, доступные физические и архитектурные характеристики, ссылки на фото и панорамы, источники на уровне атрибутов, даты, статус сверки, расхождения и историю изменений. ГАР/ФИАС, ГИС ЖКХ, ЕГРН и другие доступные реестры — источники атрибутов в пределах их компетенции. Не выдумывать данные; неизвестное явно отмечать.
- Разделять картографические атрибуты (`osm_tags`), паспортные сведения, доказательства/наблюдения и игровые/3D-параметры. Экспортировать в OSM только подтверждённые сведения из источников, разрешённых для OSM; материалы Яндекса не переносить в OSM без соответствующего разрешения. Панорамы использовать для сверки в рамках условий источника.
- Это целевая архитектура, не утверждение о завершённой миграции. Согласовать схему и проверить уникальность, ссылочную целостность, сохранение границы и совместимость существующих валидаторов/потребителей до переключения.

---

### 5.2. Полнота паспортов и визуальная сверка

- Обязательный минимум здания для проекта: геометрия, назначение, высота, надземная этажность, материал/цвет стен, форма/материал/цвет крыши; остальные поля обязательны при применимости. Агенты обязаны искать идентификаторы ГАР и кадастра, официальные паспорта и устранять пробелы. Отсутствие данных не выдумывать; временные оценки отличать от подтверждённых сведений, незакрытые обязательные пробелы блокируют приёмку достоверности.
- Отдельные агентские роли: паспорта/реестры, визуальная сверка по фото/спутнику/панорамам и указаниям владельца, подбор и генерация ассетов, персонажи и озвучка, контроль качества и OSM writeback. Результаты связывать по составному PK; сохранять источники, статус и индивидуальные корректировки. В OSM передавать только проверенные допустимые сведения, не игровые оценки.
- Подробная схема: [docs/asset-generation.md](docs/asset-generation.md).

---

## 6. OSM writeback

Verified fills may be written back to OSM via the Editing API.

1. Prefer dry-run / `osmChange` draft first.
2. Live push **only** if an access token is already present
   (`.osm_token` gitignored, or env override). No live push without a stored token.
3. OAuth2 scopes: `write_api` + `read_prefs`. Client id/secret in env or
   gitignored `.osm_oauth_app.json` — owner registers the app.
4. Never invent tokens; never print token values into git, chat, or docs.
5. After a successful push, refresh `data/area.osm` from the updated data.
6. When `scripts/osm_writeback.py` and `docs/osm_writeback.md` exist, follow them.

Optional env names (document only): `OSM_OAUTH_CLIENT_ID`,
`OSM_OAUTH_CLIENT_SECRET`, `OSM_OAUTH_REDIRECT_URI`, `OSM_OAUTH_ACCESS_TOKEN`,
`OSM_API_URL`.

---

## 7. Offline 3D pipeline

For OSM/DEM → mesh bake / import / runtime **3D** stages:

**Forbidden:** Overpass-on-import, Nominatim, Cesium ion, Terrain Tiles / AWS
elevation, OpenTopography, Mapzen, GUGiK NMT API, Google 3D Tiles, 3DMR HTTP,
build-time asset downloads by the tool, runtime streaming of tiles/meshes from
the network.

**Allowed:** already-vendored repo inputs (`data/area.osm`, passport/pano
caches, committed `ground_cache/` / `tile_cache/` if present, local DEM under
e.g. `vendor/dem/`); local binaries (GDAL, osmium, Blender, Java) used **without**
network during bake; import of finished glTF/GLB/OBJ / Godot scenes.

Prefer offline-capable tools (e.g. OSM2World with local `.osm`+SRTM dir,
QGIS/GDAL DEM→mesh, BlenderGIS with local GeoTIFF, Blosm **file** source for
OSM only). Exclude tools that require online fetch during bake.

Current Godot adapter remains `scripts/world.gd` + `FeatureBuilder.gd` until migration is validated. Clip external extracts to the §3 boundary.

Separate from this rule: optional **map-mode** satellite fetch via
`scripts/fetch_tiles.py` / `TileService` is documented in README and must keep
attribution; gameplay/offline packs should ship with caches already present.

---

### 7.1. Независимый от движка конвейер мира и Blender

- Архитектура: входной полигон → сбор OSM/ГАР/DEM и сверка → канонический GeoJSON-реестр → Blender (геометрия, рельеф, материалы, LOD, инстансы) → нейтральный пакет мира → адаптер игрового движка. Blender — основной универсальный редактор и инструмент автоматизации 3D, но не источник географической истины.
- Blender Python/Geometry Nodes — воспроизводимая генерация по GeoJSON; BlenderGIS (GeoTIFF DEM, векторные данные), Blosm (локальный OSM XML как производный формат), Blender GeoTools (кандидат для прямого GeoJSON) исследовать и сравнить. При необходимости GDAL/OGR преобразует GeoJSON в поддерживаемый промежуточный формат. Плагины не могут становиться источником независимых мастер-данных.
- Сохранять редактируемые .blend, GLB/glTF 2.0, текстуры, коллизии/LOD и манифест объектов (составной PK, CRS, origin, единицы, трансформации, ссылки на ресурсы, версия границы и входных данных). Игровой движок импортирует пакет; его сцены, шейдеры и геймплей — отдельный адаптер. Поддержку других движков проверять отдельно, не обещать автоматическую совместимость всех материалов и физики.
- Сбор геоданных может быть сетевым; bake выполняется офлайн из подготовленных входов. Выбирать последние стабильные совместимые версии Blender и плагинов; фиксировать реально проверенные версии для воспроизводимости. Blender нужен для подготовки/перегенерации мира, но не для обычного запуска или экспорта игры из готовых артефактов.
- Приёмка: одинаковый вход даёт эквивалентный пакет; расширение полигона добавляет географически корректные объекты, сохраняет существующие ключи и размещение, позволяет локальную и полную пересборку; проверить импорт в Godot, коллизии, материалы, LOD, производительность. См. [docs/world-pipeline.md](docs/world-pipeline.md). Это целевые требования, а не заявление о готовой реализации. Перспектива — универсальный генератор географически достоверных 3D-миров для населённых пунктов и территорий, первоначально центральной России. Не зашивать название посёлка, размер территории или локальные особенности в ядро генератора; выносить их в профили локаций и региональные правила. Текущая игра — пилотный потребитель, а не ограничение генератора.

---

## 8. Ассеты: реализм, переиспользование, независимость от движка

- Не ограничивать поиск ресурсов типом лицензии, стоимостью, магазином или источником: рассматривать бесплатные, платные, открытые, собственные и лицензируемые проприетарные модели, материалы, анимации и инструменты. Приоритет — качество, реализм, совместимость и повторное использование. Оценивать права отдельно от технической пригодности; для фактического использования, хранения в Git и распространения соблюдать условия конкретного ресурса. Не вводить дополнительных ограничений на проект или будущую модель распространения без решения владельца. Текущий режим доступа к репозиторию и публикация сборок определяются владельцем, а не типом выбранной лицензии.
- Приоритеты: географически достоверные дома, фасады, дороги, растения, транспорт, одежда, люди и уличная инфраструктура. Проверять OSM, паспорта, спутниковые снимки и панорамы; записывать идентификатор объекта, координаты, дату источника и расхождения. Не выдумывать постоянные объекты; расширять границы только по §3. Игровые предметы маркировать отдельно.
- Канонические исходники НЕ зависят от движка: GLB/glTF 2.0, Blender/FBX для редактирования и обмена, PNG/TIFF/EXR для текстур, BVH/FBX/glTF для скелетных анимаций, WAV/OGG для звука. PBR: base color, normal, roughness, metallic, AO; фиксировать единицы, ориентацию, цветовое пространство и соглашения нормалей. Сохранять исходники и метаданные, не заменять их импортированными ресурсами Godot.
- Скелеты: единый человекоподобный профиль, карта костей, bind pose, масштаб и root motion; ретаргетинг для мужских, женских, детских и пожилых NPC. Искать готовые mocap-клипы и инструменты IK. Обязательные клипы: idle, ходьба, бег, поворот, замах, бросок яйца, реакция на попадание; проверить контакты ног и корзины с рукой. Варианты одежды и тела должны переиспользовать анимации, где это допустимо.
- Godot .tscn/.tres, AnimationTree, импортеры, шейдеры и скрипты — производные адаптеры. Не привязывать библиотеку к ним; OpenXRay и Unreal Engine могут быть исследованы отдельно без миграции текущего проекта. Не добавлять обязательный плагин без проверки Windows, Android и Web.
- Повторно использовать существующие assets/models/shared/<key>/ и textures/materials/; LOD0–2, простые коллизии, инстансинг, оптимизированные текстуры и прозрачность. Тяжёлые исходники хранить отдельно от оптимизированных вариантов. Проверять GLB на неподдерживаемые расширения и наличие материалов, костей и клипов.
- Для каждого внешнего ресурса: автор, URL, дата получения, условия/лицензия, изменения, хеш и место хранения. MIT распространяется на собственный код, а не автоматически на чужие файлы. Не помещать в Git ресурсы, для которых это не разрешено; при допустимом локальном использовании хранить отдельно вне Git. Не обходить защиту и не публиковать игровые сборки без решения владельца.
- Визуальные/технические ориентиры: реалистичная постсоветская глубинка, напряжённая атмосфера, физическое взаимодействие и детализированное окружение. Изучать сообщества, готовые ресурсы и инструменты; не считать покупку стороннего продукта разрешением на любые способы использования. Атрибуция OSM и Яндекса обязательна. Панорамы и спутниковые материалы не объявлять CC0; соблюдать условия источников.
- Перед заменой процедурной заглушки проверить сходство с референсом, импорт, масштаб, LOD, анимации и производительность. Сравнить скриншоты до/после. При отсутствии подходящего ассета оставить рабочую заглушку и зарегистрировать пробел.

### 8.0. Справочник ассетов и индивидуальная генерация

- Подбирать модели, текстуры, материалы, LOD и параметры генерации по машиночитаемым правилам соответствия атрибутов GeoJSON и ключей единого каталога ассетов. Индивидуальные подтверждённые корректировки по PK имеют приоритет над типовыми правилами; валидировать ссылки и покрытие. Схема — [docs/asset-generation.md](docs/asset-generation.md).
- Персонализировать по фото и голосу только главного героя, ключевых персонажей и боссов; обычные NPC используют типовые ассеты. Пилот — запись голоса владельца и его будущие фото. Использовать согласованные образцы, не коммитить исходные личные фото/аудио и не отправлять их сторонним провайдерам без разрешения.
- Сначала выбирать подходящие возможности уже доступных владельцу Mistral, Manus и Grok по качеству, лимитам, стоимости и экспортируемости. Новые подписки, включая отдельный Tripo, не подключать без решения владельца. GTX 1060 6 ГБ и CPU — локальный резерв, совместимость проверять. Выбирать актуальные совместимые версии; итоговые ассеты нейтральны к провайдеру и движку, игра работает офлайн.

### 8.1. Озвучка и звуковая среда

- Русская речь с естественной разговорной интонацией жителей российской глубинки; разные голоса мужчин, женщин, детей и пожилых, без карикатурного акцента. Использовать готовые подходящие записи, актёров или TTS; не имитировать конкретных реальных людей без согласия.
- Озвучить реплики из data/npc_dialog.json: пасхальные приветствия, диалоги, броски, реакции на попадание, мирное завершение; игровые подсказки и финальные события, где уместно. Несколько дублей частых реплик; синхронные субтитры. Не менять правила диалогов.
- Привязывать речь и звуки к событиям и скелетной анимации: жест, замах, выпуск яйца, попадание. Для крупного плана — lip sync (viseme/фонемы), мимика; для остальных — облегчённая анимация челюсти. Приоритеты, очередь, прерывание и защита от наложения голосов.
- Звуковой ландшафт: ветер, листва, птицы, вода, бытовые звуки по местным условиям; шаги по асфальту, грунту, траве, дереву; ракетка, яйца, корзина, транспорт. Пространственное 3D-аудио, затухание, препятствия и умеренная реверберация. Не выдумывать постоянные источники звука, противоречащие геоданным.
- Канон аудио независим от движка: WAV PCM 48 кГц (предпочтительно 24 bit) для мастеров; Ogg Vorbis/WAV для игровых копий; моно для позиционных звуков, стерео для атмосферных слоёв. Каталоги assets/audio/{voices,ambience,foley,sfx,music}/ создавать по мере появления материалов; исходники отдельно от оптимизированных копий. Манифест JSON/CSV: line_id, npc_type, voice_id, текст, путь, вариант, язык, длительность, источник, опционально тайминги фонем.
- Отдельные шины Voice, Ambience, SFX, Music; разборчивость речи, отсутствие клиппинга, согласованная громкость, настройки и субтитры. Воспроизведение офлайн без обязательного внешнего TTS в рантайме. Проверить Windows, Android и Web (включая запуск аудио после первого пользовательского жеста).
- Приёмка: полнота озвученных line_id, импорт, наличие файлов, синхронизация, разборчивость, позиционирование, бесшовные циклы и производительность. До появления записей сохранять субтитры и рабочую заглушку; не считать требования реализованной озвучкой. Источники и условия использования учитывать по §8.

---

## 9. Engine, layout, preservation

- Keep existing 3D visualization working: world build, click-to-address, layers,
  satellite underlay — or consciously evolve into gameplay while keeping the
  map as the location.
- New scripts → `scripts/`; scenes → `scenes/`; documentation → `docs/`.
- Сторонние Godot-плагины и расширения допустимы, если дают измеримую пользу, имеют подходящие права использования и проходят проверку совместимости целевых платформ. Не вводить обязательную зависимость без проверки сборки и документирования способа отката. Отладочные инструменты остаются отдельными от релиза.
- Язык общения, документации, интерфейса и комментариев — русский (см. §1).

---

### 9.1. Единая сборка релиза

- Штатный запуск и сборка требуют последней стабильной версии Godot, удовлетворяющей требованиям проекта и прошедшей проверку совместимости, и соответствующих export templates. Версию конкретной сборки фиксировать в `.github/workflows/release.yml`; обновлять после проверок, а не автоматически при каждом запуске. MCP, Node.js и агенты — только локальные необязательные инструменты отладки, см. `docs/debug-mcp.md`; не включать их autoload и editor plugins в канонический `project.godot`.
- Локальная сборка и GitHub Actions используют один `project.godot`, один `export_presets.cfg`, одну версию Godot и одинаковые команды `--headless --import` и `--export-release`; не переписывать конфигурацию специально для CI. Ошибки импорта и экспорта не скрывать. Проверять релизный артефакт на целевой платформе.

---

## 10. Verification

- Игровую механику проверять двухуровнево: воспроизводимые headless-тесты Godot/GDScript без MCP (урон, отражение яйца, попадания, диалоги, волны, здоровье, очки и переходы состояний) и интерактивный оконный прогон (управление, физика, анимации, HUD, звук, производительность) с MCP в отдельном отладочном окружении при необходимости. MCP не является обязательной зависимостью тестов или релизной сборки.
- При изменении игровой механики добавлять регрессионные сценарии с фиксированными входами и проверяемыми ожидаемыми результатами; прогон должен возвращать ненулевой код при провале. Это целевое требование, не утверждение о наличии готового набора тестов.

Minimum before claiming a change works:

```bash
godot --headless --path .
```

Then a windowed run and screenshots when UI/world visuals change. For GeoJSON /
writeback-only changes, prefer the Python validators / dry-run when those
scripts exist; do not require Godot for pure data PRs.

---

## 11. Model cost (all tasks)

**Standing owner rule** for agent model and reasoning selection:

- **Every task** — simple or complex — uses the **lowest** suitable reasoning
  level and the **cheapest** model that can plausibly complete it. Maximize
  resource savings; no “premium by default” for hard work.
- **Escalate** reasoning or model tier only when a cheaper attempt **fails**
  (blocked, wrong outcome, repeated CI failure) or the **owner explicitly
  requests** a stronger model.
- This rule **replaces** any prior “simple tasks only” guidance; cost discipline
  applies to **all** tasks without exception.

---

## 12. Pull request merge policy

**Standing owner rule** for `gamesmod/zelenaya-roshcha-3d`:

- The agent / project manager **may merge pull requests without extra human
  approval**.
- Merge **immediately** when a PR is **ready**: open (not draft), checks green
  (or no required failing checks), mergeable, no unresolved blocking review,
  and not explicitly blocked by the owner.
- Leave **draft** and **blocked** PRs alone.
- After merge conflicts: rebase/restack onto current `main`, re-check, then merge
  when clean. Do not wait for a second approval cycle solely for the merge act.

This policy is portable project policy (not Cursor-only). Prefer squash or the
repo default merge method already in use.

---

## Checklist (geodata / buildings)

- [ ] Gaps checked against Runet primary (or fresh cache)
- [ ] Secondary cartography only for remaining gaps
- [ ] Conflicts resolved toward cadastral; noted
- [ ] GeoJSON `source` / `sources[]` tagged; unresolved flagged, not fabricated
- [ ] Features conform to current versioned boundary; approved expansions validated
- [ ] Writeback dry-run; live push only with existing token
- [ ] Offline 3D bake uses vendored inputs only
- [ ] Asset licenses recorded; no secrets in git

---

## Appendix — статус из PR #3 (оба набора правил сохранены)

Исторический чеклист ветки `cursor/npc-character-types-242b` (сохранён при merge both):

- [x] Требования зафиксированы (этот файл).
- [x] FPS-контроллер от первого лица (`scripts/player.gd`).
- [x] Ракетка в руках + удар (`scripts/racket.gd`, ЛКМ).
- [x] NPC-метатели пасхальных яиц (`scripts/thrower.gd`, `scripts/egg.gd`).
- [x] Отбивание яиц ракеткой: автонаведение на метателя в секторе ±7°, отбитое
  яйцо летит со скоростью 48 м/с и обезвреживает метателя.
- [x] Детализация локации (`scripts/village_detail.gd`: деревья, кусты, подъезды,
  заборы, огороды, сараи, фонари, лавочки, машины, клумбы, трава, пасхальный стол).
- [x] Объёмное небо на официальном шейдере Godot (атмосфера + облака), см. docs/sky_volumetric.md.
- [x] HUD, счёт, здоровье, волны (`scripts/hud_game.gd`, `scripts/game.gd`):
  5 волн, комбо, меню/пауза/финал, русские тексты.
- [x] Типы NPC (женщины/мужчины/дети/старики): сцены `scenes/characters/`,
  пасхальные реплики, диалоговые правила яиц, куличи; паспорт дома по табличке (E).
  См. `docs/character-types.md`.
