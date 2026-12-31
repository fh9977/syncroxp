#!/usr/bin/env python3
"""Prepare the native Android runtime's loose Godot resource directory."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from prepare import ROOT, prepare

GAME = ROOT / "game"
BUILD = ROOT / "build"
GODOT = os.environ.get("GODOT", "godot")
RESOURCE_TYPES = {
    ".gd", ".tscn", ".scn", ".res", ".import", ".ctex", ".sample", ".fontdata",
    ".bin", ".gdshader", ".gdshaderinc", ".png", ".txt"
}


def stage():
    prepare()
    version = subprocess.check_output([GODOT, "--version"], text=True).strip()
    if not version.startswith("4.5.1."):
        raise SystemExit(f"Use Godot 4.5.1 for this Android template. Found {version}.")
    BUILD.mkdir(exist_ok=True)
    output = BUILD / "assets"
    with tempfile.TemporaryDirectory(dir=BUILD) as work:
        stage = Path(work) / "assets"
        stage.mkdir()
        for path in sorted(GAME.rglob("*")):
            rel = path.relative_to(GAME)
            if any(s.startswith(".") for s in rel.parts) or path.is_symlink():
                continue
            if not path.is_file() or path.suffix not in RESOURCE_TYPES:
                continue
            if rel.as_posix() in ("splash.png.import", "icon.png.import"):
                continue
            target = stage / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
        subprocess.run([GODOT, "--headless", "--path", GAME, "--script",
                        ROOT / "tools/settings.gd", "--", (stage / "project.binary").as_posix()],
                       check=True, timeout=60)
        if not (stage / "project.binary").is_file():
            raise SystemExit("Godot did not write project.binary")
        if output.exists():
            output.rename(Path(work) / "previous")
        stage.rename(output)
    print(f"Prepared {output}")


if __name__ == "__main__":
    stage()
