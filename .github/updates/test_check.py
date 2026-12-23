import io
import json
from pathlib import Path
import shutil
import tarfile
import tempfile
import unittest
from unittest.mock import patch

import check


class SourceTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for file in (check.INTEL, check.ARM, check.SIKA, "shared-dxvk/sources.tsv", "shared-dxvk/build.sh"):
            (self.root / file).parent.mkdir(exist_ok=True)
            shutil.copyfile(check.ROOT / file, self.root / file)
        override = patch.object(check, "ROOT", self.root)
        override.start()
        self.addCleanup(override.stop)

    def test_sikarugir_uses_asset_revision_and_correct_wine_line(self):
        check.store(check.SIKA, {"version": "10.0_6"})
        assets = []
        for name in ("WS12WineSikarugir10.0_9", "WS12WineSikarugir10.0_10",
                     "WS12WineSikarugir11.0", "WS11WineSikarugir10.0_15", "WS12WineSikarugir10.0-debug"):
            file = name + ".tar.xz"
            assets.append({"name": file, "digest": "sha256:" + "a" * 64, "state": "uploaded",
                           "browser_download_url": "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/" + file})
        with patch.object(check, "api", return_value={"assets": assets, "draft": False, "prerelease": False}):
            rev, pin = check.sikarugir()
            self.assertEqual(rev, "10.0_10")
            self.assertTrue(pin["url"].endswith("10.0_10.tar.xz"))
            assets[1]["digest"] = "md5:bad"
            with self.assertRaises(ValueError):
                check.sikarugir()

    def test_server_digest_mismatch_cannot_bump_binary_base(self):
        old = check.read(check.SIKA)
        with patch.object(check, "download", side_effect=lambda url, file: file.write_bytes(b"bad")):
            with self.assertRaises(ValueError):
                check.prepare("sikarugir", "10.0_11", {"sha256": "a" * 64, "url": "https://example.org"})
        self.assertEqual(check.read(check.SIKA), old)

    def test_sikarugir_detects_changed_files_without_replacing_patch_guards(self):
        scripts = self.root / "components/Scripts"
        scripts.mkdir()
        sha = check.hashlib.sha256(b"ok").hexdigest()
        (scripts / "build-winemac-focus.sh").write_text(f"MAC_SHA={sha}\n")
        (scripts / "build-wine10-msync.sh").write_text(f"SERVER_SHA={sha}\nNTDLL_SHA={sha}\n")
        archive = self.root / "wine.tar.xz"
        with tarfile.open(archive, "w:xz") as tar:
            for name in ("bin/wineserver", "lib/wine/x86_64-unix/winemac.so", "lib/wine/x86_64-unix/ntdll.so"):
                item = tarfile.TarInfo("wswine.bundle/" + name)
                item.size = 2
                tar.addfile(item, io.BytesIO(b"no" if name.endswith("ntdll.so") else b"ok"))
        message = check.check_wine_components(archive)
        self.assertIn("ntdll.so", message)
        self.assertNotIn("winemac.so", message)
        self.assertIn(f"NTDLL_SHA={sha}", (scripts / "build-wine10-msync.sh").read_text())

    def test_source_indexes_filter_channels_and_hosts(self):
        with patch.object(check, "download", return_value=(
                b"https://media.codeweavers.com/pub/crossover/source/crossover-sources-99.8.0.tar.gz "
                b"https://other.example/crossover-sources-99.9.9.tar.gz")):
            self.assertEqual(check.source_release("crossover")[0], "99.8.0")
        with patch.object(check, "download", return_value=(
                b'href="wine-11.90.tar.xz" href="wine-11.9.tar.xz" href="wine-11.91-rc1.tar.xz" '
                b'href="wine-12.0.tar.xz"')):
            self.assertEqual(check.source_release("wine-arm64")[0], "11.90")

    def test_no_downgrades_or_rewritten_history(self):
        old, new = "a" * 40, "b" * 40
        for status in ("ahead", "behind", "diverged"):
            with patch.object(check, "api", side_effect=[{"sha": new}, {"status": status}]):
                if status == "diverged":
                    with self.assertRaises(ValueError):
                        check.newer("a/b", old, "v1")
                else:
                    self.assertEqual(check.newer("a/b", old, "v1"), new if status == "ahead" else None)
        with patch.object(check, "api", return_value={"sha": old}):
            self.assertIsNone(check.newer("a/b", old, "v1"))

    def test_refuse_beta_or_moved_release(self):
        tag = check.read(check.ARM)["fex-source"]["tag"]
        with patch.object(check, "newer", return_value="b" * 40):
            for ref, prerelease in ((tag, False), ("FEX-9000-beta", False), ("FEX-9001", True)):
                with patch.object(check, "api", return_value=dict(tag_name=ref, prerelease=prerelease, draft=False)):
                    with self.assertRaises(ValueError):
                        check.discover("fex")

    def test_d9vk_updates_both_headers_with_one_revision(self):
        tree = {"tree": [{"path": p, "type": "commit", "sha": "a" * 40} for p in check.HEADERS],
                "truncated": False}
        with patch.object(check, "newer", side_effect=[None, "b" * 40]), patch.object(check, "api", return_value=tree):
            revision, data = check.dxvk()
        self.assertEqual(revision, "b" * 12)
        self.assertEqual(set(data[1]), {"d9vk", "SPIRV-Headers", "Vulkan-Headers"})
        with patch.object(check, "download", side_effect=lambda url, file: file.write_bytes(b"checked")), \
                patch.object(check, "check_patches", return_value="OK"):
            check.prepare("shared-dxvk", revision, data)
        source = (self.root / "shared-dxvk/sources.tsv").read_text()
        self.assertEqual(source.count("a" * 40), 2)
        self.assertEqual(source.count(check.hashlib.sha256(b"checked").hexdigest()), 3)
        tree["truncated"] = True
        with patch.object(check, "newer", side_effect=[None, "c" * 40]), patch.object(check, "api", return_value=tree):
            with self.assertRaises(ValueError):
                check.dxvk()
        self.assertEqual(source, (self.root / "shared-dxvk/sources.tsv").read_text())

    def test_patch_order_and_wine_headers(self):
        archive = self.root / "sources.tar"
        with tarfile.open(archive, "w") as tar:
            f = tarfile.TarInfo("wine-11.18/loader/main.c")
            f.size = 4
            tar.addfile(f, io.BytesIO(b"old\n"))
        files = []
        for first, last in [("old", "new"), ("new", "next")]:
            file = self.root / (first + ".patch")
            file.write_text("--- /dev/fd/11\t2026-10-04 01:44:37\n+++ wine-11.18/loader/main.c\t2026-10-04 01:44:36\n"
                            f"@@ -1 +1 @@\n-{first}\n+{last}\n")
            files.append(file)
        self.assertIn("All 2", check.check_patches(archive, files, wine=True))
        self.assertIn("new.patch", check.check_patches(archive, list(reversed(files)), wine=True))
        self.assertFalse((self.root / "loader/main.c").exists())

    def test_failure_is_isolated(self):
        out = io.StringIO()
        with patch.object(check, "COMPONENTS", ["crossover", "sikarugir"]), \
                patch.object(check, "discover", side_effect=[OSError("offline"), ("10.0_9", {})]), \
                patch.dict(check.os.environ, {"GITHUB_ACTIONS": "true", "RUNNER_TEMP": str(self.root),
                                              "GITHUB_STEP_SUMMARY": str(self.root / "summary")}), \
                patch("sys.stdout", new=out), patch("sys.stderr", new=io.StringIO()):
            check.scan()
        self.assertEqual(json.loads(out.getvalue()), [{"component": "sikarugir", "revision": "10.0_9"}])
        self.assertTrue((self.root / "check-failed").is_file())


if __name__ == "__main__":
    unittest.main()
