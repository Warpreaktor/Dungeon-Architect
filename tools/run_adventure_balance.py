#!/usr/bin/env python3
"""Run independent expedition simulations and save reproducible JSONL results."""

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
from itertools import product
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from run_tests import ERROR_PATTERN

ROOT = Path(__file__).resolve().parents[1]
POLICIES = ("reckless", "normal", "expert", "survivor")


def as_text(value):
    return value.decode(errors="replace") if isinstance(value, bytes) else value or ""


def simulate(godot, job, timeout):
    seed, difficulty, hero, policy, raids, probe = job
    identity = dict(seed=str(seed), difficulty=difficulty, hero=hero, policy=policy,
                    mode="probe" if probe else "expedition", start_raid=probe or 1)
    command = [godot, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT),
               "--script", "res://tools/adventure_balance_sim.gd", "--",
               str(seed), difficulty, hero, policy, str(1 if probe else raids)]
    if probe:
        command.append(str(probe))
    output, error = "", ""
    try:
        with tempfile.TemporaryDirectory(prefix="da-balance-") as directory:
            env = dict(os.environ, HOME=directory, XDG_DATA_HOME=directory,
                       XDG_CONFIG_HOME=directory, APPDATA=directory, LOCALAPPDATA=directory)
            result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True,
                                    text=True, errors="replace", timeout=timeout)
        output = result.stdout
        if result.returncode or ERROR_PATTERN.search(output + "\n" + result.stderr):
            error = f"exit={result.returncode}: " + (output + result.stderr)[-3000:]
    except subprocess.TimeoutExpired as exc:
        output, error = as_text(exc.stdout), f"timeout after {timeout:g}s"
    except OSError as exc:
        error = str(exc)
    rows = []
    for line in output.splitlines():
        if line.startswith("BALANCE "):
            try:
                rows.append(json.loads(line[8:]))
            except json.JSONDecodeError:
                error = error or "invalid JSON output"
    if not rows or rows[-1].get("type") != "summary":
        error = error or "missing summary"
    if error:
        rows.append(dict(identity, type="runner_error", error=error))
    return rows


def fingerprint():
    digest = hashlib.sha256()
    paths = [*ROOT.glob("data/**/*.tres"), *ROOT.glob("heroes/**/*.tres"),
             *ROOT.glob("monsters/**/*.tres"), *ROOT.glob("items/**/*.tres"), *ROOT.glob("abilities/**/*.tres"),
             *ROOT.glob("scripts/**/*.gd"), Path(__file__), ROOT / "tools/adventure_balance_sim.gd"]
    for path in sorted(set(paths)):
        digest.update(path.relative_to(ROOT).as_posix().encode())
        digest.update(path.read_bytes())
    return digest.hexdigest()


def main():
    difficulties = sorted(p.stem for p in (ROOT / "data/adventure/difficulties").glob("*.tres"))
    heroes = sorted(p.stem for p in (ROOT / "heroes").glob("*.tres"))
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--seeds", nargs="+", type=int, default=[42])
    parser.add_argument("--difficulties", nargs="+", choices=difficulties, default=difficulties)
    parser.add_argument("--heroes", nargs="+", choices=heroes, default=heroes)
    parser.add_argument("--strategies", nargs="+", choices=POLICIES, default=list(POLICIES))
    parser.add_argument("--max-raids", type=int, default=8)
    parser.add_argument("--probe-raids", nargs="+", type=int, help="Independent tier probes, not completed expeditions")
    parser.add_argument("--workers", type=int, default=1)
    parser.add_argument("--timeout", type=float, default=1800, help="Seconds per scenario")
    parser.add_argument("--output", type=Path, default=Path("balance.jsonl"))
    args = parser.parse_args()
    if min(args.max_raids, args.workers, args.timeout, *(args.probe_raids or [1])) <= 0:
        parser.error("limits must be positive")
    godot = shutil.which(args.godot) or (str(Path(args.godot).resolve()) if Path(args.godot).is_file() else None)
    if godot is None:
        parser.error("Godot executable not found")
    jobs = list(product(args.seeds, args.difficulties, args.heroes, args.strategies,
                        [args.max_raids], args.probe_raids or [None]))
    counts = Counter()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8") as report, ThreadPoolExecutor(max_workers=args.workers) as pool:
        def write(row):
            report.write(json.dumps(row, ensure_ascii=False, sort_keys=True) + "\n")
        write(dict(type="metadata", fingerprint=fingerprint(), scenarios=len(jobs),
                   godot=subprocess.check_output([godot, "--version"], text=True).strip()))
        report.flush()
        for index, (job, rows) in enumerate(zip(jobs, pool.map(lambda j: simulate(godot, j, args.timeout), jobs)), 1):
            for row in rows:
                write(row)
            report.flush()
            last = rows[-1]
            status = "runner_error" if last["type"] == "runner_error" else last["outcome"]
            counts[status] += 1
            print(f"[{index}/{len(jobs)}] {job}: {status}, completed={last.get('completed', '-')}", flush=True)
    print(dict(counts), args.output)
    return int(any(status not in ("limit", "defeat") for status in counts))


if __name__ == "__main__":
    raise SystemExit(main())
