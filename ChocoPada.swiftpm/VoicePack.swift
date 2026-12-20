import Foundation

/// Data-only contract for a home voice. No dependency on lessons, progress or a TTS engine.
struct VoiceManifest: Sendable {
    enum Event: String, Sendable { case morning, day, evening, night, first, tap }
    struct Phrase: Sendable {
        let event: Event
        let korean, japanese, audio: String
    }
    let kind, schema, id, version, title, language: String
    let phrases: [Phrase]
    let dates, counts: [String: String]

    nonisolated var files: Set<String> {
        Set(phrases.map(\.audio)).union(dates.values).union(counts.values)
    }

    nonisolated static func parse(_ data: Data) throws -> Self {
        let invalid = VoiceError("voice.json の形式、台詞、日付、ファイル名を確認してください。")
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["kind"] as? String == "chocopada.home-voice" else {
            throw VoiceError("ホーム用の音声パックを選んでください。")
        }
        guard object["schema"] as? String == "1.0.0" else {
            throw VoiceError("対応する音声パックの schema は 1.0.0 です。")
        }
        guard let pack = try? JSONDecoder().decode(Self.self, from: data),
              object.count == 9, let rows = object["phrases"] as? [[String: Any]],
              rows.allSatisfy({ $0.count == 4 }) else { throw invalid }
        func matches(_ value: String, _ pattern: String) -> Bool {
            value.range(of: "\\A(?:" + pattern + ")\\z", options: .regularExpression) != nil
        }
        func text(_ value: String, max: Int) -> Bool {
            value.unicodeScalars.count <= max && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && value.rangeOfCharacter(from: .controlCharacters) == nil
        }
        guard pack.language == "ko-KR", text(pack.title, max: 60),
              matches(pack.id, #"[a-z0-9][a-z0-9-]{0,63}"#),
              matches(pack.version, #"(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})"#),
              pack.phrases.count <= 256, pack.dates.count <= 1461, pack.counts.count <= 998,
              pack.phrases.allSatisfy({ text($0.korean, max: 120) && text($0.japanese, max: 120) }),
              !pack.files.isEmpty,
              pack.files.allSatisfy({ matches($0, #"[a-z0-9][a-z0-9_-]{0,79}\.(m4a|wav)"#) }),
              pack.counts.keys.allSatisfy({ matches($0, #"[2-9]|[1-9][0-9]{1,2}"#) }) else { throw invalid }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        for key in pack.dates.keys {
            let p = key.split(separator: "-").compactMap { Int($0) }
            guard matches(key, #"[0-9]{4}-[0-9]{2}-[0-9]{2}"#), p.count == 3, p[0] > 0,
                  DateComponents(year: p[0], month: p[1], day: p[2]).isValidDate(in: calendar)
            else { throw invalid }
        }
        return pack
    }
}

// The detached importer decodes the whole manifest, including nested values.
#if compiler(>=6.2)
extension VoiceManifest: nonisolated Decodable {}
extension VoiceManifest.Event: nonisolated Decodable {}
extension VoiceManifest.Phrase: nonisolated Decodable {}
#else
extension VoiceManifest: Decodable {}
extension VoiceManifest.Event: Decodable {}
extension VoiceManifest.Phrase: Decodable {}
#endif

struct VoiceError: LocalizedError, Sendable {
    let reason: String
    nonisolated init(_ reason: String) { self.reason = reason }
    var errorDescription: String? { reason }
}

struct VoicePack: Identifiable, Sendable {
    let directory: URL
    let manifest: VoiceManifest
    var id: String { directory.lastPathComponent }
    func clip(_ filename: String?) -> URL? {
        filename.map { directory.appendingPathComponent($0) }
    }
}

struct VoiceStore: Sendable {
    // VoiceSettings imports on a detached task, including with MainActor as the default isolation.
    nonisolated static let local = VoiceStore(root: FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
    )[0].appendingPathComponent("HomeVoices"))
    let root: URL

    nonisolated private func read(_ url: URL, limit: Int) throws -> Data {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue > 0, size.intValue <= limit else {
            throw VoiceError("ファイルの種類またはサイズを確認してください。\(url.lastPathComponent)")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let bytes = try handle.read(upToCount: limit + 1), bytes.count == size.intValue else {
            throw VoiceError("ファイルを読み込めません。\(url.lastPathComponent)")
        }
        return bytes
    }

    nonisolated func load(_ key: String) -> VoicePack? {
        guard UUID(uuidString: key) != nil else { return nil }
        let folder = root.appendingPathComponent(key)
        guard let data = try? read(folder.appendingPathComponent("voice.json"), limit: 512 * 1024),
              let manifest = try? VoiceManifest.parse(data) else { return nil }
        return VoicePack(directory: folder, manifest: manifest)
    }

    nonisolated func installed() -> [VoicePack] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.compactMap(load).sorted { $0.manifest.title < $1.manifest.title }
    }

    func remove(_ key: String) throws {
        guard UUID(uuidString: key) != nil else { throw VoiceError("音声パックを選んでください。") }
        try FileManager.default.removeItem(at: root.appendingPathComponent(key))
    }

    // Only copy regular files named in the manifest. A failed import never replaces a working pack.
    nonisolated func install(from folder: URL, validate: (URL) throws -> Void) throws -> VoicePack {
        let manager = FileManager.default
        let data = try read(folder.appendingPathComponent("voice.json"), limit: 512 * 1024)
        let manifest = try VoiceManifest.parse(data)
        guard !installed().contains(where: {
            $0.manifest.id == manifest.id && $0.manifest.version == manifest.version
        }) else { throw VoiceError("この音声パックの同じ版が登録済みです。") }
        let key = UUID().uuidString
        let staging = root.appendingPathComponent(".import-" + key)
        let target = root.appendingPathComponent(key)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }
        var remaining = 128 * 1024 * 1024
        for name in manifest.files {
            try Task.checkCancellation()
            let bytes = try read(folder.appendingPathComponent(name), limit: min(remaining, 2 * 1024 * 1024))
            remaining -= bytes.count
            let file = staging.appendingPathComponent(name)
            try bytes.write(to: file)
            try validate(file)
        }
        try data.write(to: staging.appendingPathComponent("voice.json"))
        try manager.moveItem(at: staging, to: target)
        return VoicePack(directory: target, manifest: manifest)
    }
}
