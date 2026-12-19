#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc -frontend -parse HangulBiyori.swiftpm/*.swift
swiftc -swift-version 5 HangulBiyori.swiftpm/Workbook.swift HangulBiyori.swiftpm/Progress.swift HangulBiyori.swiftpm/Files.swift Tests/main.swift -o "$test_dir/test"
"$test_dir/test"
