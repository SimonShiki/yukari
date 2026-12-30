#!/usr/bin/env python3
"""Fetch, manifest, and install patched Flutter Linux engine libraries."""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

DEFAULT_MANIFEST_URL = (
    "https://github.com/SimonShiki/yukari/releases/download/"
    "flutter-linux-engine/linux-engine.json"
)
REPO_ROOT = Path(__file__).resolve().parents[1]
PATCHES_DIR = REPO_ROOT / "tool" / "flutter_patches"
CACHE_ROOT = REPO_ROOT / ".dart_tool" / "yukari_linux_engine"
LIB_NAME = "libflutter_linux_gtk.so"
VALID_MODES = ("debug", "profile", "release")
ENGINE_SHA_RE = re.compile(r"^[0-9a-f]{40}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
ASSET_KEY_RE = re.compile(r"^linux-(x64|arm64)-(debug|profile|release)$")
ASSET_FILE_RE = re.compile(
    r"^flutter-(linux-(?:x64|arm64)-(?:debug|profile|release))-libflutter_linux_gtk\.so\.gz$"
)
ARCH_MAP = {
    "x86_64": "x64",
    "amd64": "x64",
    "x64": "x64",
    "linux-x64": "x64",
    "aarch64": "arm64",
    "arm64": "arm64",
    "linux-arm64": "arm64",
}


def normalize_arch(raw: str | None = None) -> str:
    value = (raw if raw is not None else platform.machine()).strip().lower()
    if value not in ARCH_MAP:
        raise ValueError(f"Unsupported Linux architecture: {value!r}")
    return ARCH_MAP[value]


def compute_patches_sha256(patches_dir: Path) -> str:
    patches = sorted(p for p in patches_dir.glob("*.patch") if p.is_file())
    if not patches:
        raise RuntimeError(f"No .patch files found in {patches_dir}")
    digest = hashlib.sha256()
    for patch in patches:
        digest.update(patch.name.encode("utf-8") + b"\0" + patch.read_bytes())
    return digest.hexdigest()


def _read_engine_from_root(root: Path) -> str:
    for rel in ("bin/cache/engine.stamp", "bin/internal/engine.version"):
        candidate = root / rel
        if candidate.is_file():
            return candidate.read_text(encoding="utf-8").strip()
    raise ValueError(f"No engine version file found under {root}")


def read_engine_version(flutter_root: Path | None = None) -> str:
    root = flutter_root or (Path(r) if (r := os.environ.get("FLUTTER_ROOT", "").strip()) else None)
    if root is not None:
        version = _read_engine_from_root(root)
    else:
        data = json.loads(subprocess.check_output(["flutter", "--version", "--machine"], text=True))
        version = str(data.get("engineRevision", "")).strip()
    if not ENGINE_SHA_RE.match(version):
        raise ValueError(f"Invalid Flutter engine version: {version!r}")
    return version


def cache_library_path(
    cache_root: Path, engine_version: str, patches_sha256: str, arch: str, mode: str
) -> Path:
    return cache_root / engine_version / patches_sha256 / arch / mode / LIB_NAME


def _is_safe_asset_file(name: object) -> bool:
    return (
        isinstance(name, str)
        and name not in ("", ".", "..")
        and "/" not in name
        and "\\" not in name
        and Path(name).name == name
    )


def _sha256_gzip(path: Path) -> str:
    digest = hashlib.sha256()
    with gzip.open(path, "rb") as fh:
        while chunk := fh.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()


def _atomic_write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, suffix=".tmp")
    tmp = Path(tmp_name)
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def _fetch_one(url: str, expected_sha256: str, lib_path: Path) -> None:
    lib_path.parent.mkdir(parents=True, exist_ok=True)
    fd_gz, gz_name = tempfile.mkstemp(dir=lib_path.parent, suffix=".download")
    fd_so, so_name = tempfile.mkstemp(dir=lib_path.parent, suffix=".so.tmp")
    os.close(fd_gz)
    os.close(fd_so)
    tmp_gz, tmp_so = Path(gz_name), Path(so_name)
    try:
        with urllib.request.urlopen(url, timeout=60) as resp, tmp_gz.open("wb") as out:
            shutil.copyfileobj(resp, out)
        digest = hashlib.sha256()
        with gzip.open(tmp_gz, "rb") as src, tmp_so.open("wb") as out:
            while chunk := src.read(1024 * 1024):
                digest.update(chunk)
                out.write(chunk)
        got = digest.hexdigest()
        if got != expected_sha256:
            raise RuntimeError(f"SHA-256 mismatch for {url}: expected {expected_sha256}, got {got}")
        os.chmod(tmp_so, 0o755)
        os.replace(tmp_so, lib_path)
    finally:
        tmp_gz.unlink(missing_ok=True)
        tmp_so.unlink(missing_ok=True)


def resolve_flutter_engine_version(flutter_version: str = "") -> str:
    version = flutter_version.strip()
    if not version:
        action = (REPO_ROOT / ".github/actions/setup-flutter/action.yml").read_text(encoding="utf-8")
        match = re.search(r"^\s*flutter-version:\s*(\S+)\s*$", action, re.MULTILINE)
        if not match:
            raise ValueError("Could not find flutter-version in setup-flutter/action.yml")
        version = match.group(1)
    url = f"https://raw.githubusercontent.com/flutter/flutter/{version}/bin/internal/engine.version"
    with urllib.request.urlopen(url, timeout=30) as resp:
        engine_version = resp.read().decode("utf-8").strip()
    if not ENGINE_SHA_RE.match(engine_version):
        raise ValueError(f"Invalid engine.version for Flutter {version}: {engine_version!r}")
    return engine_version


def cmd_manifest(args: argparse.Namespace) -> int:
    engine_version = args.engine_version or resolve_flutter_engine_version(args.flutter_version)
    if not ENGINE_SHA_RE.match(engine_version):
        raise ValueError(f"Invalid engine_version: {engine_version!r}")
    specs = list(args.specs)
    if args.assets_dir:
        found = [
            f"{m.group(1)}={p}"
            for p in sorted(Path(args.assets_dir).glob("*.so.gz"))
            if (m := ASSET_FILE_RE.match(p.name))
        ]
        if not found:
            raise ValueError(f"No matching .so.gz assets found in {args.assets_dir}")
        specs.extend(found)
    if not specs:
        raise ValueError("At least one asset is required")
    assets: dict[str, dict[str, str]] = {}
    for spec in specs:
        key, raw_path = spec.split("=", 1)
        if not ASSET_KEY_RE.match(key):
            raise ValueError(f"Invalid asset key: {key!r}")
        path = Path(raw_path)
        if not _is_safe_asset_file(path.name):
            raise ValueError(f"Unsafe asset filename: {path.name!r}")
        assets[key] = {"file": path.name, "sha256": _sha256_gzip(path)}
    manifest = {
        "engine_version": engine_version,
        "patches_sha256": compute_patches_sha256(Path(args.patches_dir)),
        "assets": assets,
    }
    _atomic_write(
        Path(args.output),
        (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode("utf-8"),
    )
    return 0


def cmd_fetch(args: argparse.Namespace) -> int:
    arch = normalize_arch(args.arch)
    engine_version = read_engine_version(Path(args.flutter_root) if args.flutter_root else None)
    patches_sha = compute_patches_sha256(Path(args.patches_dir))
    modes = VALID_MODES if args.mode == "all" else (args.mode,)
    missing = [
        (mode, p)
        for mode in modes
        if not (p := cache_library_path(Path(args.cache_root), engine_version, patches_sha, arch, mode)).is_file()
    ]
    if not missing:
        print(f"[yukari] Patched Linux engine already cached ({engine_version[:10]}, {arch})")
        return 0
    with urllib.request.urlopen(args.manifest_url, timeout=30) as resp:
        manifest = json.loads(resp.read().decode("utf-8"))
    if manifest.get("engine_version") != engine_version or manifest.get("patches_sha256") != patches_sha:
        raise RuntimeError(
            f"Published Linux engine mismatch "
            f"(engine {str(manifest.get('engine_version', ''))[:10]} vs {engine_version[:10]}, "
            f"patches {str(manifest.get('patches_sha256', ''))[:10]} vs {patches_sha[:10]})"
        )
    assets = manifest["assets"]
    for mode, lib_path in missing:
        key = f"linux-{arch}-{mode}"
        entry = assets[key]
        filename, expected_sha = entry.get("file"), str(entry.get("sha256", ""))
        if not _is_safe_asset_file(filename):
            raise ValueError(f"Unsafe asset filename for {key}: {filename!r}")
        if not SHA256_RE.match(expected_sha):
            raise ValueError(f"Invalid SHA-256 digest for {key}")
        _fetch_one(urllib.parse.urljoin(args.manifest_url, filename), expected_sha, lib_path)
        print(f"[yukari] Cached patched {LIB_NAME} ({key})")
    return 0


def cmd_install(args: argparse.Namespace) -> int:
    arch = normalize_arch(args.arch)
    engine_version = read_engine_version(Path(args.flutter_root) if args.flutter_root else None)
    patches_sha = compute_patches_sha256(Path(args.patches_dir))
    lib_path = cache_library_path(Path(args.cache_root), engine_version, patches_sha, arch, args.mode)
    if not lib_path.is_file():
        print(f"[yukari] Using stock {LIB_NAME}")
        return 0
    dest = Path(args.dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=dest.parent, suffix=".so.tmp")
    os.close(fd)
    tmp = Path(tmp_name)
    try:
        shutil.copyfile(lib_path, tmp)
        os.chmod(tmp, 0o755)
        os.replace(tmp, dest)
    finally:
        tmp.unlink(missing_ok=True)
    print(f"[yukari] Installed patched {LIB_NAME} ({engine_version[:10]}, {arch}, {args.mode})")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    p_manifest = sub.add_parser("manifest")
    p_manifest.add_argument("--engine-version", default=None)
    p_manifest.add_argument("--flutter-version", default="")
    p_manifest.add_argument("--assets-dir", default=None)
    p_manifest.add_argument("--patches-dir", default=str(PATCHES_DIR))
    p_manifest.add_argument("--output", required=True)
    p_manifest.add_argument("specs", nargs="*", metavar="KEY=PATH")
    p_manifest.set_defaults(func=cmd_manifest)

    p_fetch = sub.add_parser("fetch")
    p_fetch.add_argument("--mode", choices=(*VALID_MODES, "all"), default="all")
    p_fetch.add_argument("--arch", default=None)
    p_fetch.add_argument("--flutter-root", default=None)
    p_fetch.add_argument("--manifest-url", default=DEFAULT_MANIFEST_URL)
    p_fetch.add_argument("--patches-dir", default=str(PATCHES_DIR))
    p_fetch.add_argument("--cache-root", default=str(CACHE_ROOT))
    p_fetch.set_defaults(func=cmd_fetch)

    p_install = sub.add_parser("install")
    p_install.add_argument("--flutter-root", default=None)
    p_install.add_argument("--arch", default=None)
    p_install.add_argument("--mode", choices=VALID_MODES, required=True)
    p_install.add_argument("--dest", required=True)
    p_install.add_argument("--patches-dir", default=str(PATCHES_DIR))
    p_install.add_argument("--cache-root", default=str(CACHE_ROOT))
    p_install.set_defaults(func=cmd_install)

    try:
        args = parser.parse_args(argv)
        return args.func(args)
    except Exception as exc:
        print(exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
