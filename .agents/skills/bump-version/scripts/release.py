"""Update the ChocoPada iPad app version, build number and changelog. Run from the repository root."""

import argparse
from pathlib import Path
import re
import subprocess

MANIFEST = Path("ChocoPada.swiftpm/Package.swift")
CHANGELOG = Path("CHANGELOG.md")
TREE = "https://github.com/titsuki/ChocoPada-iPad/tree/"
GROUPS = ("Improvements", "Removals", "Additions", "Fixes")
# Review with the migration tests when changing the Swift decoders.
LEGACY_IMPORTS = "workbook schema 1 (integer), progress versions 1 and 2 (integers)"
NUMBER = r"(?:0|[1-9][0-9]*)"
VERSION = rf"{NUMBER}\.{NUMBER}\.{NUMBER}"
SWIFT_VERSION = rf"SemanticVersion\(\s*({NUMBER})\s*,\s*({NUMBER})\s*,\s*({NUMBER})\s*\)"
APP = re.compile(r"^(?P<indent>[ \t]*)\.iOSApplication\(\s*$.*?^(?P=indent)\),?[ \t]*$", re.M | re.S)


def number(version):
    if not re.fullmatch(VERSION, version):
        raise ValueError(f"Expected X.Y.Z, got {version!r}.")
    return tuple(map(int, version.split(".")))


def read_versions():
    source = MANIFEST.read_text(encoding="utf-8")
    apps = list(APP.finditer(source))
    if len(apps) != 1:
        raise ValueError(f"Expected one .iOSApplication in {MANIFEST}.")

    def field(key, value):
        pattern = re.compile(rf'^[ \t]*{key}:[ \t]*"({value})"[ \t]*,?[ \t]*(?://.*)?$', re.M)
        matches = list(pattern.finditer(source, *apps[0].span()))
        if len(matches) != 1:
            raise ValueError(f"Expected one valid {key} in {MANIFEST}.")
        return matches[0]

    return field("displayVersion", VERSION), field("bundleVersion", NUMBER)


def compatibility(manifest):
    workbook = MANIFEST.with_name("Workbook.swift").read_text(encoding="utf-8")
    progress = MANIFEST.with_name("Progress.swift").read_text(encoding="utf-8")

    def extract(source, pattern, name):
        matches = re.findall(pattern, source, re.M)
        if len(matches) != 1:
            raise ValueError(f"Cannot determine {name} for Compatibility.")
        return matches[0]

    def declaration(source, name, value):
        return extract(source, rf"^\s*static let {name}\s*=\s*{value}[ \t]*(?://.*)?$", name)

    minimum = extract(manifest, r'^\s*platforms\s*:\s*\[\s*\.iOS\("(\d+(?:\.\d+)*)"\)', "minimum iPadOS")
    current = ".".join(declaration(workbook, "currentSchema", SWIFT_VERSION))
    saved = ".".join(declaration(progress, "currentVersion", SWIFT_VERSION))
    schemas = declaration(workbook, "supportedSchemas", r"\[([^\]]+)\]")
    schemas = re.sub(SWIFT_VERSION, r"\1.\2.\3", schemas)
    versions = [s.strip() for s in schemas.strip().removesuffix(",").split(",")]
    versions = [current if s == "currentSchema" else s for s in versions]
    if current not in versions or not all(re.fullmatch(VERSION, v) for v in versions):
        raise ValueError("Cannot determine supportedSchemas for Compatibility.")
    majors = sorted({number(v)[0] for v in versions})
    readable = ", ".join(f"{major}.x.x" for major in majors)
    return (
        "## Compatibility\n\n"
        f"- Workbook schemas: {readable} (new workbooks: {current})\n"
        f"- Progress format: {saved}\n"
        f"- Legacy imports: {LEGACY_IMPORTS}\n"
        f"- Minimum iPadOS: {minimum}"
    )


def read_entry(version, changelog, expected_compatibility=None):
    entries = re.split(r"(?=^# New in )", changelog, flags=re.M)
    entries = [entry.strip() for entry in entries if entry.strip()]
    if not entries or entries[0].splitlines()[0] != f"# New in {version}:":
        raise ValueError(f"CHANGELOG.md must start with # New in {version}:")
    previous = None
    for entry in entries:
        title, _, body = entry.partition("\n")
        current = title.removeprefix("# New in ").removesuffix(":")
        if previous and number(current) >= number(previous):
            raise ValueError("List each version once, newest first.")
        if not body.endswith("\n" + TREE + current):
            raise ValueError(f"Expected the tree URL for {current}.")
        previous = current
    notes = entries[0].split("\n", 1)[1].rsplit("\n", 1)[0].strip()
    section = re.search(r"^## Compatibility$", notes, re.M)
    if expected_compatibility and (not section or notes[section.start():] != expected_compatibility):
        raise ValueError("Missing or outdated Compatibility section. Run release.py compatibility.")
    changes = notes[:section.start()].rstrip() if section else notes
    if changes.startswith("+ "):
        if re.findall(r"^\+ (.+):$", changes, re.M) != list(GROUPS):
            raise ValueError("Expected changelog groups in order: " + ", ".join(GROUPS))
        if not re.search(r"^    \+ (?!None\.$).+", changes, re.M):
            raise ValueError("Write the release notes in CHANGELOG.md before continuing.")
    elif not changes:
        raise ValueError("Write the release notes in CHANGELOG.md before continuing.")
    return notes


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def prepare(display, build, changelog, target):
    current = display[1]
    if number(target) <= number(current):
        raise ValueError(f"Choose a version higher than {current}.")
    if git("branch", "--show-current") != f"bump-{target}":
        raise ValueError(f"Switch to bump-{target} before preparing the release.")
    if git("rev-parse", "--is-shallow-repository") == "true":
        raise ValueError("Fetch the full release history and tags before preparing a release.")
    tags = {tag for tag in git("tag", "--list").splitlines() if re.fullmatch(VERSION, tag)}
    if tags and (current not in tags or number(target) <= max(map(number, tags))):
        raise ValueError("Check the current release tag and choose a higher version.")

    groups = "\n".join(f"+ {group}:\n    + None." for group in GROUPS)
    details = compatibility(display.string)
    updated = f"# New in {target}:\n\n{groups}\n\n{details}\n\n{TREE}{target}\n"
    if changelog:
        updated += "\n" + changelog

    # Both matches refer to the original source. Replace the later span first.
    source = display.string
    edits = [(display.span(1), target), (build.span(1), str(int(build[1]) + 1))]
    for (start, end), value in sorted(edits, reverse=True):
        source = source[:start] + value + source[end:]
    MANIFEST.write_text(source, encoding="utf-8")
    CHANGELOG.write_text(updated, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("check", "prepare", "notes", "compatibility"))
    parser.add_argument("version", nargs="?")
    args = parser.parse_args()
    try:
        display, build = read_versions()
        current = display[1]
        if args.action == "prepare" and not args.version:
            parser.error("prepare requires a target version")
        if args.action != "prepare" and args.version is not None and args.version != current:
            parser.error(f"Expected {args.version}, found {current}.")

        if args.action == "compatibility":
            print(compatibility(display.string))
            return

        # The previous release may predate this section or support different formats.
        releasing = args.action == "notes" or (args.action == "check" and args.version is not None)
        changelog = notes = ""
        if CHANGELOG.exists():
            changelog = CHANGELOG.read_text(encoding="utf-8")
            notes = read_entry(current, changelog, compatibility(display.string) if releasing else None)
        elif releasing:
            parser.error("Write the release notes in CHANGELOG.md before continuing.")

        if args.action == "prepare":
            prepare(display, build, changelog, args.version)
            print(f"Prepared {args.version} (build {int(build[1]) + 1}). Review and complete CHANGELOG.md.")
        elif args.action == "notes":
            print(notes)
        else:
            print(current)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
