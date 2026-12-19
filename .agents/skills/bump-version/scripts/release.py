"""Update the ChocoPada iPad app version, build number and changelog. Run from the repository root."""

import argparse
from pathlib import Path
import re
import subprocess

MANIFEST = Path("ChocoPada.swiftpm/Package.swift")
CHANGELOG = Path("CHANGELOG.md")
TREE = "https://github.com/titsuki/ChocoPada-iPad/tree/"
GROUPS = ("Improvements", "Removals", "Additions", "Fixes")
NUMBER = r"(?:0|[1-9][0-9]*)"
VERSION = rf"{NUMBER}\.{NUMBER}\.{NUMBER}"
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


def read_entry(version, changelog):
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
    if notes.startswith("+ "):
        if re.findall(r"^\+ (.+):$", notes, re.M) != list(GROUPS):
            raise ValueError("Expected changelog groups in order: " + ", ".join(GROUPS))
        if not re.search(r"^    \+ (?!None\.$).+", notes, re.M):
            raise ValueError("Write the release notes in CHANGELOG.md before continuing.")
    elif not notes:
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
    updated = f"# New in {target}:\n\n{groups}\n\n{TREE}{target}\n"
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
    parser.add_argument("action", choices=("check", "prepare", "notes"))
    parser.add_argument("version", nargs="?")
    args = parser.parse_args()
    try:
        display, build = read_versions()
        current = display[1]
        if args.action == "prepare" and not args.version:
            parser.error("prepare requires a target version")
        if args.action != "prepare" and args.version is not None and args.version != current:
            parser.error(f"Expected {args.version}, found {current}.")

        changelog = notes = ""
        if CHANGELOG.exists():
            changelog = CHANGELOG.read_text(encoding="utf-8")
            notes = read_entry(current, changelog)
        elif args.action == "notes" or (args.action == "check" and args.version):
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
