# Assets

Общие требования к подбору, импорту, лицензированию и проверке ассетов — [AGENTS.md](../AGENTS.md), §8. Этот README описывает структуру и уже имеющиеся ресурсы; упоминания CC0 ниже относятся к конкретным образцам, а не к ограничению поиска.

Структура ассетов для FPS «Зелёная Роща». Полный план: см. store-doc `docs/assets-folder-plan.md` (координаторский store).

- `textures/`, `models/`, `tiles/` — source + `lod0..2` (LOD выбирает код, не отдельные паки).
- `textures/materials/` — **общие** материалы по ключу (reuse: один тип крыши/стены → один каталог).
- `houses/house-NN/` — паспортные ссылки и references, без дублей текстур.
- `panoramas/` — геопривязанный слой точек Яндекса (`lat`/`lon` → `WorldConfig.project`).
- `licenses/` — атрибуция до коммита новых файлов.

Пилот сейчас: дом 5 (мансарда: зелёные скаты + белые дормеры/сайдинг; силикатный кирпич), точка панорамы №43, sat research `tiles/sources/house5/`, **CC0 rural props** в `models/shared/` — batch 1 (bench/bin/phone-booth/fence/gate/well) + batch 2 (swings, mangals, dumpster, poles/wires, trees/species, bushes, lamp, cabinet, firewood, dish, mailbox); см. `licenses/external-props.md`.  
**CC0 character samples** в `models/characters/` — folk (сарафан / пальто) + 1990s (спортивка / петушок / лыжи); см. `models/characters/LICENSE.md`, `licenses/external-characters.md`.  
Пересмотр мансарды / sat / props: store `docs/house5-mansard-pano.md`.
