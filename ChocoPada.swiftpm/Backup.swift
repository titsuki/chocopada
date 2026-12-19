import SwiftUI
import UniformTypeIdentifiers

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
        guard data.count <= Progress.maxBytes else { throw AppProblem("学習データが32 MBを超えます。") }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
    static func keepPrevious() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try Data(contentsOf: file).write(to: file.deletingLastPathComponent().appendingPathComponent("Previous.json"), options: .atomic)
        }
    }
}
