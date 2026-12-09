# External props — скачанные CC0 (world_boundary / surrounds)

Дата загрузок: **2026-12-09**.  
Стиль цели: HL / S.T.A.L.K.E.R. rural — износ, не fantasy.  
Источники матчинга: Yandex pano/sat, OSM в `data/world_boundary.geojson`, `scripts/village_detail.gd`.  
Текстуры: **только LOD-appropriate** (Poly Haven **1k**; tevy — встроенные compressed textures в `lod*.glb`). 2k/4k/8k **не** качались.

Альтернатива в рантайме до wiring: процедурные меши из `scripts/village_detail.gd`.

## Landed — batch 1 (House 5 surrounds, PR #1)

| Key | Role | Source | License | Files | Notes |
|---|---|---|---|---|---|
| `bench-wood-park` | лавка | [Poly Haven — Painted Wooden Bench](https://polyhaven.com/a/painted_wooden_bench) (Kirill Sannikov) | CC0 | `models/shared/bench-wood-park/lod0/*.gltf` + 1k jpg | worn wood PBR |
| `trash-bin-metal` | урна | [Poly Haven — Metal Trash Can](https://polyhaven.com/a/metal_trash_can) (GurJas Studios) | CC0 | `…/trash-bin-metal/lod0/` | rust maps included |
| `fence-chainlink` | рабица | [Poly Haven — Modular Chainlink Fence](https://polyhaven.com/a/modular_chainlink_fence) (James Ray Cock; wire: Amal Kumar) | CC0 | `…/fence-chainlink/lod0/` | 1k tex; mesh bin ~3 MB |
| `fence-wood-picket` | жердевой забор | [tevy — Diagonal Roundpole Fence](https://tevy.dev/models/roundpole-fence) | CC0-1.0 | `lod0.glb`…`lod2.glb` | rural yard fence |
| `gate-wood-yard` | калитка | [tevy — Wooden Farm Gate](https://tevy.dev/models/wooden-gate) | CC0-1.0 | `lod0`…`lod2` | plot entrance |
| `well-village` | колодец | [tevy — Village Well](https://tevy.dev/models/village-well) | CC0-1.0 | `lod0`…`lod2` | |
| `phone-booth-street` | будка | [tevy — Street Telephone Booth](https://tevy.dev/models/telephone-booth) | CC0-1.0 | **`lod1` + `lod2` only** | lod0 (~14 MB / 31k tris) omitted |

## Landed — batch 2 (expanded village props)

### Playground / yard fire / bins

| Key | Role | Source | License | Files | Notes |
|---|---|---|---|---|---|
| `swing-two-seat` | качели | [tevy — Two-Seat Playground Swing](https://tevy.dev/models/playground-two-seat-swing) | CC0-1.0 | lod0–2 | `data/props.geojson` (дом 8А) |
| `playground-slide` | горка | [tevy — Playground Slide Tower](https://tevy.dev/models/playground-slide-tower) | CC0-1.0 | lod0–2 | |
| `mangal-iron-brazier` | мангал / очаг | [tevy — Standing Iron Brazier](https://tevy.dev/models/standing-iron-brazier) | CC0-1.0 | lod0–2 | closest CC0 yard grill stand-in |
| `burn-barrel-yard` | бочка-мангал | [tevy — Burn Barrel](https://tevy.dev/models/burn-barrel) | CC0-1.0 | lod0–2 | STALKER-ish yard fire |
| `dumpster-yard` | контейнер | [tevy — Wheeled Dumpster](https://tevy.dev/models/dumpster) | CC0-1.0 | lod0–2 | дворные баки |

### Poles / wires / lamps / cabinets

| Key | Role | Source | License | Files | Notes |
|---|---|---|---|---|---|
| `pole-wood-utility` | деревянный столб | [tevy — Wooden Utility Pole](https://tevy.dev/models/utility-pole) | CC0-1.0 | lod0–2 | OSM `power=line` |
| `pole-concrete-utility` | бетонный столб | [tevy — Concrete Utility Pole](https://tevy.dev/models/concrete-utility-pole) | CC0-1.0 | lod0–2 | |
| `pole-wood-transformer` | столб+ТП | [tevy — Wooden Utility Pole with Transformer](https://tevy.dev/models/transformer-utility-pole) | CC0-1.0 | **lod1–2 only** | lod0 (~12 MB) skipped |
| `wire-overhead-span` | пролёт проводов | [tevy — Overhead Power Line Span](https://tevy.dev/models/overhead-power-line-span) | CC0-1.0 | lod0–2 | ~40 m span |
| `pole-modular-electricity` | модульные столбы | [Poly Haven — Modular Electricity Poles](https://polyhaven.com/a/modular_electricity_poles) (James Ray Cock) | CC0 | `lod0/` glTF **1k** | pieces + wires kit |
| `lamp-street` | фонарь | [tevy — Street Lamp](https://tevy.dev/models/street-lamp) | CC0-1.0 | lod0–2 | |
| `cabinet-street-junction` | уличный шкаф | [tevy — Street Junction Cabinet](https://tevy.dev/models/junction-cabinet) | CC0-1.0 | lod0–2 | pano blue cabinet |

### Trees (species) / bushes

| Key | Role | Source | License | Files |
|---|---|---|---|---|
| `tree-silver-birch` | берёза | [tevy — Silver Birch](https://tevy.dev/models/silver-birch) | CC0-1.0 | lod0–2 |
| `tree-norway-spruce` | ель | [tevy — Norway Spruce](https://tevy.dev/models/norway-spruce) | CC0-1.0 | lod0–2 |
| `tree-young-spruce` | молодая ель | [tevy — Young Norway Spruce](https://tevy.dev/models/young-spruce) | CC0-1.0 | lod0–2 |
| `tree-scots-pine` | сосна | [tevy — Scots Pine](https://tevy.dev/models/scots-pine) | CC0-1.0 | lod0–2 |
| `tree-aspen` | осина | [tevy — Aspen](https://tevy.dev/models/aspen) | CC0-1.0 | lod0–2 |
| `tree-rowan` | рябина | [tevy — Rowan](https://tevy.dev/models/rowan) | CC0-1.0 | lod0–2 |
| `tree-apple` | яблоня | [tevy — Apple Tree](https://tevy.dev/models/apple-tree) | CC0-1.0 | lod0–2 |
| `bush-bilberry` | черника | [tevy — Bilberry Bush](https://tevy.dev/models/bilberry-bush) | CC0-1.0 | lod0–2 |
| `bush-hazel` | лещина | [tevy — Hazel Shrub](https://tevy.dev/models/hazel-shrub) | CC0-1.0 | lod0–2 |
| `bush-juniper` | можжевельник | [tevy — Common Juniper](https://tevy.dev/models/juniper-shrub) | CC0-1.0 | lod0–2 |
| `bush-rose-red` | роза | [tevy — Red Rose Bush](https://tevy.dev/models/red-rose-bush) | CC0-1.0 | lod0–2 |

### Pano / sat extras

| Key | Role | Source | License | Files |
|---|---|---|---|---|
| `firewood-stack` | дровяник | [tevy — Firewood Stack](https://tevy.dev/models/firewood-stack) | CC0-1.0 | lod0–2 |
| `satellite-dish-small` | тарелка | [tevy — Small Rooftop Satellite Dish](https://tevy.dev/models/rooftop-satellite-dish-small) | CC0-1.0 | lod0–2 |
| `mailbox-rural` | почтовый ящик | [tevy — Rural Mailbox](https://tevy.dev/models/mailbox) | CC0-1.0 | lod0–2 |

Каждый key: `models/shared/<key>/meta.json` + `README.md`. Канон файлов — внутри key (tevy: `lodN.glb`; Poly Haven: `lod0/` glTF+1k textures).

**Godot runtime:** tevy `lod*.glb` из коробки с `EXT_meshopt_compression` +
`KHR_mesh_quantization` не грузятся через `GLTFDocument` без плагинов.
Для wired keys (фонарь, ящик, дрова, шкаф, тарелка, качели, горка, берёза,
молодая ель) meshopt/quantize сняты скриптом `scripts/dequantize_tevy_glb.sh`
(`gltf-transform copy` + `dequantize`). KTX/BasisU текстуры оставлены.

## Not downloaded (shortlist leftovers)

| Candidate | Why skipped |
|---|---|
| Poly Haven Modular Street Seating | alt bench; primary painted bench landed |
| GamePip Street Props (itch, CC0) | flat LP pack; tevy/Poly Haven cover needed props |
| Quaternius / poly.pizza | ultra-light LOD2 backup — not needed yet |
| tevy Park Bench / Public Waste Bin / City Litter Bin | superseded by Poly Haven PBR bin or too large/city |
| tevy transformer-utility-pole **lod0** | ~12 MB / 59k tris — lod1–2 kept |
| tevy phone-booth **lod0** | ~14 MB — lod1–2 kept (batch 1) |
| Sketchfab «Barbecue mangal» / paid stores | license unclear or paid |
| Half-Life / S.T.A.L.K.E.R. packs | copyright Valve/GSC — forbidden |

## License terms (summary)

- **CC0 / CC0-1.0**: public domain dedication — коммерческое и некоммерческое использование, правки, без обязательной атрибуции (мы всё равно фиксируем источник).
- Poly Haven: https://polyhaven.com/license  
- tevy: models marked `license: CC0-1.0` in https://tevy.dev/models.json  

Запрещено без отдельного решения: ассеты из HL/STALKER, платные сторы, непроверенный AI-only источник.
