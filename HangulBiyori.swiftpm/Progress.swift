import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct Book: Codable {
    var title: String
    var level: Int?
    var page: Int?
    var topic: String?
    var items: [[String]]
}

struct StudyDay: Codable {
    var count = 0
    var correct = 0
    static func key(_ date: Date = Date()) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!,c.month!,c.day!)
    }
}

struct Round: Codable {
    var items: [[Int]]
    var pos = 0
    var results: [Bool] = []
    var letter = 0
    var hint = false
    var shown = false
    var ended = false
    var draft = ""
    var active = 0
    var drawings: [Data]?
    var drawingWidths: [Double]?
    var score: Int { results.filter { $0 }.count }
    var ref: [Int] { items[pos] }
    var key: String { "\(ref[0]):\(ref[1])" }
}

struct Progress: Codable {
    var version = 1
    var current = "d0"
    var sessions: [String:Round] = [:]
    var history: [String:StudyDay] = [:]
    var best: [String:Int] = [:]
    var review: [String] = []
    var custom: [Book] = []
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
    static func references(_ list: [String]) -> [[Int]] {
        list.map { $0.split(separator: ":").compactMap { Int($0) } }
    }
    static func valid(_ book: Book) -> Bool {
        !book.title.isEmpty && (1...200).contains(book.items.count) && book.items.allSatisfy {
            $0.count == 2 && !$0[0].syllables.isEmpty && !$0[1].isEmpty &&
            $0[0].precomposedStringWithCanonicalMapping.unicodeScalars.allSatisfy {
                (0xAC00...0xD7A3).contains($0.value) || " .,!?。！？".unicodeScalars.contains($0)
            } && $0.allSatisfy { $0.count <= 150 }
        }
    }
    static func decode(_ data: Data, library: [Book]) throws -> Progress {
        let invalid = AppProblem("保存ファイルが不正か、別のバージョンです。")
        guard data.count <= 32*1024*1024 else { throw invalid }
        let p = try JSONDecoder().decode(Progress.self, from: data)
        let books = library + p.custom
        func validPair(_ pair: [Int]) -> Bool {
            pair.count == 2 && books.indices.contains(pair[0]) && books[pair[0]].items.indices.contains(pair[1])
        }
        guard p.version == 1, p.custom.allSatisfy({ valid($0) }),
              p.sessions[p.current] != nil, (0...10000).contains(p.delay),
              references(p.review).allSatisfy(validPair),
              Set(p.review).count == p.review.count,
              p.review.allSatisfy({ $0.range(of:"^[0-9]+:[0-9]+$",options:.regularExpression) != nil }),
              p.history.values.allSatisfy({ (0...1000000).contains($0.count) && $0.correct >= 0 && $0.correct <= $0.count })
        else { throw invalid }
        for (key,r) in p.sessions {
            guard r.items.indices.contains(r.pos), r.items.allSatisfy(validPair),
                  r.results.count == r.pos + (r.shown ? 1 : 0), [0,1].contains(r.active),
                  key == "r" || key == "d\(r.ref[0])" || (1...6).contains(where: { key == "t\($0)" }),
                  r.drawings == nil || r.drawings?.count == 2,
                  r.drawingWidths == nil || (r.drawingWidths?.count == 2 && r.drawingWidths!.allSatisfy { $0 >= 1 && $0 <= 4096 })
            else { throw invalid }
            let length = books[r.ref[0]].items[r.ref[1]][0].syllables.count
            guard r.letter >= 0, r.letter < length || (r.shown && r.letter == length) else { throw invalid }
        }
        return p
    }
}

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(_ bytes: Data) { data = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw AppProblem("読み込めません。") }
        self.data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum LocalStore {
    static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Progress.json")
    }
    static func store(_ data: Data) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
    static func keepPrevious() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try Data(contentsOf: file).write(to: file.deletingLastPathComponent().appendingPathComponent("Previous.json"), options: .atomic)
        }
    }
}
