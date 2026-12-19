import Foundation

struct StudyDay: Codable {
    var count = 0
    var correct = 0
    static func key(_ date: Date = Date()) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!,c.month!,c.day!)
    }
}

struct Round: Codable {
    // Keep the existing scoring flag in backups. A visible hint is temporary.
    private enum CodingKeys: String, CodingKey {
        case items, pos, results, letter, usedHint = "hint", shown, ended, draft, active, drawings, drawingWidths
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

struct Progress: Codable {
    static let currentVersion = SemanticVersion(2, 0, 0)
    private(set) var version = currentVersion
    var installed: [Workbook]?
    var hidden: Set<String>?
    var bundleVersions: [String:SemanticVersion]?
    var current = ""
    var sessions: [String:Round] = [:]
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
        let old = Catalog(bundled: bundled, progress: self)
        if let current = old.packs.first(where: { $0.id == pack.id }), current.version >= pack.version {
            throw AppProblem("同じIDの問題集が登録済みです。更新には現在のバージョン \(current.version) より新しい版を選んでください。")
        }
        hidden?.remove(pack.id)
        var next = installed ?? []
        next.removeAll { $0.id == pack.id }
        next.append(pack)
        installed = next
        reconcile(bundled, previous: old)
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

    // A round is a snapshot of its question order. Keep it only while the
    // same answers can still be scored, including in mixed review/exam rounds.
    private mutating func reconcile(_ bundled: [Workbook], previous: Catalog? = nil) {
        let catalog = Catalog(bundled: bundled, progress: self)
        let versions = Dictionary(uniqueKeysWithValues: bundled.map { ($0.id, $0.version) })
        let pinned = Set((installed ?? []).map(\.id))
        let changed = (bundleVersions ?? [:]).filter {
            !pinned.contains($0.key) && versions[$0.key] != $0.value
        }.keys
        bundleVersions = versions
        review.removeAll { key in
            guard let ref = QuestionRef(key) else { return true }
            return catalog.questions[ref] == nil
        }
        func compatible(_ ref: QuestionRef) -> Bool {
            guard let question = catalog.questions[ref] else { return false }
            if let previous { return previous.questions[ref]?.answer == question.answer }
            return !changed.contains { ref.lesson.hasPrefix("d/\($0)/") }
        }
        sessions = sessions.filter { key, round in
            round.items.allSatisfy(compatible) &&
                (!key.hasPrefix("d/") || round.items == catalog.references(key))
        }
        best = best.filter { key, _ in
            guard key.hasPrefix("d/") else { return true }
            let refs = catalog.references(key)
            return !refs.isEmpty && refs.allSatisfy(compatible) && (previous == nil || previous?.references(key) == refs)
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
            "不要な追加教材を個別に書き出してから整理してください。教材を削除するとその進捗も消えます。"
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
        let record = try decode(data, library: library)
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

    static func decode(_ data: Data, library: [Workbook]) throws -> Progress {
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
        for (_,r) in p.sessions {
            guard r.items.indices.contains(r.pos), r.results.count == r.pos + (r.shown ? 1 : 0),
                  [0,1].contains(r.active), r.letter >= 0,
                  r.drawings == nil || r.drawings?.count == 2,
                  r.drawingWidths == nil || (r.drawingWidths?.count == 2 && r.drawingWidths!.allSatisfy { $0 >= 1 && $0 <= 4096 })
            else { throw invalid }
        }
        let versions = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0.version) })
        if legacy {
            let initial = SemanticVersion(1, 0, 0)
            p.bundleVersions = versions.merging(["daily": initial, "themes": initial]) { _, old in old }
        }
        guard p.bundleVersions != nil else { throw invalid }
        if p.bundleVersions != versions { p.reconcile(library) }
        let catalog = Catalog(bundled: library, progress: p)
        guard p.sessions[p.current] != nil || (catalog.order.isEmpty && p.current.isEmpty),
              p.review.allSatisfy({ key in QuestionRef(key).map { catalog.questions[$0] != nil } ?? false })
        else { throw invalid }
        for (key,r) in p.sessions {
            guard r.items.allSatisfy({ catalog.questions[$0] != nil }),
                  let question = catalog.questions[r.ref] else { throw invalid }
            if key.hasPrefix("d/") {
                guard r.items == catalog.references(key) else { throw invalid }
            } else if key != "r" {
                guard (1...6).contains(where: { key == "t\($0)" }), r.items.count == 10 else { throw invalid }
            }
            let length = question.answer.syllables.count
            guard r.letter < length || (r.shown && r.letter == length) else { throw invalid }
        }
        return p
    }
}
