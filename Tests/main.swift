// Run from the repository root. No Apple UI frameworks are required.
import Foundation

func rejects(file: StaticString = #file, line: UInt = #line, _ operation: () throws -> Void) {
    do { try operation() } catch { return }
    fatalError("Expected an error", file: file, line: line)
}

let resources = URL(fileURLWithPath: "ChocoPada.swiftpm/Resources")
let files = try FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil)
let library = try files.filter { $0.lastPathComponent.hasSuffix(".pack.json") }
    .sorted { $0.path < $1.path }.map(Workbook.read)
if CommandLine.arguments.contains("--resources-only") {
    let (loaded, warnings) = Files.workbooks()
    assert(warnings.isEmpty && loaded.map(\.id) == library.map(\.id))
    for name in ["HangulMobile.bin", "HangulAux.bin", "Labels.json", "Seoul.png", "ChocoPada.png",
                 "BundleAnswers-1.0.0.json", "YouTubePlayer.js"] {
        let resource = resources.appendingPathComponent(name)
        let found = try Files.resource(resource.deletingPathExtension().lastPathComponent, resource.pathExtension)
        assert(FileManager.default.contentsEqual(atPath: found.path, andPath: resource.path))
    }
    print("OK: app resources in", Files.bundle.bundleURL.lastPathComponent)
    exit(0)
}
assert(library.map(\.id) == ["daily"])
let catalog = Catalog(bundled: library, progress: Progress.initial(library))
assert(Workbook.supportedSchemas.contains(Workbook.currentSchema))
for schema in Workbook.supportedSchemas {
    let schemaURL = URL(fileURLWithPath: "Schemas/workbook-v\(schema).schema.json")
    let definition = try JSONSerialization.jsonObject(with: Data(contentsOf: schemaURL)) as? [String: Any]
    let properties = definition?["properties"] as? [String: Any]
    let format = properties?["schema"] as? [String: Any]
    assert(format?["const"] as? String == schema.description)
}

let row = SyllableRow("  오늘은,  날씨가 좋아요! ")
assert(row.letters == Array("오늘은날씨가좋아요"))
assert(row.wordStarts == [3, 6])
assert(row.visibleWordStarts(confirmed: 0, draft: nil).isEmpty)
assert(row.visibleWordStarts(confirmed: 3, draft: nil).isEmpty)
assert(row.visibleWordStarts(confirmed: 4, draft: nil) == [3])
assert(row.visibleWordStarts(confirmed: 9, draft: nil) == [3, 6])
assert(row.spacedPrefix(3) == "오늘은")
assert(row.spacedPrefix(5) == "오늘은 날씨")
assert(row.visibleWordStarts(confirmed: 0, draft: SyllableRow("오늘 은날")) == [2])
assert(SyllableRow("안녕하세요").wordStarts.isEmpty)
assert(SyllableRow("좋은 아침".decomposedStringWithCanonicalMapping).wordStarts == [2])
for item in catalog.questions.values {
    let layout = SyllableRow(item.answer)
    assert(layout.letters == item.answer.syllables)
    assert(item.matches(layout.spacedPrefix(layout.letters.count)))
}
print("OK: word gaps, partial reveal, keyboard draft, grading for all bundled questions")

let clip = Question(id: "coffee", answer: "커피 한 잔 주세요.", prompt: "コーヒーを一杯ください。",
                    original: "커피 1잔 주세요.", start: 0.5, end: 2.8)
let audioLesson = Lesson(id: "order", title: "注文", audioURL: "https://example.com/cafe.mp3", items: [clip])
let v1 = SemanticVersion(1, 0, 0)
let v2 = SemanticVersion(2, 0, 0)
let v3 = SemanticVersion(3, 0, 0)
let audioPack = Workbook(schema: v1, id: "cafe", version: v1, title: "カフェ", lessons: [audioLesson])
try audioPack.validate()
assert(clip.matches(clip.answer))
assert(clip.matches(String(clip.answer.syllables)))
assert(clip.matches("커피 1잔 주세요"))
assert(!clip.matches("wrong"))
var reversedClip = clip
reversedClip.end = clip.start
let invalidLesson = Lesson(id: "a", title: "A", audioURL: audioLesson.audioURL, items: [reversedClip])
rejects { try Workbook(schema: v1, id: "x", version: v1, title: "test", lessons: [invalidLesson]).validate() }
assert(catalog.nextLesson(after: "d/daily/1") == "d/daily/2")
assert(catalog.nextLesson(after: "d/daily/12") == nil)
assert((1...6).map { catalog.examPool($0).count } == [20,20,20,20,20,20])
print("OK: audio clips, scoring, exam pools")

var practice = Round(items: catalog.references("d/daily/1"))
assert(!practice.usedHint && !practice.hintVisible)
practice.toggleHint()
assert(practice.usedHint && practice.hintVisible)
practice.toggleHint()
assert(practice.usedHint && !practice.hintVisible)
practice.toggleHint()
practice.letter += 1
assert(practice.usedHint && !practice.hintVisible)
practice.toggleHint()
practice.draft = "안"
assert(!practice.hintVisible)
practice.draft = ""
assert(!practice.hintVisible)
practice.toggleHint()
let hintData = try JSONEncoder().encode(practice)
let resumed = try JSONDecoder().decode(Round.self, from: hintData)
assert(resumed.usedHint && !resumed.hintVisible)
practice.hideHint()
practice.shown = true
practice.toggleHint()
assert(!practice.hintVisible && practice.usedHint)
let nextQuestion = Round(items: practice.items, pos: 1, results: [false])
assert(!nextQuestion.usedHint && !nextQuestion.hintVisible)
print("OK: hint toggle, handwriting and keyboard advance, resume, next question")

do {
    assert(Progress.initial([]).homeAction == .library)
    var home = Progress.initial(library)
    let key = home.current
    assert(home.homeAction == .start)
    let first = home.sessions[key]!
    home.sessions[key]?.toggleHint()
    assert(home.homeAction == .resume)
    home.sessions[key] = first
    home.sessions[key]?.drawings = [Data(), Data([1, 2])]
    assert(home.homeAction == .resume)
    home.sessions[key] = first
    home.sessions[key]?.draft = "안"
    let restored = try Progress.decode(home.encoded(for: "ホーム"), library: library)
    assert(restored.homeAction == .resume && restored.sessions[key]?.draft == "안")

    home.current = "t1"
    home.sessions["t1"] = Round(items: Array(catalog.examPool(1).prefix(10)))
    assert(home.homeAction == .resume)
    home.current = "r"
    home.sessions["r"] = Round(items: [first.ref], results: [true], shown: true)
    assert(home.homeAction == .resume)
    home.sessions["r"]?.ended = true
    let completed = try Progress.decode(home.encoded(for: "結果"), library: library)
    assert(completed.homeAction == .results && completed.sessions["r"]?.score == 1)
}
print("OK: home actions for empty, new, partial, exam, review and completed sessions")

do {
    let calendar = Calendar(identifier: .gregorian)
    let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 8))!
    let evening = calendar.date(byAdding: .hour, value: 12, to: date)!
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: date)!
    var saved = Progress.initial(library)
    saved.current = "t1"
    saved.sessions["t1"] = Round(items: Array(catalog.examPool(1).prefix(10)), draft: "안")
    saved.best["t1"] = 8
    let original = saved
    saved.prepareDaily(in: catalog, on: date)
    let ref = saved.daily!.round.ref
    assert(saved.daily?.round.items.count == 1 && catalog.questions[ref] != nil)
    var fresh = Progress.initial(library)
    fresh.prepareDaily(in: catalog, on: evening)
    assert(fresh.daily == saved.daily)

    saved.daily?.round.draft = "하"
    saved.daily?.round.toggleHint()
    var restored = try Progress.decode(saved.backup(library: library), library: library)
    assert(saved.hasSameSavedContent(as: restored))
    restored.prepareDaily(in: catalog, on: evening)
    assert(restored.daily?.round.draft == "하" && restored.daily?.round.usedHint == true)
    restored.daily?.round.shown = true
    restored.daily?.round.results = [false]
    var answered = try Progress.decode(restored.backup(library: library), library: library)
    answered.prepareDaily(in: catalog, on: evening)
    assert(answered == restored)
    answered.prepareDaily(in: catalog, on: tomorrow)
    assert(answered.daily?.round.ref != ref && answered.daily?.round.shown == false)
    assert(answered.daily?.round.draft == "" && answered.daily?.round.usedHint == false)
    assert(answered.current == original.current && answered.sessions == original.sessions && answered.best == original.best)

    var malformed = saved
    malformed.daily?.round.items.append(ref)
    rejects { _ = try Progress.decode(JSONEncoder().encode(malformed), library: library) }
    malformed.daily?.round.items = [QuestionRef("d/missing/1", "1")]
    rejects { _ = try Progress.decode(JSONEncoder().encode(malformed), library: library) }
    var single = Progress.initial([audioPack])
    single.prepareDaily(in: Catalog(bundled: [audioPack], progress: single), on: date)
    assert(single.daily != nil)
    single.remove(audioPack.id, bundled: [audioPack])
    single.prepareDaily(in: Catalog(bundled: [audioPack], progress: single), on: date)
    assert(single.daily == nil && single.homeAction == .library)
}
print("OK: daily selection, same-day draft and result, separate exam, rollover, validation and removal")

do {
    func greeting(_ year: Int, _ month: Int, _ day: Int, count: Int = 0) -> DuckGreeting {
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 8))!
        return DuckGreeting(at: date, today: StudyDay(count: count))
    }
    var morning = greeting(2026, 12, 20)
    assert(morning.dateLine.korean == "오늘은 2026년 12월 20일 일요일이에요.")
    assert(morning.dateLine.japanese == "今日は2026年12月20日、日曜日です。")
    let dateLine = "오늘은 이천이십육 년 십이월 이십 일, 일요일이에요."
    assert(morning.utterances == [dateLine, "좋은 아침이에요!"])
    morning.comment = DuckPhrase.next(after: morning.comment)
    assert(morning.utterances == [dateLine, morning.comment.korean])
    assert(greeting(2026, 6, 1, count: 3).utterances ==
           ["오늘은 이천이십육 년 유월 일 일, 월요일이에요.", "오늘 벌써 3문제나 풀었네요!"])
    assert(greeting(2026, 10, 10).utterances[0] == "오늘은 이천이십육 년 시월 십 일, 토요일이에요.")
    assert(greeting(2028, 2, 29).utterances[0] == "오늘은 이천이십팔 년 이월 이십구 일, 화요일이에요.")
    assert(greeting(2026, 12, 31).day != greeting(2027, 1, 1).day)
}
print("OK: date before comment, Korean numeral readings, weekdays, leap day, June and October")
try testHomeVoices()

let legacy = Data("""
{"version":1,"current":"d22","sessions":{
 "d22":{"items":[[22,0]],"pos":0,"results":[],"letter":1,"hint":false,"shown":false,
        "ended":false,"draft":"한","active":1},
 "d0":{"items":[[0,0],[0,1],[0,2],[0,3],[0,4],[0,5],[0,6],[0,7],[0,8],[0,9]],
       "pos":1,"results":[true],"letter":0,"hint":false,"shown":false,"ended":false,"draft":"","active":0}},
 "history":{"2026-01-01":{"count":7,"correct":3}},"best":{"d0":8,"d12":9,"d22":1,"t1":9},
 "review":["0:1","12:2","22:0"],"custom":[{"title":"test","items":[["한국어","韓国語"]]}],
 "delay":820,"pen":false,"auto":true,"sound":true,"keyboard":true}
""".utf8)
let encoder = JSONEncoder()
var p = try Progress.decode(legacy, library: library.reversed())
assert(p.version == v2 && p.current == "d/user-v1-0/1" && p.sessions[p.current]?.draft == "한")
assert(p.sessions["d/daily/1"]?.score == 1 && p.best["d/themes/1"] == nil)
assert(p.review == ["d/daily/1/2","d/user-v1-0/1/1"])
// Older backups used integer versions in the envelope, bundled revisions and user packs.
var oldBackup = try JSONSerialization.jsonObject(with: encoder.encode(p)) as! [String: Any]
oldBackup["version"] = 2
oldBackup["bundleVersions"] = ["daily": 1, "themes": 1]
var oldPacks = oldBackup["installed"] as! [[String: Any]]
oldPacks[0]["schema"] = 1
oldPacks[0]["version"] = 7
oldBackup["installed"] = oldPacks
let upgraded = try Progress.decode(JSONSerialization.data(withJSONObject: oldBackup), library: library)
assert(upgraded.version == v2 && upgraded.bundleVersions?["daily"] == v1)
assert(upgraded.current == p.current && upgraded.sessions[p.current]?.draft == "한")
assert(upgraded.best == p.best && upgraded.review == p.review && upgraded.total == 7)
assert(upgraded.sessions["d/daily/1"]?.score == 1)
let normalized = try JSONSerialization.jsonObject(with: encoder.encode(upgraded)) as! [String: Any]
assert(normalized["version"] as? String == "2.0.0")
assert((normalized["bundleVersions"] as? [String: String])?["daily"] == "1.0.0")
let normalizedPack = (normalized["installed"] as! [[String: Any]])[0]
assert(normalizedPack["schema"] as? String == "1.0.0" && normalizedPack["version"] as? String == "7.0.0")
for unsupportedVersion in ["2.0.1", "2.1.0", "3.0.0", "2.0", "02.0.0"] {
    oldBackup["version"] = unsupportedVersion
    rejects { _ = try Progress.decode(JSONSerialization.data(withJSONObject: oldBackup), library: library) }
}
print("OK: integer v2 backup, nested versions, progress preservation, unsupported formats")

func checkOriginalBundles() throws {
    let newer = library.map {
        Workbook(schema: $0.schema, id: $0.id, version: v2, title: "新版", lessons: $0.lessons)
    }
    let migrated = try Progress.decode(legacy, library: newer)
    assert(migrated.sessions["d/daily/1"]?.score == 1 && migrated.best == p.best)

    // A pre-update v2 backup has no saved answers. Exercise all remaining bundled lessons.
    var original = Progress.initial(library)
    for key in catalog.order { original.best[key] = 5 }
    let data = try encoder.encode(original)
    let json = try JSONSerialization.jsonObject(with: data) as! [String:Any]
    assert(json["bundleAnswers"] == nil)
    let restored = try Progress.decode(data, library: newer)
    assert(restored.best == original.best)

    var changed = newer
    let daily = changed.removeFirst()
    var lessons = daily.lessons
    var items = lessons[0].items
    items[0] = Question(id: items[0].id, answer: "새", prompt: "新")
    lessons[0] = Lesson(id: lessons[0].id, title: lessons[0].title, items: items)
    changed.append(Workbook(schema: daily.schema, id: daily.id, version: v2, title: daily.title, lessons: lessons))
    let result = try Progress.decode(legacy, library: changed)
    assert(result.sessions["d/daily/1"] == nil && result.best["d/daily/1"] == nil)
    assert(result.best["d/themes/1"] == nil && result.total == 7)
}
try checkOriginalBundles()
print("OK: direct upgrade from original v1 and v2 backups, all bundled lessons")

let before = p
do {
    let items = (1...3).map { Question(id: String($0), answer: "한", prompt: "例") }
    let themes = Workbook(schema: v1, id: "themes", version: v1, title: "外部",
                          lessons: [Lesson(id: "1", title: "例", items: items)])
    let previous = library + [themes]
    let key = "d/themes/1"
    var old = try Progress.decode(legacy, library: previous)
    old.current = key
    old.sessions[key] = Round(items: Catalog(bundled: previous, progress: old).references(key))
    old.sessions[key]?.draft = "ㅎ"
    old.sessions["r"] = Round(items: old.review.compactMap { QuestionRef($0) })
    let migrated = try Progress.decode(old.backup(library: previous), library: library)
    assert(migrated.sessions["r"] == nil && migrated.review == before.review)
    assert(migrated.current != key && migrated.best[key] == nil && migrated.total == 7)
    for record in [migrated, before] {
        var restored = try Progress.decode(record.backup(library: library), library: library)
        try restored.install(themes, bundled: library)
        assert(restored.best[key] == 9 && restored.review.contains(key + "/3"))
        assert(restored.sessions[key] == old.sessions[key] || record == before)
        _ = try restored.backup(library: library)
        restored.remove("themes", bundled: library)
        assert(restored.best[key] == nil && restored.review == before.review)
    }
}
print("OK: v1 and v2 optional workbook migration, reimport and removal")

func sample(_ version: SemanticVersion, _ answer: String = "하나", _ id: String = "test") -> Workbook {
    let item = Question(id: id, answer: answer, prompt: "例")
    return Workbook(schema: v1, id: "extra", version: version, title: "第\(version)版",
                    lessons: [Lesson(id: "a", title: "A", items: [item])])
}
var revisions = Progress.initial([])
for version in [v1, SemanticVersion(1, 0, 1), SemanticVersion(1, 9, 9),
                SemanticVersion(1, 10, 0), SemanticVersion(1, 10, 2), SemanticVersion(1, 10, 10), v2] {
    try revisions.install(sample(version), bundled: [])
    rejects { try revisions.install(sample(version), bundled: []) }
}
rejects { try revisions.install(sample(SemanticVersion(1, 99, 99)), bundled: []) }
print("OK: numeric major, minor and patch ordering")

let key = "d/extra/a"
try p.install(sample(v1), bundled: library)
p.sessions[key] = Round(items: [QuestionRef(key,"test")], letter: 1, draft: "하")
p.current = key
p.review.append(key+"/test")
p.best[key] = 1
try p.install(sample(v2), bundled: library)
assert(p.sessions[key]?.draft == "하" && p.best[key] == 1)
rejects { try p.install(sample(v2), bundled: library) }
rejects { try p.install(sample(v1), bundled: library) }
rejects { try p.install(sample(v3, "123"), bundled: library) }
rejects { try p.install(sample(v3, "한", "bad/id"), bundled: library) }
let duplicate = sample(v3).lessons
rejects { try Workbook(schema: v1, id: "x", version: v1, title: "test", lessons: duplicate+duplicate).validate() }
var badClip = audioLesson
badClip.audioURL = "file:///untrusted"
rejects { try Workbook(schema: v1, id: "x", version: v1, title: "test", lessons: [badClip]).validate() }
assert(p.sessions[key]?.draft == "하")
p = try Progress.decode(encoder.encode(p), library: library.reversed())
assert(p.current == key && p.installed?.last?.version == v2)
try p.install(sample(v3, "이"), bundled: library)
assert(p.sessions[key]?.letter == 0 && p.best[key] == nil)
try p.install(sample(SemanticVersion(4, 0, 0), "이", "new"), bundled: library)
assert(!p.review.contains(key+"/test"))
p.remove("extra", bundled: library)
assert(p.sessions[key] == nil && p.sessions[p.current] != nil && p.total == before.total)
assert(p.sessions["d/user-v1-0/1"]?.draft == "한" && p.best["d/daily/1"] == 8)
print("OK: install, update, invalid input, backup, deletion")

func checkBundledUpdates() throws {
    let first = Question(id: "one", answer: "하나", prompt: "一")
    let second = Question(id: "two", answer: "둘", prompt: "二")
    func edition(_ version: SemanticVersion, _ items: [Question]) -> Workbook {
        Workbook(schema: v1, id: "extra", version: version, title: "例", lessons: [
            Lesson(id: "a", title: "A", items: items),
            Lesson(id: "b", title: "B", items: [first])
        ])
    }
    let original = edition(v1, [first, second])
    let other = "d/extra/b"
    let one = QuestionRef(key, first.id), two = QuestionRef(key, second.id)
    var record = Progress.initial([original])
    record.sessions[key] = Round(items: [one, two], pos: 1, results: [true], draft: "둘")
    record.sessions["r"] = Round(items: [one, QuestionRef(other, first.id)])
    record.sessions["t1"] = Round(items: Array(repeating: two, count: 10))
    record.best = [key: 2, other: 1]
    record.review = [one.key, two.key]
    record = record.asImport()
    let corrected = edition(SemanticVersion(1, 0, 1), [
        Question(id: first.id, answer: first.answer, prompt: "ひとつ"), second
    ])
    let updated = try Progress.decode(record.backup(library: [original]), library: [corrected])
    assert(updated.revision == record.revision && updated.modified == record.modified)
    let translated = try Progress.snapshot(record.backup(library: [original]), library: [corrected])
    let translationSync = try DriveAction.decide(local: updated, remote: translated, anchor: record.revision, creating: false)
    assert(translationSync == .unchanged)
    assert(updated.sessions[key]?.draft == "둘" && updated.sessions[key]?.score == 1)
    assert(updated.best == record.best && updated.review == record.review)
    assert(updated.sessions["r"] != nil && updated.sessions["t1"] != nil)

    let saved = try updated.backup(library: [corrected])
    let changed = Question(id: first.id, answer: "한", prompt: first.prompt)
    let correctedAnswer = try Progress.decode(saved, library: [edition(v2, [changed, second])])
    let reordered = try Progress.decode(saved, library: [edition(v2, [second, first])])
    let removed = try Progress.decode(saved, library: [edition(v2, [first])])
    for result in [correctedAnswer, reordered, removed] {
        assert(result.revision != nil && result.revision != updated.revision)
        assert(result.current == key && result.sessions[key]?.pos == 0 && result.sessions[key]?.draft == "")
        assert(result.best[key] == nil && result.best[other] == 1)
    }
    assert(correctedAnswer.sessions["r"] == nil && correctedAnswer.sessions["t1"] != nil)
    assert(reordered.sessions["r"] != nil && reordered.sessions["t1"] != nil)
    assert(removed.sessions["r"] != nil && removed.sessions["t1"] == nil)
    assert(correctedAnswer.review == record.review && removed.review == [one.key])

    // A remote read must retain the provider's identity until we adopt it.
    let revised = [edition(v2, [changed, second])]
    let incoming = try Progress.snapshot(saved, library: revised)
    let reread = try Progress.snapshot(saved, library: revised)
    assert(incoming.needsRevision && incoming.record == reread.record && incoming.record.revision == updated.revision)
    let adopted = incoming.forDevice()
    let nextSync = try DriveAction.decide(local: adopted, remote: reread, anchor: incoming.record.revision, creating: false)
    assert(nextSync == .upload)
    let stored = try Progress.snapshot(adopted.encoded(for: "test"), library: revised)
    assert(!stored.needsRevision && stored.forDevice() == adopted)
    let settled = try DriveAction.decide(local: adopted, remote: stored, anchor: adopted.revision, creating: false)
    assert(settled == .unchanged)

    // An old backup of a third-party bundle can learn the answers only if
    // opened with the same edition before the next update.
    var json = try JSONSerialization.jsonObject(with: saved) as! [String:Any]
    json.removeValue(forKey: "bundleAnswers")
    let old = try JSONSerialization.data(withJSONObject: json)
    let next = edition(v2, [first, second])
    let unknown = try Progress.decode(old, library: [next])
    assert(unknown.sessions[key]?.pos == 0 && unknown.best[key] == nil)
    let backfilled = try Progress.decode(old, library: [corrected])
    let resumed = try Progress.decode(encoder.encode(backfilled), library: [next])
    assert(resumed.sessions[key]?.draft == "둘" && resumed.best == record.best)

    try record.install(edition(v2, [first, second]), bundled: [original])
    let pinned = try Progress.decode(encoder.encode(record), library: [edition(v3, [changed])])
    assert(pinned.sessions[key]?.draft == "둘" && pinned.best == record.best)
    let installedOnly = try Progress.decode(encoder.encode(record), library: [])
    assert(installedOnly.sessions[key]?.draft == "둘" && installedOnly.best == record.best)
}
try checkBundledUpdates()
print("OK: bundled corrections, answer and order changes, mixed rounds, overrides")

var blank = Progress.initial(library)
for pack in library { blank.remove(pack.id, bundled: library) }
blank = try Progress.decode(encoder.encode(blank), library: library)
assert(blank.current.isEmpty && blank.sessions.isEmpty)
blank.restore("daily", bundled: library)
assert(blank.current == "d/daily/1")
let partialLibrary = library.filter { $0.id != "daily" }
rejects { _ = try Progress.decode(encoder.encode(blank), library: partialLibrary) }
rejects { _ = try Progress.decode(legacy, library: partialLibrary) }
blank.remove("daily", bundled: library)
let intentionallyHidden = try Progress.decode(encoder.encode(blank), library: partialLibrary)
assert(intentionallyHidden.current.isEmpty)
var broken = before
broken.sessions[broken.current]?.pos = 100
rejects { _ = try Progress.decode(encoder.encode(broken), library: library) }
broken = before
broken.review.append("d/missing/1/1")
rejects { _ = try Progress.decode(encoder.encode(broken), library: library) }
print("OK: empty library, changed bundled files, invalid backups")

var user = Progress.initial([])
let created = try user.create(PersonalLesson(title: "テスト", items: [["하나","一"]]), bundled: [])
let personal = user.installed!.first!
assert(user.current == created && user.authored?.contains(personal.id) == true)
let export = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pack.json")
defer { try? FileManager.default.removeItem(at: export) }
do {
    let book = try Workbook.read(URL(fileURLWithPath: "Tests/youtube.pack.json"))
    let lesson = book.lessons[0]
    let first = lesson.items[0]
    assert(book.schema == SemanticVersion(1, 1, 0) && lesson.hasYouTube)
    assert(first.youtube == YouTubeClip(videoID: "Abc_123-XyZ", start: 12.25, end: 15.8))
    assert(first.matches("아침여섯시에일어나요") && first.matches("아침 6시에 일어나요"))
    var record = Progress.initial([])
    try record.install(book, bundled: [])
    let key = book.key(for: lesson)
    record.keyboard = true
    assert(!record.sessions[key]!.usesKeyboard(for: first, preference: record.keyboard))
    var plain = first
    plain.youtube = nil
    assert(record.sessions[key]!.usesKeyboard(for: plain, preference: record.keyboard))
    record.sessions[key]?.draft = "아침"
    assert(record.sessions[key]!.usesKeyboard(for: first, preference: record.keyboard))
    record.sessions[key]?.videoKeyboard = false
    record.prepareDaily(in: Catalog(bundled: [], progress: record))
    let restored = try Progress.decode(encoder.encode(record), library: [])
    assert(restored.installed == [book] && restored.sessions[key]?.draft == "아침")
    assert(!restored.sessions[key]!.usesKeyboard(for: first, preference: restored.keyboard))
    assert(restored.keyboard)
    record.sessions[key]?.videoKeyboard = true
    assert(record.sessions[key]!.usesKeyboard(for: first, preference: false))
    let index = Catalog(bundled: [], progress: restored)
    assert(index.questions[restored.daily!.round.ref]?.youtube != nil)
    try restored.installed![0].exportData().write(to: export)
    let reimported = try Workbook.read(export)
    assert(reimported == book)

    func invalid(_ clip: YouTubeClip, schema: SemanticVersion = book.schema,
                 audio: String? = nil, japanese: Bool = false, times: Bool = false) {
        var item = first
        item.youtube = clip
        if times { item.start = 0; item.end = 2 }
        let mixed = Lesson(id: "test", title: "テスト", audioURL: audio, japaneseAudio: japanese, items: [item])
        let bad = Workbook(schema: schema, id: book.id, version: v2, title: book.title, lessons: [mixed])
        rejects { try record.install(bad, bundled: []) }
        var backup = restored
        backup.installed = [bad]
        rejects { _ = try Progress.decode(encoder.encode(backup), library: []) }
    }
    let valid = first.youtube!
    for id in ["", "abcd", "Abc_123-XyZx", "https://youtu.be/Abc_123-XyZ", "1234567890'", "1234567890\n"] {
        invalid(YouTubeClip(videoID: id, start: 0, end: 10))
    }
    for (start, end) in [(-0.1, 4.0), (2, 2), (3, 2), (0, 86400.1)] {
        invalid(YouTubeClip(videoID: valid.videoID, start: start, end: end))
    }
    invalid(valid, schema: v1)
    invalid(valid, audio: audioLesson.audioURL, times: true)
    invalid(valid, japanese: true)
    invalid(valid, times: true)
    let focusSchema = SemanticVersion(1, 2, 0)
    var focused = valid
    focused.focus = .init(start: 13.4, end: 13.9)
    invalid(focused) // 1.1.0 has no timing guide
    var target = first
    target.youtube = focused
    let updated = Workbook(schema: focusSchema, id: book.id, version: v2, title: book.title,
                           lessons: [Lesson(id: lesson.id, title: lesson.title, items: [target])])
    var trial = Progress.initial([])
    try trial.install(updated, bundled: [])
    let readBack = try Progress.decode(encoder.encode(trial), library: [])
    assert(readBack.installed == [updated])
    for (a, b) in [(12.24, 13.0), (14.0, 14.0), (14.1, 14.0), (15.0, 15.81)] {
        focused.focus = .init(start: a, end: b)
        invalid(focused, schema: focusSchema)
    }
    assert(record.installed == [book])
    print("OK: YouTube workbook, grading, daily question, backup, export and invalid clips")
}

let personalData = try personal.exportData()
assert(personalData.contains(0x0A)) // Keep human-readable formatting when it fits.
try personalData.write(to: export)
let copy = try Workbook.read(export)
assert(copy.schema == Workbook.currentSchema && copy.version == v1)
assert(copy.id == personal.id && copy.lessons[0].items[0].answer == "하나")
try user.install(Workbook(schema: v1, id: copy.id, version: v2, title: "修正", lessons: copy.lessons), bundled: [])
assert(user.current == created && user.installed?.count == 1)
assert(user.installed?.first?.schema == v1 && user.installed?.first?.version == v2)
let future = SemanticVersion(Workbook.currentSchema.major + 1, 0, 0)
let unsupported = Workbook(schema: future, id: copy.id, version: v3, title: "更新", lessons: copy.lessons)
rejects { try user.install(unsupported, bundled: []) }
assert(user.installed?.first?.version == v2 && user.current == created)
var incompatible = user
incompatible.installed = [unsupported]
rejects { _ = try Progress.decode(encoder.encode(incompatible), library: []) }
// A future schema may also change the required fields.
try Data("{\"schema\":\"\(future)\"}".utf8).write(to: export)
do {
    _ = try Workbook.read(export)
    fatalError("Accepted an unsupported workbook schema")
} catch let error as AppProblem {
    assert(error.reason.contains("スキーマ \(future)"))
    assert(error.reason.contains("1.x.x"))
}
try JSONSerialization.data(withJSONObject: oldPacks[0]).write(to: export)
let oldBook = try Workbook.read(export)
assert(oldBook.schema == v1 && oldBook.version == SemanticVersion(7, 0, 0))
// Later minor and patch schemas can add optional fields. Keep the declared
// schema through installation, backup restore and workbook export.
for schema in [SemanticVersion(1, 0, 1), SemanticVersion(1, 1, 0), SemanticVersion(1, 10, 2)] {
    var compatible = try JSONSerialization.jsonObject(with: encoder.encode(audioPack)) as! [String: Any]
    compatible["schema"] = schema.description
    compatible["extraMetadata"] = ["author": "test"]
    try JSONSerialization.data(withJSONObject: compatible).write(to: export)
    let imported = try Workbook.read(export)
    assert(imported.schema == schema && imported.version == v1)
    var progress = Progress.initial([])
    try progress.install(imported, bundled: [])
    let restored = try Progress.decode(encoder.encode(progress), library: [])
    try restored.installed!.first!.exportData().write(to: export)
    let exported = try Workbook.read(export)
    assert(exported.schema == schema && exported.version == v1)
    assert(exported.lessons[0].items[0].answer == clip.answer)

    compatible["lessons"] = []
    try JSONSerialization.data(withJSONObject: compatible).write(to: export)
    rejects { _ = try Workbook.read(export) }
}
var malformed = try JSONSerialization.jsonObject(with: encoder.encode(copy)) as! [String: Any]
let invalidVersions: [Any?] = [nil, NSNull(), "1", "1.0", "01.0.0", "1.00.0", "1.0.-1", "1.0.0.0",
                               "1.0.0-beta", "+1.0.0", "1.0.0 ", "0.0.0", 0, -1, 1.5, true]
for invalid in invalidVersions {
    malformed["version"] = invalid
    try JSONSerialization.data(withJSONObject: malformed).write(to: export)
    rejects { _ = try Workbook.read(export) }
}
malformed["version"] = "1.0.1"
for invalid in invalidVersions + ["0.9.0", "2.0.0", "2.1.0"] {
    malformed["schema"] = invalid
    try JSONSerialization.data(withJSONObject: malformed).write(to: export)
    rejects { _ = try Workbook.read(export) }
}
print("OK: workbook schema, content revisions, incompatible imports and backups")
user.remove(copy.id, bundled: [])
assert(user.current.isEmpty && user.authored?.isEmpty == true)
try Data("{}".utf8).write(to: export)
rejects { _ = try Workbook.read(export) }
print("OK: editor, workbook file round trip, removal, malformed JSON")

func checkWorkbookExport() throws {
    // Fill a real note, not trailing JSON whitespace that disappears when encoded.
    let limit = 4 * 1024 * 1024
    func fixture(legacy: Bool) -> Data {
        let version = legacy ? "1" : #""1.0.0""#
        let header = #"{"schema":\#(version),"version":\#(version),"id":"v10","title":"練習","lessons":["#
        let lesson = #"{"id":"l","title":"注文","items":[{"id":"a","answer":"물","prompt":"水","note":"注記/"#
        let tail = #""},{"id":"b","answer":"커피","prompt":"珈琲","original":"커피!"}]}]}"#
        var data = Data((header + lesson).utf8)
        data.append(Data(repeating: 0x78, count: limit - data.count - tail.utf8.count))
        data.append(contentsOf: tail.utf8)
        return data
    }

    let input = fixture(legacy: false)
    try input.write(to: export)
    let source = try Workbook.read(export)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let pretty = try encoder.encode(source)
    assert(input.count == limit && pretty.count > limit)
    let data = try source.exportData()
    assert(data.count == limit)
    try data.write(to: export)
    let reopened = try Workbook.read(export)
    var target = Progress.initial([])
    try target.install(reopened, bundled: [])
    assert(target.installed == [source])
    let questions = Catalog(bundled: [], progress: target).questions
    assert(questions.count == source.count)
    for lesson in source.lessons {
        for item in lesson.items {
            assert(questions[QuestionRef(source.key(for: lesson), item.id)] == item)
        }
    }

    try (input + Data([0x20])).write(to: export)
    rejects { _ = try Workbook.read(export) }
    // Expanding integer versions to strings overflows even the compact encoding.
    try fixture(legacy: true).write(to: export)
    let legacy = try Workbook.read(export)
    do {
        _ = try legacy.exportData()
        fatalError("Exported a workbook that exceeds the import limit")
    } catch let error as AppProblem {
        assert(error.reason.contains("4 MiB"))
    }
    let invalid = Workbook(schema: v1, id: "bad", version: v1, title: "test", lessons: [invalidLesson])
    rejects { _ = try invalid.exportData() }
    print("OK: V10 workbook round trip, pretty \(pretty.count) bytes, compact \(data.count) bytes, overflow and validation")
}
try checkWorkbookExport()

let anchor = UUID(), local = UUID(), remote = UUID()
func checkSync(_ from: UUID?, _ to: UUID?, since base: UUID?, creating: Bool = false, expect: DriveAction) throws {
    var device = Progress.initial(library)
    device.revision = from
    let incoming = to.map { revision -> Progress.Snapshot in
        var copy = device
        copy.revision = revision
        return Progress.Snapshot(record: copy, needsRevision: false)
    }
    let result = try DriveAction.decide(local: device, remote: incoming, anchor: base, creating: creating)
    assert(result == expect)
}
try checkSync(nil, nil, since: nil, creating: true, expect: .upload)
try checkSync(local, nil, since: nil, creating: true, expect: .upload)
try checkSync(nil, remote, since: nil, creating: true, expect: .download)
try checkSync(local, remote, since: nil, creating: true, expect: .conflict)
try checkSync(anchor, remote, since: anchor, expect: .download)
try checkSync(local, anchor, since: anchor, expect: .upload)
try checkSync(local, local, since: anchor, expect: .unchanged)
try checkSync(local, remote, since: anchor, expect: .conflict)
rejects { try checkSync(local, nil, since: anchor, expect: .upload) }
rejects { try checkSync(local, nil, since: nil, expect: .upload) }
print("OK: folder setup, restore, one-sided updates, conflicts and missing file")

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: folder) }
let selectedFile = try DriveFile.select(in: folder)
assert(selectedFile == .current && selectedFile.rawValue == "ChocoPada.json")
let destination = folder.appendingPathComponent(selectedFile.rawValue)
let legacyURL = folder.appendingPathComponent("HangulBiyori.json")
let oldLinkData = Data(#"{"bookmark":"AQ==","name":"旧版"}"#.utf8)
let oldLink = try JSONDecoder().decode(DriveLink.self, from: oldLinkData)
assert(oldLink.filename == legacyURL.lastPathComponent)
let link = DriveLink(bookmark: Data([1]), name: "新規", anchor: anchor, file: selectedFile)
let restoredLink = try JSONDecoder().decode(DriveLink.self, from: encoder.encode(link))
assert(restoredLink.filename == destination.lastPathComponent && restoredLink.anchor == anchor)
let placeholder = folder.appendingPathComponent(".HangulBiyori.json.icloud")
try Data().write(to: placeholder)
let offlineFile = try DriveFile.select(in: folder)
assert(offlineFile == .legacy)
try FileManager.default.removeItem(at: placeholder)
var snapshot = Progress.initial(library)
snapshot.revision = anchor
let oldBytes = try encoder.encode(snapshot)
try DriveFile.write(oldBytes, to: legacyURL, replacing: nil)
let reselected = try DriveFile.select(in: folder)
assert(reselected.rawValue == legacyURL.lastPathComponent)
let oldRecord = try Progress.decode(DriveFile.read(legacyURL)!, library: library)
assert(oldRecord.revision == anchor && !FileManager.default.fileExists(atPath: destination.path))
try DriveFile.write(oldBytes, to: destination, replacing: nil)
rejects { _ = try DriveFile.select(in: folder) }
try FileManager.default.removeItem(at: legacyURL)
let currentFile = try DriveFile.select(in: folder)
assert(currentFile == .current)
print("OK: ChocoPada filenames, old bookmarks, legacy files, offline placeholders and ambiguous folders")
snapshot.revision = remote
snapshot.history["2026-12-01"] = StudyDay(count: 10, correct: 6)
let newBytes = try encoder.encode(snapshot)
rejects { try DriveFile.write(newBytes, to: destination, replacing: nil) }
try DriveFile.write(newBytes, to: destination, replacing: oldBytes)
rejects { try DriveFile.write(oldBytes, to: destination, replacing: oldBytes) }
let fromFolder = try Progress.decode(DriveFile.read(destination)!, library: library)
assert(fromFolder.total == 10 && fromFolder.revision == remote)
try FileManager.default.removeItem(at: destination)
rejects { try DriveFile.write(oldBytes, to: destination, replacing: newBytes) }
assert(!FileManager.default.fileExists(atPath: destination.path))
try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: export)
rejects { _ = try DriveFile.read(destination) }
print("OK: folder round trip, stale writes, file removal and symlink protection")

try await checkPendingConflict(in: folder.appendingPathComponent("V9"), library: library)
print("OK: V9 pending conflict across restart, lost acknowledgement, marker failure and stale choice")

// Exercise the production store in an isolated application-support directory.
let store = LocalStore(directory: folder.appendingPathComponent("study"))
let fm = FileManager.default
func bytes(_ url: URL) -> Data? { try? Data(contentsOf: url) }
func launch(_ linked: Bool = false) -> LocalStore.Launch { store.open(library: library, linked: linked) }

func checkMissingWorkbook() throws {
    let isolated = LocalStore(directory: folder.appendingPathComponent("missing-workbook"))
    var full = Progress.initial(library).asImport()
    let lesson = "d/daily/1"
    full.sessions[lesson]?.draft = "안"
    full.best[lesson] = 8
    full.review = [lesson + "/1"]
    full.history["2026-12-01"] = StudyDay(count: 10, correct: 8)
    let data = try full.encoded(for: "test")
    try isolated.store(data)
    try oldBytes.write(to: isolated.previous)
    for available in [partialLibrary, []] {
        let paused = isolated.open(library: available, linked: true)
        assert(paused.recovery?.retryOnly == true && paused.recovery?.reason.contains("daily") == true)
        rejects { _ = try isolated.recover(paused.recovery!, from: nil, library: available) }
        rejects { _ = try Progress.snapshot(data, library: available) }
        rejects { _ = try LocalStore.Candidate(url: isolated.file, library: available) }
        assert(bytes(isolated.file) == data && bytes(isolated.previous) == oldBytes)
    }
    let retry = isolated.open(library: library, linked: true)
    assert(retry.recovery == nil && retry.record == full)
    try data.write(to: isolated.pending)
    try newBytes.write(to: isolated.file)
    assert(isolated.open(library: partialLibrary, linked: true).recovery?.retryOnly == true)
    assert(bytes(isolated.pending) == data && bytes(isolated.file) == newBytes)
    assert(isolated.open(library: library, linked: true).record == full)

    // Simulate an older device that already saved a reduced record under the same UUID.
    let incoming = try Progress.snapshot(data, library: library)
    var reduced = full
    reduced.best.removeValue(forKey: lesson)
    reduced.review = []
    reduced.sessions[lesson]?.draft = ""
    assert(reduced.total == full.total && reduced.revision == full.revision)
    let mismatch = try DriveAction.decide(local: reduced, remote: incoming, anchor: full.revision, creating: false)
    assert(mismatch == .conflict)
    var draftOnly = full
    draftOnly.sessions[lesson]?.draft = "안녕"
    let draftConflict = try DriveAction.decide(local: draftOnly, remote: incoming, anchor: nil, creating: true)
    assert(draftConflict == .conflict)
    var emptied = Progress.initial([])
    emptied.revision = full.revision
    let reopened = try Progress.decode(encoder.encode(emptied), library: library)
    let emptyConflict = try DriveAction.decide(local: reopened, remote: incoming, anchor: full.revision, creating: false)
    assert(emptyConflict == .conflict)
    full.sessions[lesson]?.toggleHint()
    let other = "d/daily/2"
    full.sessions[other] = Round(items: catalog.references(other))
    full.sessions[other]?.toggleHint()
    let savedHint = try Progress.snapshot(encoder.encode(full), library: library)
    let same = try DriveAction.decide(local: full, remote: savedHint, anchor: full.revision, creating: false)
    assert(same == .unchanged && full.sessions[lesson]?.hintVisible == true)
}
try checkMissingWorkbook()
print("OK: missing workbook pause, retry, pending rollback and equal UUID conflicts")

assert(launch().recovery == nil && launch().record.total == 0)
assert(launch(true).recovery != nil)
try store.store(oldBytes)
assert(launch().record.revision == anchor && launch().recovery == nil)
let corrupt = Data("broken".utf8)
try corrupt.write(to: store.previous)
assert(launch().recovery == nil)
try newBytes.write(to: store.previous)
try fm.removeItem(at: store.file)
assert(launch().recovery?.candidate?.record.total == 10)
try corrupt.write(to: store.file)
let failedLaunch = launch().recovery!
assert(failedLaunch.candidate?.record.total == 10 && !failedLaunch.retryOnly)
assert(bytes(failedLaunch.original!) == corrupt && bytes(store.previous) == newBytes)
// Directory enumeration may return a relative URL or a different /var alias on macOS.
let preserved = failedLaunch.original!
let retried = launch().recovery!
assert(retried.original?.resolvingSymlinksInPath().path == preserved.resolvingSymlinksInPath().path)
let copies = try fm.contentsOfDirectory(atPath: preserved.deletingLastPathComponent().path)
assert(copies == [preserved.lastPathComponent])
assert(bytes(preserved) == corrupt && bytes(store.file) == corrupt)
try Data().write(to: store.previous)
assert(launch().recovery?.candidate == nil && bytes(store.previous) == Data())
try fm.removeItem(at: store.previous)
assert(launch().recovery?.candidate == nil && bytes(store.previous) == nil)
try fm.removeItem(at: store.file)
assert(launch().recovery != nil)
try fm.createDirectory(at: store.file, withIntermediateDirectories: false)
assert(launch().recovery?.retryOnly == true)
try fm.removeItem(at: store.file)
try store.store(oldBytes)
assert(launch().recovery == nil)
print("OK: first launch, missing, corrupt, inaccessible and valid records, separate preservation")

try corrupt.write(to: store.file)
try newBytes.write(to: store.previous)
let issue = launch(true).recovery!
let choice = issue.candidate!
try oldBytes.write(to: store.previous)
rejects { _ = try store.recover(issue, from: choice, library: library) }
assert(bytes(store.file) == corrupt && bytes(store.previous) == oldBytes)
try newBytes.write(to: store.previous)
try oldBytes.write(to: store.file)
rejects { _ = try store.recover(issue, from: choice, library: library) }
assert(bytes(store.file) == oldBytes)
try corrupt.write(to: store.file)
try fm.createDirectory(at: store.syncReview, withIntermediateDirectories: false)
rejects { _ = try store.recover(issue, from: choice, library: library) }
assert(bytes(store.previous) == newBytes && launch(true).recovery != nil)
try fm.removeItem(at: store.syncReview)
let recovered = try store.recover(issue, from: choice, library: library)
assert(launch(true).record.total == 10 && bytes(store.previous) == newBytes)
assert(bytes(issue.original!) == corrupt && recovered.revision != remote)
let decision = try DriveAction.decide(local: recovered, remote: Progress.snapshot(newBytes, library: library),
                                      anchor: store.syncAnchor(remote), creating: false)
assert(decision == .conflict)
store.finishComparison()
let normalAnchor = try store.syncAnchor(remote)
assert(normalAnchor == remote)
try corrupt.write(to: store.file)
let reset = try store.recover(launch().recovery!, from: nil, library: library)
assert(reset.total == 0 && reset.revision != nil && launch().recovery == nil)
assert(bytes(store.previous) == newBytes && bytes(issue.original!) == corrupt)
print("OK: stale source and destination, recovery write failure, restart, reset and sync comparison")

func boundaryRecord(_ record: Progress) throws -> Progress {
    var snapshot = record
    let extra = Progress.maxBytes - (try encoder.encode(snapshot)).count
    snapshot.sessions[snapshot.current]?.draft += String(repeating: "a", count: extra)
    return snapshot
}
func checkLimits() throws {
    let exact = try boundaryRecord(snapshot.asImport())
    let data = try exact.backup(library: library)
    assert(data.count == 33_554_432)
    try store.store(data)
    assert(launch().record.sessions[exact.current]?.draft == exact.sessions[exact.current]?.draft)
    try DriveFile.write(data, to: store.previous, replacing: newBytes)
    let candidate = try LocalStore.Candidate(url: store.previous, library: library)
    try corrupt.write(to: store.file)
    let restored = try store.recover(launch().recovery!, from: candidate, library: library)
    let restoredData = try restored.encoded(for: "復元後の保存")
    let savedBeforeFailure = bytes(store.file)!
    assert(restoredData.count == Progress.maxBytes && launch().record.total == snapshot.total)
    var larger = exact
    larger.sessions[larger.current]?.draft += "b"
    let over = try encoder.encode(larger)
    assert(over.count == 33_554_433)
    rejects { _ = try larger.backup(library: library) }
    rejects { _ = try Progress.decode(over, library: library) }
    rejects { try store.store(over) }
    rejects { try DriveFile.write(over, to: store.previous, replacing: data) }
    assert(bytes(store.previous) == data && bytes(store.file) == savedBeforeFailure)
    try fm.removeItem(at: destination) // symlink from the earlier folder test
    try over.write(to: destination)
    rejects { _ = try DriveFile.read(destination) }
    rejects { _ = try LocalStore.Candidate(url: destination, library: library) }
    try over.write(to: store.file)
    let oversized = launch().recovery!
    assert(bytes(oversized.original!) == over && bytes(store.previous) == data)
    try store.store(oldBytes)
    let withoutUpdate = try boundaryRecord(Progress.initial(library))
    rejects { _ = try withoutUpdate.backup(library: library) }
    // A valid file at the limit can be too large to re-import with metadata.
    let unversioned = try encoder.encode(withoutUpdate)
    try store.store(unversioned)
    rejects { try store.replace(newBytes, library: library) }
    assert(bytes(store.previous) == data && bytes(store.file) == unversioned)
    try store.store(oldBytes)
    var invalid = snapshot
    invalid.review = ["d/daily/1/1", "d/daily/1/1"]
    rejects { _ = try invalid.backup(library: library) }
    print("OK: actual 32 MiB export, restore, local and folder I/O, +1 byte, invalid and expanded imports")
}
try checkLimits()

try legacy.write(to: store.file)
let converted = launch().record
assert(converted.current == before.current && converted.total == 7 && converted.review == before.review)
let convertedData = try converted.backup(library: library)
try store.replace(convertedData, library: library)
assert(bytes(store.previous) == legacy && launch().record.total == 7)
try store.store(oldBytes)
try newBytes.write(to: store.previous)
try oldBytes.write(to: store.pending)
try convertedData.write(to: store.file) // killed before Previous was committed
assert(launch().record.revision == anchor && bytes(store.previous) == newBytes && bytes(store.pending) == nil)
try corrupt.write(to: store.file)
rejects { try store.replace(newBytes, library: library) }
assert(bytes(store.file) == corrupt && bytes(store.previous) == newBytes)
try store.store(oldBytes)
try fm.removeItem(at: store.previous)
try fm.createDirectory(at: store.previous, withIntermediateDirectories: false)
rejects { try store.replace(newBytes, library: library) }
assert(bytes(store.file) == oldBytes && bytes(store.pending) == nil)
try fm.removeItem(at: store.previous)
try newBytes.write(to: store.previous)
try fm.createDirectory(at: store.pending, withIntermediateDirectories: false)
rejects { try store.replace(convertedData, library: library) }
assert(bytes(store.file) == oldBytes && bytes(store.previous) == newBytes)
try fm.removeItem(at: store.pending)
rejects { try store.replace(corrupt, library: library) }
assert(bytes(store.file) == oldBytes && bytes(store.previous) == newBytes)
var editing = launch().record
for change in 1...3 {
    let original = bytes(store.file)
    if change == 3 { editing.remove("extra", bundled: library) }
    else { try editing.install(sample(SemanticVersion(change,0,0), "이"), bundled: library) }
    try store.replace(editing.asImport().encoded(for: "教材変更"), library: library)
    let previous = try LocalStore.Candidate(url: store.previous, library: library)
    assert(previous.data == original)
    assert(launch().record.installed?.count == editing.installed?.count)
}
print("OK: v1 launch, interrupted replacement, failed staging, rollback and workbook changes")

let blocked = LocalStore(directory: folder.appendingPathComponent("blocked"))
try fm.createDirectory(at: blocked.directory, withIntermediateDirectories: true)
try corrupt.write(to: blocked.file)
try newBytes.write(to: blocked.previous)
let unavailable = blocked.directory.appendingPathComponent("Unreadable")
try Data().write(to: unavailable)
let blockedIssue = blocked.open(library: library, linked: false).recovery!
assert(blockedIssue.retryOnly)
rejects { _ = try blocked.recover(blockedIssue, from: nil, library: library) }
assert(bytes(blocked.file) == corrupt && bytes(blocked.previous) == newBytes)
try fm.removeItem(at: unavailable)
let retryIssue = blocked.open(library: library, linked: false).recovery!
let external = folder.appendingPathComponent("external.json")
try legacy.write(to: external)
let externalCandidate = try LocalStore.Candidate(url: external, library: library)
let externalResult = try blocked.recover(retryIssue, from: externalCandidate, library: library)
assert(externalResult.total == 7 && externalResult.current == before.current && bytes(external) == legacy)
assert(bytes(blocked.previous) == newBytes && bytes(retryIssue.original!) == corrupt)
let expandedLegacy = String(decoding: legacy, as: UTF8.self).replacingOccurrences(
    of: "\"draft\":\"\"", with: "\"draft\":\""+String(repeating: "a", count: Progress.maxBytes-legacy.count)+"\"")
assert(expandedLegacy.utf8.count == Progress.maxBytes)
try Data(expandedLegacy.utf8).write(to: blocked.file)
let migratedIssue = blocked.open(library: library, linked: false).recovery!
assert(migratedIssue.reason.contains("32 MiB") && bytes(blocked.previous) == newBytes)
assert(LocalStore.message(CocoaError(.fileWriteOutOfSpace)).contains("空き容量"))
print("OK: failed preservation and retry, external restore, oversized v1 migration and capacity guidance")
