#!/usr/bin/env python3
"""Restore the large binary resources from the Git checkout, entirely offline."""
import hashlib
import json
from pathlib import Path
import tempfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"


def verify(path, metadata):
    if path.stat().st_size != metadata["bytes"]:
        return False
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1048576), b""):
            digest.update(chunk)
    return digest.hexdigest() == metadata["sha256"]


def prepare():
    manifest = json.loads((ASSETS / "manifest.json").read_text(encoding="utf-8"))
    for name, metadata in manifest.items():
        dest = (ROOT / name).resolve()
        if not dest.is_relative_to(ROOT) or dest == ROOT:
            raise ValueError(f"Invalid destination {name}")
        if dest.exists():
            if not verify(dest, metadata):
                raise SystemExit(f"{name} differs from the original. Move it aside before restoring.")
            print(f"Verified {name}")
            continue
        dest.parent.mkdir(parents=True, exist_ok=True)
        if metadata["codec"] not in ("deflate", "raw"):
            raise ValueError("Unknown compression")
        decoder = zlib.decompressobj() if metadata["codec"] == "deflate" else None
        with tempfile.TemporaryDirectory(dir=dest.parent) as temp:
            restored = Path(temp) / "data"
            with restored.open("wb") as out:
                for part in metadata["parts"]:
                    if Path(part).name != part:
                        raise ValueError(f"Invalid asset name {part}")
                    with (ASSETS / part).open("rb") as src:
                        for chunk in iter(lambda: src.read(1048576), b""):
                            out.write(decoder.decompress(chunk) if decoder else chunk)
                if decoder:
                    out.write(decoder.flush())
                    if not decoder.eof or decoder.unused_data:
                        raise ValueError(f"Invalid compressed stream for {name}")
            if not verify(restored, metadata):
                raise ValueError(f"Checksum mismatch for {name}")
            restored.replace(dest)
        print(f"Restored {name}")


if __name__ == "__main__":
    prepare()
