"""Validate the versioned workbook definitions with Python jsonschema."""

import json
from pathlib import Path
import re
import unittest

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
SCHEMAS = ROOT / "Schemas"
RESOURCES = ROOT / "ChocoPada.swiftpm/Resources"


class WorkbookSchemaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.validators = {}
        for path in SCHEMAS.glob("workbook-v*.schema.json"):
            definition = json.loads(path.read_text(encoding="utf-8"))
            Draft202012Validator.check_schema(definition)
            version = definition["properties"]["schema"]["const"]
            legacy = type(version) is int and version == 1
            triplet = isinstance(version, str) and re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", version)
            if not (legacy or triplet) or path.name != f"workbook-v{version}.schema.json":
                raise ValueError(f"Invalid workbook schema version in {path.name}")
            cls.validators[version] = Draft202012Validator(definition)

    def test_bundled_workbooks(self):
        paths = list(RESOURCES.glob("*.pack.json"))
        self.assertTrue(paths)
        for path in paths:
            with self.subTest(file=path.name):
                pack = json.loads(path.read_text(encoding="utf-8"))
                self.assertIsInstance(pack["schema"], str)
                self.validators[pack["schema"]].validate(pack)

    def test_readme_examples(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        section = readme.split("## 問題集JSONの例\n", 1)[1].split("\n## ", 1)[0]
        examples = re.findall(r"^```json\n(.*?)\n```$", section, re.M | re.S)
        self.assertTrue(examples)
        for example in examples:
            pack = json.loads(example)
            with self.subTest(workbook=pack["id"]):
                self.assertIsInstance(pack["schema"], str)
                self.validators[pack["schema"]].validate(pack)

    def test_v1_content_revisions_and_audio(self):
        question = dict(id="q", answer="커피", prompt="コーヒー")
        lesson = dict(id="l", title="注文", items=[question])
        pack = dict(schema=1, id="cafe", title="カフェ", version=7, lessons=[lesson])
        self.validators[1].validate(pack)
        validator = self.validators["1.0.0"]
        pack.update(schema="1.0.0", version="7.10.2")
        validator.validate(pack)
        for revision in [1, "1", "1.0", "1.2.3.4", "1.01.0", "1.0.-1", "0.0.0", "v1.0.0"]:
            self.assertFalse(validator.is_valid({**pack, "version": revision}))
        # The published definition describes exactly 1.0.0. The app's broader
        # read compatibility is tested separately in main.swift.
        for change in [dict(schema=1), dict(schema="1.0.1"), dict(schema="1.1.0"), dict(lessons=[])]:
            self.assertFalse(validator.is_valid({**pack, **change}))
        question.update(start=0, end=1.5)
        self.assertFalse(validator.is_valid(pack))
        lesson["audioURL"] = "https://example.com/cafe.mp3"
        validator.validate(pack)
        lesson["items"].append(dict(id="q2", answer="물", prompt="水"))
        self.assertFalse(validator.is_valid(pack))


if __name__ == "__main__":
    unittest.main()
