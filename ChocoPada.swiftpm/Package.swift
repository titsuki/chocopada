// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "ChocoPada",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "ちょこっとパダスギ",
            targets: ["AppModule"],
            // Stable app identity keeps existing on-device progress and folder bookmarks.
            bundleIdentifier: "app.hangulbiyori.pencil.local",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .pencil),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [
                .portrait, .landscapeRight, .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [
        .executableTarget(name: "AppModule",path: ".",resources: [.process("Resources")])
    ],
    swiftLanguageVersions: [.v5]
)
