import Foundation

struct AppProblem: LocalizedError {
    let reason: String
    init(_ message: String) { reason = message }
    var errorDescription: String? { reason }
}

extension String {
    var syllables: [Character] {
        precomposedStringWithCanonicalMapping.filter {
            guard let code = $0.unicodeScalars.first?.value else { return false }
            return (0xAC00...0xD7A3).contains(code)
        }.map { $0 }
    }
}

// Spaces separate tiles without occupying a position in the graded answer.
struct SyllableRow {
    let letters: [Character]
    let wordStarts: Set<Int>

    init(_ text: String) {
        var letters = [Character]()
        var starts = Set<Int>()
        for word in text.split(whereSeparator: \.isWhitespace) {
            let syllables = String(word).syllables
            guard !syllables.isEmpty else { continue }
            if !letters.isEmpty { starts.insert(letters.count) }
            letters.append(contentsOf: syllables)
        }
        self.letters = letters
        wordStarts = starts
    }

    func spacedPrefix(_ count: Int) -> String {
        var text = ""
        for i in letters.indices.prefix(count) {
            if wordStarts.contains(i) { text.append(" ") }
            text.append(letters[i])
        }
        return text
    }

    func visibleWordStarts(confirmed: Int, draft: SyllableRow?) -> Set<Int> {
        var starts = wordStarts.filter { $0 < confirmed }
        if let draft {
            starts.formUnion(draft.wordStarts.filter { $0 >= confirmed && $0 < letters.count })
        }
        return starts
    }
}

// The editor and v1 backups supply pairs of Korean text and a Japanese cue.
struct PersonalLesson: Decodable {
    let title: String
    let items: [[String]]

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...200).contains(items.count) && items.allSatisfy {
            $0.count == 2 && Question.validAnswer($0[0]) && !$0[1].isEmpty &&
            $0.allSatisfy { $0.count <= 150 }
        }
    }
}

// Optional per question so older readers can ignore the clip and speak the answer.
struct YouTubeClip: Codable, Equatable {
    struct Focus: Codable, Equatable {
        let start: Double
        let end: Double
    }

    let videoID: String
    let start: Double
    let end: Double
    var focus: Focus?

    var isValid: Bool {
        if let focus, !(start <= focus.start && focus.start < focus.end && focus.end <= end) {
            return false
        }
        return videoID.utf8.count == 11 && videoID.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        } && start >= 0 && end > start && end <= 86400
    }
}

struct Question: Codable, Identifiable, Equatable {
    let id: String
    let answer: String
    let prompt: String
    var original: String?
    var note: String?
    var start: Double?
    var end: Double?
    var youtube: YouTubeClip?

    static func validAnswer(_ value: String) -> Bool {
        !value.syllables.isEmpty && value.precomposedStringWithCanonicalMapping.unicodeScalars.allSatisfy {
            (0xAC00...0xD7A3).contains($0.value) || " .,!?。！？".unicodeScalars.contains($0)
        }
    }

    static func clean(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace && !"。！？.,?!".contains($0) }
    }

    func matches(_ input: String) -> Bool {
        let typed = Self.clean(input)
        return typed == Self.clean(answer) || original.map { Self.clean($0) == typed } == true
    }
}

struct Lesson: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    var level: Int?
    var page: Int?
    var topic: String?
    var audioURL: String?
    var japaneseAudio: Bool?
    let items: [Question]

    var hasYouTube: Bool { items.contains { $0.youtube != nil } }
}

struct Workbook: Codable, Identifiable, Equatable {
    // Format for newly authored workbooks. Each title has its own revision (version).
    static let currentSchema = SemanticVersion(1, 2, 0)
    // Published definitions. Readers accept compatible additions within each major.
    static let supportedSchemas = [SemanticVersion(1, 0, 0), SemanticVersion(1, 1, 0), currentSchema]
    private static let supportedMajors = Set(supportedSchemas.map(\.major))

    let schema: SemanticVersion
    let id: String
    let version: SemanticVersion
    let title: String
    let lessons: [Lesson]

    var count: Int { lessons.reduce(0) { $0 + $1.items.count } }

    func key(for lesson: Lesson) -> String { "d/\(id)/\(lesson.id)" }

    static func personal(_ book: PersonalLesson, id: String) throws -> Workbook {
        guard book.isValid else { throw AppProblem("自作問題の書式を確認してください。") }
        let items = book.items.enumerated().map { i, pair in
            Question(id: String(i+1), answer: pair[0], prompt: pair[1])
        }
        return Workbook(schema: currentSchema, id: id, version: SemanticVersion(1, 0, 0), title: book.title,
                        lessons: [Lesson(id: "1", title: book.title, items: items)])
    }

    static let maxBytes = 4 * 1024 * 1024
    private static let sizeError = AppProblem("問題集は4 MiB（4,194,304バイト）以内にしてください。")

    static func read(_ url: URL) throws -> Workbook {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= maxBytes else { throw sizeError }
        return try decode(Data(contentsOf: url))
    }

    private static func decode(_ data: Data) throws -> Workbook {
        guard data.count <= maxBytes else { throw sizeError }
        let pack: Workbook
        do { pack = try JSONDecoder().decode(Self.self, from: data) }
        catch is DecodingError { throw AppProblem("問題集のJSON形式を確認してください。") }
        try pack.validate()
        return pack
    }

    func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self)
        if data.count > Self.maxBytes {
            encoder.outputFormatting.remove(.prettyPrinted)
            data = try encoder.encode(self)
        }
        // Check the exact bytes passed to the file exporter with the import rules.
        guard try Self.decode(data) == self else {
            throw AppProblem("書き出した問題集を同じ内容で読み込めません。")
        }
        return data
    }

    private static func checkSchema(_ schema: SemanticVersion) throws {
        guard supportedMajors.contains(schema.major) else {
            let supported = supportedMajors.sorted().map { "\($0).x.x" }.joined(separator: "、")
            throw AppProblem("問題集のスキーマ \(schema) には対応していません。このアプリの対応スキーマは \(supported) です。")
        }
    }

    func validate() throws {
        try Self.checkSchema(schema)
        func validID(_ s: String) -> Bool {
            (1...80).contains(s.utf8.count) && s.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45,46,95].contains($0)
            }
        }
        func text(_ s: String) -> Bool {
            !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && s.count <= 300
        }
        guard version > SemanticVersion(0, 0, 0), validID(id), text(title),
              (1...500).contains(lessons.count), Set(lessons.map(\.id)).count == lessons.count else {
            throw AppProblem("問題集の形式、ID、版番号、レッスン数を確認してください。")
        }
        for lesson in lessons {
            let invalid = AppProblem("「\(lesson.title)」のID、問題文、音声区間を確認してください。")
            guard validID(lesson.id), text(lesson.title), (1...200).contains(lesson.items.count),
                  Set(lesson.items.map(\.id)).count == lesson.items.count,
                  lesson.level.map({ (1...6).contains($0) }) ?? true else { throw invalid }
            if let raw = lesson.audioURL {
                guard let url = URL(string: raw), url.scheme == "https", url.host?.isEmpty == false,
                      url.user == nil, url.password == nil else { throw invalid }
            }
            for item in lesson.items {
                guard validID(item.id), text(item.prompt), text(item.answer), Question.validAnswer(item.answer),
                      item.original.map({ text($0) && !$0.syllables.isEmpty }) ?? true else { throw invalid }
                if let clip = item.youtube {
                    if clip.focus != nil && schema < SemanticVersion(1, 2, 0) {
                        throw AppProblem("聞き取り箇所の指定には問題集スキーマ1.2.0以上が必要です。")
                    }
                    guard schema >= SemanticVersion(1, 1, 0), clip.isValid, lesson.audioURL == nil,
                          lesson.japaneseAudio != true, item.start == nil, item.end == nil else {
                        throw AppProblem("「\(lesson.title)」の問題「\(item.id)」のYouTube設定を確認してください。スキーマ1.1.0以上で動画IDと開始・終了秒を指定し、MP3や日本語音声とは併用しないでください。")
                    }
                }
                if lesson.audioURL != nil || item.start != nil || item.end != nil {
                    guard lesson.audioURL != nil, let start = item.start, let end = item.end,
                          start >= 0, end > start, end <= 86400 else { throw invalid }
                }
            }
        }
    }
}

extension Workbook {
    // Check the format before decoding version-specific fields, including in backups.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard let schema = try? values.decode(SemanticVersion.self, forKey: .schema) else {
            throw AppProblem("問題集の「schema」を「1.0.0」のように指定してください。")
        }
        try Self.checkSchema(schema)
        self.schema = schema
        id = try values.decode(String.self, forKey: .id)
        guard let revision = try? values.decode(SemanticVersion.self, forKey: .version) else {
            throw AppProblem("問題集の「version」を「1.0.0」のように指定してください。")
        }
        version = revision
        title = try values.decode(String.self, forKey: .title)
        lessons = try values.decode([Lesson].self, forKey: .lessons)
    }
}

// Reference strings use a separator forbidden in every component ID.
struct QuestionRef: Codable, Hashable {
    let lesson: String
    let item: String
    var key: String { "\(lesson)/\(item)" }
    init(_ lesson: String, _ item: String) {
        self.lesson = lesson
        self.item = item
    }
    init?(_ key: String) {
        guard let i = key.lastIndex(of: "/") else { return nil }
        self.init(String(key[..<i]), String(key[key.index(after: i)...]))
    }
    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let key = try? value.decode(String.self), let ref = QuestionRef(key) {
            self = ref
        } else {
            let pair = try value.decode([Int].self)
            guard pair.count == 2, let ref = Self.legacy(pair[0], pair[1]) else { throw AppProblem("問題番号が不正です。") }
            self = ref
        }
    }
    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(key)
    }

    // Only v1 used positional references: 12 daily, 10 thematic, then user lessons.
    static func legacy(_ index: Int, _ item: Int) -> QuestionRef? {
        guard index >= 0, (0..<200).contains(item) else { return nil }
        let key: String
        switch index {
        case 0..<12: key = "d/daily/\(index+1)"
        case 12..<22: key = "d/themes/\(index-11)"
        default: key = "d/user-v1-\(index-22)/1"
        }
        return QuestionRef(key, String(item+1))
    }
}

struct Catalog {
    let packs: [Workbook]
    let order: [String]
    let lessons: [String:Lesson]
    let questions: [QuestionRef:Question]

    init(bundled: [Workbook], progress: Progress) {
        let installed = progress.installed ?? []
        let hidden = progress.hidden ?? []
        let overrides = Set(installed.map(\.id))
        packs = bundled.filter { !hidden.contains($0.id) && !overrides.contains($0.id) } + installed
        var keys = [String](), byKey = [String:Lesson](), byRef = [QuestionRef:Question]()
        for pack in packs {
            for lesson in pack.lessons {
                let key = pack.key(for: lesson)
                keys.append(key)
                byKey[key] = lesson
                for item in lesson.items { byRef[QuestionRef(key, item.id)] = item }
            }
        }
        order = keys
        lessons = byKey
        questions = byRef
    }

    func references(_ key: String) -> [QuestionRef] {
        lessons[key]?.items.map { QuestionRef(key, $0.id) } ?? []
    }

    func examPool(_ grade: Int) -> [QuestionRef] {
        order.filter { lessons[$0]?.level == grade }.flatMap(references)
    }

    func nextLesson(after key: String) -> String? {
        guard let i = order.firstIndex(of: key), i+1 < order.count,
              order[i+1].split(separator: "/").dropLast() == key.split(separator: "/").dropLast() else { return nil }
        return order[i+1]
    }
}
