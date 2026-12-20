import Foundation

struct LocalStore {
    let directory: URL
    static let device = LocalStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    var file: URL { directory.appendingPathComponent("Progress.json") }
    var previous: URL { directory.appendingPathComponent("Previous.json") }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    func store(_ data: Data, pendingConflict: Bool = false) throws {
        try Progress.checkSize(data.count, operation: "端末保存")
        try requireNoPending()
        if pendingConflict { try requireSyncReview() }
        try write(data, to: file)
    }

    static func message(_ error: Error) -> String {
        if let error = error as? CocoaError, error.code == .fileWriteOutOfSpace {
            return "空き容量が不足しています。空き容量を確保して再試行してください。"
        }
        return error.localizedDescription
    }
}

extension LocalStore {
    struct Launch {
        let record: Progress
        let recovery: Recovery?
    }

    struct Recovery {
        let reason: String
        var original: URL?
        var candidate: Candidate?
        var retryOnly = false
    }

    struct Candidate {
        let url: URL
        let data: Data
        let record: Progress

        init(url: URL, library: [Workbook]) throws {
            self.url = url
            guard let data = try DriveFile.read(url) else { throw AppProblem("ファイルが見つかりません。") }
            self.data = data
            record = try Progress.restorable(data, library: library, operation: "復元後の保存")
        }
    }

    private var rejected: URL { directory.appendingPathComponent("Unreadable") }

    private func exists(_ url: URL) throws -> Bool {
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
            return true
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return false
        }
    }

    // Preserve exact input, including oversized files. A failed copy never
    // removes the source. Retrying the same launch does not duplicate it.
    private func preserve(_ url: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: rejected, withIntermediateDirectories: true)
        for copy in try fm.contentsOfDirectory(at: rejected, includingPropertiesForKeys: nil)
            where fm.contentsEqual(atPath: url.path, andPath: copy.path) { return copy }
        let copy = rejected.appendingPathComponent(UUID().uuidString)
        try fm.copyItem(at: url, to: copy)
        guard fm.contentsEqual(atPath: url.path, andPath: copy.path) else {
            throw AppProblem("原本の保管を確認できません。")
        }
        return copy
    }

    func open(library: [Workbook], linked: Bool) -> Launch {
        func waiting(_ recovery: Recovery?) -> Launch {
            Launch(record: .initial(library), recovery: recovery)
        }
        do {
            if try exists(pending) {
                guard let old = try DriveFile.read(pending) else { throw CocoaError(.fileReadNoSuchFile) }
                _ = try Progress.decode(old, library: library)
                try movePending(to: file)
            }
            var issue = Recovery(reason: "このiPadの学習記録が見つかりません。")
            if try exists(file) {
                do {
                    guard let data = try DriveFile.read(file) else { throw CocoaError(.fileReadNoSuchFile) }
                    let current = try Progress.decode(data, library: library)
                    _ = try current.encoded(for: "移行後の保存")
                    return Launch(record: current, recovery: nil)
                } catch let error as Progress.MissingWorkbooks {
                    throw error
                } catch is CocoaError {
                    throw AppProblem("このiPadの学習記録にアクセスできません。")
                } catch {
                    issue = Recovery(reason: "学習記録を読み込めません。\(error.localizedDescription)")
                    issue.original = try preserve(file)
                }
            } else if !linked, try !exists(previous), try !exists(rejected), try !exists(syncReview) {
                return waiting(nil)
            }
            if try exists(previous) {
                do {
                    issue.candidate = try Candidate(url: previous, library: library)
                } catch let error as Progress.MissingWorkbooks {
                    throw error
                } catch let error as CocoaError {
                    throw error
                } catch {
                    _ = try preserve(previous)
                    issue = Recovery(reason: issue.reason + "\n退避分も読み込めません。\(error.localizedDescription)",
                                     original: issue.original)
                }
            }
            return waiting(issue)
        } catch let error as Progress.MissingWorkbooks {
            return waiting(Recovery(reason: error.localizedDescription, retryOnly: true))
        } catch {
            return waiting(Recovery(reason: "記録の確認または別保管ができません。\(Self.message(error))\n端末のロックや空き容量を確認して再試行してください。",
                                    retryOnly: true))
        }
    }
}

extension LocalStore {
    // Recovery and unresolved conflicts both invalidate the last sync point.
    var syncReview: URL { directory.appendingPathComponent("ReviewSync") }

    private var hasReviewMarker: Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: syncReview.path)
        return attributes?[.type] as? FileAttributeType == .typeRegular
    }

    func requireSyncReview() throws {
        // Retry a failed marker before saving edits. The old anchor may still be
        // on disk if the app exits before UserDefaults flushes the change.
        if !hasReviewMarker { try write(Data(), to: syncReview) }
    }

    func syncAnchor(_ lastSync: UUID?) throws -> UUID? {
        try exists(syncReview) ? nil : lastSync
    }

    func finishComparison() {
        // Leaving the marker on failure only requires another comparison.
        if hasReviewMarker { try? FileManager.default.removeItem(at: syncReview) }
    }

    func recover(_ issue: Recovery, from candidate: Candidate?, library: [Workbook]) throws -> Progress {
        guard !issue.retryOnly else { throw AppProblem(issue.reason) }
        let restored = try (candidate?.verified() ?? Progress.initial(library)).asImport()
        let data = try restored.encoded(for: "復元後の保存")
        _ = try Progress.decode(data, library: library)
        if let original = issue.original {
            guard FileManager.default.contentsEqual(atPath: original.path, andPath: file.path) else {
                throw AppProblem("端末の記録が変わりました。読み込みを再試行してください。")
            }
        } else if try exists(file) {
            throw AppProblem("端末の記録が見つかりました。読み込みを再試行してください。")
        }
        try requireSyncReview()
        try store(data)
        return restored
    }
}

extension LocalStore.Candidate {
    func verified() throws -> Progress {
        guard try DriveFile.read(url) == data else {
            throw AppProblem("選んだ記録が変わりました。読み込みをやり直して内容を確認してください。")
        }
        return record
    }
}

extension LocalStore {
    var pending: URL { directory.appendingPathComponent("PendingPrevious.json") }

    // All three names live in the same directory. Publishing Previous is
    // the commit point. Before that, a restart rolls back using Pending.
    private func movePending(to destination: URL) throws {
        guard rename(pending.path, destination.path) == 0 else {
            throw AppProblem("学習記録の入れ替えができません。空き容量とアクセス権を確認して再試行してください。")
        }
    }

    func replace(_ data: Data, library: [Workbook], pendingConflict: Bool = false) throws {
        _ = try Progress.decode(data, library: library)
        try requireNoPending()
        if pendingConflict { try requireSyncReview() }
        guard let old = try DriveFile.read(file) else {
            try store(data)
            return
        }
        _ = try Progress.restorable(old, library: library, operation: "退避後の復元")
        try write(old, to: pending)
        do {
            try write(data, to: file)
            try movePending(to: previous)
        } catch {
            try movePending(to: file)
            throw error
        }
    }

    private func requireNoPending() throws {
        if try exists(pending) {
            throw AppProblem("前回の入れ替えが未完了です。アプリを開き直してください。")
        }
    }
}
