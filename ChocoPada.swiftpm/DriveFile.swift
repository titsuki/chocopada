import Foundation

enum DriveAction {
    case upload, download, unchanged, conflict

    // A missing file is only a valid destination during explicit setup.
    static func decide(local: UUID?, remote: UUID?, anchor: UUID?, creating: Bool) throws -> Self {
        guard let remote else {
            guard creating, anchor == nil else {
                throw AppProblem("保存ファイルが見つかりません。フォルダを確認してください。")
            }
            return .upload
        }
        if remote == local { return .unchanged }
        if local == nil || local == anchor { return .download }
        if remote == anchor { return .upload }
        return .conflict
    }
}

struct DriveLink: Codable, Sendable {
    var bookmark: Data
    var name: String
    var anchor: UUID?
    var file: DriveFile?

    // Links saved before the rename always referred to the original file.
    // Keep that choice even if the file goes offline or disappears.
    nonisolated var filename: String { (file ?? .legacy).rawValue }
}

enum DriveFile: String, Codable, Sendable {
    case current = "ChocoPada.json"
    case legacy = "HangulBiyori.json"

    // Only discover the filename when explicitly linking a folder.
    nonisolated static func select(in folder: URL) throws -> Self {
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        func contains(_ file: Self) -> Bool {
            names.contains(file.rawValue) || names.contains(".\(file.rawValue).icloud")
        }
        guard contains(.legacy) else { return .current }
        guard !contains(.current) else {
            throw AppProblem("新旧2つの保存ファイルがあります。片方を別のフォルダに移してから選び直してください。")
        }
        return .legacy
    }

    nonisolated static func read(_ url: URL) throws -> Data? {
        do {
            let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
                  let count = attributes.fileSize, count <= Progress.maxBytes else {
                throw AppProblem("32 MB以下の学習データファイルを指定してください。")
            }
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    // Called inside one coordinated write. A different editor may have saved
    // while the app was decoding the previous snapshot or asking for a choice.
    nonisolated static func write(_ bytes: Data, to url: URL, replacing expected: Data?) throws {
        guard bytes.count <= Progress.maxBytes else { throw AppProblem("学習データが32 MBを超えます。") }
        guard try read(url) == expected else {
            throw AppProblem("保存先が変更されました。もう一度同期してください。")
        }
        try bytes.write(to: url, options: expected == nil ? .withoutOverwriting : .atomic)
    }
}
