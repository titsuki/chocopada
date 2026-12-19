import Foundation

// Keep the device's folder permission separate from exportable study data.
extension DriveLink {
    static var saved: Self? {
        get {
            guard let data = UserDefaults.standard.data(forKey: "driveLink") else { return nil }
            return try? JSONDecoder().decode(Self.self, from: data)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "driveLink")
            } else {
                UserDefaults.standard.removeObject(forKey: "driveLink")
            }
        }
    }
}

// File providers can block while downloading an item. Keep all coordinated
// access off the UI actor, and only hold the security scope during file I/O.
actor DriveFolder {
    func select(_ url: URL) throws -> DriveLink {
        guard url.startAccessingSecurityScopedResource() else {
            throw AppProblem("保存先のフォルダにアクセスできません。")
        }
        defer { url.stopAccessingSecurityScopedResource() }
        var failure: NSError?
        var result: Result<DriveFile, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { folder in
            result = Result { try DriveFile.select(in: folder) }
        }
        if let failure { throw failure }
        guard let result else { throw AppProblem("保存先を確認できません。") }
        return DriveLink(bookmark: try url.bookmarkData(options: .minimalBookmark),
                         name: url.lastPathComponent, file: try result.get())
    }

    private func access<T>(_ link: DriveLink, operation: (URL) throws -> T) throws -> (DriveLink, T) {
        var stale = false
        let folder = try URL(resolvingBookmarkData: link.bookmark, options: .withoutUI,
                             relativeTo: nil, bookmarkDataIsStale: &stale)
        guard folder.startAccessingSecurityScopedResource() else {
            throw AppProblem("連携を解除して同じフォルダを選び直してください。")
        }
        defer { folder.stopAccessingSecurityScopedResource() }
        var refreshed = link
        if stale { refreshed.bookmark = try folder.bookmarkData(options: .minimalBookmark) }
        refreshed.name = folder.lastPathComponent
        return (refreshed, try operation(folder.appendingPathComponent(link.filename)))
    }

    private func checkVersions(_ url: URL) throws {
        if let versions = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !versions.isEmpty {
            throw AppProblem("ファイルに複数のバージョンがあります。「ファイル」で確認してください。")
        }
    }

    func read(_ link: DriveLink) throws -> (DriveLink, Data?) {
        try access(link) { file in
            var failure: NSError?
            var result: Result<Data?, Error>?
            NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &failure) { url in
                result = Result {
                    try checkVersions(url)
                    return try DriveFile.read(url)
                }
            }
            if let failure {
                if failure.domain == NSCocoaErrorDomain,
                   [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) { return nil }
                throw failure
            }
            guard let result else { throw AppProblem("保存先を読み込めません。") }
            return try result.get()
        }
    }

    func write(_ bytes: Data, to link: DriveLink, replacing expected: Data?) throws -> DriveLink {
        try access(link) { file in
            var failure: NSError?
            var result: Result<Void, Error>?
            NSFileCoordinator().coordinate(writingItemAt: file, options: [], error: &failure) { url in
                result = Result {
                    try checkVersions(url)
                    try DriveFile.write(bytes, to: url, replacing: expected)
                }
            }
            if let failure { throw failure }
            guard let result else { throw AppProblem("保存先に書き込めません。") }
            try result.get()
        }.0
    }
}
