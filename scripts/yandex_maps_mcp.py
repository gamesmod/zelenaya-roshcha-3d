#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""MCP-сервер Яндекс.Карт для проекта «Зелёная Роща 3D».

Работает по stdio (JSON-RPC 2.0, Model Context Protocol) и отдаёт инструменты:

  yandex_geocode          — прямой геокодинг адреса (Geocoder API v1);
  yandex_reverse_geocode  — обратный геокодинг координат;
  yandex_static_map       — статическая карта-картинка (Static API v1);
  yandex_satellite_image  — спутниковый снимок окрестности из тайлов Яндекса;
  yandex_panorama_find    — поиск панорам вокруг точки;
  yandex_panorama_image   — полотно панорамы или перспективный вид из неё.

Ключи Geocoder API и Static API берутся из переменных окружения
YANDEX_MAPS_API_KEY и YANDEX_STATIC_API_KEY (их задаёт коннектор Manus).
Панорамы и спутниковые тайлы Яндекса работают без ключа — с обязательным
Referer https://yandex.ru/maps/, как в остальных скриптах проекта.

Запуск вручную:
    python scripts/yandex_maps_mcp.py
"""

from __future__ import annotations

import base64
import io
import json
import math
import os
import sys
import time
import urllib.parse
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "tmp" / "yandex_maps"

GEOCODER_URL = os.environ.get("YANDEX_GEOCODER_URL",
                              "https://geocode-maps.yandex.ru/v1").rstrip("/")
STATIC_URL = "https://static-maps.yandex.ru/v1"
SAT_TILE_URL = ("https://core-sat.maps.yandex.net/tiles?l=sat&v=3.1502.0"
                "&x={x}&y={y}&z={z}&lang=ru_RU")
PANO_API = ("https://api-maps.yandex.ru/services/panoramas/1.x/"
            "?l=stv&lang=ru_RU&origin=userAction&provider=streetview")
PANO_TILE = "https://pano.maps.yandex.net/{img}/{lvl}.{x}.{y}"
YANDEX_REFERER = "https://yandex.ru/maps/"
USER_AGENT = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
              "(KHTML, like Gecko) Chrome/124.0 Safari/537.36")
R = 6378137.0
E_WGS84 = 0.0818191908426  # тайлы Яндекса — эллиптический Меркатор, EPSG:3395
TILE_PX = 256
SERVER_NAME = "yandex-maps"
SERVER_VERSION = "1.0.0"


class ToolError(Exception):
    """Ошибка инструмента, которую нужно вернуть модели текстом."""


def log(message: str) -> None:
    print(f"[yandex-maps] {message}", file=sys.stderr, flush=True)


# ---------------------------------------------------------------------------
# Сеть и общие помощники
# ---------------------------------------------------------------------------

def http_get(url: str, headers: dict | None = None, timeout: int = 30,
             retries: int = 4) -> tuple[bytes, str]:
    """GET с повторами: сервис панорам отвечает 429 при частых запросах."""
    last: Exception | None = None
    for attempt in range(retries):
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, **(headers or {})})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as response:
                return response.read(), response.headers.get("Content-Type", "")
        except urllib.error.HTTPError as exc:
            last = exc
            if exc.code not in (429, 500, 502, 503, 504):
                raise
            retry_after = exc.headers.get("Retry-After", "")
            delay = float(retry_after) if retry_after.replace(".", "", 1).isdigit() else 0.0
            time.sleep(max(delay, 1.2 * (attempt + 1)))
        except Exception as exc:  # noqa: BLE001 — сетевые сбои повторяем
            last = exc
            time.sleep(0.7 * (attempt + 1))
    raise ToolError(f"Сервис Яндекса не ответил: {url.split('?')[0]} ({last})")


def get_json(url: str, headers: dict | None = None) -> dict:
    data, _ = http_get(url, headers)
    return json.loads(data.decode("utf-8"))


def require_key(env_name: str, hint: str) -> str:
    key = os.environ.get(env_name, "").strip()
    if not key:
        raise ToolError(
            f"Не задан ключ {env_name}. Добавьте ключ Яндекс.Карт в коннекторе "
            f"«Yandex Maps» ({hint})."
        )
    return key


def out_path(filename: str, default_name: str) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    name = (filename or default_name).strip()
    if not name.lower().endswith((".png", ".jpg", ".jpeg")):
        name += ".png"
    path = Path(name)
    if not path.is_absolute():
        path = OUT_DIR / path.name
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Расстояние по земной сфере, метры."""
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * R * math.asin(math.sqrt(a))


def draw_attribution(image: Image.Image, text: str = "© Яндекс") -> Image.Image:
    """Подпись «© Яндекс» в левом нижнем углу — условие использования тайлов."""
    image = image.convert("RGB")
    draw = ImageDraw.Draw(image)
    font = None
    for candidate in ("C:/Windows/Fonts/arial.ttf", "C:/Windows/Fonts/segoeui.ttf"):
        try:
            font = ImageFont.truetype(candidate, 14)
            break
        except OSError:
            continue
    if font is None:
        font = ImageFont.load_default()
    draw.text((8, image.height - 22), text, font=font,
              fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
    return image


def image_result(path: Path, text: dict, include_preview: bool = True) -> list[dict]:
    """Текст + небольшая превью-картинка для модели."""
    content = [{"type": "text", "text": json.dumps(text, ensure_ascii=False, indent=2)}]
    if include_preview:
        try:
            preview = Image.open(path).convert("RGB")
            preview.thumbnail((640, 640))
            buffer = io.BytesIO()
            preview.save(buffer, format="JPEG", quality=82)
            content.append({
                "type": "image",
                "data": base64.b64encode(buffer.getvalue()).decode("ascii"),
                "mimeType": "image/jpeg",
            })
        except Exception as exc:  # noqa: BLE001 — превью не должно ломать результат
            log(f"preview failed: {exc}")
    return content


# ---------------------------------------------------------------------------
# Геокодинг
# ---------------------------------------------------------------------------

def parse_geocoder(data: dict) -> dict:
    collection = data.get("response", {}).get("GeoObjectCollection", {})
    meta = collection.get("metaDataProperty", {}).get("GeocoderResponseMetaData", {})
    objects = []
    for member in collection.get("featureMember", []):
        geo = member.get("GeoObject", {})
        gmd = geo.get("metaDataProperty", {}).get("GeocoderMetaData", {})
        pos = geo.get("Point", {}).get("pos", "")
        lon = lat = None
        if pos:
            lon, lat = (float(value) for value in pos.split()[:2])
        components = [
            {"kind": item.get("kind"), "name": item.get("name")}
            for item in gmd.get("Address", {}).get("Components", [])
        ]
        envelope = geo.get("boundedBy", {}).get("Envelope", {})
        objects.append({
            "lat": lat,
            "lon": lon,
            "address": gmd.get("text"),
            "formatted": gmd.get("Address", {}).get("formatted"),
            "kind": gmd.get("kind"),
            "precision": gmd.get("precision"),
            "components": components,
            "bounded_by": [envelope.get("lowerCorner"), envelope.get("upperCorner")]
                          if envelope else None,
        })
    return {
        "request": meta.get("request"),
        "found": meta.get("found"),
        "objects": objects,
    }


def geocode(address: str, lang: str = "ru_RU", results: int = 3) -> dict:
    key = require_key("YANDEX_MAPS_API_KEY", "JavaScript API и Геокодер")
    results = max(1, min(int(results), 10))
    params = {
        "apikey": key,
        "geocode": address,
        "format": "json",
        "lang": lang,
        "results": str(results),
    }
    data = get_json(f"{GEOCODER_URL}?{urllib.parse.urlencode(params)}")
    return parse_geocoder(data)


def reverse_geocode(lat: float, lon: float, lang: str = "ru_RU",
                    kind: str = "", results: int = 1) -> dict:
    key = require_key("YANDEX_MAPS_API_KEY", "JavaScript API и Геокодер")
    results = max(1, min(int(results), 10))
    params = {
        "apikey": key,
        "geocode": f"{lon:.7f},{lat:.7f}",
        "format": "json",
        "lang": lang,
        "results": str(results),
        "sco": "longlat",
    }
    if kind:
        params["kind"] = kind
    data = get_json(f"{GEOCODER_URL}?{urllib.parse.urlencode(params)}")
    result = parse_geocoder(data)
    result["query"] = {"lat": lat, "lon": lon}
    return result


# ---------------------------------------------------------------------------
# Статическая карта
# ---------------------------------------------------------------------------

def static_map(lat: float, lon: float, zoom: int | None = None,
               span: tuple[float, float] | None = None,
               width: int = 650, height: int = 450, maptype: str = "map",
               theme: str = "", placemarks: list[dict] | None = None,
               filename: str = "") -> dict:
    key = os.environ.get("YANDEX_STATIC_API_KEY", "").strip() \
        or os.environ.get("YANDEX_MAPS_API_KEY", "").strip()
    if not key:
        raise ToolError(
            "Не задан ключ YANDEX_STATIC_API_KEY. Добавьте ключ Static API "
            "Яндекс.Карт в коннекторе «Yandex Maps»."
        )
    width = max(50, min(int(width), 650))
    height = max(50, min(int(height), 450))
    params = {
        "apikey": key,
        "ll": f"{lon:.7f},{lat:.7f}",
        "size": f"{width},{height}",
        "lang": "ru_RU",
        "maptype": maptype or "map",
    }
    if zoom is not None:
        params["z"] = str(max(0, min(int(zoom), 21)))
    elif span:
        params["spn"] = f"{span[0]:.7f},{span[1]:.7f}"
    else:
        params["z"] = "16"
    if theme in ("light", "dark"):
        params["theme"] = theme
    if placemarks:
        marks = []
        for mark in placemarks:
            style = mark.get("style", "pm2rdm")
            marks.append(f"{float(mark['lon']):.7f},{float(mark['lat']):.7f},{style}")
        params["pt"] = "~".join(marks)

    url = f"{STATIC_URL}?{urllib.parse.urlencode(params)}"
    data, content_type = http_get(url)
    if "image" not in content_type:
        raise ToolError(f"Static API вернул не изображение: {data[:300]!r}")
    path = out_path(filename, f"static_{lat:.5f}_{lon:.5f}.png")
    path.write_bytes(data)
    return {
        "file": str(path),
        "size": [width, height],
        "center": {"lat": lat, "lon": lon},
        "attribution": "© Яндекс",
    }


# ---------------------------------------------------------------------------
# Спутниковый снимок
# ---------------------------------------------------------------------------

def ellipsoidal_merc_y(lat: float) -> float:
    phi = math.radians(lat)
    es = E_WGS84 * math.sin(phi)
    return R * math.log(math.tan(math.pi * 0.25 + phi * 0.5)
                        * ((1.0 - es) / (1.0 + es)) ** (E_WGS84 * 0.5))


def lonlat_to_tile_f(lat: float, lon: float, zoom: int) -> tuple[float, float]:
    n = 2 ** zoom
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - ellipsoidal_merc_y(lat) / (math.pi * R)) / 2.0 * n
    return x, y


def satellite_image(lat: float, lon: float, zoom: int = 17,
                    width: int = 1280, height: int = 720,
                    filename: str = "") -> dict:
    zoom = max(10, min(int(zoom), 19))
    width = max(128, min(int(width), 2560))
    height = max(128, min(int(height), 2560))
    fx, fy = lonlat_to_tile_f(lat, lon, zoom)
    tx0 = math.floor(fx - width / 2.0 / TILE_PX)
    tx1 = math.floor(fx + width / 2.0 / TILE_PX)
    ty0 = math.floor(fy - height / 2.0 / TILE_PX)
    ty1 = math.floor(fy + height / 2.0 / TILE_PX)
    n = 2 ** zoom
    tx0, tx1 = max(0, tx0), min(n - 1, tx1)
    ty0, ty1 = max(0, ty0), min(n - 1, ty1)
    jobs = [(x, y) for y in range(ty0, ty1 + 1) for x in range(tx0, tx1 + 1)]
    if len(jobs) > 160:
        raise ToolError(
            f"Слишком большой охват: {len(jobs)} тайлов при z={zoom}. "
            "Уменьшите width/height или zoom."
        )

    def grab(job: tuple[int, int]) -> tuple[int, int, Image.Image | None]:
        x, y = job
        url = SAT_TILE_URL.format(x=x, y=y, z=zoom)
        last = None
        for attempt in range(3):
            try:
                data, content_type = http_get(url, {"Referer": YANDEX_REFERER}, timeout=25)
                if "image" not in content_type:
                    raise RuntimeError(f"content-type {content_type}")
                return x, y, Image.open(io.BytesIO(data)).convert("RGB")
            except Exception as exc:  # noqa: BLE001
                last = exc
                time.sleep(0.7 * (attempt + 1))
        log(f"tile {zoom}/{x}/{y} failed: {last}")
        return x, y, None

    mosaic = Image.new("RGB", ((tx1 - tx0 + 1) * TILE_PX, (ty1 - ty0 + 1) * TILE_PX),
                       (34, 40, 32))
    with ThreadPoolExecutor(max_workers=8) as pool:
        for x, y, tile in pool.map(grab, jobs):
            if tile is not None:
                mosaic.paste(tile, ((x - tx0) * TILE_PX, (y - ty0) * TILE_PX))

    left = round((fx - tx0) * TILE_PX - width / 2.0)
    top = round((fy - ty0) * TILE_PX - height / 2.0)
    crop = mosaic.crop((left, top, left + width, top + height))
    path = out_path(filename, f"sat_{lat:.5f}_{lon:.5f}_z{zoom}.png")
    draw_attribution(crop).save(path)
    return {
        "file": str(path),
        "size": [width, height],
        "center": {"lat": lat, "lon": lon},
        "zoom": zoom,
        "tiles": len(jobs),
        "attribution": "© Яндекс",
    }


# ---------------------------------------------------------------------------
# Панорамы
# ---------------------------------------------------------------------------

def pano_meta_by_ll(lon: float, lat: float, zoom: int = 17) -> dict | None:
    url = f"{PANO_API}&ll={lon:.6f},{lat:.6f}&z={zoom}"
    try:
        data = get_json(url, {"Referer": YANDEX_REFERER})
    except Exception as exc:  # noqa: BLE001
        log(f"panorama lookup {lon},{lat}: {exc}")
        return None
    if data.get("status") != "success":
        return None
    return data.get("data", {}).get("Data")


def pano_meta_by_oid(oid: str) -> dict:
    data = get_json(f"{PANO_API}&oid={urllib.parse.quote(oid)}", {"Referer": YANDEX_REFERER})
    if data.get("status") != "success" or not data.get("data", {}).get("Data"):
        raise ToolError(f"Панорама {oid} не найдена.")
    return data["data"]["Data"]


def pano_summary(data: dict, distance: float | None = None) -> dict:
    coords = data["Point"]["coordinates"]
    stamp = data.get("timestamp")
    date = None
    if stamp:
        date = datetime.fromtimestamp(int(stamp), tz=timezone.utc).strftime("%Y-%m-%d")
    levels = [
        {"level": z["level"], "width": z["width"], "height": z["height"]}
        for z in data["Images"]["Zooms"]
    ]
    return {
        "panorama_id": data["panoramaId"],
        "image_id": data["Images"]["imageId"],
        "lat": coords[1],
        "lon": coords[0],
        "distance_m": None if distance is None else round(distance, 1),
        "date": date,
        "levels": levels,
    }


def find_panoramas(lat: float, lon: float, radius_m: float = 60.0,
                   limit: int = 5) -> list[dict]:
    found: dict[str, dict] = {}

    def consider(data: dict) -> None:
        if not data or "panoramaId" not in data:
            return
        coords = data["Point"]["coordinates"]
        dist = distance_m(lat, lon, coords[1], coords[0])
        if dist > max(radius_m, 1.0):
            return
        pid = data["panoramaId"]
        if pid not in found or dist < found[pid]["distance_m"]:
            found[pid] = pano_summary(data, dist)

    consider(pano_meta_by_ll(lon, lat))
    if radius_m > 0:
        step = 15.0
        n = int(radius_m // step)
        points = []
        for dy in range(-n, n + 1):
            for dx in range(-n, n + 1):
                dist = math.hypot(dx * step, dy * step)
                if 0 < dist <= radius_m:
                    dlat = dy * step / 111320.0
                    dlon = dx * step / (111320.0 * math.cos(math.radians(lat)))
                    points.append((lon + dlon, lat + dlat))
        with ThreadPoolExecutor(max_workers=3) as pool:
            for data in pool.map(lambda p: pano_meta_by_ll(*p), points):
                consider(data)
    return sorted(found.values(), key=lambda item: item["distance_m"])[:max(1, int(limit))]


def panorama_strip(image_id: str, level: int) -> tuple[Image.Image, dict]:
    zoom = None
    for candidate in pano_meta_by_oid_cache.get(image_id, []):
        if candidate["level"] == level:
            zoom = candidate
    if zoom is None:
        raise ToolError(f"Уровень {level} недоступен для панорамы.")
    cols = (zoom["width"] + TILE_PX - 1) // TILE_PX
    rows = (zoom["height"] + TILE_PX - 1) // TILE_PX
    if cols * rows > 600:
        raise ToolError(
            f"Уровень {level} — {cols}x{rows} тайлов, это слишком много. "
            "Выберите уровень 2–4."
        )
    canvas = Image.new("RGB", (cols * TILE_PX, rows * TILE_PX), (24, 24, 24))

    def grab(job: tuple[int, int]) -> tuple[int, int, Image.Image | None]:
        x, y = job
        url = PANO_TILE.format(img=image_id, lvl=level, x=x, y=y)
        last = None
        for attempt in range(4):
            try:
                data, content_type = http_get(url, {"Referer": YANDEX_REFERER}, timeout=30)
                if "image" not in content_type:
                    raise RuntimeError(f"content-type {content_type}")
                return x, y, Image.open(io.BytesIO(data)).convert("RGB")
            except Exception as exc:  # noqa: BLE001
                last = exc
                time.sleep(1.0 * (attempt + 1))
        log(f"pano tile {level}.{x}.{y} failed: {last}")
        return x, y, None

    jobs = [(x, y) for y in range(rows) for x in range(cols)]
    with ThreadPoolExecutor(max_workers=8) as pool:
        for x, y, tile in pool.map(grab, jobs):
            if tile is not None:
                canvas.paste(tile, (x * TILE_PX, y * TILE_PX))
    return canvas.crop((0, 0, zoom["width"], zoom["height"])), zoom


pano_meta_by_oid_cache: dict[str, list[dict]] = {}


def horizon_row(image: Image.Image) -> int:
    """Строка горизонта: максимальный перепад яркости «небо → земля»."""
    gray = image.convert("L")
    width, height = gray.size
    pixels = gray.load()
    means = []
    step = 4
    for y in range(0, height, step):
        xs = range(0, width, 16)
        means.append((y, sum(pixels[x, y] for x in xs) / len(xs)))
    best, best_delta = height // 2, 0.0
    for index in range(3, len(means) - 3):
        delta = (means[index - 3][1] - means[index + 3][1]) / 3.0
        y = means[index][0]
        if height * 0.35 < y < height * 0.9 and delta > best_delta:
            best, best_delta = y, delta
    return int(best)


def render_view(strip: Image.Image, heading: float, pitch: float, fov: float,
                width: int, height: int) -> Image.Image:
    """Перспективный вид из равнопромежуточной полосы панорамы (numpy)."""
    import numpy as np

    source = np.asarray(strip.convert("RGB"))
    src_h, src_w = source.shape[:2]
    horizon = horizon_row(strip)
    full_h = 2.0 * horizon
    hfov = math.radians(fov)
    vfov = 2.0 * math.atan(math.tan(hfov / 2.0) * height / width)
    u = (np.arange(width) / width - 0.5) * hfov
    v = (0.5 - np.arange(height) / height) * vfov + math.radians(pitch)
    U, V = np.meshgrid(u, v)
    lon = math.radians(heading) + np.arctan2(np.sin(U), np.cos(U) * np.cos(V))
    lat = np.arctan2(np.sin(V), np.cos(U) * np.cos(V))
    x = ((lon / (2.0 * math.pi) + 0.5) % 1.0) * src_w
    y = full_h / 2.0 - lat / (math.pi / 2.0) * (full_h / 2.0)
    xi = np.floor(x).astype(np.int64) % src_w
    yi = np.floor(y).astype(np.int64)
    result = np.full((height, width, 3), 30, dtype=np.uint8)
    mask = (yi >= 0) & (yi < src_h)
    result[mask] = source[yi[mask], xi[mask]]
    return Image.fromarray(result)


def panorama_image(oid: str = "", lat: float | None = None, lon: float | None = None,
                   level: int = 3, heading: float = 0.0, pitch: float = 0.0,
                   fov: float = 80.0, width: int = 1280, height: int = 720,
                   mode: str = "view", filename: str = "") -> dict:
    if oid:
        meta = pano_meta_by_oid(oid)
    else:
        if lat is None or lon is None:
            raise ToolError("Укажите oid панорамы или lat/lon точки.")
        meta = pano_meta_by_ll(lon, lat)
        if not meta:
            candidates = find_panoramas(lat, lon, radius_m=60.0, limit=1)
            if not candidates:
                raise ToolError(f"Панорамы рядом с {lat:.5f},{lon:.5f} не найдены.")
            meta = pano_meta_by_oid(candidates[0]["panorama_id"])
    levels = {z["level"]: z for z in meta["Images"]["Zooms"]}
    if level not in levels:
        raise ToolError(f"Уровня {level} нет; доступны: {sorted(levels)}")
    pano_meta_by_oid_cache[meta["Images"]["imageId"]] = meta["Images"]["Zooms"]
    strip, zoom = panorama_strip(meta["Images"]["imageId"], level)
    pano = pano_summary(meta)
    if mode == "strip":
        image = strip
        name = filename or f"pano_{meta['panoramaId']}_l{level}.jpg"
    else:
        width = max(320, min(int(width), 2048))
        height = max(180, min(int(height), 2048))
        image = render_view(strip, heading, pitch, fov, width, height)
        name = filename or (f"pano_{meta['panoramaId']}_h{heading:.0f}"
                            f"_p{pitch:.0f}_l{level}.jpg")
    path = out_path(name, "pano.jpg")
    image.save(path, quality=88)
    pano["heading_deg"] = heading
    pano["pitch_deg"] = pitch
    pano["fov_deg"] = fov
    pano["level"] = level
    pano["level_size"] = [zoom["width"], zoom["height"]]
    pano["file"] = str(path)
    pano["attribution"] = "© Яндекс"
    return pano


# ---------------------------------------------------------------------------
# Описание инструментов
# ---------------------------------------------------------------------------

TOOLS = [
    {
        "name": "yandex_geocode",
        "description": "Прямой геокодинг адреса через Яндекс.Геокодер: адрес → координаты, "
                       "адресные компоненты и границы объекта. Требует ключ YANDEX_MAPS_API_KEY.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "address": {"type": "string", "description": "Адрес, например «посёлок Зелёная Роща, 5» или «Углич, Ярославская область»"},
                "lang": {"type": "string", "description": "Язык ответа, по умолчанию ru_RU"},
                "results": {"type": "integer", "description": "Сколько объектов вернуть (1–10), по умолчанию 3"},
            },
            "required": ["address"],
        },
    },
    {
        "name": "yandex_reverse_geocode",
        "description": "Обратный геокодинг: координаты → адрес и адресные компоненты. "
                       "Требует ключ YANDEX_MAPS_API_KEY.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "lat": {"type": "number", "description": "Широта"},
                "lon": {"type": "number", "description": "Долгота"},
                "kind": {"type": "string", "enum": ["house", "street", "locality", "district"],
                         "description": "Вид топонима (необязательно)"},
                "lang": {"type": "string", "description": "Язык ответа, по умолчанию ru_RU"},
                "results": {"type": "integer", "description": "Сколько объектов вернуть (1–10)"},
            },
            "required": ["lat", "lon"],
        },
    },
    {
        "name": "yandex_static_map",
        "description": "Статическая карта-картинка Яндекс.Карт с метками. Сохраняет PNG "
                       "в tmp/yandex_maps и возвращает путь. Требует ключ YANDEX_STATIC_API_KEY.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "lat": {"type": "number", "description": "Широта центра"},
                "lon": {"type": "number", "description": "Долгота центра"},
                "zoom": {"type": "integer", "description": "Масштаб 0–21 (если не задан span)"},
                "span": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2,
                         "description": "Протяжённость области [долгота, широта] в градусах"},
                "width": {"type": "integer", "description": "Ширина, px (до 650)"},
                "height": {"type": "integer", "description": "Высота, px (до 450)"},
                "maptype": {"type": "string", "enum": ["map", "driving", "transit", "admin"],
                            "description": "Тип карты"},
                "theme": {"type": "string", "enum": ["light", "dark"], "description": "Тема карты"},
                "placemarks": {
                    "type": "array",
                    "description": "Метки: [{lat, lon, style?}], стиль по умолчанию pm2rdm",
                    "items": {
                        "type": "object",
                        "properties": {
                            "lat": {"type": "number"},
                            "lon": {"type": "number"},
                            "style": {"type": "string"},
                        },
                        "required": ["lat", "lon"],
                    },
                },
                "filename": {"type": "string", "description": "Имя файла результата"},
            },
            "required": ["lat", "lon"],
        },
    },
    {
        "name": "yandex_satellite_image",
        "description": "Спутниковый снимок окрестности точки из тайлов Яндекса (EPSG:3395) "
                       "с подписью «© Яндекс». Не требует ключа.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "lat": {"type": "number", "description": "Широта центра"},
                "lon": {"type": "number", "description": "Долгота центра"},
                "zoom": {"type": "integer", "description": "Масштаб 10–19, по умолчанию 17"},
                "width": {"type": "integer", "description": "Ширина, px (128–2560)"},
                "height": {"type": "integer", "description": "Высота, px (128–2560)"},
                "filename": {"type": "string", "description": "Имя файла результата"},
            },
            "required": ["lat", "lon"],
        },
    },
    {
        "name": "yandex_panorama_find",
        "description": "Поиск панорам Яндекса вокруг точки: panoramaId, imageId, координаты, "
                       "дата съёмки и расстояние. Не требует ключа.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "lat": {"type": "number", "description": "Широта"},
                "lon": {"type": "number", "description": "Долгота"},
                "radius_m": {"type": "number", "description": "Радиус поиска, метры (по умолчанию 60)"},
                "limit": {"type": "integer", "description": "Сколько панорам вернуть"},
            },
            "required": ["lat", "lon"],
        },
    },
    {
        "name": "yandex_panorama_image",
        "description": "Снимок панорамы Яндекса по oid или ближайшей к точке: перспективный вид "
                       "(heading/pitch/fov) или полотно уровня. Не требует ключа.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "oid": {"type": "string", "description": "Идентификатор панорамы (необязательно)"},
                "lat": {"type": "number", "description": "Широта, если не задан oid"},
                "lon": {"type": "number", "description": "Долгота, если не задан oid"},
                "level": {"type": "integer", "description": "Уровень детализации 0–4, по умолчанию 3"},
                "heading": {"type": "number", "description": "Азимут кадра, градусы (0 = север)"},
                "pitch": {"type": "number", "description": "Наклон кадра, градусы"},
                "fov": {"type": "number", "description": "Горизонтальный угол обзора, градусы"},
                "width": {"type": "integer", "description": "Ширина кадра, px"},
                "height": {"type": "integer", "description": "Высота кадра, px"},
                "mode": {"type": "string", "enum": ["view", "strip"],
                         "description": "view — перспективный вид, strip — полотно уровня"},
                "filename": {"type": "string", "description": "Имя файла результата"},
            },
        },
    },
]


# ---------------------------------------------------------------------------
# JSON-RPC / MCP
# ---------------------------------------------------------------------------

def tool_call(name: str, args: dict) -> list[dict]:
    if name == "yandex_geocode":
        result = geocode(args["address"], args.get("lang", "ru_RU"),
                         args.get("results", 3))
        return [{"type": "text", "text": json.dumps(result, ensure_ascii=False, indent=2)}]
    if name == "yandex_reverse_geocode":
        result = reverse_geocode(float(args["lat"]), float(args["lon"]),
                                 args.get("lang", "ru_RU"), args.get("kind", ""),
                                 args.get("results", 1))
        return [{"type": "text", "text": json.dumps(result, ensure_ascii=False, indent=2)}]
    if name == "yandex_static_map":
        span = args.get("span")
        result = static_map(float(args["lat"]), float(args["lon"]),
                            args.get("zoom"), tuple(span) if span else None,
                            args.get("width", 650), args.get("height", 450),
                            args.get("maptype", "map"), args.get("theme", ""),
                            args.get("placemarks"), args.get("filename", ""))
        return image_result(Path(result["file"]), result)
    if name == "yandex_satellite_image":
        result = satellite_image(float(args["lat"]), float(args["lon"]),
                                 args.get("zoom", 17), args.get("width", 1280),
                                 args.get("height", 720), args.get("filename", ""))
        return image_result(Path(result["file"]), result)
    if name == "yandex_panorama_find":
        found = find_panoramas(float(args["lat"]), float(args["lon"]),
                               float(args.get("radius_m", 60)),
                               int(args.get("limit", 5)))
        text = {"count": len(found), "panoramas": found}
        return [{"type": "text", "text": json.dumps(text, ensure_ascii=False, indent=2)}]
    if name == "yandex_panorama_image":
        result = panorama_image(args.get("oid", ""), args.get("lat"), args.get("lon"),
                                int(args.get("level", 3)), float(args.get("heading", 0)),
                                float(args.get("pitch", 0)), float(args.get("fov", 80)),
                                int(args.get("width", 1280)), int(args.get("height", 720)),
                                args.get("mode", "view"), args.get("filename", ""))
        return image_result(Path(result["file"]), result)
    raise ToolError(f"Неизвестный инструмент: {name}")


def send(message: dict) -> None:
    sys.stdout.buffer.write((json.dumps(message, ensure_ascii=False) + "\n").encode("utf-8"))
    sys.stdout.buffer.flush()


def handle(message: dict) -> None:
    method = message.get("method", "")
    msg_id = message.get("id")
    params = message.get("params") or {}
    if method == "initialize":
        version = params.get("protocolVersion", "2024-11-05")
        send({
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": {
                "protocolVersion": version,
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {"name": SERVER_NAME, "version": SERVER_VERSION},
            },
        })
        return
    if method == "ping":
        send({"jsonrpc": "2.0", "id": msg_id, "result": {}})
        return
    if method == "tools/list":
        send({"jsonrpc": "2.0", "id": msg_id, "result": {"tools": TOOLS}})
        return
    if method == "tools/call":
        name = params.get("name", "")
        args = params.get("arguments") or {}
        try:
            content = tool_call(name, args)
            send({"jsonrpc": "2.0", "id": msg_id,
                  "result": {"content": content, "isError": False}})
        except ToolError as exc:
            send({"jsonrpc": "2.0", "id": msg_id,
                  "result": {"content": [{"type": "text", "text": str(exc)}],
                             "isError": True}})
        except Exception as exc:  # noqa: BLE001 — ошибку нужно вернуть клиенту
            log(f"tool {name} failed: {exc!r}")
            send({"jsonrpc": "2.0", "id": msg_id,
                  "result": {"content": [{"type": "text", "text": f"Ошибка: {exc}"}],
                             "isError": True}})
        return
    if msg_id is not None:
        send({"jsonrpc": "2.0", "id": msg_id,
              "error": {"code": -32601, "message": f"Неизвестный метод: {method}"}})


def main() -> int:
    log(f"server started, project {ROOT}")
    for raw in sys.stdin.buffer:
        line = raw.decode("utf-8", errors="replace").strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError as exc:
            log(f"bad json: {exc}")
            continue
        if "id" not in message and message.get("method", "").startswith("notifications/"):
            continue
        try:
            handle(message)
        except Exception as exc:  # noqa: BLE001
            log(f"handle failed: {exc!r}")
            if message.get("id") is not None:
                send({"jsonrpc": "2.0", "id": message["id"],
                      "error": {"code": -32603, "message": str(exc)}})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
