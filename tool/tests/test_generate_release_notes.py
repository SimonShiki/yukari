import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import generate_release_notes as grn  # noqa: E402


class GenerateReleaseNotesTest(unittest.TestCase):
    def test_strip_frontmatter(self) -> None:
        raw = "---\r\nbreaking: true\r\n---\r\n\r\n# Breaking\r\n\r\nDetails\r\n"
        self.assertEqual(grn.strip_frontmatter(raw), "# Breaking\n\nDetails")

    def test_classify_gitmoji_and_conventional_commits(self) -> None:
        self.assertEqual(
            grn.classify_commit(":sparkles: feat(home): add update banner"),
            ("feat", "**home**: add update banner"),
        )
        self.assertEqual(
            grn.classify_commit(":bug: fix: avoid stale tray check"),
            ("fix", "avoid stale tray check"),
        )
        self.assertEqual(
            grn.classify_commit("⚡ perf: trim manifest payload"),
            ("improve", "trim manifest payload"),
        )
        self.assertEqual(
            grn.classify_commit(":wrench: chore: bump version"),
            ("other", "chore: bump version"),
        )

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
        self.assertIn("## ✨ Features", notes)
        self.assertIn("`aaaaaaa`", notes)
        self.assertIn("## 🐛 Fixes", notes)
        self.assertIn("<details>", notes)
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


if __name__ == "__main__":
    unittest.main()
