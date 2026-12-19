"""Exercise the bump-version helper in disposable Git repositories."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / ".agents/skills/bump-version/scripts/release.py"
PACKAGE = Path("ChocoPada.swiftpm/Package.swift")


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.repo = Path(directory.name)
        self.manifest = self.repo / PACKAGE
        self.manifest.parent.mkdir()
        self.original = '''// swift-tools-version: 5.9
let package = Package(
    name: "ChocoPada",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "ChocoPada",
            displayVersion: "1.0.0",
            bundleVersion: "9",
            supportedDeviceFamilies: [.pad]
        )
    ],
    swiftLanguageVersions: [.v5]
)
'''
        self.manifest.write_text(self.original)
        self.changelog = self.repo / "CHANGELOG.md"
        self.git("init", "-q", "-b", "master")
        self.git("add", str(PACKAGE))
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.org",
                 "-c", "commit.gpgsign=false", "commit", "-qm", "Initial version")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True)

    def helper(self, *args, error=None):
        result = subprocess.run([sys.executable, HELPER, *args], cwd=self.repo,
                                text=True, capture_output=True)
        if error:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(error, result.stderr)
        else:
            self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def test_first_release_and_retry(self):
        self.assertEqual(self.helper("check"), "1.0.0")
        self.assertFalse(self.changelog.exists())
        self.git("switch", "-c", "bump-1.0.1")
        self.helper("prepare", "1.0.1")
        expected = self.original.replace('"1.0.0"', '"1.0.1"').replace('"9"', '"10"')
        self.assertEqual(self.manifest.read_text(), expected)
        self.helper("check", "1.0.1", error="Write the release notes")
        draft = self.changelog.read_text()
        self.assertIn("https://github.com/titsuki/ChocoPada-iPad/tree/1.0.1", draft)
        self.changelog.write_text(draft.replace("None.", "Improve practice.", 1))
        self.assertEqual(self.helper("check", "1.0.1"), "1.0.1")
        self.assertIn("Improve practice.", self.helper("notes", "1.0.1"))
        self.helper("prepare", "1.0.1", error="higher than")
        self.assertEqual(self.manifest.read_text(), expected)

    def test_preserve_previous_release(self):
        old = "# New in 1.0.0:\n\nFirst release.\n\nhttps://github.com/titsuki/ChocoPada-iPad/tree/1.0.0\n"
        self.changelog.write_text(old)
        self.git("tag", "1.0.0")
        self.git("switch", "-c", "bump-1.1.0")
        self.helper("prepare", "1.1.0")
        self.assertTrue(self.changelog.read_text().endswith(old))
        self.changelog.write_text(self.changelog.read_text().replace("None.", "New options.", 1))
        self.assertNotIn("First release.", self.helper("notes", "1.1.0"))
        self.assertEqual(self.helper("check"), "1.1.0")

    def test_invalid_targets_leave_files_untouched(self):
        self.helper("prepare", "1.1.0", error="Switch to bump-1.1.0")
        for invalid in ("1.1", "v1.1.0", "1.01.0", "1.1.0-beta"):
            self.helper("prepare", invalid, error="Expected X.Y.Z")
        for version in ("1.0.0", "0.9.0"):
            self.helper("prepare", version, error="higher than")
        self.git("switch", "-c", "bump-1.1.0")
        self.git("tag", "1.0.0")
        self.git("tag", "1.1.0")
        self.helper("prepare", "1.1.0", error="release tag")
        self.assertEqual(self.manifest.read_text(), self.original)
        self.assertFalse(self.changelog.exists())

    def test_malformed_manifest_is_not_modified(self):
        self.git("switch", "-c", "bump-1.1.0")
        for field, replacement in [('bundleVersion', 'bundleVersion: "bad",'),
                                   ('displayVersion', 'displayVersion: "1.0.0",\n            displayVersion: "1.1.0",')]:
            with self.subTest(field=field):
                line = next(s.strip() for s in self.original.splitlines() if field in s)
                malformed = self.original.replace(line, replacement)
                self.manifest.write_text(malformed)
                self.helper("prepare", "1.1.0", error=field)
                self.assertEqual(self.manifest.read_text(), malformed)
                self.assertFalse(self.changelog.exists())


if __name__ == "__main__":
    unittest.main()
