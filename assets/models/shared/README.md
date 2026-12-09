# Shared models

Каталог имеющихся моделей; условия конкретных ресурсов приведены как метаданные. Общие требования выбора новых моделей — [AGENTS.md](../../../AGENTS.md), §8; тип лицензии не ограничивает поиск.

Переиспользуемые меши. LOD выбирает код (`models/lod0..2` + файлы внутри key).

## Пилот / surrounds (batch 1)

| Key | Назначение | Статус | License |
|---|---|---|---|
| `window-pvc-white` | окна ПВХ | stub only | — |
| `siding-vinyl-white` | щеки дормеров / мансардный эркер | stub only | — |
| `dormer-siding-white` | меш дормера мансарды | stub only | — |
| `bench-wood-park` | лавка | **CC0 glTF 1k** (Poly Haven) | CC0 |
| `trash-bin-metal` | урна | **CC0 glTF 1k** (Poly Haven) | CC0 |
| `phone-booth-street` | телефонная будка | **CC0 glb lod1–2** (tevy) | CC0-1.0 |
| `fence-wood-picket` | жердевой забор | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `fence-chainlink` | сетка-рабица | **CC0 glTF 1k** (Poly Haven) | CC0 |
| `gate-wood-yard` | калитка / ворота двора | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `well-village` | колодец | **CC0 glb lod0–2** (tevy) | CC0-1.0 |

## Expanded village props (batch 2, world_boundary)

| Key | Назначение | Статус | License |
|---|---|---|---|
| `swing-two-seat` | качели | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `playground-slide` | горка | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `mangal-iron-brazier` | мангал / железный очаг | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `burn-barrel-yard` | бочка-мангал | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `dumpster-yard` | мусорный контейнер | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `pole-wood-utility` | деревянный столб ЛЭП | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `pole-concrete-utility` | бетонный столб ЛЭП | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `pole-wood-transformer` | столб с трансформатором | **CC0 glb lod1–2** (tevy) | CC0-1.0 |
| `wire-overhead-span` | пролёт проводов | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `pole-modular-electricity` | модульные столбы/провода | **CC0 glTF 1k** (Poly Haven) | CC0 |
| `lamp-street` | уличный фонарь | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `cabinet-street-junction` | уличный шкаф | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-silver-birch` | берёза | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-norway-spruce` | ель | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-young-spruce` | молодая ель | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-scots-pine` | сосна | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-aspen` | осина | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-rowan` | рябина | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `tree-apple` | яблоня | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `bush-bilberry` | черника | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `bush-hazel` | лещина | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `bush-juniper` | можжевельник | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `bush-rose-red` | роза | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `firewood-stack` | дровяник | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `satellite-dish-small` | спутниковая тарелка | **CC0 glb lod0–2** (tevy) | CC0-1.0 |
| `mailbox-rural` | почтовый ящик | **CC0 glb lod0–2** (tevy) | CC0-1.0 |

Атрибуция и URL: `licenses/external-props.md`.  
Wiring: `scripts/shared_prop.gd` (lod0→lod1→lod2) + реестр `data/props.geojson`  
(только OSM/паспорт/панорама). Уличные фонари/лавки/урны/ящики вдоль OSM-дорог  
тоже идут через SharedProp; процедурные заглушки — только fallback.
