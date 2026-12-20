import json
from pathlib import Path
import unittest

from jsonschema import Draft202012Validator, FormatChecker

root = Path(__file__).resolve().parents[1]
schema = json.loads((root / "Schemas/home-voice-v1.0.0.schema.json").read_text())
validate = Draft202012Validator(schema, format_checker=FormatChecker())
example = json.loads((root / "Tests/home-voice.json").read_text())


class VoiceSchemaTests(unittest.TestCase):
    def test_sample_and_partial_packs(self):
        Draft202012Validator.check_schema(schema)
        validate.validate(example)
        for key in ["phrases", "dates", "counts"]:
            partial = dict(example, phrases=[], dates={}, counts={})
            partial[key] = example[key]
            validate.validate(partial)

    def test_invalid(self):
        for change in [
            dict(kind="workbook"), dict(schema="2.0.0"), dict(version=1), dict(title=" "),
            dict(id="../pack"), dict(language="ja-JP"), dict(phrases=[], dates={}, counts={}),
            dict(dates={"2027-02-29": "x.wav"}), dict(counts={"1": "one.wav"}),
            dict(counts={"02": "x.wav"}), dict(counts={"2": "https://example.org/hi.wav"}),
            dict(unknown=True), dict(phrases=[dict(example["phrases"][0], event="code")]),
            dict(phrases=[dict(example["phrases"][0], audio="../x.wav")]),
        ]:
            with self.subTest(change=change):
                self.assertFalse(validate.is_valid({**example, **change}))
