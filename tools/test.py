#!/usr/bin/env python3
"""Exercise the shipped scripts using isolated user data and the headless engine."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

from prepare import ROOT, prepare

TESTS = {p.stem: p for p in sorted((ROOT / "tests").glob("*.gd"))}


def run(test):
    with tempfile.TemporaryDirectory(prefix="qa.") as folder:
        env = dict(os.environ, SYNCRO_GARAGE_TEST=Path(folder).as_posix() + "/",
                   XDG_DATA_HOME=folder, HOME=folder, APPDATA=folder)
        result = subprocess.run(
            [env.get("GODOT", "godot"), "--headless", "--path", ROOT / "game",
             "--script", TESTS[test], "--", "--test"],
            env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=480)
        print(result.stdout, flush=True)
        return not result.returncode and not any(s in result.stdout for s in ("ERROR:", "FAIL "))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suites", nargs="*", help="Default is all of " + ", ".join(TESTS))
    args = parser.parse_args()
    if set(args.suites) - TESTS.keys():
        parser.error("Unknown suite. Choose from " + ", ".join(TESTS))
    prepare()
    failed = []
    for name in args.suites or TESTS:
        print(f"Running {name}", flush=True)
        if not run(name):
            failed.append(name)
    if failed:
        raise SystemExit("Failed suites: " + ", ".join(failed))
