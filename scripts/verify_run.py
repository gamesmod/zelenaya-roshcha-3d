#!/usr/bin/env python3
"""Запуск теста проекта Godot с отдельной папкой результатов в tmp/verify.

Скрипт не требует сторонних Python-пакетов. По умолчанию запускает Godot
headless в offline-режиме; произвольную команду можно передать после `--`.
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
SECRET_FLAG_RE = re.compile(r"^--?(?:api[-_]?key|token|password|passwd|secret|authorization)(?:=|$)", re.I)
DIAGNOSTIC_RE = re.compile(r"\b(?:ERROR|SCRIPT ERROR|Parse Error|WARNING|Traceback)\b", re.I)
FATAL_DIAGNOSTIC_RE = re.compile(r"\b(?:ERROR|SCRIPT ERROR|Parse Error|Traceback)\b", re.I)


def timestamp() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def slug(text: str) -> str:
    value = re.sub(r"[^A-Za-z0-9._-]+", "-", text.strip()).strip("-._")
    return value[:48] or "test"


def redacted_command(argv: list[str]) -> list[str]:
    """Mask common secret flags before writing command arguments to the manifest."""
    out: list[str] = []
    mask_next = False
    for arg in argv:
        if mask_next:
            out.append("[REDACTED]")
            mask_next = False
            continue
        if SECRET_FLAG_RE.match(arg):
            if "=" in arg:
                out.append(arg.split("=", 1)[0] + "=[REDACTED]")
            else:
                out.append(arg)
                mask_next = True
            continue
        # Also mask KEY=value forms, without dumping the value.
        if re.match(r"(?i)^(?:api[-_]?key|token|password|passwd|secret|authorization)=", arg):
            out.append(arg.split("=", 1)[0] + "=[REDACTED]")
        else:
            out.append(arg)
    return out


def git_info(project_root: Path) -> dict[str, Any]:
    def git(*args: str) -> str | None:
        try:
            result = subprocess.run(
                ["git", *args], cwd=project_root, capture_output=True,
                text=True, timeout=5, check=False,
            )
            if result.returncode == 0:
                return result.stdout.strip()
        except (OSError, subprocess.TimeoutExpired):
            pass
        return None

    commit = git("rev-parse", "HEAD")
    branch = git("branch", "--show-current")
    status = git("status", "--porcelain")
    return {
        "commit": commit,
        "branch": branch,
        "working_tree_dirty": bool(status) if status is not None else None,
    }


def find_godot(explicit: str | None) -> str:
    candidate = explicit or os.environ.get("GODOT_BIN")
    if candidate:
        resolved = shutil.which(candidate)
        if resolved:
            return resolved
        path = Path(candidate).expanduser()
        if path.is_file():
            return str(path.resolve())
        raise FileNotFoundError(f"Не найден исполняемый файл Godot: {candidate}")
    for name in ("godot", "godot4", "Godot_v4.7.2-stable_win64_console.exe"):
        resolved = shutil.which(name)
        if resolved:
            return resolved
    raise FileNotFoundError(
        "Godot не найден. Укажите --godot <путь> или задайте переменную GODOT_BIN."
    )


def godot_version(executable: str | None) -> str | None:
    if not executable:
        return None
    try:
        result = subprocess.run(
            [executable, "--version"], capture_output=True, text=True,
            timeout=10, check=False,
        )
        output = (result.stdout or result.stderr).strip()
        return output.splitlines()[0] if output else None
    except (OSError, subprocess.TimeoutExpired):
        return None


def atomic_json(path: Path, value: dict[str, Any]) -> None:
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def parse_args(argv: list[str]) -> tuple[argparse.Namespace, list[str]]:
    if "--" in argv:
        separator = argv.index("--")
        wrapper_argv = argv[:separator]
        command_argv = argv[separator + 1 :]
    else:
        wrapper_argv = argv
        command_argv = []

    parser = argparse.ArgumentParser(
        description="Запускает тест и сохраняет результат в tmp/verify/<год>/<дата>/<запуск>/"
    )
    parser.add_argument("--test", required=True, help="Короткое имя теста, например headless-offline или benchmark")
    parser.add_argument("--project", default=".", help="Корень Godot-проекта (по умолчанию: текущая папка)")
    parser.add_argument("--output-root", default="tmp/verify", help="Корень результатов относительно проекта")
    parser.add_argument("--godot", help="Путь к исполняемому файлу Godot; также поддерживается GODOT_BIN")
    parser.add_argument("--timeout", type=float, default=300, help="Лимит теста в секундах; 0 отключает лимит")
    parser.add_argument("--quit-after", type=int, default=60, help="Число кадров для стандартного headless-теста")
    opts = parser.parse_args(wrapper_argv)
    return opts, command_argv


def build_command(opts: argparse.Namespace, project_root: Path, run_paths: dict[str, Path], custom: list[str]) -> tuple[list[str], str | None]:
    godot: str | None = None
    if custom:
        replacements = {
            "{project}": str(project_root),
            "{run_dir}": str(run_paths["run_dir"]),
            "{logs}": str(run_paths["logs_dir"]),
            "{reports}": str(run_paths["reports_dir"]),
            "{screenshots}": str(run_paths["screenshots_dir"]),
        }
        command = []
        for part in custom:
            for marker, value in replacements.items():
                part = part.replace(marker, value)
            command.append(part)
        if opts.godot or os.environ.get("GODOT_BIN"):
            godot = find_godot(opts.godot)
        else:
            first = Path(command[0]).name.lower() if command else ""
            if "godot" in first:
                godot = shutil.which(command[0]) or command[0]
        return command, godot

    godot = find_godot(opts.godot)
    command = [
        godot, "--headless", "--path", str(project_root),
        "--quit-after", str(opts.quit_after), "--", "--offline",
    ]
    return command, godot


def write_summary(path: Path, manifest: dict[str, Any]) -> None:
    result = manifest.get("result", {})
    lines = [
        f"Тест: {manifest['test_name']}",
        f"Статус: {manifest['status']}",
        f"Начало: {manifest['started_at']}",
        f"Окончание: {manifest.get('finished_at') or 'выполняется'}",
        f"Длительность, с: {manifest.get('duration_seconds')}",
        f"Код возврата обёртки: {result.get('return_code')}",
        f"Код возврата тестовой команды: {result.get('process_return_code')}",
        f"Godot: {manifest.get('godot_version') or 'не определён'}",
        f"Лог: logs/run.log",
    ]
    if result.get("error"):
        lines.extend(["", "Ошибка:", str(result["error"])])
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def run(argv: list[str]) -> int:
    opts, custom_command = parse_args(argv)
    project_root = Path(opts.project).expanduser().resolve()
    if not project_root.is_dir():
        print(f"Ошибка: корневая папка проекта не существует: {project_root}", file=sys.stderr)
        return 2

    output_root = Path(opts.output_root).expanduser()
    if not output_root.is_absolute():
        output_root = project_root / output_root
    output_root = output_root.resolve()

    now = datetime.now().astimezone()
    day_folder = output_root / now.strftime("%Y") / now.strftime("%Y-%m-%d")
    test_name = slug(opts.test)
    run_id = f"{now.strftime('%Y%m%d-%H%M%S')}_{test_name}"
    run_dir = day_folder / run_id
    suffix = 1
    while run_dir.exists():
        run_dir = day_folder / f"{run_id}-{suffix:02d}"
        suffix += 1

    paths = {
        "run_dir": run_dir,
        "logs_dir": run_dir / "logs",
        "reports_dir": run_dir / "reports",
        "screenshots_dir": run_dir / "screenshots",
    }
    for path in paths.values():
        path.mkdir(parents=True, exist_ok=True)

    manifest_path = run_dir / "manifest.json"
    log_path = paths["logs_dir"] / "run.log"
    errors_path = paths["logs_dir"] / "errors.txt"
    summary_path = paths["reports_dir"] / "summary.txt"

    manifest: dict[str, Any] = {
        "schema_version": SCHEMA_VERSION,
        "run_id": run_dir.name,
        "test_name": test_name,
        "status": "running",
        "started_at": timestamp(),
        "finished_at": None,
        "duration_seconds": None,
        "project_root": str(project_root),
        "run_directory": str(run_dir),
        "directories": {
            "logs": str(paths["logs_dir"]),
            "reports": str(paths["reports_dir"]),
            "screenshots": str(paths["screenshots_dir"]),
        },
        "host": {
            "platform": platform.platform(),
            "python": platform.python_version(),
        },
        "repository": git_info(project_root),
        "godot_version": None,
        "command": [],
        "result": {"return_code": None, "error": None, "diagnostic_lines": 0},
        "notes": "Секреты и переменные окружения в manifest не записываются.",
    }
    atomic_json(manifest_path, manifest)
    start_clock = time.monotonic()
    output = ""
    return_code = 1
    error: str | None = None
    command: list[str] = []

    try:
        command, godot_executable = build_command(opts, project_root, paths, custom_command)
        manifest["command"] = redacted_command(command)
        manifest["godot_version"] = godot_version(godot_executable)
        env = os.environ.copy()
        env.update({
            "VERIFY_RUN_DIR": str(run_dir),
            "VERIFY_LOG_DIR": str(paths["logs_dir"]),
            "VERIFY_REPORT_DIR": str(paths["reports_dir"]),
            "VERIFY_SCREENSHOT_DIR": str(paths["screenshots_dir"]),
            "VERIFY_MANIFEST_PATH": str(manifest_path),
        })
        manifest["environment_variables_provided"] = [
            "VERIFY_RUN_DIR", "VERIFY_LOG_DIR", "VERIFY_REPORT_DIR",
            "VERIFY_SCREENSHOT_DIR", "VERIFY_MANIFEST_PATH",
        ]
        atomic_json(manifest_path, manifest)

        print(f"Каталог прогона: {run_dir}")
        print("Команда: " + shlex.join(redacted_command(command)))
        timeout = None if opts.timeout <= 0 else opts.timeout
        completed = subprocess.run(
            command,
            cwd=project_root,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
        )
        output = completed.stdout or ""
        return_code = completed.returncode
        print(output, end="" if output.endswith("\n") or not output else "\n")
    except subprocess.TimeoutExpired as exc:
        partial = exc.stdout or ""
        if isinstance(partial, bytes):
            partial = partial.decode("utf-8", errors="replace")
        output = str(partial)
        error = f"Тест превысил лимит {opts.timeout:g} секунд и был остановлен."
        return_code = 124
        if output:
            print(output, end="" if output.endswith("\n") else "\n")
        print(error, file=sys.stderr)
    except (OSError, FileNotFoundError, ValueError) as exc:
        error = str(exc)
        return_code = 127
        print(f"Ошибка запуска теста: {error}", file=sys.stderr)
    finally:
        log_path.write_text(output, encoding="utf-8")
        diagnostic_lines = [line for line in output.splitlines() if DIAGNOSTIC_RE.search(line)]
        fatal_diagnostics = [line for line in output.splitlines() if FATAL_DIAGNOSTIC_RE.search(line)]
        if diagnostic_lines:
            errors_path.write_text("\n".join(diagnostic_lines) + "\n", encoding="utf-8")
        elapsed = round(time.monotonic() - start_clock, 3)
        manifest["finished_at"] = timestamp()
        manifest["duration_seconds"] = elapsed
        effective_return_code = return_code
        if effective_return_code == 0 and fatal_diagnostics:
            effective_return_code = 2
        manifest["status"] = "passed" if effective_return_code == 0 and error is None else "failed"
        manifest["command"] = redacted_command(command)
        manifest["result"] = {
            "return_code": effective_return_code,
            "process_return_code": return_code,
            "error": error,
            "diagnostic_lines": len(diagnostic_lines),
            "fatal_diagnostic_lines": len(fatal_diagnostics),
            "log_file": str(log_path),
            "errors_file": str(errors_path) if diagnostic_lines else None,
            "summary_file": str(summary_path),
        }
        write_summary(summary_path, manifest)
        atomic_json(manifest_path, manifest)
        relative_run = run_dir.relative_to(output_root)
        latest = output_root / "latest.txt"
        latest.parent.mkdir(parents=True, exist_ok=True)
        latest.write_text(relative_run.as_posix() + "\n", encoding="utf-8")

    effective_return_code = manifest["result"]["return_code"]
    print(f"Статус: {manifest['status']}; код возврата: {effective_return_code}")
    print(f"Manifest: {manifest_path}")
    return effective_return_code


if __name__ == "__main__":
    raise SystemExit(run(sys.argv[1:]))
