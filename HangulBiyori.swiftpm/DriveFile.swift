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

enum DriveFile {
    nonisolated static let name = "HangulBiyori.json"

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
