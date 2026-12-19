#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc -frontend -parse HangulBiyori.swiftpm/*.swift
# Exercise the package build flag without a generated Bundle.module accessor.
swiftc -swift-version 5 -D SWIFT_PACKAGE HangulBiyori.swiftpm/Workbook.swift HangulBiyori.swiftpm/Progress.swift HangulBiyori.swiftpm/Files.swift HangulBiyori.swiftpm/DriveFile.swift Tests/main.swift -o "$test_dir/test"
cp -R HangulBiyori.swiftpm/Resources "$test_dir/HangulBiyori_AppModule.bundle"
"$test_dir/test" --resources-only
mv "$test_dir/HangulBiyori_AppModule.bundle" "$test_dir/Resources"
"$test_dir/test" --resources-only
"$test_dir/test"

if command -v xcrun >/dev/null && sdk=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null); then
    set --
    for file in HangulBiyori.swiftpm/*.swift; do
        [ "${file##*/}" = Package.swift ] || set -- "$@" "$file"
    done
    set -- -typecheck -parse-as-library -module-name AppModule \
        -target arm64-apple-ios17.0 -sdk "$sdk" -D SWIFT_PACKAGE "$@"
    xcrun --sdk iphoneos swiftc -swift-version 5 "$@"
    if xcrun --sdk iphoneos swiftc -help | grep -q -- '-default-isolation'; then
        xcrun --sdk iphoneos swiftc -swift-version 6 -default-isolation MainActor "$@"
    fi
fi
