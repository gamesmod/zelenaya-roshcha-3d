# External props — скачанные CC0 (дом 5 surrounds)

Дата загрузки: **2026-12-09**.  
Стиль цели: HL / S.T.A.L.K.E.R. rural — износ, не fantasy.  
Текстуры: **только LOD-appropriate** (Poly Haven **1k**; tevy — встроенные compressed textures в `lod*.glb`). 2k/4k/8k **не** качались.

Альтернатива в рантайме до wiring: процедурные меши из `scripts/village_detail.gd`.

## Landed

| Key | Role | Source | License | Files | Notes |
|---|---|---|---|---|---|
| `bench-wood-park` | лавка | [Poly Haven — Painted Wooden Bench](https://polyhaven.com/a/painted_wooden_bench) (Kirill Sannikov) | CC0 | `models/shared/bench-wood-park/lod0/*.gltf` + 1k jpg | worn wood PBR |
| `trash-bin-metal` | урна | [Poly Haven — Metal Trash Can](https://polyhaven.com/a/metal_trash_can) (GurJas Studios) | CC0 | `…/trash-bin-metal/lod0/` | rust maps included |
| `fence-chainlink` | рабица | [Poly Haven — Modular Chainlink Fence](https://polyhaven.com/a/modular_chainlink_fence) (James Ray Cock; wire: Amal Kumar) | CC0 | `…/fence-chainlink/lod0/` | 1k tex; mesh bin ~3 MB |
| `fence-wood-picket` | жердевой забор | [tevy — Diagonal Roundpole Fence](https://tevy.dev/models/roundpole-fence) | CC0-1.0 | `lod0.glb`…`lod2.glb` | rural yard fence |
| `gate-wood-yard` | калитка | [tevy — Wooden Farm Gate](https://tevy.dev/models/wooden-gate) | CC0-1.0 | `lod0`…`lod2` | plot entrance |
| `well-village` | колодец | [tevy — Village Well](https://tevy.dev/models/village-well) | CC0-1.0 | `lod0`…`lod2` | |
| `phone-booth-street` | будка | [tevy — Street Telephone Booth](https://tevy.dev/models/telephone-booth) | CC0-1.0 | **`lod1` + `lod2` only** | lod0 (~14 MB / 31k tris) omitted |

Каждый key: `models/shared/<key>/meta.json` + `README.md`. Канон файлов — внутри key (tevy: `lodN.glb`; Poly Haven: `lod0/` glTF+1k textures).

## Not downloaded (shortlist leftovers)

| Candidate | Why skipped |
|---|---|
| Poly Haven Modular Street Seating | alt bench; primary painted bench landed |
| GamePip Street Props (itch, CC0) | flat LP pack; tevy/Poly Haven cover phone/gate/bin; itch bulk zip not needed |
| Quaternius / poly.pizza | ultra-light LOD2 backup — not needed yet |
| tevy Park Bench / Public Waste Bin | superseded by Poly Haven PBR bench/bin |
| Half-Life / S.T.A.L.K.E.R. packs | copyright Valve/GSC — forbidden |

## License terms (summary)

- **CC0 / CC0-1.0**: public domain dedication — коммерческое и некоммерческое использование, правки, без обязательной атрибуции (мы всё равно фиксируем источник).
- Poly Haven: https://polyhaven.com/license  
- tevy: models marked `license: CC0-1.0` in https://tevy.dev/models.json  

Запрещено без отдельного решения: ассеты из HL/STALKER, платные сторы, непроверенный AI-only источник.
