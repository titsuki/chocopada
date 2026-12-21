import SwiftUI
import PencilKit
import AVFoundation
import AudioToolbox

enum Panel: String, Identifiable {
    case library, review, test, calendar, settings, summary
    var id: String { rawValue }
}

@MainActor final class Study: ObservableObject {
    private(set) var books: [Workbook]
    private(set) var catalog: Catalog
    private let recording = Recording()
    let video = VideoPlayback()
    private let announcements = SpeechSequence()
    private var lessonSpeaker: AVSpeechSynthesizer?
    private var pendingGreeting: DuckGreeting?
    private var greetedDay: String?
    private var playback: Task<Void,Never>?
    @Published var audioStatus = ""
    let reader = Recognizer()
    @Published var state: Progress
    private enum Screen { case home, lesson, daily }
    @Published private var screen = Screen.home
    var isHome: Bool { screen == .home }
    var isDaily: Bool { screen == .daily }
    @Published var panel: Panel?
    @Published var note = ""
    @Published var error: String?
    @Published var loading = true
    @Published var checking = false
    @Published var saved = true
    @Published var cloudText = "このiPadに保存"
    @Published var conflict: Progress?
    @Published var syncing = false
    #if CLOUD_SYNC
    @Published var cloudEnabled = UserDefaults.standard.bool(forKey: "cloudEnabled")
    #else
    @Published var cloudEnabled = false
    #endif
    @Published var drive = DriveLink.saved {
        didSet { DriveLink.saved = drive }
    }
    @Published var driveWarning: String?
    var syncNeedsAttention: Bool { conflict != nil || driveWarning != nil }
    let driveFolder = DriveFolder()
    var driveConflictBytes: Data?
    var syncEnabled: Bool { drive != nil || cloudEnabled }
    var cloudTask: Task<Void,Never>?
    var resyncNeeded = false
    @Published var inkVersion = [0,0]
    var ink = [PKDrawing(),PKDrawing()]
    var widths = [CGFloat(240), CGFloat(240)]
    var writing: Int?
    var token = UUID()
    var timer: Task<Void,Never>?
    private var saveTask: Task<Void,Never>?
    private var hasStarted = false
    var hasLesson: Bool { !state.current.isEmpty }
    var exam: Bool { !isDaily && state.current.hasPrefix("t") }
    var round: Round {
        get { isDaily ? state.daily!.round : state.sessions[state.current]! }
        set {
            if isDaily { state.daily?.round = newValue }
            else { let key = state.current; state.sessions[key] = newValue }
        }
    }
    var lesson: Lesson { catalog.lessons[round.ref.lesson]! }
    var question: Question { catalog.questions[round.ref]! }
    @Published private(set) var recognitionUnavailable = false
    var keyboard: Bool {
        get { recognitionUnavailable || round.usesKeyboard(for: question, preference: state.keyboard) }
        set {
            if question.youtube != nil { round.videoKeyboard = newValue }
            else { state.keyboard = newValue }
        }
    }
    var answer: [Character] { question.answer.syllables }
    var title: String {
        if isDaily { return "今日の一問" }
        if exam { return "\(state.current.dropFirst())級テスト" }
        if state.current == "r" { return "復習" }
        return hasLesson ? lesson.title : "問題集"
    }
    @Published private(set) var recovery: LocalStore.Recovery?
    let store = LocalStore.device

    private static var hasSyncHistory: Bool {
        let defaults = UserDefaults.standard
        return defaults.data(forKey: "driveLink") != nil || defaults.bool(forKey: "cloudEnabled") ||
            defaults.string(forKey: "lastSync") != nil
    }

    init() {
        let (library, warnings) = Files.workbooks()
        books = library
        let launch = LocalStore.device.open(library: library, linked: Self.hasSyncHistory)
        catalog = Catalog(bundled: library, progress: launch.record)
        state = launch.record
        recovery = launch.recovery
        error = warnings.isEmpty ? nil : warnings.joined(separator: "\n")
        if recovery == nil {
            if state.revision == nil { drive?.anchor = nil }
            restorePads()
        }
    }

    func retryLaunch() {
        guard recovery != nil else { return }
        let (library, warnings) = Files.workbooks()
        books = library
        error = warnings.isEmpty ? nil : warnings.joined(separator: "\n")
        let launch = store.open(library: books, linked: Self.hasSyncHistory)
        if let issue = launch.recovery {
            recovery = issue
        } else {
            if launch.record.revision == nil { drive?.anchor = nil }
            apply(launch.record)
            recovery = nil
            Task { await boot() }
        }
    }

    func recover(_ candidate: LocalStore.Candidate?) throws {
        guard let issue = recovery else { return }
        let restored = try store.recover(issue, from: candidate, library: books)
        apply(restored)
        recovery = nil
        Task { await boot() }
    }

    func boot() async {
        guard recovery == nil, !hasStarted else { return }
        hasStarted = true
        do { try await reader.prepare() }
        catch { self.error = "認識モデルを開けません。\(error.localizedDescription)"; recognitionUnavailable = true }
        loading = false
        if let greeting = pendingGreeting {
            pendingGreeting = nil
            announce(greeting, automatic: true)
        }
        if syncEnabled { await sync() }
    }
    func persist() {
        guard recovery == nil else { return }
        saveTask?.cancel()
        do {
            try store.store(state.encoded(for: "端末保存"), pendingConflict: conflict != nil)
            saved = true
        } catch {
            saved = false
            self.error = "未保存です。"+LocalStore.message(error)+" 再試行してください。"
        }
    }
    func changed(immediate: Bool = true) {
        guard recovery == nil else { return }
        state.revision = UUID()
        state.modified = Date()
        if immediate { persist() }
        else {
            saveTask?.cancel()
            saveTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                if !Task.isCancelled { self?.persist() }
            }
        }
        scheduleSync()
    }
    private func stopAudio(pauseVideo: Bool = true) {
        if pauseVideo { video.pause() }
        pendingGreeting = nil
        playback?.cancel()
        playback = nil
        recording.stop()
        announcements.stop()
        lessonSpeaker?.stopSpeaking(at: .immediate)
        audioStatus = ""
    }
    func stop() {
        stopAudio()
        timer?.cancel()
        token = UUID()
        checking = false
        writing = nil
    }
    func restorePads() {
        stop()
        guard hasLesson else { return }
        if round.hintVisible { round.hideHint() }
        for i in 0...1 {
            let bytes = round.drawings?[i] ?? Data()
            ink[i] = bytes.isEmpty ? PKDrawing() : ((try? PKDrawing(data: bytes)) ?? PKDrawing())
            widths[i] = CGFloat(round.drawingWidths?[i] ?? 240)
            inkVersion[i] += 1
        }
        note = ""
    }
    func keepInk() {
        round.drawings = ink.map { $0.strokes.isEmpty ? Data() : $0.dataRepresentation() }
        round.drawingWidths = widths.map { Double($0) }
    }
    func open(_ destination: Panel) {
        guard recovery == nil else { return }
        stop()
        persist()
        panel = destination
    }
    func goHome() {
        stop()
        persist()
        panel = nil
        screen = .home
    }
    func startDaily() {
        guard isHome, hasLesson else { return }
        let previous = state.daily?.day
        state.prepareDaily(in: catalog)
        guard let daily = state.daily else { return }
        if previous != daily.day { changed() }
        enterLesson(.daily)
    }
    func continueFromHome() {
        switch state.homeAction {
        case .library: open(.library)
        case .results: open(.summary)
        case .start, .resume:
            enterLesson()
        }
    }
    func select(_ key: String, restart: Bool = false) {
        stop()
        if state.sessions[key] == nil || state.sessions[key]?.ended == true || restart {
            let pairs: [QuestionRef]
            if key == "r" {
                pairs = state.review.compactMap { QuestionRef($0) }
            } else if key.hasPrefix("t"), let grade = Int(key.dropFirst()) {
                let pool = catalog.examPool(grade)
                guard pool.count >= 10 else { return }
                pairs = Array(pool.shuffled().prefix(10))
            } else {
                pairs = catalog.references(key)
            }
            guard !pairs.isEmpty else { return }
            state.sessions[key] = Round(items: pairs)
        }
        state.current = key
        changed()
        enterLesson()
    }
    private func enterLesson(_ destination: Screen = .lesson) {
        greetedDay = nil
        panel = nil
        screen = destination
        restorePads()
        if state.auto && !round.shown { listen() }
    }
    func listen(slow: Bool = false) {
        guard !isHome, hasLesson else { return }
        if let clip = question.youtube {
            stopAudio(pauseVideo: false)
            video.play(clip, slow: slow)
            return
        }
        stopAudio()
        guard let raw = lesson.audioURL, let url = URL(string: raw),
              let start = question.start, let end = question.end else { speak(slow); return }
        audioStatus = "音声を準備中…"
        playback = Task { [weak self] in
            guard let self else { return }
            do {
                try await recording.play(url, start: start, end: end, slow: slow)
                if !Task.isCancelled { audioStatus = "" }
            } catch {
                guard !Task.isCancelled else { return }
                audioStatus = "音声を取得できないため読み上げます"
                speak(slow)
            }
        }
    }
    func readVideoAnswer() {
        guard !isHome, hasLesson, question.youtube != nil else { return }
        stopAudio()
        speak(false)
    }
    private func speak(_ slow: Bool) {
        let japanese = lesson.japaneseAudio == true
        guard let voice = AVSpeechSynthesisVoice(language: japanese ? "ja-JP" : "ko-KR") else {
            error = "iPadの設定から読み上げ音声を追加してください。"
            return
        }
        let line = AVSpeechUtterance(string: japanese ? question.prompt : question.answer)
        line.voice = voice
        line.rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.66 : 0.92)
        if lessonSpeaker == nil { lessonSpeaker = AVSpeechSynthesizer() }
        lessonSpeaker?.speak(line)
    }
    func announce(_ greeting: DuckGreeting, automatic: Bool = false) {
        guard isHome, panel == nil, recovery == nil, error == nil else { return }
        // Repeated activation must not interrupt a greeting or a manual replay.
        if automatic {
            guard DuckGreeting.allowsAutomaticSpeech(bundleID: Bundle.main.bundleIdentifier),
                  greetedDay != greeting.day else { return }
            if loading {
                pendingGreeting = greeting
                return
            }
        }
        stopAudio()
        greetedDay = greeting.day
        announcements.start(greeting.speech, language: greeting.language) { [weak self] in
            if !automatic { self?.error = "iPadの設定から読み上げ音声を追加してください。" }
        }
    }
    func startStroke(_ i: Int) {
        guard !isHome, hasLesson else { return }
        timer?.cancel()
        let old = round.active
        writing = i
        if old != i && !exam && state.delay > 0 && !ink[old].strokes.isEmpty && !checking {
            grade(old, automatic: true)
        }
        round.active = i
    }
    func stroke(_ drawing: PKDrawing, at i: Int, width: CGFloat) {
        guard !isHome, hasLesson, !round.shown, !keyboard, width > 1 else { return }
        ink[i] = drawing
        widths[i] = width
        keepInk()
        changed(immediate: false)
        if writing == nil && !checking { schedule(i) }
    }
    func endStroke(_ i: Int) {
        if writing == i { writing = nil }
        if !checking { schedule(i) }
    }
    private func schedule(_ i: Int) {
        timer?.cancel()
        guard !isHome, hasLesson, !exam, !round.shown, state.delay > 0, panel == nil, !keyboard, !ink[i].strokes.isEmpty else { return }
        let delay = UInt64(state.delay)*1_000_000
        timer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self, self.writing == nil, self.panel == nil else { return }
            self.grade(i,automatic: true)
        }
    }
    func erase(undo: Bool) {
        stop()
        let i = round.active
        if keyboard { round.draft = "" }
        else {
            if undo && !ink[i].strokes.isEmpty { ink[i] = PKDrawing(strokes: Array(ink[i].strokes.dropLast())) }
            else { ink[i] = PKDrawing() }
            inkVersion[i] += 1
            keepInk()
        }
        note = ""
        changed()
    }
    var hintCharacter: Character? {
        guard hasLesson, !exam, !round.shown, round.hintVisible else { return nil }
        let letters = answer
        let cursor = keyboard ? min(round.draft.syllables.count, letters.count-1) : round.letter
        return letters[cursor]
    }
    func toggleHint() {
        guard hasLesson, !exam, !round.shown else { return }
        let firstUse = !round.usedHint
        round.toggleHint()
        note = ""
        if firstUse { changed() }
    }
    func grade(_ i: Int, automatic: Bool = false) {
        guard !isHome, hasLesson, !checking, !round.shown, !loading, panel == nil, writing != i || keyboard else { return }
        timer?.cancel()
        if keyboard {
            let clean = Question.clean(round.draft)
            guard !clean.isEmpty else { note = "答えを入力してください。"; return }
            if question.matches(round.draft) { finish(true) }
            else if exam { finish(false) }
            else { note = "つづりを確認してください。" }
            return
        }
        guard let bitmap = InkBitmap(ink[i]) else {
            if !automatic { note = "マスにもう少し大きく書いてください。" }
            return
        }
        checking = true
        let request = UUID(), count = ink[i].strokes.count
        token = request
        let expected = answer[round.letter]
        Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await reader.check(bitmap, expected: expected)
                guard token == request else { return }
                checking = false
                guard writing != i, ink[i].strokes.count == count else {
                    if writing == nil { schedule(i) }
                    return
                }
                if result.ok {
                    round.letter += 1
                    if round.letter == answer.count { finish(true); return }
                    let other = 1-i
                    ink[i] = PKDrawing()
                    inkVersion[i] += 1
                    round.active = other
                    keepInk()
                    note = "「\(expected)」正解！"
                    if state.sound { AudioServicesPlaySystemSound(1104) }
                    changed()
                    if writing == nil { schedule(other) }
                } else if exam && !automatic { finish(false) }
                else {
                    round.active = i
                    note = "「\(result.guessed)」と認識。\(result.errors.joined(separator: "・"))を確認してください。"
                }
            } catch {
                guard token == request else { return }
                checking = false
                self.error = "判定できませんでした。\(error.localizedDescription)"
            }
        }
    }
    func finish(_ ok: Bool) {
        guard !round.shown else { return }
        stop()
        round.hideHint()
        let good = ok && !round.usedHint
        let id = round.ref.key
        let length = answer.count
        if ok { round.letter = length }
        round.results.append(good)
        round.shown = true
        round.drawings = nil
        state.review.removeAll { $0 == id }
        if !good { state.review.append(id) }
        let day = StudyDay.key()
        state.history[day,default: StudyDay()].count += 1
        if good {
            state.history[day,default: StudyDay()].correct += 1
            if state.sound { AudioServicesPlaySystemSound(1057) }
        }
        if !isDaily && round.pos+1 == round.items.count {
            let key = state.current
            let best = max(state.best[key] ?? 0,round.score)
            state.best[key] = best
        }
        note = ""
        changed()
        if !good && state.auto { listen(slow: true) }
    }
    func next() {
        if isDaily { goHome(); return }
        if round.pos+1 == round.items.count {
            round.ended = true
            changed()
            open(.summary)
        } else {
            let r = round
            round = Round(items: r.items, pos: r.pos+1, results: r.results, videoKeyboard: r.videoKeyboard)
            restorePads()
            changed()
            if state.auto { listen() }
        }
    }
    func addCustom(_ book: PersonalLesson) throws {
        var next = state
        let key = try next.create(book, bundled: books)
        try replace(with: next, imported: true)
        select(key)
    }
    func replace(with progress: Progress, imported: Bool) throws {
        guard recovery == nil else { throw AppProblem("学習記録の復旧を先に完了してください。") }
        let p = imported ? progress.asImport() : progress
        try store.replace(p.encoded(for: "入れ替え後の保存"), library: books,
                          pendingConflict: imported && conflict != nil)
        apply(p)
        if imported { scheduleSync() }
    }

    private func apply(_ p: Progress) {
        recording.clear()
        catalog = Catalog(bundled: books, progress: p)
        state = p
        if !hasLesson || (isDaily && state.daily == nil) {
            screen = .home
            if panel == .summary { panel = .library }
        }
        restorePads()
        saveTask?.cancel()
        saved = true
    }
}
