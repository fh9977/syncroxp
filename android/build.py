#!/usr/bin/env python3
"""Package a staged Godot 4.5.1 game with the Syncro XP 1.34 Android runtime."""
import argparse
import hashlib
import os
from pathlib import Path
import secrets
import shutil
import struct
import subprocess
import tempfile
from zipfile import ZipFile, ZipInfo, ZIP_STORED

HERE = Path(__file__).resolve().parent
RUNTIME = Path(os.environ.get("SYNCROXP_APK", HERE / "The-Syncro-Experience-1.34.apk")).resolve()
RUNTIME_SHA256 = "f1df78d00255fb45f1003c6198ea9719765a1898373907bc1882cbdd71f191b0"
INDEX = "assets.sparsepck"
KEYS = Path(os.environ.get("SYNCROXP_SIGNING_DIR", HERE / ".local-signing")).resolve()
ALIAS = "syncroxp-local"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def tool(name):
    directory = os.environ.get("ANDROID_BUILD_TOOLS") if name != "keytool" else None
    path = shutil.which(name, path=directory)
    require(path, f"Missing {name}. Check the JDK and Android SDK Build Tools paths.")
    return path


def signing_key():
    """Keep a stable development signer across local builds. Never embed the key."""
    store = KEYS / "debug.p12"
    password = KEYS / "debug.pass"
    if store.exists() or password.exists():
        require(store.is_file() and password.is_file(), f"Incomplete signing pair in {KEYS}")
        return store, password

    KEYS.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Create the password exclusively. A concurrent invocation must not replace it.
    with password.open("x", encoding="ascii") as out:
        out.write(secrets.token_hex(32) + "\n")
    subprocess.run([
        tool("keytool"), "-genkeypair", "-alias", ALIAS,
        "-keystore", store, "-storetype", "PKCS12", "-storepass:file", password,
        "-keyalg", "RSA", "-keysize", "3072", "-validity", "10000",
        "-dname", "CN=Syncro XP local development",
    ], check=True)
    print(f"Created a local development signing key in {KEYS}. Keep this directory private.")
    return store, password


def game_files(root):
    require(root.is_dir(), f"Missing staged assets directory {root}")
    files = {}
    for path in sorted(root.rglob("*")):
        name = path.relative_to(root).as_posix()
        require(not path.is_symlink(), f"Refusing to package a symbolic link: {name}")
        if not path.is_file() or name in (INDEX, "_cl_") or name.startswith("dexopt/"):
            continue
        require(not {".git", ".local-signing", ".env"}.intersection(path.parts)
                and path.suffix.lower() not in {".p12", ".keystore", ".jks", ".pass", ".apk"},
                f"Unexpected private or build file in stage: {name}")
        files[name] = path
    require("project.binary" in files and files["project.binary"].read_bytes().startswith(b"ECFG"),
            "Expected Godot project.binary. Run tools/stage.py first.")
    for scene in ("Pass.tscn", "Werk17.tscn"):
        require(scene in files or scene + ".remap" in files, f"Missing scene {scene}")
    return files


def sparse_index(entries):
    # Godot PCK v3, engine 4.5.1, relative file base + sparse (flags 2 | 4).
    # Loose files have offset zero. Godot uses MD5 only as an asset checksum.
    header = struct.pack("<4s5IQQ64x", b"GDPC", 3, 4, 5, 1, 6, 0, 104)
    data = bytearray(header + struct.pack("<I", len(entries)))
    for name, (size, checksum) in entries.items():
        encoded = name.encode("utf-8")
        encoded += b"\0" * (-len(encoded) % 4)
        data.extend(struct.pack("<I", len(encoded)) + encoded)
        data.extend(struct.pack("<QQ16sI", 0, size, checksum, 0))
    return data


def fingerprint(data):
    return len(data), hashlib.md5(data, usedforsecurity=False).digest()


def runtime_names(base):
    """Keep the Android launcher, startup arguments and dex profiles only."""
    for name in base.namelist():
        if name.startswith("assets/") and not (name == "assets/_cl_" or name.startswith("assets/dexopt/")):
            continue
        if name.startswith("META-INF/") and name.upper().endswith((".MF", ".SF", ".RSA", ".DSA", ".EC")):
            continue
        yield name


def package(files, raw):
    require(hashlib.sha256(RUNTIME.read_bytes()).hexdigest() == RUNTIME_SHA256,
            "The Android runtime is missing or has changed.")
    entries = {}
    with ZipFile(RUNTIME) as base, ZipFile(raw, "w", allowZip64=False) as out:
        for name in runtime_names(base):
            item = base.getinfo(name)
            out.writestr(ZipInfo(item.filename), base.read(item), compress_type=item.compress_type)
        for name, path in files.items():
            data = path.read_bytes()
            entries[name] = fingerprint(data)
            out.writestr("assets/" + name, data, compress_type=ZIP_STORED)
        out.writestr("assets/" + INDEX, sparse_index(entries), compress_type=ZIP_STORED)
    return entries


def verify(signed, entries):
    subprocess.run([tool("zipalign"), "-c", "-P", "16", "4", signed], check=True)
    result = subprocess.check_output([tool("apksigner"), "verify", "--verbose", signed], text=True)
    for scheme in ("v2", "v3"):
        require(any(line.startswith("Verified using " + scheme + " scheme") and line.endswith("true")
                    for line in result.splitlines()), f"Missing {scheme} signature")
    info = subprocess.check_output([tool("aapt2"), "dump", "badging", signed], encoding="utf-8")
    for field in ("name='uk.syncro.simulator.vanpair'", "versionCode='37'", "versionName='1.34.0'",
                  "application-label:'The Syncro Experience'", "native-code: 'arm64-v8a'"):
        require(field in info, f"Unexpected Android metadata. Expected {field}")
    with ZipFile(RUNTIME) as base, ZipFile(signed) as apk:
        expected = set(runtime_names(base)) | {"assets/" + INDEX} | {"assets/" + n for n in entries}
        require(len(apk.namelist()) == len(expected) and set(apk.namelist()) == expected,
                "Unexpected APK entries")
        for name in runtime_names(base):
            require(apk.read(name) == base.read(name), f"Changed runtime file {name}")
        require(apk.read("assets/" + INDEX) == sparse_index(entries), "Changed resource index")
        for name, expected_sum in entries.items():
            require(fingerprint(apk.read("assets/" + name)) == expected_sum, f"Changed asset {name}")
    print(f"Verified alignment, v2/v3 signatures, Android metadata and {len(entries)} game resources.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    stage, output = args.stage.resolve(), args.output.resolve()
    require(output.suffix.lower() == ".apk" and not output.is_relative_to(stage),
            "Choose an output .apk outside the staged directory.")
    require(not KEYS.is_relative_to(stage), "Do not store the signing key in the staged directory.")
    for name in ("zipalign", "apksigner", "aapt2", "keytool"):
        tool(name)
    require(RUNTIME.is_file(), "Set SYNCROXP_APK to your local original 1.34 APK.")
    require(output != RUNTIME, "Choose a different output file from the original APK.")
    files = game_files(stage)
    output.parent.mkdir(parents=True, exist_ok=True)
    old_mask = os.umask(0o077)
    try:
        store, password = signing_key()
    finally:
        os.umask(old_mask)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        raw, aligned, signed = [Path(tmp) / name for name in ("raw.apk", "aligned.apk", "signed.apk")]
        entries = package(files, raw)
        subprocess.run([tool("zipalign"), "-P", "16", "4", raw, aligned], check=True)
        subprocess.run([
            tool("apksigner"), "sign", "--ks", store, "--ks-key-alias", ALIAS,
            "--ks-pass", "file:" + str(password), "--v1-signing-enabled", "false",
            "--v2-signing-enabled", "true", "--v3-signing-enabled", "true",
            "--v4-signing-enabled", "false", "--out", signed, aligned,
        ], check=True)
        verify(signed, entries)
        signed.replace(output)
    print(f"{output} ({output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        raise SystemExit(f"Build failed: {exc}") from exc
