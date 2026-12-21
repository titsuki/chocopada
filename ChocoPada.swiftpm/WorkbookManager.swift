import SwiftUI
import UniformTypeIdentifiers

@MainActor struct WorkbookManager: View {
    @ObservedObject var study: Study
    @State private var importing = false
    @State private var incoming: Workbook?
    @State private var removing: Workbook?
    @State private var removalWarning = ""
    @State private var status = ""
    @State private var exporting = false
    @State private var filename = ""
    @State private var file: BackupFile?

    var body: some View {
        List {
            Section {
                Button { importing = true } label: {
                    Label("問題集を追加・更新", systemImage: "square.and.arrow.down")
                }
                if !status.isEmpty { Text(status).font(.callout) }
            } footer: {
                Text("「ファイル」から問題集のJSONを選びます。同じIDでバージョンが新しいものを読み込むと更新できます。")
            }
            Section("登録済み") {
                ForEach(study.catalog.packs) { pack in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pack.title).bold()
                            Text(details(pack)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            Button {
                                do {
                                    file = BackupFile(try pack.exportData())
                                    filename = pack.id + ".pack.json"
                                    exporting = true
                                } catch { exportFailed(error) }
                            } label: { Label("JSONを書き出す", systemImage: "square.and.arrow.up") }
                            Button(role: .destructive) { confirmRemoval(pack) } label: {
                                Label("削除", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
                        }.accessibilityLabel("\(pack.title)の管理")
                    }
                }
            }
            let available = study.books.filter { study.state.hidden?.contains($0.id) == true }
            if !available.isEmpty {
                Section("同梱版を再追加") {
                    ForEach(available) { pack in
                        Button {
                            change { $0.restore(pack.id, bundled: study.books) }
                        } label: { Label(pack.title, systemImage: "plus.circle") }
                    }
                }
            }
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json,
                      defaultFilename: filename) { result in
            switch result {
            case .success: status = "問題集を書き出しました。"
            case .failure(let error): exportFailed(error)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                incoming = try Workbook.read(url)
            } catch { status = error.localizedDescription }
        }
        .alert("問題集を登録しますか？", isPresented: present($incoming), presenting: incoming) { pack in
            Button(study.catalog.packs.contains { $0.id == pack.id } ? "更新" : "追加") {
                change { try $0.install(pack, bundled: study.books) }
            }
            Button("キャンセル", role: .cancel) {}
        } message: { pack in
            Text(preview(pack))
        }
        .alert("問題集を削除しますか？", isPresented: present($removing), presenting: removing) { pack in
            Button("削除", role: .destructive) {
                change { $0.remove(pack.id, bundled: study.books) }
            }
            Button("キャンセル", role: .cancel) {}
        } message: { pack in
            Text("\(removalWarning)\n\n「\(pack.title)」の途中経過・最高点と該当する復習問題を削除します。学習カレンダーは残ります。")
        }
    }

    private func exportFailed(_ error: Error) {
        status = "問題集を書き出せませんでした。\(error.localizedDescription) 再利用する場合は削除しないでください。"
    }

    private func confirmRemoval(_ pack: Workbook) {
        do {
            _ = try pack.exportData()
            removalWarning = "再利用する場合は、書き出しが完了したことを確認してください。"
        } catch {
            removalWarning = "この問題集は単体で書き出せません。\(error.localizedDescription) 元のJSONがない場合は削除しないでください。"
        }
        removing = pack
    }

    private func present(_ value: Binding<Workbook?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func details(_ pack: Workbook) -> String {
        return "\(pack.id)　 v\(pack.version)　 スキーマ \(pack.schema)　 \(pack.lessons.count)レッスン・\(pack.count)問"
    }

    private func preview(_ pack: Workbook) -> String {
        var text = pack.title + "\n" + details(pack)
        if !Workbook.supportedSchemas.contains(pack.schema) {
            text += "\nこのアプリが対応していない項目は、保存や書き出しの際に失われます。元のJSONを保管してください。"
        }
        if let current = study.catalog.packs.first(where: { $0.id == pack.id }) {
            text += "\n「\(current.title)」 v\(current.version) を置き換えます。問題の構成や答えが変わるレッスンは最初からになります。"
        }
        let hosts = Set(pack.lessons.compactMap { URL(string: $0.audioURL ?? "")?.host })
        if !hosts.isEmpty { text += "\n音声の取得先　" + hosts.sorted().joined(separator: "、") }
        if pack.lessons.contains(where: \.hasYouTube) {
            text += "\n動画の問題を開くと YouTube に接続し、指定区間を再生できます。"
        }
        return text
    }

    private func change(_ edit: (inout Progress) throws -> Void) {
        do {
            var next = study.state
            try edit(&next)
            try study.replace(with: next, imported: true)
            status = "問題集の一覧を更新しました。"
        } catch { status = error.localizedDescription }
    }
}
