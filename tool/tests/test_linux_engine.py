import gzip
import hashlib
import http.server
import json
import stat
import sys
import tempfile
import threading
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import linux_engine as le  # noqa: E402

ENGINE_A = "a" * 40
ENGINE_B = "b" * 40


def _start_server(directory: Path) -> tuple[http.server.ThreadingHTTPServer, str, list[str]]:
    hits: list[str] = []

    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=str(directory), **kwargs)

        def do_GET(self) -> None:  # noqa: N802
            hits.append(self.path)
            super().do_GET()

        def log_message(self, format: str, *args) -> None:  # noqa: A002
            return

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_address[1]}", hits


def _make_flutter_root(root: Path, *, stamp: str | None = None, version: str | None = None) -> Path:
    if stamp is not None:
        p = root / "bin/cache/engine.stamp"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(stamp + "\n", encoding="utf-8")
    if version is not None:
        p = root / "bin/internal/engine.version"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(version + "\n", encoding="utf-8")
    return root


def _write_patches(patches_dir: Path, files: dict[str, bytes]) -> Path:
    patches_dir.mkdir(parents=True, exist_ok=True)
    for name, content in files.items():
        (patches_dir / name).write_bytes(content)
    return patches_dir


class LinuxEngineTest(unittest.TestCase):
    def test_normalize_arch(self) -> None:
        for raw, expected in [
            ("x86_64", "x64"),
            ("amd64", "x64"),
            ("x64", "x64"),
            ("linux-x64", "x64"),
            ("aarch64", "arm64"),
            ("arm64", "arm64"),
            ("linux-arm64", "arm64"),
        ]:
            self.assertEqual(le.normalize_arch(raw), expected)
        with self.assertRaises(ValueError):
            le.normalize_arch("riscv64")

    def test_compute_patches_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            empty = root / "empty"
            empty.mkdir()
            with self.assertRaises(RuntimeError):
                le.compute_patches_sha256(empty)

            d1 = _write_patches(root / "p1", {"02.patch": b"b", "01.patch": b"a"})
            d2 = _write_patches(root / "p2", {"01.patch": b"a", "02.patch": b"b"})
            d3 = _write_patches(root / "p3", {"01.patch": b"a", "02.patch": b"c"})
            self.assertEqual(le.compute_patches_sha256(d1), le.compute_patches_sha256(d2))
            self.assertNotEqual(le.compute_patches_sha256(d1), le.compute_patches_sha256(d3))

    def test_read_engine_version(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.assertEqual(
                le.read_engine_version(_make_flutter_root(root / "s1", stamp=ENGINE_A, version=ENGINE_B)),
                ENGINE_A,
            )
            self.assertEqual(
                le.read_engine_version(_make_flutter_root(root / "s2", version=ENGINE_B)),
                ENGINE_B,
            )
            with self.assertRaises(ValueError):
                le.read_engine_version(_make_flutter_root(root / "s3", stamp="not-a-sha"))

    def test_manifest_fetch_and_install(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            srv_dir = root / "srv"
            srv_dir.mkdir()
            patches = _write_patches(root / "patches", {"01.patch": b"patch"})
            patches_sha = le.compute_patches_sha256(patches)
            sdk = _make_flutter_root(root / "sdk", stamp=ENGINE_A)
            cache = root / "cache"
            payload = b"patched-lib-bytes"
            gz = srv_dir / "flutter-linux-x64-release-libflutter_linux_gtk.so.gz"
            gz.write_bytes(gzip.compress(payload))
            manifest_path = srv_dir / "linux-engine.json"

            # Manifest rejects bad key and bad engine version.
            self.assertNotEqual(le.main([
                "manifest", "--engine-version", ENGINE_A, "--patches-dir", str(patches),
                "--output", str(root / "bad1.json"), f"windows-x64-release={gz}",
            ]), 0)
            self.assertNotEqual(le.main([
                "manifest", "--engine-version", "BAD", "--patches-dir", str(patches),
                "--output", str(root / "bad2.json"), f"linux-x64-release={gz}",
            ]), 0)

            self.assertEqual(le.main([
                "manifest", "--engine-version", ENGINE_A, "--patches-dir", str(patches),
                "--output", str(manifest_path), f"linux-x64-release={gz}",
            ]), 0)
            data = json.loads(manifest_path.read_text(encoding="utf-8"))
            self.assertEqual(data["assets"]["linux-x64-release"]["sha256"], hashlib.sha256(payload).hexdigest())

            # --assets-dir discovers matching .so.gz files automatically.
            assets_manifest = root / "assets-dir-manifest.json"
            self.assertEqual(le.main([
                "manifest", "--engine-version", ENGINE_A, "--patches-dir", str(patches),
                "--assets-dir", str(srv_dir), "--output", str(assets_manifest),
            ]), 0)
            self.assertEqual(
                json.loads(assets_manifest.read_text(encoding="utf-8"))["assets"]["linux-x64-release"]["sha256"],
                hashlib.sha256(payload).hexdigest(),
            )

            server, base_url, hits = _start_server(srv_dir)
            try:
                fetch_args = [
                    "fetch", "--mode", "release", "--arch", "x64",
                    "--flutter-root", str(sdk),
                    "--manifest-url", f"{base_url}/linux-engine.json",
                    "--patches-dir", str(patches),
                    "--cache-root", str(cache),
                ]
                self.assertEqual(le.main(fetch_args), 0)
                cached = le.cache_library_path(cache, ENGINE_A, patches_sha, "x64", "release")
                self.assertEqual(cached.read_bytes(), payload)
                self.assertTrue(stat.S_IMODE(cached.stat().st_mode) & stat.S_IXUSR)
                self.assertEqual(len(hits), 2)

                # Cache hit makes zero HTTP requests.
                self.assertEqual(le.main(fetch_args), 0)
                self.assertEqual(len(hits), 2)

                # Engine mismatch and 404 fail non-zero.
                self.assertNotEqual(le.main([
                    "fetch", "--mode", "release", "--arch", "x64",
                    "--flutter-root", str(_make_flutter_root(root / "sdk_b", stamp=ENGINE_B)),
                    "--manifest-url", f"{base_url}/linux-engine.json",
                    "--patches-dir", str(patches),
                    "--cache-root", str(root / "cache_mismatch"),
                ]), 0)
                self.assertNotEqual(le.main([
                    "fetch", "--mode", "release", "--arch", "x64",
                    "--flutter-root", str(sdk),
                    "--manifest-url", f"{base_url}/missing.json",
                    "--patches-dir", str(patches),
                    "--cache-root", str(root / "cache_404"),
                ]), 0)

                # Checksum mismatch fails closed with no file written.
                gz.write_bytes(gzip.compress(b"tampered"))
                bad_cache = root / "cache_bad"
                self.assertNotEqual(le.main([
                    "fetch", "--mode", "release", "--arch", "x64",
                    "--flutter-root", str(sdk),
                    "--manifest-url", f"{base_url}/linux-engine.json",
                    "--patches-dir", str(patches),
                    "--cache-root", str(bad_cache),
                ]), 0)
                self.assertFalse(le.cache_library_path(bad_cache, ENGINE_A, patches_sha, "x64", "release").exists())
            finally:
                server.shutdown()
                server.server_close()

            # Install: missing cache leaves stock untouched; valid cache overwrites +x.
            dest = root / "bundle/lib/libflutter_linux_gtk.so"
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(b"stock-so")
            self.assertEqual(le.main([
                "install", "--flutter-root", str(sdk), "--arch", "x64", "--mode", "release",
                "--dest", str(dest), "--patches-dir", str(patches), "--cache-root", str(root / "empty_cache"),
            ]), 0)
            self.assertEqual(dest.read_bytes(), b"stock-so")
            self.assertEqual(le.main([
                "install", "--flutter-root", str(sdk), "--arch", "x64", "--mode", "release",
                "--dest", str(dest), "--patches-dir", str(patches), "--cache-root", str(cache),
            ]), 0)
            self.assertEqual(dest.read_bytes(), payload)
            self.assertTrue(stat.S_IMODE(dest.stat().st_mode) & stat.S_IXUSR)


if __name__ == "__main__":
    unittest.main()
