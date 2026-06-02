#!/usr/bin/env python3
"""Run a .sh script and stream its output in real time."""

from __future__ import annotations

import argparse
import os
import queue
import re
import subprocess
import sys
import threading
import uuid
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent
SCRIPTS_DIR = PROJECT_ROOT / "scripts"

_active_processes: dict[str, subprocess.Popen[str]] = {}
_process_lock = threading.Lock()


@dataclass
class ScriptArg:
    name: str
    default: str = ""
    description: str = ""


@dataclass
class ScriptEnv:
    name: str
    default: str = ""
    description: str = ""


@dataclass
class ScriptStep:
    id: str
    title: str
    number: int | None = None


@dataclass
class ScriptInfo:
    path: str
    name: str
    description: str = ""
    args: list[ScriptArg] = field(default_factory=list)
    env: list[ScriptEnv] = field(default_factory=list)
    steps: list[ScriptStep] = field(default_factory=list)


@dataclass
class RunOptions:
    args: list[str] = field(default_factory=list)
    env: dict[str, str] = field(default_factory=dict)
    cwd: Path | None = None
    timeout: int | None = None


def resolve_script(script: str | Path) -> Path:
    path = Path(script)
    if not path.is_absolute():
        path = (PROJECT_ROOT / path).resolve()
    else:
        path = path.resolve()

    if not str(path).startswith(str(PROJECT_ROOT)):
        raise ValueError(f"Script must be inside project directory: {script}")

    if not path.is_file():
        raise FileNotFoundError(f"Script not found: {script}")

    if path.suffix != ".sh":
        raise ValueError(f"Only .sh scripts are supported: {script}")

    return path


def _parse_annotation(line: str) -> tuple[str, str] | None:
    match = re.match(r"^#\s*@(\w+):\s*(.+)$", line.strip())
    if not match:
        return None
    return match.group(1).lower(), match.group(2).strip()


def _parse_field(value: str) -> tuple[str, str, str]:
    parts = [part.strip() for part in value.split("|")]
    while len(parts) < 3:
        parts.append("")
    return parts[0], parts[1], parts[2]


def parse_script_metadata(script_path: Path) -> ScriptInfo:
    info = ScriptInfo(
        path=script_path.relative_to(PROJECT_ROOT).as_posix(),
        name=script_path.stem.replace("_", " ").title(),
    )

    with script_path.open(encoding="utf-8") as handle:
        for line in handle:
            if not line.startswith("#"):
                break

            parsed = _parse_annotation(line)
            if not parsed:
                continue

            key, value = parsed
            if key == "name":
                info.name = value
            elif key == "description":
                info.description = value
            elif key == "arg":
                name, default, description = _parse_field(value)
                info.args.append(ScriptArg(name, default, description))
            elif key == "env":
                name, default, description = _parse_field(value)
                info.env.append(ScriptEnv(name, default, description))

    return info


BANNER_PATTERN = re.compile(r'\bbanner\s+"([^"]+)"')
STEP_ECHO_PATTERN = re.compile(
    r'echo\s+"\[STEP\]\s+([^"$\\]+)"',
    re.IGNORECASE,
)
STEP_CALL_PATTERN = re.compile(r'\bstep\s+"([^"]+)"')


def _step_from_title(title: str) -> ScriptStep | None:
    paso_match = re.match(r"^Paso (\d+):\s*(.+)$", title)
    if paso_match:
        number = int(paso_match.group(1))
        return ScriptStep(
            id=f"paso-{number}",
            number=number,
            title=paso_match.group(2),
        )

    if title.startswith("RUNBOOK"):
        return ScriptStep(id="runbook", title=title)

    if title == "Resumen":
        return ScriptStep(id="resumen", title="Resumen")

    return None


def _step_from_annotation(value: str) -> ScriptStep | None:
    parts = [part.strip() for part in value.split("|")]
    if len(parts) == 3:
        step_id, number_raw, title = parts
        number = int(number_raw) if number_raw.isdigit() else None
        return ScriptStep(id=step_id, number=number, title=title)

    if len(parts) == 2 and parts[0].isdigit():
        number = int(parts[0])
        return ScriptStep(id=f"paso-{number}", number=number, title=parts[1])

    if len(parts) == 1 and parts[0]:
        slug = re.sub(r"[^a-z0-9]+", "-", parts[0].lower()).strip("-")
        return ScriptStep(id=f"step-{slug}", title=parts[0])

    return None


def parse_script_steps(script_path: Path) -> list[ScriptStep]:
    content = script_path.read_text(encoding="utf-8")
    explicit_steps: list[ScriptStep] = []

    for line in content.splitlines():
        parsed = _parse_annotation(line)
        if parsed and parsed[0] == "step":
            step = _step_from_annotation(parsed[1])
            if step:
                explicit_steps.append(step)

    if explicit_steps:
        return explicit_steps

    steps: list[ScriptStep] = []
    seen_ids: set[str] = set()

    for title in BANNER_PATTERN.findall(content):
        step = _step_from_title(title)
        if step and step.id not in seen_ids:
            steps.append(step)
            seen_ids.add(step.id)

    for title in STEP_ECHO_PATTERN.findall(content):
        slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
        step_id = f"step-{slug}"
        if step_id in seen_ids:
            continue
        steps.append(ScriptStep(id=step_id, title=title))
        seen_ids.add(step_id)

    for title in STEP_CALL_PATTERN.findall(content):
        slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
        step_id = f"step-{slug}"
        if step_id in seen_ids:
            continue
        steps.append(ScriptStep(id=step_id, title=title))
        seen_ids.add(step_id)

    return steps


def parse_script_info(script_path: Path) -> ScriptInfo:
    info = parse_script_metadata(script_path)
    info.steps = parse_script_steps(script_path)
    return info


def list_scripts() -> list[ScriptInfo]:
    scripts: list[ScriptInfo] = []
    search_roots = [SCRIPTS_DIR, PROJECT_ROOT]

    seen: set[Path] = set()
    for root in search_roots:
        if not root.exists():
            continue
        for script_path in sorted(root.rglob("*.sh")):
            if not script_path.is_file() or script_path in seen:
                continue
            seen.add(script_path)
            scripts.append(parse_script_info(script_path))

    return sorted(scripts, key=lambda item: item.path)


def script_info_to_dict(info: ScriptInfo) -> dict:
    return {
        "path": info.path,
        "name": info.name,
        "description": info.description,
        "args": [
            {
                "name": arg.name,
                "default": arg.default,
                "description": arg.description,
            }
            for arg in info.args
        ],
        "env": [
            {
                "name": env.name,
                "default": env.default,
                "description": env.description,
            }
            for env in info.env
        ],
        "steps": [
            {
                "id": step.id,
                "number": step.number,
                "title": step.title,
            }
            for step in info.steps
        ],
    }


def stop_run(run_id: str) -> bool:
    with _process_lock:
        process = _active_processes.get(run_id)

    if process is None or process.poll() is not None:
        return False

    process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()

    return True


def stream_script(
    script_path: Path,
    options: RunOptions | None = None,
    run_id: str | None = None,
) -> Iterator[dict]:
    options = options or RunOptions()
    run_id = run_id or str(uuid.uuid4())

    cmd = ["bash", str(script_path), *options.args]
    merged_env = {**os.environ, **options.env}
    cwd = str(options.cwd or script_path.parent)

    yield {
        "type": "start",
        "run_id": run_id,
        "command": " ".join(cmd),
        "cwd": cwd,
        "env": list(options.env.keys()),
    }

    process = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
        cwd=cwd,
        env=merged_env,
    )

    with _process_lock:
        _active_processes[run_id] = process

    log_queue: queue.Queue[tuple[str, str] | None] = queue.Queue()

    def enqueue_stream(stream, stream_name: str) -> None:
        assert stream is not None
        for line in iter(stream.readline, ""):
            log_queue.put((stream_name, line))
        stream.close()
        log_queue.put(None)

    threads = []
    for stream, name in ((process.stdout, "stdout"), (process.stderr, "stderr")):
        thread = threading.Thread(
            target=enqueue_stream,
            args=(stream, name),
            daemon=True,
        )
        thread.start()
        threads.append(thread)

    try:
        active_threads = len(threads)
        while active_threads > 0 or not log_queue.empty():
            try:
                item = log_queue.get(timeout=0.1)
            except queue.Empty:
                continue

            if item is None:
                active_threads -= 1
                continue

            stream_name, line = item
            yield {"type": "log", "stream": stream_name, "line": line}

    except KeyboardInterrupt:
        process.terminate()
        process.wait()
        yield {"type": "error", "message": "Interrupted"}
        return
    finally:
        with _process_lock:
            _active_processes.pop(run_id, None)

    for thread in threads:
        thread.join(timeout=1)

    if process.returncode is None:
        process.wait()

    if process.returncode == -15 or process.returncode == -9:
        yield {"type": "done", "exit_code": process.returncode, "status": "stopped"}
    else:
        yield {"type": "done", "exit_code": process.returncode, "status": "completed"}


def run_script(script_path: Path, *script_args: str, **script_env: str) -> int:
    options = RunOptions(args=list(script_args), env=script_env)
    exit_code = 0
    for event in stream_script(script_path, options):
        if event["type"] == "start":
            print(f"Running: {event['command']}\n", flush=True)
        elif event["type"] == "log":
            print(event["line"], end="", flush=True)
        elif event["type"] == "error":
            print(f"\n{event['message']}", file=sys.stderr)
            return 130
        elif event["type"] == "done":
            exit_code = event["exit_code"]
    return exit_code


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Run a shell script and show logs on the console as they arrive."
    )
    parser.add_argument("script", type=Path, help="Path to the .sh file")
    parser.add_argument(
        "args",
        nargs="*",
        help="Optional arguments forwarded to the shell script",
    )
    parsed = parser.parse_args()

    try:
        script_path = resolve_script(parsed.script)
    except (FileNotFoundError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)

    sys.exit(run_script(script_path, *parsed.args))


if __name__ == "__main__":
    main()
