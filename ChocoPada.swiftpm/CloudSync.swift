import Foundation
#if CLOUD_SYNC
import CloudKit
#endif

// The default build has no CloudKit entitlement. It never opens a container.
extension Study {
    func scheduleSync() {
        guard recovery == nil, syncEnabled, conflict == nil else { return }
        if drive != nil { cloudText = "フォルダへの保存待ち" }
        if syncing {
            resyncNeeded = true
            return
        }
        cloudTask?.cancel()
        cloudTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled { await self?.sync() }
        }
    }

    func setCloud(_ enabled: Bool) {
        guard recovery == nil, drive == nil else { return }
        cloudEnabled = enabled
        UserDefaults.standard.set(enabled,forKey: "cloudEnabled")
        cloudTask?.cancel()
        conflict = nil
        if enabled { Task { await sync() } }
        else { cloudText = "このiPadに保存" }
    }

    func sync(preferLocal: Bool = false, preferRemote: Bool = false) async {
        guard recovery == nil else { return }
        if drive != nil {
            await syncDrive(choice: preferLocal ? .upload : nil)
            return
        }
        #if CLOUD_SYNC
        guard cloudEnabled, !syncing, !loading else { return }
        guard writing == nil, !checking else { scheduleSync(); return }
        guard conflict == nil || preferLocal || preferRemote else { return }
        syncing = true
        defer {
            syncing = false
            if resyncNeeded {
                resyncNeeded = false
                scheduleSync()
            }
        }
        let initial = state.revision
        cloudText = "iCloudと同期中"
        do {
            let container = CKContainer.default()
            let database = container.privateCloudDatabase
            let user = try await container.userRecordID().recordName
            guard recovery == nil, cloudEnabled else { return }
            let defaults = UserDefaults.standard
            if let previous = defaults.string(forKey: "syncAccount"), previous != user {
                setCloud(false)
                throw AppProblem("iCloudのアカウントが変わりました。以前の記録を保護するため同期を停止しました。")
            }
            defaults.set(user,forKey: "syncAccount")
            let anchor = try store.syncAnchor(defaults.string(forKey: "lastSync").flatMap(UUID.init(uuidString:)))
            let id = CKRecord.ID(recordName: "progress-v1")
            let record: CKRecord
            var remote: Progress.Snapshot?
            do {
                let fetched = try await database.record(for: id)
                guard let url = (fetched["snapshot"] as? CKAsset)?.fileURL else {
                    throw AppProblem("iCloudの記録を読み込めません。")
                }
                guard let data = try DriveFile.read(url) else { throw AppProblem("同期先を読み込めません。") }
                remote = try Progress.snapshot(data, library: books)
                record = fetched
            } catch let issue as CKError where issue.code == .unknownItem {
                record = CKRecord(recordType: "StudyProgress", recordID: id)
            }
            guard recovery == nil, cloudEnabled, !Task.isCancelled else { return }
            guard state.revision == initial, writing == nil, !checking else { scheduleSync(); return }
            if let remote, let incoming = remote.record.revision {
                var action = try DriveAction.decide(local: state, remote: remote, anchor: anchor, creating: false)
                if action != .unchanged && (preferLocal || preferRemote) {
                    guard conflict == remote.record else {
                        conflict = remote.record
                        cloudText = "記録が変わりました。もう一度選んでください"
                        return
                    }
                    action = preferLocal ? .upload : .download
                }
                switch action {
                case .unchanged:
                    markSynced(incoming)
                    return
                case .conflict:
                    conflict = remote.record
                    defaults.removeObject(forKey: "lastSync")
                    try store.requireSyncReview()
                    cloudText = "同期する記録を選んでください"
                    return
                case .download:
                    try replace(with: remote.forDevice(), imported: false)
                    markSynced(incoming)
                    if remote.needsRevision { resyncNeeded = true }
                    return
                case .upload:
                    if incoming == initial { state = state.asImport() }
                }
            } else if preferLocal || preferRemote {
                throw AppProblem("同期先の記録が変わりました。再確認してください。")
            } else if remote != nil {
                throw AppProblem("iCloudのデータ形式に対応していません。")
            }
            guard let revision = state.revision else {
                cloudText = "最初の学習後に同期します"
                return
            }
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let snapshot = try state.encoded(for: "iCloudへの保存")
            try store.store(snapshot)
            try snapshot.write(to: temp, options: .atomic)
            defer { try? FileManager.default.removeItem(at: temp) }
            record["snapshot"] = CKAsset(fileURL: temp)
            _ = try await database.save(record)
            guard recovery == nil, cloudEnabled else { return }
            markSynced(revision)
            if state.revision != revision { scheduleSync() }
        } catch {
            if !Task.isCancelled { cloudText = "同期を保留中。\(LocalStore.message(error))" }
        }
        #else
        cloudText = "このiPadに保存"
        #endif
    }

    func markSynced(_ revision: UUID) {
        guard recovery == nil else { return }
        UserDefaults.standard.set(revision.uuidString,forKey: "lastSync")
        store.finishComparison()
        conflict = nil
        cloudText = "iCloudと同期済み"
    }

    func useRemote() {
        guard recovery == nil, conflict != nil else { return }
        if drive != nil {
            Task { await syncDrive(choice: .download) }
        } else {
            Task { await sync(preferRemote: true) }
        }
    }
}
