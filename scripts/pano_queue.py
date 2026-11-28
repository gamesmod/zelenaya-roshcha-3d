#!/usr/bin/env python3
"""Очередь панорам: следит за /tmp/pano_queue.txt и качает новые oid по одному.

Строка файла: <oid> [lat lon]. Готовые полотна (/tmp/pano_work/<oid>/equirect.png)
пропускаются. Лог — /tmp/pano_queue.log.
"""
import os
import subprocess
import time

QUEUE = "/tmp/pano_queue.txt"
DONE = "/tmp/pano_work"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)


def main():
    seen = set()
    while True:
        if os.path.exists(QUEUE):
            with open(QUEUE) as f:
                for line in f:
                    parts = line.split()
                    if not parts:
                        continue
                    oid = parts[0]
                    if oid in seen:
                        continue
                    seen.add(oid)
                    eq = os.path.join(DONE, oid, "equirect.png")
                    if os.path.exists(eq):
                        log(f"skip {oid}: already stitched")
                        continue
                    log(f"start {oid}")
                    r = subprocess.run(
                        ["python3", os.path.join(ROOT, "scripts/fetch_pano.py"), oid],
                        capture_output=True, text=True)
                    tail = (r.stdout or "").strip().splitlines()[-2:]
                    log(f"done {oid} rc={r.returncode}: {' | '.join(tail)}")
        time.sleep(4)


if __name__ == "__main__":
    main()
