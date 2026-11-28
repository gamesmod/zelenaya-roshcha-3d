#!/usr/bin/env python3
"""Контактные листы тура: по 15 точек на лист, 4 направления в строке."""
import glob
import os
import json

from PIL import Image, ImageDraw, ImageFont

TOUR = "/home/ubuntu/roshcha3d/docs/verify/tour"
FOUND = "/tmp/pano_found.json"
OUT = "/home/ubuntu/roshcha3d/docs/verify/tour_sheet_%d.jpg"
TW, TH = 400, 225
LAB = 34
PER = 15

fb = ImageFont.truetype(
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
fs = ImageFont.truetype(
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)

found = json.load(open(FOUND))
order = sorted(found.items(), key=lambda kv: (kv[1]["lat"], kv[1]["lon"]))


def sheet(start):
    rows = order[start:start + PER]
    W = TW * 4
    Hh = LAB + TH * len(rows)
    img = Image.new("RGB", (W, Hh), (12, 20, 16))
    d = ImageDraw.Draw(img)
    for r, (pano, info) in enumerate(rows):
        n = start + r + 1
        y = LAB + r * TH
        d.rectangle([0, y, W, y + 22], fill=(12, 20, 16))
        d.text((6, y + 2), "%02d  %.5f, %.5f" % (n, info["lat"], info["lon"]),
               font=fs, fill=(220, 230, 222))
        for c, ang in enumerate(("000", "090", "180", "270")):
            p = os.path.join(TOUR, "%02d_%s.jpg" % (n, ang))
            if os.path.exists(p):
                im = Image.open(p).resize((TW, TH), Image.LANCZOS)
                img.paste(im, (c * TW, y + 24))
                d.text((c * TW + 6, y + 26), ang + "°", font=fs,
                       fill=(255, 240, 180), stroke_width=2,
                       stroke_fill=(20, 20, 20))
    d.text((8, 6), "Тур по панорамам п. Зелёная Роща · точки %d–%d из %d"
           % (start + 1, start + len(rows), len(order)), font=fb,
           fill=(236, 244, 238))
    return img


def main():
    n = 0
    for start in range(0, len(order), PER):
        n += 1
        img = sheet(start)
        path = OUT % n
        img.save(path, quality=85)
        print("saved", path, img.size, flush=True)


if __name__ == "__main__":
    main()
