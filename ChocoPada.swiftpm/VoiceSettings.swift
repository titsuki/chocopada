import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor struct VoiceSettings: View {
    @AppStorage("homeVoicePack") private var selected = ""
    @State private var packs: [VoicePack] = []
    @State private var choosing = false
    @State private var importing = false
    @State private var removing: VoicePack?
    @State private var message = ""

    var body: some View {
        Form {
            Section("ホームで使う声") {
                option("", "iPadの標準音声")
                ForEach(packs) { pack in
                    option(pack.id, "\(pack.manifest.title)　v\(pack.manifest.version)")
                        .swipeActions {
                            Button("削除", role: .destructive) { removing = pack }
                        }
                }
            }
            Section {
                if importing {
                    ProgressView("音声を確認中…")
                } else {
                    Button("音声パックを追加") { choosing = true }
                }
                if !message.isEmpty { Text(message).font(.callout) }
            } footer: {
                Text("ZIPを展開し、voice.json と音声が入ったフォルダを選びます。音声はこのiPadにコピーされ、学習記録には含まれません。未収録の台詞や日付は標準音声で読み上げます。")
            }
        }
        .disabled(importing)
        .navigationTitle("アヒルの声")
        .onAppear {
            packs = VoiceStore.local.installed()
            if !packs.contains(where: { $0.id == selected }) { selected = "" }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder): install(folder)
            case .failure(let error): message = error.localizedDescription
            }
        }
        .alert(item: $removing) { pack in
            Alert(title: Text("「\(pack.manifest.title)」を削除しますか？"),
                  message: Text("このiPadにコピーした音声だけを削除します。"),
                  primaryButton: .destructive(Text("削除")) {
                      do {
                          try VoiceStore.local.remove(pack.id)
                          if selected == pack.id { selected = "" }
                          packs.removeAll { $0.id == pack.id }
                          message = ""
                      } catch { message = error.localizedDescription }
                  }, secondaryButton: .cancel(Text("キャンセル")))
        }
    }

    private func option(_ key: String, _ label: String) -> some View {
        Button {
            selected = key
            message = ""
        } label: {
            HStack {
                Text(label)
                Spacer()
                if selected == key { Image(systemName: "checkmark") }
            }
        }
        .accessibilityValue(selected == key ? "選択中" : "")
    }

    private func install(_ folder: URL) {
        importing = true
        message = ""
        Task {
            defer { importing = false }
            do {
                let pack = try await Task.detached(priority: .userInitiated) {
                    let scoped = folder.startAccessingSecurityScopedResource()
                    defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
                    return try VoiceStore.local.install(from: folder) { url in
                        try autoreleasepool {
                            guard let audio = try? AVAudioPlayer(contentsOf: url),
                                  audio.duration > 0, audio.duration <= 30 else {
                                throw VoiceError("30秒以内の音声を確認してください。\(url.lastPathComponent)")
                            }
                        }
                    }
                }.value
                packs = VoiceStore.local.installed()
                selected = pack.id
                message = "「\(pack.manifest.title)」を追加しました。ホームの吹き出しで試せます。"
            } catch {
                message = "追加できませんでした。\(error.localizedDescription)"
            }
        }
    }
}
