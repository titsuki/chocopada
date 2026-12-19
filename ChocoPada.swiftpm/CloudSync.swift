import Foundation
#if CLOUD_SYNC
import CloudKit
#endif

// The default build has no CloudKit entitlement. It never opens a container.
extension Study {
    func scheduleSync() {
        guard syncEnabled, conflict == nil else { return }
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
        guard drive == nil else { return }
        cloudEnabled = enabled
        UserDefaults.standard.set(enabled,forKey: "cloudEnabled")
        cloudTask?.cancel()
        conflict = nil
        if enabled { Task { await sync() } }
        else { cloudText = "このiPadに保存" }
    }

    func sync(preferLocal: Bool = false) async {
        if drive != nil {
            await syncDrive(choice: preferLocal ? .upload : nil)
            return
        }
        #if CLOUD_SYNC
        guard cloudEnabled, !syncing, !loading else { return }
        guard writing == nil, !checking else { scheduleSync(); return }
        guard conflict == nil || preferLocal else { return }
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
            let defaults = UserDefaults.standard
            if let previous = defaults.string(forKey: "syncAccount"), previous != user {
                setCloud(false)
                throw AppProblem("iCloudのアカウントが変わりました。以前の記録を保護するため同期を停止しました。")
            }
            defaults.set(user,forKey: "syncAccount")
            let anchor = defaults.string(forKey: "lastSync")
            let id = CKRecord.ID(recordName: "progress-v1")
            let record: CKRecord
            var remote: Progress?
            do {
                let fetched = try await database.record(for: id)
                guard let url = (fetched["snapshot"] as? CKAsset)?.fileURL else {
                    throw AppProblem("iCloudの記録を読み込めません。")
                }
                remote = try Progress.decode(Data(contentsOf: url), library: books)
                record = fetched
            } catch let issue as CKError where issue.code == .unknownItem {
                record = CKRecord(recordType: "StudyProgress", recordID: id)
            }
            guard cloudEnabled, !Task.isCancelled else { return }
            guard state.revision == initial, writing == nil, !checking else { scheduleSync(); return }
            if let remote, let incoming = remote.revision {
                if incoming == initial {
                    markSynced(incoming)
                    return
                }
                if incoming.uuidString != anchor && !(preferLocal && incoming == cloudChoiceID) {
                    if initial == nil || initial?.uuidString == anchor {
                        try replace(with: remote,imported: false)
                        markSynced(incoming)
                    } else {
                        cloudChoiceID = incoming
                        conflict = remote
                        cloudText = "同期する記録を選んでください"
                    }
                    return
                }
            } else if remote != nil {
                throw AppProblem("iCloudのデータ形式に対応していません。")
            }
            guard let revision = initial else {
                cloudText = "最初の学習後に同期します"
                return
            }
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try JSONEncoder().encode(state).write(to: temp, options: .atomic)
            defer { try? FileManager.default.removeItem(at: temp) }
            record["snapshot"] = CKAsset(fileURL: temp)
            _ = try await database.save(record)
            markSynced(revision)
            if state.revision != revision { scheduleSync() }
        } catch {
            if !Task.isCancelled { cloudText = "同期を保留中。\(error.localizedDescription)" }
        }
        #else
        cloudText = "このiPadに保存"
        #endif
    }

    func markSynced(_ revision: UUID) {
        UserDefaults.standard.set(revision.uuidString,forKey: "lastSync")
        conflict = nil
        cloudChoiceID = nil
        cloudText = "iCloudと同期済み"
    }

    func useRemote() {
        if drive != nil {
            Task { await syncDrive(choice: .download) }
            return
        }
        guard let remote = conflict, let version = remote.revision else { return }
        do {
            try replace(with: remote,imported: false)
            markSynced(version)
        } catch { self.error = error.localizedDescription }
    }
}
