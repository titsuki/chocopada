import Foundation

enum DriveAction {
    case upload, download, unchanged, conflict

    // A missing file is only a valid destination during explicit setup.
    static func decide(local: Progress, remote: Progress.Snapshot?, anchor: UUID?, creating: Bool) throws -> Self {
        guard let remote else {
            guard creating, anchor == nil else {
                throw AppProblem("保存ファイルが見つかりません。フォルダを確認してください。")
            }
            return .upload
        }
        guard let incoming = remote.record.revision else {
            throw AppProblem("更新情報のないファイルです。「JSONを読み込む」で取り込んでください。")
        }
        if incoming == local.revision {
            // Older builds could save a reduced record without changing its UUID.
            return !remote.needsRevision && local.hasSameSavedContent(as: remote.record) ? .unchanged : .conflict
        }
        if local.revision == nil || local.revision == anchor { return .download }
        if incoming == anchor { return .upload }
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
            // A coordinated URL can outlive the file. URL resource values may still
            // describe a regular file after it has been replaced by a symlink.
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let count = (attributes[.size] as? NSNumber)?.intValue else {
                throw CocoaError(.fileReadUnknown)
            }
            try Progress.checkSize(count, operation: "読み込み", reading: true)
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    // Called inside one coordinated write. A different editor may have saved
    // while the app was decoding the previous snapshot or asking for a choice.
    nonisolated static func write(_ bytes: Data, to url: URL, replacing expected: Data?) throws {
        try Progress.checkSize(bytes.count, operation: "フォルダ保存")
        guard try read(url) == expected else {
            throw AppProblem("保存先が変更されました。もう一度同期してください。")
        }
        if expected != nil {
            try bytes.write(to: url, options: .atomic)
        } else {
            // Never publish a partial first file, and never replace a racing creator.
            let staging = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
            defer { try? FileManager.default.removeItem(at: staging) }
            try bytes.write(to: staging, options: .withoutOverwriting)
            try FileManager.default.moveItem(at: staging, to: url)
        }
    }
}
