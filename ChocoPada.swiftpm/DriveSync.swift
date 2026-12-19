import Foundation

extension Study {
    func disconnectDrive() {
        guard recovery == nil, !syncing, drive != nil else { return }
        cloudTask?.cancel()
        drive = nil
        driveWarning = nil
        conflict = nil
        driveConflictBytes = nil
        cloudText = "このiPadに保存"
    }

    func syncDrive(selecting folder: URL? = nil, choice: DriveAction? = nil) async {
        guard recovery == nil, !cloudEnabled, !syncing, !loading else { return }
        guard conflict == nil || choice != nil else { return }
        guard writing == nil, !checking else { scheduleSync(); return }
        syncing = true
        driveWarning = nil
        cloudText = "フォルダを確認中"
        defer {
            syncing = false
            if resyncNeeded {
                resyncNeeded = false
                scheduleSync()
            }
        }

        do {
            let source: DriveLink
            if let folder {
                source = try await driveFolder.select(folder)
            } else if let drive {
                source = drive
            } else { return }

            guard recovery == nil else { return }
            let initial = state.revision
            var (link, bytes) = try await driveFolder.read(source)
            guard recovery == nil else { return }
            let incoming = try bytes.map { try Progress.decode($0, library: books) }
            if let incoming, incoming.revision == nil {
                throw AppProblem("更新情報のないファイルです。「JSONを読み込む」で取り込んでください。")
            }
            var action = try DriveAction.decide(local: state.revision, remote: incoming?.revision,
                                                anchor: store.syncAnchor(link.anchor), creating: folder != nil)
            if let choice, conflict != nil {
                // A choice is valid for the exact pair shown in Settings only.
                guard bytes == driveConflictBytes, state.revision == initial else {
                    conflict = incoming
                    driveConflictBytes = bytes
                    cloudText = "記録が変わりました。もう一度選んでください"
                    return
                }
                action = choice
            }

            switch action {
            case .conflict:
                drive = link
                conflict = incoming
                driveConflictBytes = bytes
                cloudText = "設定で残す記録を選んでください"
                return
            case .download:
                guard let incoming else { return }
                guard writing == nil, !checking else {
                    drive = link
                    scheduleSync()
                    return
                }
                try replace(with: incoming, imported: false)
                link.anchor = incoming.revision
            case .upload:
                if state.revision == nil {
                    state.revision = UUID()
                    state.modified = Date()
                }
                // Store this exact revision locally before advancing the folder.
                let snapshot = try state.encoded(for: "フォルダ保存")
                do {
                    try store.store(snapshot)
                    saved = true
                } catch {
                    saved = false
                    throw error
                }
                let revision = state.revision
                link = try await driveFolder.write(snapshot, to: link, replacing: bytes)
                guard recovery == nil else { return }
                link.anchor = revision
                if state.revision != revision { resyncNeeded = true }
            case .unchanged:
                link.anchor = state.revision
            }
            drive = link
            store.finishComparison()
            conflict = nil
            driveConflictBytes = nil
            cloudText = "フォルダに保存済み"
        } catch {
            cloudText = drive == nil ? "フォルダを設定できませんでした" : "同期を保留中"
            driveWarning = LocalStore.message(error)
        }
    }
}
