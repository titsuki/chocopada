import SwiftUI
import UIKit

extension Color {
    static let royal = Color(red:0.13,green:0.39,blue:0.83)
    static let navy = Color(red:0.10,green:0.20,blue:0.32)
    static let hair = Color(red:0.81,green:0.87,blue:0.93)
    static let mist = Color(red:0.94,green:0.97,blue:1)
    static let paper = Color(red:0.965,green:0.976,blue:0.992)
    static let pine = Color(red:0.08,green:0.49,blue:0.39)
}

enum Brand {
    static let name = "ちょこっとパダスギ"
    static let nickname = "ちょこパダ"
    static let wordmark = "ヘッドホンをつけた板チョコと「받아」"
    static let tagline = "毎日ちょこっと、韓国語を聴いて書く。"
    @MainActor static let seoul = (try? Files.resource("Seoul","png")).flatMap { UIImage(contentsOfFile:$0.path) }
}

@MainActor struct BrandLogo: View {
    let size: CGFloat
    private static let artwork = (try? Files.resource("ChocoPada", "png")).flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        Group {
            if let artwork = Self.artwork {
                Image(uiImage: artwork).resizable().scaledToFit()
            } else {
                Image(systemName: "headphones").foregroundStyle(.pink)
            }
        }
        .frame(width: size, height: size)
        .background(Color.pink.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .accessibilityLabel(Brand.wordmark)
    }
}

@main @MainActor struct ChocoPadaApp: App {
    @StateObject private var study = Study()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group {
                if let issue = study.recovery {
                    RecoveryView(study: study, issue: issue)
                } else {
                    Desk(study: study)
                }
            }
                .preferredColorScheme(.light)
                .tint(Color.royal)
                .task { await study.boot() }
                .onChange(of: phase) { _, phase in
                    guard study.recovery == nil else { return }
                    if phase == .active {
                        if study.syncEnabled { Task { await study.sync() } }
                    } else {
                        study.stop()
                        study.persist()
                        if phase == .background, study.drive != nil {
                            Task { await study.sync() }
                        }
                    }
                }
        }
    }
}

struct CardButton: ButtonStyle {
    var filled = false
    var yellow = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:16, weight:.semibold, design:.rounded))
            .lineLimit(1).minimumScaleFactor(0.65)
            .foregroundStyle(filled ? Color.white : (yellow ? Color.brown : Color.navy))
            .padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:44)
            .background(filled ? Color.royal : (yellow ? Color.yellow.opacity(0.16) : Color.white), in:RoundedRectangle(cornerRadius:13))
            .overlay(RoundedRectangle(cornerRadius:13).stroke(filled ? Color.clear : (yellow ? Color.orange.opacity(0.55) : Color.hair)))
            .shadow(color:Color.navy.opacity(0.10),radius:0,y:2)
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

@MainActor struct SettingsButton: View {
    @ObservedObject var study: Study

    var body: some View {
        Button { study.open(.settings) } label: {
            Image(systemName:"gearshape").font(.title3).frame(width:44,height:44)
                .overlay(alignment:.topTrailing) {
                    if study.syncNeedsAttention || !study.saved { Circle().fill(.orange).frame(width:10,height:10) }
                }
        }.accessibilityLabel("設定")
    }
}

@MainActor struct Desk: View {
    @ObservedObject var study: Study
    @FocusState private var typing: Bool
    @AppStorage("videoCaptionSpace") private var videoCaptionSpace = true

    var body: some View {
        ZStack {
            if study.isHome || !study.hasLesson {
                Home(study: study)
            } else {
                workspace
            }
        }
        .sheet(item:$study.panel) { page in
            Panels(study:study, page:page).preferredColorScheme(.light)
        }
        .alert(Brand.name,isPresented:Binding(get:{ study.error != nil && study.panel == nil },set:{ if !$0 { study.error = nil } })) {
            Button("閉じる",role:.cancel) {}
        } message: { Text(study.error ?? "") }
    }

    private var workspace: some View {
        GeometryReader { space in
            let short = space.size.height < 840
            let narrow = space.size.width < 625
            let w = min(space.size.width,1024)
            let innerWidth = w - (narrow ? 24 : 48)
            let video = study.question.youtube
            let videoSize = VideoHeaderSize(width: innerWidth, short: short, hasFocus: video?.focus != nil,
                                            captionSpace: videoCaptionSpace)
            let videoHeight = videoSize.height
            let minimum = videoHeight + (study.keyboard && !study.round.shown ? 238 : 400)
            let h = video == nil ? space.size.height : max(space.size.height, minimum)
            let compact = video == nil ? h < (narrow ? 655 : 570) : h < videoHeight + (study.keyboard ? 510 : 650)
            let headerHeight: CGFloat = compact ? 60 : short ? 106 : 142
            let reserve: CGFloat = (compact ? 289 : (short ? 462 : 575)) + (video == nil ? 0 : videoHeight - headerHeight + 10)
            let side = max(94,min(338, (w - (narrow ? 70 : 256))/2, h - reserve - (narrow ? 55 : 0)))
            VStack(spacing:short ? 8 : 15) {
                if !compact { topBar(width: w) }
                HStack(spacing:10) {
                    if compact { homeButton.labelStyle(.iconOnly) }
                    Button { study.open(study.exam ? .test : .library) } label: {
                        Text(study.title).font(.headline).lineLimit(1)
                        Image(systemName:"chevron.down").font(.caption.bold())
                    }
                    Spacer()
                    if video != nil {
                        Toggle("字幕余白", isOn: $videoCaptionSpace)
                            .toggleStyle(.button).controlSize(.small).font(.subheadline.bold())
                            .accessibilityLabel("動画の上下に余白を付ける")
                    }
                    if !narrow && study.round.items.count <= 12 {
                        ForEach(study.round.items.indices,id:\.self) { i in
                            Capsule().fill(marker(i)).frame(width:15,height:7)
                        }
                    }
                    Text("\(study.round.pos+1) / \(study.round.items.count)").monospacedDigit().bold()
                }
                .frame(height:30)
                if let video {
                    VideoHeader(study: study, playback: study.video, clip: video, prompt: prompt, size: videoSize)
                } else {
                    header(height: headerHeight, narrow: narrow || compact)
                }
                VStack(spacing: short ? 7 : 12) {
                    HStack {
                        Label(study.round.shown ? "答え合わせ" : study.exam ? "級テスト" : "書き取り",systemImage:"pencil.tip").bold()
                        Spacer()
                        if !study.round.shown {
                            if compact && study.keyboard && !study.exam {
                                hintButton.labelStyle(.iconOnly).frame(width:44, height:44)
                            }
                            Button {
                                study.stop()
                                study.round.hideHint()
                                let useKeyboard = !study.keyboard
                                if useKeyboard && study.round.draft.isEmpty {
                                    study.round.draft = SyllableRow(study.question.answer).spacedPrefix(study.round.letter)
                                }
                                study.keyboard = useKeyboard
                                typing = useKeyboard
                                study.changed()
                            } label: {
                                Label(study.keyboard ? "手書き" : "キーボード",
                                      systemImage:study.keyboard ? "pencil" : "keyboard")
                            }.disabled(study.recognitionUnavailable)
                        }
                    }.frame(height:30)
                    if !compact || !study.keyboard { tiles(short || narrow) }
                    if study.round.shown {
                        result
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else {
                        Text(message).font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(2).minimumScaleFactor(0.72)
                            .frame(height:compact ? 22 : 34)
                        if study.keyboard {
                            TextField("한국어",text:Binding(get:{ study.round.draft },set:{
                                study.round.draft = $0
                                study.changed(immediate:false)
                            }))
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder).font(.title2).multilineTextAlignment(.center)
                            .focused($typing).submitLabel(.done)
                            .onSubmit { typing = false; study.grade(0) }
                            if !compact { tools(horizontal:true) }
                        } else {
                            HStack(spacing:16) {
                                InkSquare(study:study,index:0,side:side)
                                InkSquare(study:study,index:1,side:side)
                                if !narrow { tools(horizontal:false).frame(width:135) }
                            }
                            if narrow { tools(horizontal:true) }
                        }
                    }
                    HStack {
                        Button(study.round.shown ? "もう一度聞く" : study.exam ? "パスする" : "答えを見る") {
                            typing = false
                            if study.round.shown { study.listen() } else { study.finish(false) }
                        }
                        .disabled(study.checking)
                        Spacer()
                        Button(actionLabel) {
                            typing = false
                            if study.round.shown { study.next() } else { study.grade(study.round.active) }
                        }
                        .buttonStyle(CardButton(filled:true))
                        .disabled(study.loading || study.checking)
                        .frame(width:min(292,w*0.40))
                    }.frame(height:48)
                }
                .padding(.horizontal,narrow ? 12 : 26)
                .padding(.vertical,short ? 9 : 17)
                .background(.white,in:RoundedRectangle(cornerRadius:24))
                .overlay(RoundedRectangle(cornerRadius:24).stroke(Color.hair))
                .shadow(color:.navy.opacity(0.05),radius:10,y:5)
                if !compact {
                    HStack {
                        Label(study.saved ? (study.syncEnabled || study.syncNeedsAttention ? study.cloudText : "このiPadに保存") : "保存に失敗しました",
                              systemImage:study.saved && !study.syncNeedsAttention ? "checkmark.circle" : "exclamationmark.triangle")
                            .lineLimit(1).foregroundStyle(study.saved ? (study.syncNeedsAttention ? Color.orange : Color.pine) : Color.red)
                        Spacer()
                        Button { study.open(.calendar) } label: {
                            Label("\(study.state.streak)日連続", systemImage:"flame.fill").foregroundStyle(.orange)
                        }
                    }.font(.footnote).frame(height:21)
                }
            }
            .foregroundStyle(Color.navy)
            .padding(.horizontal,narrow ? 12 : 24)
            .frame(width:w)
            .modifier(VideoWorkspace(height: video == nil ? nil : h))
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(Color.paper.ignoresSafeArea())
        }
    }

    private var actionLabel: String {
        if study.loading { return "準備中…" }
        if study.checking { return "判定中…" }
        if !study.round.shown { return "判定する" }
        if study.isDaily { return "ホームに戻る" }
        return study.round.pos+1 == study.round.items.count ? "結果を見る" : "次の問題"
    }

    private var message: String {
        if !study.note.isEmpty { return study.note }
        if let hint = study.hintCharacter { return "「\(hint)」を書いてみよう。" }
        if !study.audioStatus.isEmpty { return study.audioStatus }
        if study.keyboard { return "韓国語を入力してください。スペースは省略できます。" }
        if study.exam || study.state.delay == 0 { return "1文字ずつ書いて「判定する」を押してください。" }
        if study.question.youtube != nil { return "動画を聴いて、左右のマスに交互に1文字ずつ書いてください。" }
        return "左右のマスに交互に、1文字ずつ書いてください。"
    }

    private func marker(_ i: Int) -> Color {
        if i < study.round.results.count { return study.round.results[i] ? .pine : .orange }
        return i == study.round.pos ? .royal : .hair
    }

    @ViewBuilder private var navigationButtons: some View {
        Button { study.open(.library) } label: { Label("問題集",systemImage:"book") }
        Button { study.open(.test) } label: { Label("級テスト",systemImage:"medal") }
        Button { study.open(.calendar) } label: { Label("カレンダー",systemImage:"calendar") }
    }

    private var homeButton: some View {
        Button {
            typing = false
            study.goHome()
        } label: {
            Label("ホーム", systemImage: "house.fill").frame(minWidth:44, minHeight:44)
        }
    }

    private func topBar(width: CGFloat) -> some View {
        HStack(spacing:width < 625 ? 12 : 20) {
            if width < 500 { homeButton.labelStyle(.iconOnly) } else { homeButton }
            Spacer(minLength:0)
            if width < 500 {
                navigationButtons.labelStyle(.iconOnly).frame(minWidth:36, minHeight:44)
            } else {
                navigationButtons
            }
            SettingsButton(study: study)
        }
        .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
        .frame(height:48)
    }

    private var prompt: String {
        if !study.round.shown, study.lesson.audioURL != nil || study.question.youtube != nil, study.lesson.japaneseAudio != true,
           let topic = study.lesson.topic { return topic }
        return study.question.prompt
    }

    private func header(height:CGFloat,narrow:Bool) -> some View {
        ZStack(alignment:.trailing) {
            Color(red:0.88,green:0.955,blue:1)
            if !narrow, let image = Brand.seoul {
                Image(uiImage:image).resizable().scaledToFit().frame(height:height)
            }
            HStack(spacing:14) {
                Button { study.listen() } label: {
                    Image(systemName:"speaker.wave.2.fill")
                        .font(.title2).foregroundStyle(.white).frame(width:narrow ? 46 : 64,height:narrow ? 46 : 64)
                        .background(Color.royal,in:Circle())
                }.accessibilityLabel("問題の音声を聞く")
                VStack(alignment:.leading,spacing:4) {
                    Text(prompt).font(narrow ? .headline : .title3.bold())
                        .lineLimit(2).minimumScaleFactor(0.65)
                    Button { study.listen(slow:true) } label: {
                        Label("ゆっくり",systemImage:"tortoise").font(.subheadline.bold()).foregroundStyle(Color.royal)
                    }
                }
                Spacer(minLength:0)
            }.padding(.leading,narrow ? 10 : 24).padding(.trailing,narrow ? 8 : height*2.08)
        }.frame(height:height).clipShape(RoundedRectangle(cornerRadius:21))
    }

    private func tiles(_ small: Bool) -> some View {
        let r = study.round
        let answer = SyllableRow(study.question.answer)
        let letters = answer.letters
        let draft = study.keyboard ? SyllableRow(r.draft) : nil
        let typed = draft?.letters ?? []
        let cursor = draft?.letters.count ?? r.letter
        let starts = r.shown ? answer.wordStarts : answer.visibleWordStarts(confirmed: r.letter, draft: draft)
        let width: CGFloat = small || letters.count > 12 ? 35 : 49
        let wordGap = width * 0.5
        let rowWidth = CGFloat(letters.count) * (width + 5) + CGFloat(starts.count) * wordGap + 2
        return ScrollViewReader { proxy in
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:5) {
                    ForEach(letters.indices,id:\.self) { i in
                        let done = i < r.letter
                        let focus = i == cursor && !r.shown
                        let original = r.shown || done || (r.hintVisible && focus)
                        let value = original ? String(letters[i]) : (study.keyboard && i < typed.count ? String(typed[i]) : "")
                        Text(value)
                            .font(.system(size:width*0.56,weight:.semibold))
                            .foregroundStyle(done ? Color.pine : Color.navy)
                            .frame(width:width,height:width+4)
                            .background(done ? Color.green.opacity(0.10) : (focus ? Color.mist : Color.paper),in:RoundedRectangle(cornerRadius:10))
                            .overlay(RoundedRectangle(cornerRadius:10).stroke(focus ? Color.royal : Color.hair,lineWidth:focus ? 2 : 1))
                            .id(i)
                            .padding(.leading, starts.contains(i) ? wordGap : 0)
                    }
                }.padding(2)
            }.scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: rowWidth)
                .onChange(of:cursor,initial:true) { _,v in proxy.scrollTo(min(v,letters.count-1),anchor:.center) }
        }.frame(height:width+9)
    }

    private var hintButton: some View {
        let visible = study.round.hintVisible
        return Button { study.toggleHint() } label: {
            Label(visible ? "ヒントを隠す" : "ヒント", systemImage: visible ? "lightbulb.fill" : "lightbulb")
        }
        .accessibilityValue(visible ? "オン" : "オフ")
    }

    private func tools(horizontal:Bool) -> some View {
        let layout = horizontal ? AnyLayout(HStackLayout(spacing:8)) : AnyLayout(VStackLayout(spacing:10))
        return layout {
            if !study.keyboard {
                Button { study.erase(undo:true) } label: { Label("一画戻す",systemImage:"arrow.uturn.backward") }
                    .buttonStyle(CardButton())
            }
            Button { study.erase(undo:false) } label: { Label("消す",systemImage:"eraser") }.buttonStyle(CardButton())
            if !study.exam {
                hintButton.buttonStyle(CardButton(yellow:true))
            }
        }
    }

    private var result: some View {
        let ok = study.round.results.last == true
        return VStack(spacing:10) {
            Image(systemName:ok ? "checkmark.seal.fill" : "bookmark.fill")
                .foregroundStyle(ok ? Color.pine : Color.orange).font(.largeTitle)
            Text(ok ? "正解！" : "復習リストに追加しました").font(.title3.bold())
            ScrollView {
                VStack(spacing: 6) {
                    Text(study.question.answer).font(.title.bold())
                    if let original = study.question.original { Text(original).font(.body) }
                    if let note = study.question.note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }.frame(maxWidth:.infinity).multilineTextAlignment(.center)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }
}
