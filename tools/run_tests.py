#!/usr/bin/env python3
"""Run Godot SceneTree test scripts in isolated processes."""

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

def group_regression_tests(root: Path) -> set[str]:
    return regression_tests(root, "group")


def regression_tests(root: Path, suite: str) -> set[str]:
    if suite == "campaign_editor":
        shared_adventure = ("test_adventure_shop_", "test_adventure_hire_", "test_adventure_hiring.",
                            "test_adventure_rehiring.", "test_adventure_launch.", "test_adventure_generation_pipeline.",
                            "test_adventure_generation_worker.", "test_adventure_multiple_cycles.")
        return {path.name for path in discover(root, "")
                if not path.name.startswith("test_adventure_") or path.name.startswith(shared_adventure)}
    manifest = root / "tests" / f"{suite}_suite.txt"
    return {line.strip() for line in manifest.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.lstrip().startswith("#")}


ERROR_PATTERN = re.compile(r"(?im)^\s*(?:SCRIPT ERROR:|ERROR:|Assertion failed:|ASSERTION FAILED:)")


def discover(root: Path, pattern: str) -> list[Path]:
    return sorted(path for path in (root / "tests").rglob("test_*.gd")
                  if pattern.lower() in path.name.lower())


def _run_process(command: list[str], root: Path, environment: dict[str, str],
                 timeout: float, log_path: Path) -> tuple[str, str]:
    deadline = time.monotonic() + timeout
    with log_path.open("wb") as writer, log_path.open("rb") as reader:
        with subprocess.Popen(command, cwd=root, env=environment, stdout=writer,
                              stderr=subprocess.STDOUT) as process:
            output = bytearray()
            status = "PASS"
            while True:
                chunk = reader.read()
                if chunk:
                    output.extend(chunk)
                if chunk and ERROR_PATTERN.search(output.decode("utf-8", errors="replace")):
                    status = "FAIL"
                    break
                if process.poll() is not None:
                    break
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    status = "TIMEOUT"
                    break
                time.sleep(min(0.1, remaining))
            stopped_after_error = status == "FAIL" and process.poll() is None
            if process.poll() is None:
                process.kill()
            returncode = process.wait()
            output.extend(reader.read())
    text = output.decode("utf-8", errors="replace")
    if ERROR_PATTERN.search(text):
        status = "FAIL"
    if status == "TIMEOUT":
        text = f"Exceeded {timeout:g}s timeout\n{text}"
    elif stopped_after_error:
        text += "\nProcess stopped after reported error"
    elif returncode != 0:
        status = "FAIL"
        text += f"\nExit code: {returncode}"
    return status, text


def run_test(godot: str, root: Path, path: Path, timeout: float, user_args: list[str] | None = None) -> tuple[str, float, str]:
    relative = path.relative_to(root).as_posix()
    command = [godot, "--headless", "--audio-driver", "Dummy", "--path", str(root), "--script", f"res://{relative}"]
    if user_args:
        command.extend(["--", *user_args])
    start = time.monotonic()
    try:
        with tempfile.TemporaryDirectory(prefix="da-test-") as directory:
            environment = dict(os.environ, XDG_DATA_HOME=directory, XDG_CONFIG_HOME=directory,
                               APPDATA=directory, LOCALAPPDATA=directory, HOME=directory)
            status, output = _run_process(command, root, environment, timeout, Path(directory) / "test-output.log")
    except OSError as exc:
        status = "ERROR"
        output = str(exc)
    return status, time.monotonic() - start, output


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run all Godot tests in separate headless processes")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"),
                        help="Godot executable (or GODOT_BIN environment variable)")
    parser.add_argument("--timeout", type=float, default=None,
                        help="Timeout per test in seconds (default: 60; longer for recovery, generation and acceptance matrices)")
    parser.add_argument("--workers", type=int, default=1, help="Number of isolated Godot processes to run concurrently")
    parser.add_argument("--filter", default="", help="Part of test filename")
    parser.add_argument("--population-only", action="store_true", help="Run only geometry and monster layers in adventure generation matrix tests")
    parser.add_argument("--verbose", action="store_true", help="Show successful test output")
    parser.add_argument("--list", action="store_true", help="List selected tests without running them")
    parser.add_argument("--suite", choices=("all", "group", "durability", "generation", "saves", "economy", "background_generation", "campaign_editor", "adventure_acceptance"), default="all",
                        help="Select all tests or a regression suite")
    parser.add_argument("--check-order", action="store_true", help="Run again in reverse order")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1],
                        help="Godot project root")
    args = parser.parse_args(argv)
    root = args.project.resolve()
    if args.workers < 1:
        parser.error("--workers must be positive")
    if args.check_order and args.workers != 1:
        parser.error("--check-order requires --workers 1")
    if args.timeout is not None and args.timeout <= 0:
        parser.error("--timeout must be positive")
    if not (root / "project.godot").is_file():
        print(f"Missing project.godot: {root}", file=sys.stderr)
        return 2
    tests = discover(root, args.filter)
    if args.suite != "all":
        selected = regression_tests(root, args.suite)
        available = {test.name for test in discover(root, "")}
        missing = sorted(selected - available)
        if missing:
            print("Missing regression tests: " + ", ".join(missing), file=sys.stderr)
            return 2
        tests = [test for test in tests if test.name in selected]
    if not tests:
        print("No matching tests found", file=sys.stderr)
        return 2
    if args.list:
        for path in tests:
            print(path.relative_to(root).as_posix())
        print(f"Selected {len(tests)} tests")
        return 0
    godot = shutil.which(args.godot) or (str(Path(args.godot).resolve()) if Path(args.godot).is_file() else None)
    if godot is None:
        print(f"Godot executable not found: {args.godot}", file=sys.stderr)
        return 2
    results: list[tuple[str, str, float, str]] = []
    runs = (tests, list(reversed(tests))) if args.check_order else (tests,)
    for pass_index, batch in enumerate(runs, start=1):
        if len(runs) > 1:
            print(f"\nRun {pass_index}/{len(runs)} ({'forward' if pass_index == 1 else 'reverse'})", flush=True)
        def execute(path: Path) -> tuple[str, str, float, str]:
            default_timeout = (1800.0 if path.name.startswith("test_adventure_generation_matrix_") else
                               600.0 if path.name.startswith(("test_adventure_background_", "test_adventure_profile_matrix_", "test_dungeon_trap_acceptance_")) or path.name == "test_dungeon_population_acceptance.gd" else
                               180.0 if path.name in ("test_progress_atomic_recovery.gd", "test_progress_crash_events.gd", "test_adventure_multiple_cycles.gd", "test_adventure_final_acceptance.gd", "test_adventure_hire_acceptance.gd", "test_dungeon_generation_density.gd", "test_battle_figure_layout.gd", "test_battle_fixed_formation.gd") else 60.0)
            timeout = args.timeout if args.timeout is not None else default_timeout
            user_args = ["--population-only"] if args.population_only and path.name.startswith("test_adventure_generation_matrix_") else []
            status, duration, output = run_test(godot, root, path, timeout, user_args)
            return path.relative_to(root).as_posix(), status, duration, output

        def report(result: tuple[str, str, float, str]) -> None:
            name, status, duration, output = result
            results.append(result)
            print(f"[{status:7}] {name} ({duration:.2f}s)", flush=True)
            if args.verbose and status == "PASS":
                print(output.rstrip(), flush=True)
            elif status != "PASS":
                for line in output.rstrip().splitlines()[-25:]:
                    print(f"    {line}", flush=True)

        if args.workers == 1:
            for path in batch:
                report(execute(path))
        else:
            with ThreadPoolExecutor(max_workers=args.workers) as executor:
                futures = [executor.submit(execute, path) for path in batch]
                for future in as_completed(futures):
                    report(future.result())
    passed = sum(status == "PASS" for _, status, _, _ in results)
    failed = len(results) - passed
    print(f"\nResult: {passed} passed, {failed} failed, {len(results)} runs", flush=True)
    if args.check_order:
        first = {name: status for name, status, _, _ in results[:len(tests)]}
        second = {name: status for name, status, _, _ in results[len(tests):]}
        differing = [name for name in first if first[name] != second[name]]
        if differing:
            print("Order-dependent results: " + ", ".join(differing), flush=True)
            return 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
