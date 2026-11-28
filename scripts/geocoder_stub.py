#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Заглушка Geocoder API Яндекс.Карт для тестов без настоящего ключа.

Отвечает на GET /v1 в формате Яндекс.Геокодера: прямой геокодинг адреса и
обратный геокодинг координат. Данные фиксированные — это не реальный геокодер,
а проверка разбора ответа и сетевого пути MCP-сервера.

Запуск:
    python scripts/geocoder_stub.py --port 8765

Проверка вручную:
    curl "http://127.0.0.1:8765/v1?apikey=test&geocode=посёлок%20Зелёная%20Роща,%205&format=json"
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOST = "127.0.0.1"
PORT = 8765

# Дом 5 посёлка Зелёная Роща (OSM way 738456821, см. docs/pano.md)
HOUSE_LAT = 57.556659
HOUSE_LON = 38.336664
HOUSE_TEXT = ("Россия, Ярославская область, Угличский муниципальный округ, "
              "посёлок Зелёная Роща, 5")
LOCALITY_TEXT = "Россия, Ярославская область, Угличский муниципальный округ"

HOUSE_COMPONENTS = [
    {"kind": "country", "name": "Россия"},
    {"kind": "province", "name": "Ярославская область"},
    {"kind": "area", "name": "Угличский муниципальный округ"},
    {"kind": "locality", "name": "посёлок Зелёная Роща"},
    {"kind": "house", "name": "5"},
]

LOCALITY_COMPONENTS = [
    {"kind": "country", "name": "Россия"},
    {"kind": "province", "name": "Ярославская область"},
    {"kind": "area", "name": "Угличский муниципальный округ"},
]

COORD_RE = re.compile(r"^\s*([-+]?\d+(?:[.,]\d+)?)\s*[,; ]\s*([-+]?\d+(?:[.,]\d+)?)\s*$")


def parse_coords(value: str) -> tuple[float, float] | None:
    """Координаты из geocode в формате «долгота, широта» (как у Яндекса)."""
    match = COORD_RE.match(value or "")
    if not match:
        return None
    lon = float(match.group(1).replace(",", "."))
    lat = float(match.group(2).replace(",", "."))
    if not (-180.0 <= lon <= 180.0 and -90.0 <= lat <= 90.0):
        return None
    return lon, lat


def distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * 6378137.0 * math.asin(math.sqrt(a))


def geo_object(lat: float, lon: float, kind: str, text: str,
               components: list[dict], precision: str = "exact") -> dict:
    dlat, dlon = (0.0002, 0.0003) if kind == "house" else (0.01, 0.015)
    lower = f"{lon - dlon:.7f} {lat - dlat:.7f}"
    upper = f"{lon + dlon:.7f} {lat + dlat:.7f}"
    return {
        "metaDataProperty": {
            "GeocoderMetaData": {
                "precision": precision,
                "text": text,
                "kind": kind,
                "Address": {
                    "country_code": "RU",
                    "formatted": text,
                    "Components": components,
                },
            }
        },
        "name": "5" if kind == "house" else "Зелёная Роща",
        "description": "посёлок Зелёная Роща, Ярославская область",
        "boundedBy": {"Envelope": {"lowerCorner": lower, "upperCorner": upper}},
        "Point": {"pos": f"{lon:.7f} {lat:.7f}"},
    }


def geocoder_response(request: str, obj: dict) -> dict:
    return {
        "response": {
            "GeoObjectCollection": {
                "metaDataProperty": {
                    "GeocoderResponseMetaData": {
                        "request": request,
                        "found": "1",
                        "results": "1",
                        "boundedBy": obj["boundedBy"]["Envelope"],
                    }
                },
                "featureMember": [{"GeoObject": obj}],
            }
        }
    }


class GeocoderStubHandler(BaseHTTPRequestHandler):
    """Обработчик одного эндпоинта /v1."""

    server_version = "YandexGeocoderStub/1.0"

    def do_GET(self) -> None:  # noqa: N802 — имя задаёт http.server
        parsed = urlparse(self.path)
        if parsed.path.rstrip("/") not in ("/v1", ""):
            self.send_json(404, {"error": {"status": "404", "message": "Not found"}})
            return
        params = parse_qs(parsed.query, keep_blank_values=True)
        key = (params.get("apikey") or [""])[0]
        if not key:
            self.send_json(403, {"error": {"status": "403",
                                           "message": "Invalid api key"}})
            return
        geocode = (params.get("geocode") or [""])[0].strip()
        if not geocode:
            self.send_json(400, {"error": {"status": "400",
                                           "message": "Missing geocode"}})
            return

        coords = parse_coords(geocode)
        if coords:
            lon, lat = coords
            if distance_m(HOUSE_LAT, HOUSE_LON, lat, lon) <= 3000.0:
                obj = geo_object(HOUSE_LAT, HOUSE_LON, "house", HOUSE_TEXT,
                                 HOUSE_COMPONENTS)
            else:
                obj = geo_object(lat, lon, "locality", LOCALITY_TEXT,
                                 LOCALITY_COMPONENTS, precision="other")
        else:
            obj = geo_object(HOUSE_LAT, HOUSE_LON, "house", HOUSE_TEXT,
                             HOUSE_COMPONENTS)
        print(f"[stub] {geocode!r} -> {obj['Point']['pos']}", file=sys.stderr, flush=True)
        self.send_json(200, geocoder_response(geocode, obj))

    def send_json(self, status: int, payload: dict) -> None:
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt: str, *args) -> None:
        print(f"[stub] {fmt % args}", file=sys.stderr, flush=True)


def make_server(host: str = HOST, port: int = PORT) -> ThreadingHTTPServer:
    return ThreadingHTTPServer((host, port), GeocoderStubHandler)


def main() -> int:
    parser = argparse.ArgumentParser(description="Заглушка Geocoder API Яндекса")
    parser.add_argument("--host", default=HOST)
    parser.add_argument("--port", type=int, default=PORT)
    args = parser.parse_args()
    server = make_server(args.host, args.port)
    print(f"[stub] listening on http://{args.host}:{args.port}/v1", file=sys.stderr,
          flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
