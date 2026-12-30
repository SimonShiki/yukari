import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import generate_release_notes as grn  # noqa: E402


class GenerateReleaseNotesTest(unittest.TestCase):
    def test_strip_frontmatter(self) -> None:
        raw = "---\r\nbreaking: true\r\n---\r\n\r\n# Breaking\r\n\r\nDetails\r\n"
        self.assertEqual(grn.strip_frontmatter(raw), "# Breaking\n\nDetails")

    def test_classify_gitmoji_and_conventional_commits(self) -> None:
        bucket, text = grn.classify_commit(":sparkles: feat(home): add update banner")
        self.assertEqual(bucket, "feat")
        self.assertIn("home", text)
        self.assertIn("add update banner", text)

        bucket, text = grn.classify_commit(":bug: fix: avoid stale tray check")
        self.assertEqual(bucket, "fix")
        self.assertIn("avoid stale tray check", text)

        bucket, text = grn.classify_commit("⚡ perf: trim manifest payload")
        self.assertEqual(bucket, "improve")
        self.assertIn("trim manifest payload", text)

        bucket, text = grn.classify_commit(":wrench: chore: bump version")
        self.assertEqual(bucket, "other")
        self.assertIn("bump version", text)

    def test_render_canary_notes_groups_and_compares(self) -> None:
        notes = grn.render_canary_notes(
            [
                ("a" * 40, ":sparkles: feat: add changelog"),
                ("b" * 40, ":bug: fix: handle timeout"),
                ("c" * 40, ":wrench: chore: update deps"),
            ],
            repo="SimonShiki/yukari",
            base_ref="1.3.0",
            head_ref="abc1234",
        )
        self.assertIn("aaaaaaa", notes)
        self.assertIn("bbbbbbb", notes)
        self.assertIn("ccccccc", notes)
        self.assertIn("add changelog", notes)
        self.assertIn("handle timeout", notes)
        self.assertIn("update deps", notes)
        self.assertLess(notes.index("add changelog"), notes.index("handle timeout"))
        self.assertLess(notes.index("handle timeout"), notes.index("update deps"))
        self.assertIn("https://github.com/SimonShiki/yukari/compare/1.3.0...abc1234", notes)

    def test_generate_stable_notes_reads_en_and_handles_missing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            ver = root / "1.3.1"
            ver.mkdir()
            (ver / "en.md").write_text("---\nbreaking: false\n---\n\nHello\n", encoding="utf-8")
            (ver / "zh.md").write_text("你好\n", encoding="utf-8")
            self.assertEqual(grn.generate_stable_notes("1.3.1", root), "Hello\n")
            self.assertEqual(grn.generate_stable_notes("9.9.9", root), "")

    def test_resolve_canary_base(self) -> None:
        releases = [
            {"tag_name": "flutter-linux-engine", "draft": False, "prerelease": True},
            {"tag_name": "natives", "draft": False, "prerelease": True},
            {"tag_name": "canary-current", "draft": False, "prerelease": True},
            {"tag_name": "canary-prev", "draft": False, "prerelease": True},
        ]

        def fake_gh(cmd, **kwargs):
            if cmd[:2] == ["gh", "api"]:
                return subprocess.CompletedProcess(cmd, 0, stdout=json.dumps(releases))
            if cmd[:3] == ["git", "cat-file", "-e"]:
                return subprocess.CompletedProcess(cmd, 0)
            raise AssertionError(f"unexpected cmd: {cmd}")

        with mock.patch.object(grn.subprocess, "run", side_effect=fake_gh):
            self.assertEqual(grn.resolve_canary_base("SimonShiki/yukari", "canary-current"), "canary-prev")

        def fake_fallback(cmd, **kwargs):
            if cmd[:2] == ["gh", "api"]:
                raise OSError("gh unavailable")
            if cmd[:2] == ["git", "tag"]:
                return subprocess.CompletedProcess(
                    cmd, 0, stdout="flutter-linux-engine\nnatives\ncanary-1\n1.4.0\n"
                )
            if cmd[:3] == ["git", "cat-file", "-e"]:
                return subprocess.CompletedProcess(cmd, 0)
            raise AssertionError(f"unexpected cmd: {cmd}")

        with mock.patch.object(grn.subprocess, "run", side_effect=fake_fallback):
            self.assertEqual(grn.resolve_canary_base("SimonShiki/yukari", "canary-current"), "1.4.0")

        def fake_missing_commit(cmd, **kwargs):
            if cmd[:2] == ["gh", "api"]:
                return subprocess.CompletedProcess(cmd, 0, stdout=json.dumps(releases))
            if cmd[:3] == ["git", "cat-file", "-e"]:
                return subprocess.CompletedProcess(cmd, 1)
            raise AssertionError(f"unexpected cmd: {cmd}")

        with mock.patch.object(grn.subprocess, "run", side_effect=fake_missing_commit):
            self.assertIsNone(grn.resolve_canary_base("SimonShiki/yukari", "canary-current"))


if __name__ == "__main__":
    unittest.main()
