"""Offline checks for upstream refreshes. No repository permissions required."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import update


class RefreshTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.version = self.root / "version"
        self.version.write_text("0.81-r2\n")
        self.sources = self.root / "sources.tsv"
        self.original = (update.ROOT / "sources.tsv").read_text()
        self.sources.write_text(self.original)
        self.rows = [line.split("\t") for line in self.original.splitlines()]
        self.old = self.rows[0][1].split("/")[-1]
        self.new = "b" * 40
        self.links = [
            {"type": "commit", "path": path, "sha": row[1].split("/")[-1]}
            for path, row in zip(update.HEADERS, self.rows[1:3])
        ]
        self.info = {"draft": False, "prerelease": False, "tag_name": "v0.82"}
        self.api = {
            "releases/latest": self.info,
            "commits/v0.81": {"sha": self.old},
            "commits/v0.82": {"sha": self.new},
            "commits/main": {"sha": self.new},
            f"git/trees/{self.new}?recursive=1": {"tree": self.links, "truncated": False},
        }
        gh = patch.object(update, "github", side_effect=self.api.__getitem__)
        digest = patch.object(update, "digest", return_value="1" * 64)
        self.gh = gh.start()
        self.digest = digest.start()
        self.addCleanup(gh.stop)
        self.addCleanup(digest.stop)

    def test_existing_tag_preserves_peat_revision_and_files(self):
        self.info["tag_name"] = "v0.81"
        self.assertEqual(update.refresh("release", self.root), "0.81-r2")
        self.assertEqual(self.sources.read_text(), self.original)
        self.digest.assert_not_called()

    def test_new_release_follows_changed_gitlinks_only(self):
        self.links[0]["sha"] = "a" * 40
        self.assertEqual(update.refresh("release", self.root), "0.82-r1")
        self.assertEqual(self.version.read_text(), "0.82-r1\n")
        rows = [line.split("\t") for line in self.sources.read_text().splitlines()]
        self.assertTrue(rows[0][1].endswith(self.new))
        self.assertTrue(rows[1][1].endswith("a" * 40))
        self.assertEqual(rows[1][2], "1" * 64)
        self.assertEqual(rows[2:], self.rows[2:])
        self.assertEqual(self.digest.call_count, 2)

    def test_main_build_is_marked_as_preview(self):
        self.assertEqual(update.refresh("main", self.root), "0.81-r2-dev-bbbbbbbbbbbb")
        self.assertIn(self.new, self.sources.read_text())
        self.assertEqual(self.sources.read_text().splitlines()[3:], self.original.splitlines()[3:])

    def test_missing_prebuilt_toolchain_fails_before_updating(self):
        incomplete = "".join(line for line in self.original.splitlines(keepends=True)
                             if not line.startswith("llvm-darwin\t"))
        self.sources.write_text(incomplete)
        with self.assertRaisesRegex(ValueError, "Unexpected source list"):
            update.refresh("release", self.root)
        self.gh.assert_not_called()
        self.assertEqual(self.sources.read_text(), incomplete)

    def test_read_exact_sha_without_resolving_main_again(self):
        update.refresh(self.new, self.root)
        self.gh.assert_called_once_with(f"git/trees/{self.new}?recursive=1")

    def test_refuse_moved_tag_downgrade_and_prerelease(self):
        self.api["commits/v0.81"]["sha"] = self.new
        for tag in ("v0.81", "v0.80", "v0.83-rc1"):
            self.info["tag_name"] = tag
            with self.assertRaises(ValueError):
                update.refresh("release", self.root)
        self.info.update(prerelease=True, tag_name="v0.82")
        with self.assertRaises(ValueError):
            update.refresh("release", self.root)
        self.assertEqual(self.sources.read_text(), self.original)

    def test_incomplete_tree_stops_before_writing(self):
        self.links.pop()
        with self.assertRaises(ValueError):
            update.refresh("release", self.root)
        self.assertEqual(self.sources.read_text(), self.original)
        self.assertEqual(self.version.read_text(), "0.81-r2\n")

    def test_interrupting_download_keeps_pins(self):
        self.digest.side_effect = OSError("network error")
        with self.assertRaises(OSError):
            update.refresh("release", self.root)
        self.assertEqual(self.sources.read_text(), self.original)
        self.assertEqual(self.version.read_text(), "0.81-r2\n")
