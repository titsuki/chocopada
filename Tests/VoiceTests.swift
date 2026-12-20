import Foundation

func testHomeVoices() throws {
    assert(!DuckGreeting.allowsAutomaticSpeech(bundleID: "swift-playgrounds-dev-previews.swift-playgrounds-app.example"))
    assert(DuckGreeting.allowsAutomaticSpeech(bundleID: "swift-playgrounds-dev-run.swift-playgrounds-app.example"))
    assert(DuckGreeting.allowsAutomaticSpeech(bundleID: "app.chocopada.pencil.local"))
    assert(DuckGreeting.allowsAutomaticSpeech(bundleID: nil))
    let noon = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
    for (count, comment) in [(0, "오늘도 반가워요!"), (1, "오늘 첫 문제를 풀었네요!"), (3, "오늘 벌써 3문제나 풀었네요!")] {
        let greeting = DuckGreeting(at: noon, today: StudyDay(count: count))
        assert(greeting.speech.count == 2 && greeting.speech.allSatisfy { $0.clip == nil })
        assert(greeting.speech[0].text.hasPrefix("오늘은 "))
        assert(greeting.comment.korean == comment && greeting.speech[1].text == comment)
    }
    print("OK: preview auto-speech guard and standard voice matches the displayed progress")

    let fm = FileManager.default
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let source = temp.appendingPathComponent("source")
    let store = VoiceStore(root: temp.appendingPathComponent("library"))
    try fm.createDirectory(at: source, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: temp) }
    let fixture = try String(contentsOfFile: "Tests/home-voice.json", encoding: .utf8)
    for (old, new) in [("1.0.0", "2.0.0"), ("hello.wav", "../hello.wav"),
                       ("2028-02-29", "2027-02-29"), ("20\"", "01\""),
                       ("tap.m4a", "https://example.org/x.wav"), ("morning", "unsupported")] {
        let changed = fixture.replacingOccurrences(of: old, with: new)
        assert(changed != fixture)
        rejects { _ = try VoiceManifest.parse(Data(changed.utf8)) }
    }
    let manifest = source.appendingPathComponent("voice.json")
    let bytes = Data(fixture.utf8)
    try bytes.write(to: manifest)
    let parsed = try VoiceManifest.parse(bytes)
    for file in parsed.files { try Data([1]).write(to: source.appendingPathComponent(file)) }
    try Data([2]).write(to: source.appendingPathComponent("ignore.wav"))
    let pack = try store.install(from: source) { url in
        let data = try Data(contentsOf: url)
        assert(data == Data([1]))
    }
    assert(!fm.fileExists(atPath: pack.directory.appendingPathComponent("ignore.wav").path))
    assert(store.load(pack.id)?.manifest.title == "おはよう")
    assert(store.load("../source") == nil)
    rejects { _ = try store.install(from: source) { _ in } }
    let changed = fixture.replacingOccurrences(of: "example", with: "new")
    try Data(changed.utf8).write(to: manifest)
    rejects { _ = try store.install(from: source) { _ in throw VoiceError("broken audio") } }
    let file = source.appendingPathComponent("tap.m4a")
    try fm.removeItem(at: file)
    rejects { _ = try store.install(from: source) { _ in } }
    try fm.createSymbolicLink(at: file, withDestinationURL: manifest)
    rejects { _ = try store.install(from: source) { _ in } }
    try fm.removeItem(at: source)
    assert(store.installed().map(\.id) == [pack.id])
    let calendar = Calendar(identifier: .gregorian)
    func greet(_ count: Int, _ day: Int = 29) -> DuckGreeting {
        let date = calendar.date(from: DateComponents(year: 2028, month: 2, day: day, hour: 8))!
        return DuckGreeting(at: date, today: StudyDay(count: count), voice: pack)
    }
    var sample = greet(0)
    assert(sample.speech.map { $0.clip?.lastPathComponent } == ["leap.m4a", "hello.wav"])
    assert(sample.comment.korean == "안녕!" && sample.comment.japanese == "おはよう！")
    sample.comment = DuckPhrase.next(after: sample.comment, voice: pack)
    assert(sample.speech[1].clip?.lastPathComponent == "tap.m4a" && sample.comment.korean == "같이 해요!")
    assert(greet(20).speech[1].clip?.lastPathComponent == "twenty.m4a")
    assert(greet(19).speech[1].clip == nil && greet(1).speech[1].clip == nil)
    assert(greet(0, 28).speech[0].clip == nil && greet(0, 28).speech[1].clip != nil)
    try store.remove(pack.id)
    assert(store.load(pack.id) == nil && store.installed().isEmpty)
    print("OK: voice packs, isolated import, invalid files, date and phrase routing, fallback and removal")
}
