#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
swiftc -frontend -parse ChocoPada.swiftpm/*.swift
swiftc -frontend -parse -D CLOUD_SYNC ChocoPada.swiftpm/*.swift
if command -v node >/dev/null; then
    node Tests/YouTubePlayerTests.js
fi
# Exercise the package build flag without a generated Bundle.module accessor.
swiftc -swift-version 5 -D SWIFT_PACKAGE \
    ChocoPada.swiftpm/SemanticVersion.swift ChocoPada.swiftpm/Workbook.swift ChocoPada.swiftpm/Progress.swift \
    ChocoPada.swiftpm/VoicePack.swift ChocoPada.swiftpm/SpeechSequence.swift ChocoPada.swiftpm/DuckGreeting.swift \
    ChocoPada.swiftpm/Files.swift ChocoPada.swiftpm/DriveFile.swift ChocoPada.swiftpm/LocalStore.swift \
    ChocoPada.swiftpm/DriveSync.swift ChocoPada.swiftpm/CloudSync.swift \
    Tests/DriveSyncTests.swift Tests/VoiceTests.swift Tests/main.swift -o "$test_dir/test"
cp -R ChocoPada.swiftpm/Resources "$test_dir/ChocoPada_AppModule.bundle"
"$test_dir/test" --resources-only
mv "$test_dir/ChocoPada_AppModule.bundle" "$test_dir/Resources"
"$test_dir/test" --resources-only
"$test_dir/test"

if command -v xcrun >/dev/null && sdk=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null); then
    set --
    for file in ChocoPada.swiftpm/*.swift; do
        [ "${file##*/}" = Package.swift ] || set -- "$@" "$file"
    done
    set -- -typecheck -parse-as-library -module-name AppModule \
        -target arm64-apple-ios17.0 -sdk "$sdk" -D SWIFT_PACKAGE "$@"
    xcrun --sdk iphoneos swiftc -swift-version 5 "$@"
    xcrun --sdk iphoneos swiftc -swift-version 5 -D CLOUD_SYNC "$@"
    if xcrun --sdk iphoneos swiftc -help | grep -q -- '-default-isolation'; then
        xcrun --sdk iphoneos swiftc -swift-version 6 -default-isolation MainActor "$@"
    fi
fi
