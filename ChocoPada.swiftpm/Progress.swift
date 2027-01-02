import Foundation

struct StudyDay: Codable, Equatable {
    var count = 0
    var correct = 0
    static func key(_ date: Date = Date()) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!,c.month!,c.day!)
    }
}

struct Round: Codable, Equatable {
    // Keep the existing scoring flag in backups. A visible hint is temporary.
    private enum CodingKeys: String, CodingKey {
        case items, pos, results, letter, usedHint = "hint", shown, ended, draft, active, drawings, drawingWidths, videoKeyboard
    }
    var items: [QuestionRef]
    var pos = 0
    var results: [Bool] = []
    var letter = 0 {
        didSet { if letter != oldValue { hintVisible = false } }
    }
    private(set) var usedHint = false
    private(set) var hintVisible = false
    var shown = false
    var ended = false
    var draft = "" {
        didSet {
            if hintVisible && draft.syllables.count != oldValue.syllables.count { hintVisible = false }
        }
    }
    // Video practice starts on the writing pads, independent of the keyboard
    // preference for audio lessons. Keep typed work from older sessions visible.
    var videoKeyboard: Bool?
    func usesKeyboard(for question: Question, preference: Bool) -> Bool {
        guard question.youtube != nil else { return preference }
        return videoKeyboard ?? (preference && !draft.isEmpty)
    }

    var active = 0
    var drawings: [Data]?
    var drawingWidths: [Double]?
    var score: Int { results.filter { $0 }.count }
    var ref: QuestionRef { items[pos] }

    mutating func toggleHint() {
        guard !shown else { return }
        hintVisible.toggle()
        if hintVisible { usedHint = true }
    }

    mutating func hideHint() {
        hintVisible = false
    }
}

struct Progress: Codable, Equatable {
    private struct Answer: Codable, Equatable {
        let id: String
        let answer: String

        init(_ question: Question) {
            id = question.id
            answer = question.answer
        }
    }
    private typealias LessonAnswers = [String:[Answer]]

    // The original books shipped before backups stored answers. Keep their
    // reference data in the app so existing backups don't grow on migration.
    private static let initialVersion = SemanticVersion(1, 0, 0)
    private static let initialAnswers: LessonAnswers = (try? Files.json("BundleAnswers-1.0.0")) ?? [:]

    private static func answers(in packs: [Workbook], omittingInitial: Bool = false) -> LessonAnswers {
        var result = LessonAnswers()
        for pack in packs {
            for lesson in pack.lessons {
                let key = pack.key(for: lesson)
                let items = lesson.items.map(Answer.init)
                if omittingInitial && pack.version == initialVersion && initialAnswers[key] == items { continue }
                result[key] = items
            }
        }
        return result
    }

    private mutating func rememberBundleAnswers(_ bundled: [Workbook]) {
        let saved = Self.answers(in: bundled, omittingInitial: true)
        bundleAnswers = saved.isEmpty ? nil : saved
    }

    static let currentVersion = SemanticVersion(2, 0, 0)
    private(set) var version = currentVersion
    var installed: [Workbook]?
    var hidden: Set<String>?
    var bundleVersions: [String:SemanticVersion]?
    private var bundleAnswers: LessonAnswers?
    // Keep progress for the former built-in workbook outside the active catalog.
    private struct ThemeProgress: Codable, Equatable {
        let sessions: [String:Round]
        let best: [String:Int]
        let review: [String]
    }
    private var previousThemes: ThemeProgress?
    var current = ""
    var sessions: [String:Round] = [:]
    struct DailyQuestion: Codable, Equatable {
        let day: String
        var round: Round
    }
    var daily: DailyQuestion?
    var history: [String:StudyDay] = [:]
    var best: [String:Int] = [:]
    var review: [String] = []
    var authored: Set<String>?
    var delay = 820
    var pen = false
    var auto = true
    var sound = true
    var keyboard = false
    var revision: UUID?
    var modified: Date?
    var total: Int { history.values.reduce(0) { $0 + $1.count } }

    enum HomeAction { case library, start, resume, results }

    var homeAction: HomeAction {
        guard let round = sessions[current] else { return .library }
        if round.ended { return .results }
        // A new installation already has a round for the first lesson.
        if current.hasPrefix("d/"), round.results.isEmpty,
           round.letter == 0, round.draft.isEmpty, !round.usedHint,
           round.drawings?.contains(where: { !$0.isEmpty }) != true {
            return .start
        }
        return .resume
    }

    // Keep a single day alongside the regular sessions, including its answer or unfinished strokes.
    mutating func prepareDaily(in catalog: Catalog, on date: Date = Date()) {
        let day = StudyDay.key(date)
        guard daily?.day != day, !catalog.order.isEmpty else { return }
        // Count local calendar days, including days with a daylight-saving transition.
        let calendar = Calendar(identifier: .gregorian)
        let first = calendar.date(from: DateComponents(year: 1, month: 1, day: 1))!
        guard let number = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: date)).day,
              number >= 0 else { return }
        // Rotate through lessons, then advance one question on each trip through the catalog.
        let key = catalog.order[number % catalog.order.count]
        guard let lesson = catalog.lessons[key], !lesson.items.isEmpty else { return }
        let item = lesson.items[(number / catalog.order.count) % lesson.items.count]
        daily = DailyQuestion(day: day, round: Round(items: [QuestionRef(key, item.id)]))
    }

    var streak: Int {
        let calendar = Calendar(identifier: .gregorian)
        var day = Date(), n = 0
        if history[StudyDay.key(day)] == nil { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        while history[StudyDay.key(day)] != nil {
            n += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return n
    }
    static func initial(_ bundled: [Workbook]) -> Progress {
        var p = Progress()
        p.reconcile(bundled)
        return p
    }

    mutating func create(_ book: PersonalLesson, bundled: [Workbook]) throws -> String {
        let id = "user-" + UUID().uuidString.lowercased()
        try install(Workbook.personal(book, id: id), bundled: bundled)
        authored = (authored ?? []).union([id])
        return "d/\(id)/1"
    }

    mutating func install(_ pack: Workbook, bundled: [Workbook]) throws {
        try pack.validate()
        let current = Catalog(bundled: bundled, progress: self).packs.first { $0.id == pack.id }
        if let current, current.version >= pack.version {
            throw AppProblem("同じIDの問題集が登録済みです。更新には現在のバージョン \(current.version) より新しい版を選んでください。")
        }
        hidden?.remove(pack.id)
        var next = installed ?? []
        next.removeAll { $0.id == pack.id }
        next.append(pack)
        installed = next
        if pack.id == "themes", let saved = previousThemes {
            if pack.version == Self.initialVersion {
                let catalog = Catalog(bundled: bundled, progress: self)
                for (key, round) in saved.sessions {
                    guard round.items == catalog.references(key),
                          let question = catalog.questions[round.ref] else { continue }
                    let length = question.answer.syllables.count
                    if round.letter < length || (round.shown && round.letter == length) {
                        sessions[key] = round
                    }
                }
                best.merge(saved.best) { active, _ in active }
                review += saved.review
            }
            previousThemes = nil
        }
        reconcile(bundled, previous: current.map { Self.answers(in: [$0]) } ?? [:])
    }

    mutating func remove(_ id: String, bundled: [Workbook]) {
        installed?.removeAll { $0.id == id }
        authored?.remove(id)
        if bundled.contains(where: { $0.id == id }) {
            hidden = (hidden ?? []).union([id])
        }
        reconcile(bundled)
    }

    mutating func restore(_ id: String, bundled: [Workbook]) {
        hidden?.remove(id)
        reconcile(bundled)
    }

    private func previousAnswers(for bundled: [Workbook]) -> LessonAnswers {
        let pinned = Set((installed ?? []).map(\.id))
        var previous = LessonAnswers()
        for pack in bundled where !pinned.contains(pack.id) {
            guard let version = bundleVersions?[pack.id], version != pack.version else { continue }
            let fallback = version == Self.initialVersion ? Self.initialAnswers : [:]
            for lesson in pack.lessons {
                let key = pack.key(for: lesson)
                // An unknown old lesson cannot establish compatibility.
                previous[key] = bundleAnswers?[key] ?? fallback[key] ?? []
            }
        }
        return previous
    }

    // Only updated books need comparison. Mixed rounds have their own order.
    private mutating func reconcile(_ bundled: [Workbook], previous: LessonAnswers = [:]) {
        let catalog = Catalog(bundled: bundled, progress: self)
        bundleVersions = Dictionary(uniqueKeysWithValues: bundled.map { ($0.id, $0.version) })
        rememberBundleAnswers(bundled)
        review.removeAll { key in
            guard let ref = QuestionRef(key) else { return true }
            return catalog.questions[ref] == nil
        }
        func compatible(_ ref: QuestionRef) -> Bool {
            guard let question = catalog.questions[ref] else { return false }
            guard let old = previous[ref.lesson] else { return true }
            return old.contains(Answer(question))
        }
        func compatibleLesson(_ key: String) -> Bool {
            guard let lesson = catalog.lessons[key] else { return false }
            guard let old = previous[key] else { return true }
            return old == lesson.items.map(Answer.init)
        }
        sessions = sessions.filter { key, round in
            if key.hasPrefix("d/") {
                return compatibleLesson(key) && round.items == catalog.references(key)
            }
            return round.items.allSatisfy(compatible)
        }
        if let daily, !compatible(daily.round.ref) { self.daily = nil }
        best = best.filter { key, _ in
            !key.hasPrefix("d/") || compatibleLesson(key)
        }
        if sessions[current] == nil {
            if catalog.lessons[current] == nil { current = catalog.order.first ?? "" }
            if !current.isEmpty && sessions[current] == nil {
                sessions[current] = Round(items: catalog.references(current))
            }
        }
    }

    private mutating func migrateV1(_ data: Data) throws {
        struct Legacy: Decodable { let custom: [PersonalLesson] }
        let old = try JSONDecoder().decode(Legacy.self, from: data)
        let packs = try old.custom.enumerated().map { i, book in
            try Workbook.personal(book, id: "user-v1-\(i)")
        }
        installed = packs
        authored = Set(packs.map(\.id))
        hidden = nil
        func lessonKey(_ key: String) throws -> String {
            guard key.hasPrefix("d") else { return key }
            guard let index = Int(key.dropFirst()), key == "d\(index)",
                  let ref = QuestionRef.legacy(index, 0) else { throw AppProblem("レッスン番号が不正です。") }
            return ref.lesson
        }
        current = try lessonKey(current)
        sessions = try Dictionary(uniqueKeysWithValues: sessions.map { (try lessonKey($0.key), $0.value) })
        best = try Dictionary(uniqueKeysWithValues: best.map { (try lessonKey($0.key), $0.value) })
        review = try review.map { key in
            let parts = key.components(separatedBy: ":")
            guard parts.count == 2, let i = Int(parts[0]), let j = Int(parts[1]),
                  let ref = QuestionRef.legacy(i, j) else { throw AppProblem("復習リストが不正です。") }
            return ref.key
        }
        version = Self.currentVersion
    }

    nonisolated static let maxBytes = 32 * 1024 * 1024

    nonisolated static func checkSize(_ count: Int, operation: String, reading: Bool = false) throws {
        guard count > maxBytes else { return }
        let help = reading ? "上限内の別の記録を選んでください。" :
            "追加教材を整理する場合は、個別の書き出しに成功したことを確認してから削除してください。削除するとその教材の進捗も消えます。"
        throw AppProblem("\(operation)できません。学習データが上限の32 MiBを超えています。\(help)")
    }

    func encoded(for operation: String) throws -> Data {
        let bytes = try JSONEncoder().encode(self)
        try Self.checkSize(bytes.count, operation: operation)
        return bytes
    }

    func backup(library: [Workbook]) throws -> Data {
        let data = try encoded(for: "書き出し")
        let restored = try Self.restorable(data, library: library, operation: "書き出し後の復元")
        // A changed bundle would reconcile sessions during import.
        guard restored.bundleVersions == bundleVersions else {
            throw AppProblem("教材の版が変わったため、学習記録をそのまま復元できません。")
        }
        return data
    }

    static func restorable(_ data: Data, library: [Workbook], operation: String) throws -> Progress {
        // Keep the original modification date in restore previews.
        let record = try snapshot(data, library: library).record
        _ = try record.asImport().encoded(for: operation)
        return record
    }

    func asImport() -> Progress {
        var result = self
        result.revision = UUID()
        // Keep the timestamp width stable between export preflight and import.
        result.modified = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
        return result
    }

    struct MissingWorkbooks: LocalizedError {
        let ids: [String]
        var errorDescription: String? {
            "同梱問題集（\(ids.joined(separator: "、"))）を読み込めません。学習記録を保護するため、問題集が揃ってから再試行してください。"
        }
    }

    // Compare the revision actually read from the provider. A migration that
    // changes learning data becomes a new edit only when adopted locally.
    struct Snapshot {
        let record: Progress
        let needsRevision: Bool

        func forDevice() -> Progress {
            needsRevision ? record.asImport() : record
        }
    }

    func hasSameSavedContent(as other: Progress) -> Bool {
        // Switching lessons can leave a temporary hint on an inactive round.
        var local = self
        for (key, round) in sessions where round.hintVisible { local.sessions[key]?.hideHint() }
        local.daily?.round.hideHint()
        return local == other
    }

    static func decode(_ data: Data, library: [Workbook]) throws -> Progress {
        try snapshot(data, library: library).forDevice()
    }

    static func snapshot(_ data: Data, library: [Workbook]) throws -> Snapshot {
        let invalid = AppProblem("保存ファイルが不正か、別のバージョンです。")
        try checkSize(data.count, operation: "読み込み", reading: true)
        var p = try JSONDecoder().decode(Progress.self, from: data)
        let legacy = p.version == SemanticVersion(1, 0, 0)
        if legacy { try p.migrateV1(data) }
        let installed = p.installed ?? []
        guard p.version == currentVersion else {
            throw AppProblem("学習記録の保存形式 \(p.version) には対応していません。現行の保存形式は \(currentVersion) です。")
        }
        guard (0...10000).contains(p.delay),
              Set(installed.map(\.id)).count == installed.count,
              Set(installed.map(\.id)).isDisjoint(with: p.hidden ?? []),
              Set(p.review).count == p.review.count,
              p.history.values.allSatisfy({ (0...1000000).contains($0.count) && $0.correct >= 0 && $0.correct <= $0.count })
        else { throw invalid }
        for pack in installed { try pack.validate() }
        func validateRound(_ r: Round) throws {
            guard r.items.indices.contains(r.pos), r.results.count == r.pos + (r.shown ? 1 : 0),
                  [0,1].contains(r.active), r.letter >= 0,
                  r.drawings == nil || r.drawings?.count == 2,
                  r.drawingWidths == nil || (r.drawingWidths?.count == 2 && r.drawingWidths!.allSatisfy { $0 >= 1 && $0 <= 4096 })
            else { throw invalid }
        }
        for r in p.sessions.values { try validateRound(r) }
        if let daily = p.daily {
            try validateRound(daily.round)
            guard daily.round.items.count == 1, !daily.round.ended else { throw invalid }
        }
        if let saved = p.previousThemes {
            guard saved.sessions.keys.allSatisfy({ $0.hasPrefix("d/themes/") }),
                  saved.best.keys.allSatisfy({ $0.hasPrefix("d/themes/") }),
                  saved.review.allSatisfy({ $0.hasPrefix("d/themes/") }),
                  Set(saved.review).count == saved.review.count,
                  !installed.contains(where: { $0.id == "themes" }) else { throw invalid }
            for r in saved.sessions.values { try validateRound(r) }
        }
        let versions = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0.version) })
        if legacy {
            p.bundleVersions = versions.merging(["daily": initialVersion, "themes": initialVersion]) { _, old in old }
        }
        guard let savedVersions = p.bundleVersions else { throw invalid }
        var needsRevision = false
        if savedVersions != versions {
            // A failed bundle read is not an instruction to delete its progress.
            var missing = Set(savedVersions.keys).subtracting(versions.keys)
                .subtracting(p.hidden ?? []).subtracting(installed.map(\.id))
            if savedVersions["themes"] == initialVersion, missing.remove("themes") != nil {
                let saved = ThemeProgress(
                    sessions: p.sessions.filter { $0.key.hasPrefix("d/themes/") },
                    best: p.best.filter { $0.key.hasPrefix("d/themes/") },
                    review: p.review.filter { $0.hasPrefix("d/themes/") })
                if !saved.sessions.isEmpty || !saved.best.isEmpty || !saved.review.isEmpty {
                    p.previousThemes = saved
                }
            }
            guard missing.isEmpty else { throw MissingWorkbooks(ids: missing.sorted()) }
            let before = p
            p.reconcile(library, previous: p.previousAnswers(for: library))
            // Opening a first lesson in an empty catalog is not a user edit.
            // Keep the old ID so a previously emptied device can detect a conflict.
            needsRevision = (!before.current.isEmpty && before.current != p.current) ||
                (!before.sessions.isEmpty && before.sessions != p.sessions) ||
                before.best != p.best || before.review != p.review || before.daily != p.daily
        } else {
            p.rememberBundleAnswers(library)
        }
        let catalog = Catalog(bundled: library, progress: p)
        guard p.sessions[p.current] != nil || (catalog.order.isEmpty && p.current.isEmpty),
              p.review.allSatisfy({ key in QuestionRef(key).map { catalog.questions[$0] != nil } ?? false })
        else { throw invalid }
        func validateAnswer(_ r: Round) throws {
            guard let question = catalog.questions[r.ref] else { throw invalid }
            let length = question.answer.syllables.count
            guard r.letter < length || (r.shown && r.letter == length) else { throw invalid }
        }
        if let daily = p.daily { try validateAnswer(daily.round) }
        for (key,r) in p.sessions {
            guard r.items.allSatisfy({ catalog.questions[$0] != nil }) else { throw invalid }
            try validateAnswer(r)
            if key.hasPrefix("d/") {
                guard r.items == catalog.references(key) else { throw invalid }
            } else if key != "r" {
                guard (1...6).contains(where: { key == "t\($0)" }), r.items.count == 10 else { throw invalid }
            }
        }
        return Snapshot(record: p, needsRevision: needsRevision)
    }
}
