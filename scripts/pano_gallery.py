#!/usr/bin/env python3
"""HTML-галерея полного панорамного тура по docs/pano_tour/index.json."""
import html
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOUR = ROOT / "docs" / "pano_tour"
INDEX = TOUR / "index.json"
OUT = TOUR / "index.html"

CSS = """
:root { color-scheme: dark; }
* { box-sizing: border-box; }
body { margin: 0; background: #0c1410; color: #e8f0ea;
       font: 15px/1.45 system-ui, -apple-system, Segoe UI, Roboto, sans-serif; }
header { padding: 28px 32px 18px; background: #102019; border-bottom: 1px solid #24382e; }
h1 { margin: 0 0 6px; font-size: 26px; }
h2 { margin: 34px 32px 12px; font-size: 20px; color: #d9e8de; }
p, ul { margin: 6px 0; color: #b7c9bd; }
a { color: #9fd3b4; }
.map { display: block; max-width: 100%; margin: 18px 32px; border: 1px solid #2a4034; }
.point { margin: 26px 32px 34px; padding: 16px; background: #101b15;
         border: 1px solid #22362b; border-radius: 10px; }
.point h3 { margin: 0 0 4px; font-size: 18px; }
.meta { color: #8fa99a; font-size: 13px; margin-bottom: 12px; }
.grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; }
figure { margin: 0; background: #0a120e; border: 1px solid #1d2c24; }
figure img { width: 100%; display: block; }
figcaption { padding: 3px 6px; font-size: 12px; color: #c9d9cf; }
.links { margin-top: 10px; font-size: 13px; }
footer { padding: 20px 32px 40px; color: #7f998a; font-size: 12px; }
@media (max-width: 900px) { .grid { grid-template-columns: repeat(2, 1fr); } }
"""


def main():
    data = json.loads(INDEX.read_text(encoding="utf-8"))
    v = data["view"]
    parts = [
        "<!doctype html><html lang='ru'><head><meta charset='utf-8'>",
        "<meta name='viewport' content='width=device-width, initial-scale=1'>",
        "<title>Панорамный тур · Зелёная Роща</title>",
        f"<style>{CSS}</style></head><body>",
        "<header><h1>Панорамный тур по п. Зелёная Роща</h1>",
        f"<p>Точек: <b>{data['count']}</b> · ракурсов на точку: "
        f"<b>{len(v['headings'])}</b> · {v['width']}×{v['height']} · "
        f"FOV {v['fov']:.0f}° · наклон {v['pitch']:.0f}°.</p>",
        "<p>Полосы 360° — в <a href='strips/'>strips/</a>, контактные листы — "
        "в <a href='points/'>points/</a>, общие листы — в "
        "<a href='sheets/'>sheets/</a>.</p>",
        "<p>Сопоставление с 3D: <a href='compare.md'>compare.md</a> · "
        "<a href='compare_textures.jpg'>сравнение текстур</a> · "
        "<a href='facades/sheet.jpg'>фасады ключевых домов</a> · "
        "<a href='research_notes.md'>рабочие заметки</a>.</p></header>",
        "<img class='map' src='map.jpg' alt='Карта точек съёмки'>",
        "<h2>Точки съёмки</h2>",
    ]
    for rec in data["points"]:
        n = rec["num"]
        parts.append("<section class='point'>")
        parts.append(f"<h3>Точка {n:02d}</h3>")
        parts.append(f"<div class='meta'>{rec['lon']:.6f}, {rec['lat']:.6f} · "
                     f"{rec.get('date','')} · imageId {rec['imageId']} · "
                     f"центр полотна {rec['origin_heading']:.1f}° · "
                     f"горизонт {rec['horizon']:.3f}</div>")
        parts.append("<div class='grid'>")
        for h in v["headings"]:
            src = rec["views"][f"{h:03d}"]
            parts.append(f"<figure><a href='{html.escape(src)}'>"
                         f"<img loading='lazy' src='{html.escape(src)}' alt='Точка {n}, {h}°'>"
                         f"</a><figcaption>{h:03d}°</figcaption></figure>")
        parts.append("</div>")
        parts.append(f"<div class='links'><a href='strips/{n:02d}.jpg'>полоса 360°</a> · "
                     f"<a href='points/{n:02d}.jpg'>контактный лист</a> · "
                     f"oid {html.escape(rec['oid'])}</div>")
        parts.append("</section>")
    parts.append("<footer>Панорамы: © Яндекс. Данные OSM: © OpenStreetMap "
                 "contributors, ODbL 1.0. Спутник: © Яндекс.</footer>")
    parts.append("</body></html>")
    OUT.write_text("\n".join(parts), encoding="utf-8")
    print("галерея:", OUT, flush=True)


if __name__ == "__main__":
    main()
