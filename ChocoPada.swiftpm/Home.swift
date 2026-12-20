import SwiftUI

@MainActor struct Home: View {
    @ObservedObject var study: Study
    @Environment(\.scenePhase) private var phase
    @AppStorage("duckGreeting") private var autoGreeting: Bool?
    @AppStorage("homeVoicePack") private var selectedVoice = ""
    @State private var voice: VoicePack?
    @State private var greeting: DuckGreeting?

    private func greet(_ greeting: DuckGreeting, automatic: Bool = false) {
        study.announce(greeting.speech, language: voice?.manifest.language ?? "ko-KR", automatic: automatic)
    }

    private var voiceOn: Bool { autoGreeting ?? study.state.auto }
    private var today: StudyDay { study.state.history[StudyDay.key()] ?? StudyDay() }
    private var lines: DuckGreeting {
        let now = Date()
        if let greeting, greeting.day == StudyDay.key(now) { return greeting }
        return DuckGreeting(at: now, today: today, voice: voice)
    }

    var body: some View {
        GeometryReader { space in
            let width = space.size.width
            let narrow = width < 600
            let inset: CGFloat = narrow ? 16 : 36
            ScrollView {
                VStack(spacing: 0) {
                    header(narrow: narrow)
                        .frame(maxWidth: 1024).padding(.horizontal, inset).padding(.top, 16)
                    Spacer(minLength: 24)
                    VStack(spacing: narrow ? 12 : 18) {
                        TimelineView(.everyMinute) { context in
                            let layout = narrow ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 28))
                            layout {
                                if study.hasLesson {
                                    dailyButton(on: context.date).frame(maxWidth: narrow ? .infinity : 230)
                                }
                                activity
                            }
                        }
                        lessonCard(narrow: narrow)
                        HStack(spacing: narrow ? 8 : 16) {
                            shortcut(.library, "問題集", "books.vertical.fill", .royal, narrow)
                            shortcut(.review, "復習", "bookmark.fill", .pine, narrow)
                            shortcut(.test, "級テスト", "medal.fill", .orange, narrow)
                        }
                    }
                    .frame(maxWidth: 860).padding(.horizontal, inset)
                    Spacer(minLength: 24)
                    scene(width: width, availableHeight: space.size.height)
                }
                .frame(minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(LinearGradient(colors: [.paper, .mist, Color(red: 0.84, green: 0.93, blue: 1)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .foregroundStyle(Color.navy)
        .onChange(of: selectedVoice, initial: true) { _, key in
            voice = VoiceStore.local.load(key)
            let current = DuckGreeting(at: Date(), today: today, voice: voice)
            greeting = phase == .active ? current : nil
            if phase == .active, voiceOn { greet(current, automatic: true) }
        }
        .onChange(of: phase) { _, phase in
            guard phase == .active, greeting?.day != StudyDay.key() else { return }
            let current = lines
            greeting = current
            if voiceOn { greet(current, automatic: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if phase == .active { greeting = lines }
        }
    }

    private func header(narrow: Bool) -> some View {
        HStack(spacing: 10) {
            BrandLogo(size: narrow ? 42 : 58).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(narrow ? Brand.nickname : Brand.name).font(.title2.bold())
                if !narrow { Text(Brand.tagline).font(.subheadline).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            Button {
                let enable = !voiceOn
                autoGreeting = enable
                if enable { greet(lines) } else { study.stop() }
            } label: {
                Image(systemName: voiceOn ? "speaker.wave.2" : "speaker.slash")
                    .font(.title3).frame(width: 44, height: 44)
            }
            .accessibilityLabel("アヒルの自動読み上げ")
            .accessibilityValue(voiceOn ? "オン" : "オフ")
            SettingsButton(study: study)
        }
    }

    private var activity: some View {
        Button { study.open(.calendar) } label: {
            HStack(spacing: 10) {
                Image(systemName: "calendar").foregroundStyle(Color.royal)
                Text("今日 \(today.count)問")
                Spacer()
                Image(systemName: "flame.fill").foregroundStyle(.orange)
                Text("\(study.state.streak)日連続")
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.royal)
            }
            .font(.headline).monospacedDigit().frame(minHeight: 44)
            .padding(.horizontal, 6).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("学習カレンダーを開きます")
    }

    private func dailyButton(on date: Date) -> some View {
        let daily = study.state.daily
        let started = daily?.day == StudyDay.key(date)
        let answered = started && daily?.round.shown == true
        return Button { study.startDaily() } label: {
            HStack(spacing: 8) {
                Label("今日の一問", systemImage: answered ? "checkmark.circle.fill" : "sun.max.fill")
                if started {
                    Text(answered ? "解答済み" : "つづき").font(.caption.bold())
                }
                Image(systemName: "chevron.right").font(.caption.bold())
            }
        }
        .buttonStyle(CardButton(yellow: true))
    }

    private var actionTitle: String {
        switch study.state.homeAction {
        case .start: return "学習を始める"
        case .resume: return "前回のつづき"
        case .results: return "前回の結果を見る"
        case .library: return "問題集を開く"
        }
    }

    private func lessonCard(narrow: Bool) -> some View {
        let layout = narrow ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(spacing: 32))
        return layout {
            VStack(alignment: .leading, spacing: 12) {
                if study.hasLesson {
                    let round = study.round
                    Text(study.title).font(.title.bold()).lineLimit(2).minimumScaleFactor(0.7)
                    if round.ended {
                        Text("\(round.items.count)問中 \(round.score)問正解").foregroundStyle(Color.pine)
                    } else {
                        let mode = round.shown ? "答え合わせ" : study.exam ? "級テスト" : "書き取り"
                        Text("\(mode)　\(round.pos + 1) / \(round.items.count) 問目").monospacedDigit()
                    }
                    ProgressView(value: Double(round.results.count), total: Double(round.items.count))
                        .tint(round.ended ? Color.pine : Color.royal)
                } else {
                    Text("問題集がありません").font(.title2.bold())
                    Text("管理から問題集を追加するか、自作のレッスンを登録してください。")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { study.continueFromHome() } label: {
                Label(actionTitle, systemImage: study.hasLesson ? "play.fill" : "books.vertical")
                    .font(.headline).padding(.vertical, 16)
            }
            .buttonStyle(CardButton(filled: true))
            .frame(maxWidth: narrow ? .infinity : 230)
        }
        .padding(narrow ? 20 : 32)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.hair))
        .shadow(color: Color.navy.opacity(0.07), radius: 12, y: 6)
    }

    private func shortcut(_ page: Panel, _ title: String, _ icon: String, _ color: Color, _ narrow: Bool) -> some View {
        let layout = narrow ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        return Button { study.open(page) } label: {
            layout {
                Image(systemName: icon).font(.title2).foregroundStyle(color)
                    .frame(width: 44, height: 44).background(color.opacity(0.10), in: Circle())
                HStack(spacing: 4) {
                    Text(title)
                    if page == .review {
                        Text("\(study.state.review.count)").foregroundStyle(color).monospacedDigit()
                    }
                }
                .font(narrow ? .subheadline.bold() : .headline).lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, minHeight: 86)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.hair))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func phraseText(_ phrase: DuckPhrase) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(phrase.korean).font(.title3.bold())
            Text(phrase.japanese).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var bubble: some View {
        let current = lines
        return Button { greet(lines) } label: {
            HStack(spacing: 14) {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.royal)
                VStack(alignment: .leading, spacing: 14) {
                    phraseText(current.dateLine)
                    phraseText(current.comment)
                }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .padding(20).background(.white, in: RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .accessibilityHint("今日の日付とひとことを韓国語でもう一度聞きます")
    }

    private func scene(width: CGFloat, availableHeight: CGFloat) -> some View {
        // In Seoul.png the duck occupies the middle third of the panorama.
        let stacked = width < 540
        let aspect: CGFloat = 1560 / 570
        let artWidth = min(width, 840, max(520, (availableHeight - 450) * aspect))
        let height = artWidth / aspect
        let visible = min(artWidth, width * 0.40 + artWidth / 3)
        return VStack(spacing: 8) {
            if stacked { bubble.padding(.horizontal, 16) }
            ZStack(alignment: .bottomTrailing) {
                if let image = Brand.seoul {
                    Image(uiImage: image).resizable().frame(width: artWidth, height: height)
                        .frame(width: visible, alignment: .leading).clipped().accessibilityHidden(true)
                }
                Button {
                    var next = lines
                    next.comment = DuckPhrase.next(after: next.comment, voice: voice)
                    greeting = next
                    if voiceOn { greet(next) } else { study.stop() }
                } label: {
                    VStack {
                        Image(systemName: "ellipsis.bubble.fill")
                            .font(.title2).foregroundStyle(Color.royal)
                            .frame(width: 44, height: 44).background(.white, in: Circle())
                            .shadow(color: Color.navy.opacity(0.10), radius: 4, y: 2)
                        Spacer()
                    }
                    .frame(width: artWidth / 3, height: height, alignment: .topTrailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("白いアヒルの次のひとこと")
                .padding(.trailing, max(0, visible - 2 * artWidth / 3))
                if !stacked {
                    bubble
                        .background(alignment: .trailing) {
                            Rectangle().fill(.white).frame(width: 20, height: 20)
                                .rotationEffect(.degrees(45)).offset(x: 5)
                        }
                        .padding(.trailing, visible - artWidth / 3 + 24)
                        .padding(.leading, 16)
                        .frame(minHeight: height)
                }
            }
            .frame(width: width, alignment: .trailing)
        }
    }
}
