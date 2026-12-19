"""Exercise the bump-version helper in disposable Git repositories."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / ".agents/skills/bump-version/scripts/release.py"
PACKAGE = Path("ChocoPada.swiftpm/Package.swift")
COMPATIBILITY = """## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0"""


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
        self.workbook = self.manifest.with_name("Workbook.swift")
        self.workbook.write_text("static let currentSchema = SemanticVersion(1, 0, 0)\n"
                                 "static let supportedSchemas = [currentSchema]\n")
        self.progress = self.manifest.with_name("Progress.swift")
        self.progress.write_text("static let currentVersion = SemanticVersion(2, 0, 0)\n")
        self.changelog = self.repo / "CHANGELOG.md"
        self.git("init", "-q", "-b", "main")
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
        self.assertIn(COMPATIBILITY, draft)
        self.assertIn("https://github.com/titsuki/chocopada/tree/1.0.1", draft)
        self.changelog.write_text(draft.replace("None.", "Improve practice.", 1))
        self.assertEqual(self.helper("check", "1.0.1"), "1.0.1")
        notes = self.helper("notes", "1.0.1")
        self.assertIn("Improve practice.", notes)
        self.assertTrue(notes.endswith(COMPATIBILITY))
        self.helper("prepare", "1.0.1", error="higher than")
        self.assertEqual(self.manifest.read_text(), expected)

    def test_compatibility_for_existing_version(self):
        self.assertEqual(self.helper("compatibility"), COMPATIBILITY)
        self.assertFalse(self.changelog.exists())
        self.assertEqual(self.manifest.read_text(), self.original)
        header = "# New in 1.0.0:\n\nFirst release.\n\n"
        footer = "\n\nhttps://github.com/titsuki/chocopada/tree/1.0.0\n"
        self.changelog.write_text(header + COMPATIBILITY + footer)
        self.assertEqual(self.helper("check", "1.0.0"), "1.0.0")
        self.assertEqual(self.helper("notes"), "First release.\n\n" + COMPATIBILITY)
        for invalid in ("", COMPATIBILITY.replace("17.0", "16.0"),
                        COMPATIBILITY.replace("2.0.0", "1.0.0"),
                        COMPATIBILITY.replace("1.x.x", "1.0.0"),
                        COMPATIBILITY.replace("1.0.0", "1.1.0"),
                        COMPATIBILITY.replace("1 and 2", "1")):
            with self.subTest(section=invalid):
                self.changelog.write_text(header + invalid + footer)
                self.helper("check", "1.0.0", error="Compatibility")
                self.helper("notes", error="Compatibility")

    def test_rejects_tree_url_for_another_repository(self):
        self.changelog.write_text(
            "# New in 1.0.0:\n\nFirst release.\n\n" + COMPATIBILITY
            + "\n\nhttps://github.com/titsuki/other/tree/1.0.0\n"
        )
        for action in ("check", "notes"):
            with self.subTest(action=action):
                self.helper(action, "1.0.0", error="Expected the tree URL for 1.0.0")

    def test_compatibility_tracks_source_changes(self):
        self.manifest.write_text(self.original.replace("17.0", "18.1"))
        self.workbook.write_text("static let currentSchema = SemanticVersion(1, 1, 0)\n"
                                 "static let supportedSchemas = [\n"
                                 "    SemanticVersion(1, 0, 0), currentSchema,\n]\n")
        self.progress.write_text("static let currentVersion = SemanticVersion(2, 1, 0)\n")
        expected = COMPATIBILITY.replace("17.0", "18.1").replace("2.0.0", "2.1.0")
        self.assertEqual(self.helper("compatibility"), expected.replace("1.0.0", "1.1.0"))
        self.workbook.write_text(self.workbook.read_text().replace("SemanticVersion(1, 1, 0)",
                                                                   "SemanticVersion(2, 0, 0)"))
        self.assertEqual(self.helper("compatibility"),
                         expected.replace("1.x.x", "1.x.x, 2.x.x").replace("1.0.0", "2.0.0"))

    def test_unknown_schema_list_does_not_modify_files(self):
        self.workbook.write_text(self.workbook.read_text().replace("[currentSchema]", "[unknown]"))
        self.git("switch", "-c", "bump-1.0.1")
        self.helper("prepare", "1.0.1", error="supportedSchemas")
        self.assertEqual(self.manifest.read_text(), self.original)
        self.assertFalse(self.changelog.exists())

    def test_preserve_previous_release(self):
        old = "# New in 1.0.0:\n\nFirst release.\n\nhttps://github.com/titsuki/chocopada/tree/1.0.0\n"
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
