#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Автотест геокодинга MCP-сервера Яндекс.Карт на локальной заглушке.

Поднимает scripts/geocoder_stub.py на свободном порту, запускает
scripts/yandex_maps_mcp.py с тестовым ключом и подменённым YANDEX_GEOCODER_URL,
проверяет прямой и обратный геокодинг, а также сообщение об отсутствии ключа.

Запуск:
    python scripts/test_geocoder_stub.py
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
from pathlib import Path

from geocoder_stub import HOUSE_LAT, HOUSE_LON, make_server

ROOT = Path(__file__).resolve().parent.parent
SERVER = ROOT / "scripts" / "yandex_maps_mcp.py"


class McpClient:
    """Минимальный stdio-клиент MCP."""

    def __init__(self, env: dict[str, str]) -> None:
        self.proc = subprocess.Popen(
            [sys.executable, str(SERVER)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            text=True,
            encoding="utf-8",
        )
        self.next_id = 0

    def rpc(self, method: str, params: dict | None = None) -> dict:
        self.next_id += 1
        request = {"jsonrpc": "2.0", "id": self.next_id, "method": method,
                   "params": params or {}}
        assert self.proc.stdin and self.proc.stdout
        self.proc.stdin.write(json.dumps(request, ensure_ascii=False) + "\n")
        self.proc.stdin.flush()
        line = self.proc.stdout.readline()
        if not line:
            raise RuntimeError(f"Сервер завершился: {self.proc.stderr.read()[-2000:]}")
        return json.loads(line)

    def call(self, name: str, arguments: dict) -> dict:
        response = self.rpc("tools/call", {"name": name, "arguments": arguments})
        return response["result"]

    def close(self) -> None:
        if self.proc.stdin:
            self.proc.stdin.close()
        try:
            self.proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.proc.kill()


def text_of(result: dict) -> str:
    return "\n".join(item.get("text", "") for item in result.get("content", [])
                     if item.get("type") == "text")


def main() -> int:
    server = make_server("127.0.0.1", 0)
    port = server.server_address[1]
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    print(f"Заглушка Geocoder API: http://127.0.0.1:{port}/v1")

    env = os.environ.copy()
    env["YANDEX_MAPS_API_KEY"] = "test-stub-key"
    env["YANDEX_GEOCODER_URL"] = f"http://127.0.0.1:{port}/v1"
    client = McpClient(env)
    failures = 0
    try:
        init = client.rpc("initialize", {"protocolVersion": "2025-06-18",
                                         "capabilities": {},
                                         "clientInfo": {"name": "test", "version": "1"}})
        print(f"Сервер: {init['result']['serverInfo']}")

        forward = client.call("yandex_geocode", {"address": "посёлок Зелёная Роща, 5",
                                                 "results": 3})
        data = json.loads(text_of(forward))
        obj = data["objects"][0]
        print("Прямой геокодинг:", json.dumps(obj, ensure_ascii=False, indent=2))
        if abs(obj["lat"] - HOUSE_LAT) > 1e-6 or abs(obj["lon"] - HOUSE_LON) > 1e-6:
            print("FAIL: неверные координаты")
            failures += 1
        elif obj["kind"] != "house" or "Зелёная Роща" not in (obj["address"] or ""):
            print("FAIL: неверный адрес или тип")
            failures += 1
        else:
            print("OK: прямой геокодинг")

        reverse = client.call("yandex_reverse_geocode",
                              {"lat": HOUSE_LAT, "lon": HOUSE_LON})
        data = json.loads(text_of(reverse))
        obj = data["objects"][0]
        print("Обратный геокодинг:", json.dumps(obj, ensure_ascii=False, indent=2))
        if obj["kind"] != "house" or not (obj["address"] or "").endswith(", 5"):
            print("FAIL: обратный геокодинг")
            failures += 1
        else:
            print("OK: обратный геокодинг")
    finally:
        client.close()
        server.shutdown()
        server.server_close()

    # Проверка сообщения без ключа — отдельный процесс без переменных ключа.
    env_no_key = os.environ.copy()
    env_no_key["YANDEX_MAPS_API_KEY"] = ""
    env_no_key["YANDEX_GEOCODER_URL"] = f"http://127.0.0.1:{port}/v1"
    client = McpClient(env_no_key)
    try:
        client.rpc("initialize", {"protocolVersion": "2025-06-18",
                                  "capabilities": {},
                                  "clientInfo": {"name": "test", "version": "1"}})
        result = client.call("yandex_geocode", {"address": "посёлок Зелёная Роща, 5"})
        message = text_of(result)
        print("Без ключа:", message)
        if not result.get("isError") or "Не задан ключ" not in message:
            print("FAIL: нет понятного сообщения об отсутствии ключа")
            failures += 1
        else:
            print("OK: сообщение об отсутствии ключа")
    finally:
        client.close()

    print("ИТОГ:", "все проверки пройдены" if failures == 0 else f"ошибок {failures}")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
