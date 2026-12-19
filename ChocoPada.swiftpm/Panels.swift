import SwiftUI
import UniformTypeIdentifiers

@MainActor struct Panels: View {
    @ObservedObject var study: Study
    let page: Panel
    @State private var category = 0
    @State private var title = ""
    @State private var rows = ""
    @State private var warning = ""

    private var heading: String {
        switch page {
        case .library: return "問題集"
        case .test: return "級テスト"
        case .calendar: return "学習カレンダー"
        case .settings: return "設定"
        case .summary: return study.title
        }
    }
    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .library: library
                case .test: exams
                case .calendar: Stamps(study:study)
                case .settings: Preferences(study:study)
                case .summary: if study.hasLesson { summary }
                }
            }
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) {
                    Button("閉じる") { study.panel = nil }
                }
            }
        }.tint(Color.royal)
    }

    private var library: some View {
        VStack {
            Picker("種類",selection:$category) {
                Text("教材").tag(0)
                Text("復習 \(study.state.review.count)").tag(1)
                Text("自作").tag(2)
                Text("管理").tag(3)
            }.pickerStyle(.segmented).padding(.horizontal)
            switch category {
            case 0:
                List {
                    ForEach(study.catalog.packs) { pack in
                        NavigationLink {
                            List {
                                if pack.lessons.contains(where: { $0.audioURL != nil }) {
                                    Text("各問の音声をネットから取得します。再生できない場合は端末で読み上げます。").font(.footnote)
                                }
                                ForEach(pack.lessons) { book in
                                    lesson(pack.key(for: book), book)
                                }
                            }.navigationTitle(pack.title)
                        } label: {
                            VStack(alignment:.leading, spacing:5) {
                                Text(pack.title).font(.headline).foregroundStyle(Color.navy)
                                Text("\(pack.lessons.count)レッスン・\(pack.count)問")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical,6)
                        }
                    }
                    Button { category = 3 } label: {
                        Label("問題集を追加・更新・削除", systemImage:"books.vertical")
                    }
                }
            case 1:
                List {
                    if study.state.review.isEmpty {
                        Text("間違えた問題やヒントを使った問題がここに入ります。")
                    } else {
                        Button("まとめて復習する") { study.select("r",restart:true) }
                        ForEach(study.state.review,id:\.self) { key in
                            if let ref = QuestionRef(key) { phrase(ref) }
                        }
                    }
                }
            case 2:
                List {
                    ForEach(study.catalog.packs.filter { study.state.authored?.contains($0.id) == true }) { pack in
                        ForEach(pack.lessons) { book in
                            lesson(pack.key(for: book), book)
                        }
                    }
                    editor
                }.scrollDismissesKeyboard(.interactively)
            default: WorkbookManager(study: study)
            }
        }
    }

    private func lesson(_ key: String, _ book: Lesson) -> some View {
        let session = study.state.sessions[key]
        let prefix = book.page.map { "p.\($0)　" } ?? ""
        let info = prefix + (book.topic ?? book.level.map { "\($0)級" } ?? "練習")
        let best = study.state.best[key].map { "　最高 \($0)問正解" } ?? ""
        return Button { study.select(key) } label: {
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text(book.title).font(.headline).foregroundStyle(Color.navy)
                    Text("\(info)　\(book.items.count)問" + best).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(session.map { $0.ended ? "もう一度" : "\($0.results.count) / \(book.items.count)" } ?? "開始")
                Image(systemName:"chevron.right").font(.caption)
            }.padding(.vertical,6)
        }.swipeActions {
            Button("最初から") { study.select(key,restart:true) }.tint(Color.royal)
        }
    }

    private var editor: some View {
        Section("問題を追加") {
            TextField("レッスン名",text:$title)
            Text("韓国語と日本語を | またはタブで区切り、1行に1問ずつ入力します。\n좋은 아침이에요|おはようございます。")
                .font(.callout).foregroundStyle(.secondary)
            TextEditor(text:$rows).frame(minHeight:120).autocorrectionDisabled()
                .accessibilityLabel("問題と訳")
            if !warning.isEmpty { Text(warning).foregroundStyle(.red) }
            Button("登録して始める") {
                let lines = rows.precomposedStringWithCanonicalMapping.split(whereSeparator:{ $0.isNewline })
                let items = lines.map { line in
                    String(line).components(separatedBy:CharacterSet(charactersIn:"|\t")).map {
                        $0.trimmingCharacters(in:.whitespacesAndNewlines)
                    }
                }
                let b = PersonalLesson(title:title.trimmingCharacters(in:.whitespacesAndNewlines),items:items)
                guard b.isValid else {
                    warning = "レッスン名と書式を確認してください。韓国語はハングルで、1回に200問までです。"
                    return
                }
                do { try study.addCustom(b) } catch { warning = error.localizedDescription }
            }
        }
    }

    private var exams: some View {
        List {
            Text("アプリ独自の級です。各級からランダムに10問出題し、8問正解で合格です。手書きは1文字ずつ「判定する」を押します。誤答でその問題は終了し、ヒントは使えません。").font(.callout)
            ForEach(1...6,id:\.self) { grade in
                let key = "t\(grade)"
                let label = ["入門","基礎","日常会話","応用","中上級","上級"][grade-1]
                let best = study.state.best[key]
                let available = study.catalog.examPool(grade).count >= 10
                Button { study.select(key) } label: {
                    HStack {
                        Image(systemName:(best ?? 0) >= 8 ? "medal.fill" : "medal")
                            .font(.title).foregroundStyle((best ?? 0) >= 8 ? Color.orange : Color.secondary)
                        VStack(alignment:.leading,spacing:4) {
                            Text("\(grade)級　\(label)").bold().foregroundStyle(Color.navy)
                            Text(best.map { "最高 \($0) / 10" + ($0 >= 8 ? "　合格済み" : "") } ?? "未受験")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(available ? (study.state.sessions[key]?.ended == false ? "続きから" : "挑戦する") : "問題不足")
                    }.padding(.vertical,6)
                }.disabled(!available)
            }
        }
    }

    @ViewBuilder private func phrase(_ ref: QuestionRef) -> some View {
        if let item = study.catalog.questions[ref] {
            VStack(alignment:.leading,spacing:5) {
                Text(item.original ?? item.answer).bold()
                Text(item.prompt).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var summary: some View {
        let r = study.round
        return List {
            Section {
                VStack(spacing:10) {
                    Image(systemName:"checkmark.seal.fill").font(.largeTitle).foregroundStyle(Color.pine)
                    Text("\(r.score) / \(r.items.count) 問正解").font(.title.bold())
                    Text(study.exam ? (r.score >= 8 ? "合格！" : "あと\(8-r.score)問で合格") : "おつかれさまでした！")
                }.frame(maxWidth:.infinity).padding()
                if let next = study.catalog.nextLesson(after: study.state.current) {
                    Button("次のレッスン") { study.select(next) }
                }
                if !study.state.review.isEmpty {
                    Button("復習リストに挑戦") { study.select("r",restart:true) }
                }
                if study.state.current != "r" {
                    Button("もう一度") { study.select(study.state.current,restart:true) }
                }
                Button("問題集へ") { study.panel = .library }
            }
            Section("答え合わせ") {
                ForEach(r.results.indices,id:\.self) { i in
                    HStack {
                        phrase(r.items[i])
                        Spacer()
                        Text(r.results[i] ? "○" : "復習").foregroundStyle(r.results[i] ? Color.pine : Color.orange)
                    }
                }
            }
        }
    }
}

@MainActor struct Stamps: View {
    @ObservedObject var study: Study
    @State private var offset = 0
    private let cal = Calendar(identifier:.gregorian)

    var body: some View {
        let start = cal.dateInterval(of:.month,for:Date())!.start
        let first = cal.date(byAdding:.month,value:offset,to:start)!
        let blanks = cal.component(.weekday,from:first)-1
        let days = cal.range(of:.day,in:.month,for:first)!.count
        return ScrollView {
            VStack(spacing:22) {
                HStack {
                    Button { offset -= 1 } label: { Image(systemName:"chevron.left.circle").font(.title) }.accessibilityLabel("前月")
                    Spacer()
                    Text("\(String(cal.component(.year,from:first)))年\(cal.component(.month,from:first))月").font(.title2.bold())
                    Spacer()
                    Button { offset += 1 } label: { Image(systemName:"chevron.right.circle").font(.title) }.accessibilityLabel("翌月")
                }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:7),spacing:8) {
                    ForEach(["日","月","火","水","木","金","土"],id:\.self) { Text($0).font(.footnote.bold()).foregroundStyle(.secondary) }
                    ForEach(0..<(blanks+days),id:\.self) { i in
                        if i < blanks { Color.clear.frame(height:60) }
                        else { cell(i-blanks+1, first:first) }
                    }
                }
                HStack {
                    Label("\(study.state.streak)日連続",systemImage:"flame.fill").foregroundStyle(.orange)
                    Spacer()
                    Text("累計 \(study.state.total)問").bold()
                }
                Text("1問終えるとスタンプがつきます。スタンプの下は正解数と解答数です。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("今月に戻る") { offset = 0 }
            }.padding(22)
        }
    }

    private func cell(_ day: Int,first:Date) -> some View {
        let date = cal.date(byAdding:.day,value:day-1,to:first)!
        let record = study.state.history[StudyDay.key(date)]
        return VStack(spacing:3) {
            Text("\(day)").font(.headline).frame(width:36,height:36)
                .background(cal.isDateInToday(date) ? Color.royal.opacity(0.13) : .clear,in:Circle())
                .overlay {
                    if record != nil {
                        ZStack {
                            Circle().stroke(Color.red.opacity(0.78),lineWidth:2)
                            Image(systemName:"star.fill").font(.caption).offset(x:13,y:-13)
                        }.rotationEffect(.degrees(-10)).foregroundStyle(.red)
                    }
                }
            Text(record.map { "\($0.correct)/\($0.count)" } ?? " ").font(.caption2).lineLimit(1).minimumScaleFactor(0.55)
        }.frame(height:60)
    }
}

@MainActor struct Preferences: View {
    @ObservedObject var study: Study
    @State private var file: BackupFile?
    @State private var importing = false
    @State private var choosingFolder = false
    @State private var confirmDisconnect = false
    @State private var exporting = false
    @State private var pending: Progress?
    @State private var confirmImport = false
    @State private var chooseCloud = false
    @State private var status = ""
    private var previous: URL { LocalStore.file.deletingLastPathComponent().appendingPathComponent("Previous.json") }

    private func bind<T>(_ key: WritableKeyPath<Progress,T>) -> Binding<T> {
        Binding(get:{ study.state[keyPath:key] },set:{ value in
            study.state[keyPath:key] = value
            study.changed()
        })
    }

    var body: some View {
        Form {
            Section("書き取り") {
                Toggle("Apple Pencilのみで書く",isOn:bind(\.pen))
                Picker("ペンを離してから判定まで",selection:bind(\.delay)) {
                    Text("手動").tag(0)
                    ForEach([500,820,1200,1600],id:\.self) { delay in
                        Text("\(Double(delay)/1000, specifier:"%.2f")秒").tag(delay)
                    }
                }
                Toggle("次の問題を自動で読み上げる",isOn:bind(\.auto))
                Toggle("正解音",isOn:bind(\.sound))
                Text("判定が早すぎるときは1.6秒か手動を選んでください。級テストは常に手動です。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            cloud
            Section {
                Text("\(study.state.total)問  ・  \(study.state.history.count)日分の記録")
                Text("学習記録の保存形式 \(study.state.version.description)")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("ファイルに書き出す") {
                    do { file = BackupFile(try JSONEncoder().encode(study.state)); exporting = true }
                    catch { status = error.localizedDescription }
                }
                Button("JSONを読み込む") { choosingFolder = false; importing = true }
                if FileManager.default.fileExists(atPath:previous.path) {
                    Button("前回入れ替える前の記録を復元") { read(previous) }
                }
                Text("Safari版は「設定」→「書き出す」で作ったファイルを選んでください。書きかけの手書き線はSafari版から移せません。")
                    .font(.footnote).foregroundStyle(.secondary)
                if !status.isEmpty { Text(status).font(.callout) }
            } header: {
                Text("学習データ")
            } footer: {
                VStack(spacing:4) {
                    BrandLogo(size: 84).accessibilityHidden(true).padding(.bottom, 4)
                    Text(Brand.name).font(.headline)
                    Text(Brand.tagline).font(.footnote)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth:.infinity).padding(.top,12)
            }
        }
        .fileExporter(isPresented:$exporting,document:file,contentType:.json,defaultFilename:"\(Brand.name)-\(StudyDay.key())") { result in
            switch result {
            case .success: status = "保存しました。"
            case .failure(let error): status = error.localizedDescription
            }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:choosingFolder ? [.folder] : [.json]) { result in
            switch result {
            case .success(let url) where choosingFolder:
                Task { await study.syncDrive(selecting: url) }
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                read(url)
            case .failure(let error): status = error.localizedDescription
            }
        }
        .alert("学習データを入れ替えますか？",isPresented:$confirmImport) {
            Button("入れ替える",role:.destructive) {
                guard let pending else { return }
                do {
                    try study.replace(with:pending,imported:true)
                    status = "復元しました。"
                } catch { status = error.localizedDescription }
            }
            Button("キャンセル",role:.cancel) {}
        } message: {
            Text("現在の\(study.state.total)問分の記録を、選んだ\(pending?.total ?? 0)問分に入れ替えます。追加した問題集と設定も入れ替わります。同期が有効な場合は保存先にも反映されます。")
        }
    }
    private func read(_ url: URL) {
        do {
            pending = try Progress.decode(Data(contentsOf:url),library:study.books)
            confirmImport = true
        } catch { status = "読み込めませんでした。\(error.localizedDescription)" }
    }
    private func summary(_ progress: Progress) -> String {
        let date = progress.modified?.formatted(date: .numeric, time: .shortened) ?? "更新日時なし"
        return "\(progress.total)問  ・  \(date)"
    }

    private var cloud: some View {
        Section("保存先") {
            Label("このiPadに自動保存",systemImage:"ipad")
            #if CLOUD_SYNC
            if study.drive == nil {
                Toggle("iCloudと同期",isOn:Binding(get:{ study.cloudEnabled },set:{ study.setCloud($0) }))
                    .disabled(study.syncing)
                Text("オンにすると、このiPadで利用中のiCloudへ学習記録、追加した問題集、自作問題、設定、書きかけの筆跡を保存します。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            #endif
            if let drive = study.drive {
                Label("\(drive.name) / \(drive.filename)",systemImage:"folder")
            } else if !study.cloudEnabled {
                Button("iCloud Driveのフォルダを選ぶ") {
                    choosingFolder = true
                    importing = true
                }.disabled(study.loading || study.syncing)
                Text("iCloud Driveで空の専用フォルダを選ぶと、学習記録・追加した問題集・設定・筆跡を「\(DriveFile.current.rawValue)」に自動保存します。旧版から引き継ぐときは、同じフォルダを選ぶと以前のファイルを使えます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if study.syncEnabled || study.syncing || study.driveWarning != nil {
                Text(study.cloudText).font(.callout)
            }
            if let warning = study.driveWarning {
                Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
            }
            if study.syncEnabled {
                if let incoming = study.conflict {
                    let source = study.drive == nil ? "iCloud" : "フォルダ"
                    Text("このiPadと\(source)に異なる記録があります。")
                    LabeledContent("このiPad",value:summary(study.state))
                    LabeledContent(source,value:summary(incoming))
                    Button("残す記録を選ぶ") { chooseCloud = true }.disabled(study.syncing)
                        .confirmationDialog("一方の記録を両方に反映します。先にファイルに書き出すこともできます。",isPresented:$chooseCloud,titleVisibility:.visible) {
                            Button("このiPadの記録を残す",role:.destructive) { Task { await study.sync(preferLocal:true) } }
                            Button("\(source)の記録を残す",role:.destructive) { study.useRemote() }
                            Button("キャンセル",role:.cancel) {}
                        }
                } else {
                    Button("今すぐ同期") { Task { await study.sync() } }.disabled(study.loading || study.syncing)
                }
            }
            if study.drive != nil {
                Button("フォルダの連携を解除",role:.destructive) { confirmDisconnect = true }
                    .disabled(study.syncing)
                    .confirmationDialog("このiPadとフォルダの記録は両方とも残ります。",isPresented:$confirmDisconnect,titleVisibility:.visible) {
                        Button("連携を解除",role:.destructive) { study.disconnectDrive() }
                        Button("キャンセル",role:.cancel) {}
                    }
            }
        }
    }
}
