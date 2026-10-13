#!/usr/bin/env python3
"""TC-SYS-010: replay the same scenarios and seeded histories through the Swift and Kotlin reducers
and require byte-identical canonical traces (compared through per-scenario / per-seed FNV-1a digests).

Usage: python3 tools/compare_replay.py            (runs both test suites first)
       python3 tools/compare_replay.py --no-run   (compares existing outputs)
Exit code 0 only when complete, passing results match. --no-run reuses Kotlin outputs only.
"""
import glob
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SWIFT_PKG = os.path.join(ROOT, "ios", "ReelDimCore")
ANDROID = os.path.join(ROOT, "android")
KOTLIN_OUT = os.path.join(ANDROID, "core", "build", "replay")


def swift(*args):
    return subprocess.run(
        ["swift", "run", "-c", "release", "--package-path", SWIFT_PKG, "reeldim-replay", *args],
        capture_output=True, text=True,
        check=True,
    ).stdout


def validate_output(name, text, scenario_ids=None):
    """Matching empty, truncated or failing outputs are not conformance evidence."""
    lines = text.strip().splitlines()
    if not lines:
        return False
    if name == "scenarios":
        rows = [re.fullmatch(r"SCENARIO (\S+) PASS [0-9a-f]{16}", line) for line in lines[:-1]]
        if not rows or not all(rows):
            return False
        ids = [row[1] for row in rows]
        return (len(ids) == len(set(ids)) and lines[-1] == f"TOTAL {len(ids)} FAILED 0"
                and (scenario_ids is None or set(ids) == set(scenario_ids)))
    summary = re.fullmatch(r"FUZZ histories=10000 reducerSteps=(\d+) violations=0 digest=[0-9a-f]{16}", lines[-1])
    rows = [re.fullmatch(r"SEED (\d+) [0-9a-f]{16} (\d+)", line) for line in lines[:10000]]
    return (summary is not None and len(rows) == 10000 and all(rows)
            and [int(row[1]) for row in rows] == list(range(1, 10001))
            and sum(int(row[2]) for row in rows) == int(summary[1]) > 0
            and all(re.fullmatch(r"TRANSITION \S+ \d+", line) for line in lines[10000:-1]))


def main():
    if "--no-run" not in sys.argv:
        for filename in ("scenarios.txt", "fuzz.txt"):
            try:
                os.remove(os.path.join(KOTLIN_OUT, filename))
            except FileNotFoundError:
                pass
        subprocess.run(["./gradlew", "--no-daemon", "-q", ":core:test", "--rerun-tasks"], cwd=ANDROID, check=True)
    scenario_ids = []
    for filename in glob.glob(os.path.join(ROOT, "contracts", "scenarios", "*.json")):
        with open(filename, encoding="utf-8") as f:
            scenario_ids.extend(s["id"] for s in json.load(f)["scenarios"])
    pairs = [
        ("scenarios", swift("scenarios", os.path.join(ROOT, "contracts", "scenarios")), "scenarios.txt"),
        ("fuzz", swift("fuzz", "1", "10000"), "fuzz.txt"),
    ]
    ok = True
    for name, swift_out, kotlin_file in pairs:
        with open(os.path.join(KOTLIN_OUT, kotlin_file), encoding="utf-8") as f:
            kotlin_out = f.read()
        s_lines, k_lines = swift_out.strip().splitlines(), kotlin_out.strip().splitlines()
        diffs = [(i, a, b) for i, (a, b) in enumerate(zip(s_lines, k_lines)) if a != b]
        if len(s_lines) != len(k_lines):
            diffs.append((-1, f"{len(s_lines)} lines", f"{len(k_lines)} lines"))
        print(f"{name}: swift={len(s_lines)} kotlin={len(k_lines)} lines, mismatches={len(diffs)}")
        print(f"  swift : {s_lines[-1] if s_lines else '-'}")
        print(f"  kotlin: {k_lines[-1] if k_lines else '-'}")
        for i, a, b in diffs[:10]:
            print(f"  line {i}:\n    swift : {a}\n    kotlin: {b}")
        valid = (validate_output(name, swift_out, scenario_ids)
                 and validate_output(name, kotlin_out, scenario_ids))
        if not valid:
            print(f"  {name}: missing, incomplete or failing evidence")
        ok = ok and not diffs and valid
    print("CROSS_PLATFORM_REPLAY", "MATCH" if ok else "MISMATCH")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"CROSS_PLATFORM_REPLAY ERROR: {error}", file=sys.stderr)
        sys.exit(1)
