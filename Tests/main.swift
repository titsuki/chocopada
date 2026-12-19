// Run from the repository root. No Apple UI frameworks are required.
import Foundation

func rejects(_ operation: () throws -> Void) {
    do { try operation(); fatalError("Expected an error") } catch {}
}

let resources = URL(fileURLWithPath: "ChocoPada.swiftpm/Resources")
let files = try FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil)
let library = try files.filter { $0.lastPathComponent.hasSuffix(".pack.json") }
    .sorted { $0.path < $1.path }.map(Workbook.read)
if CommandLine.arguments.contains("--resources-only") {
    let (loaded, warnings) = Files.workbooks()
    assert(warnings.isEmpty && loaded.map(\.id) == library.map(\.id))
    for name in ["HangulMobile.bin", "HangulAux.bin", "Labels.json", "Seoul.png", "ChocoPada.png"] {
        let resource = resources.appendingPathComponent(name)
        let found = try Files.resource(resource.deletingPathExtension().lastPathComponent, resource.pathExtension)
        assert(FileManager.default.contentsEqual(atPath: found.path, andPath: resource.path))
    }
    print("OK: app resources in", Files.bundle.bundleURL.lastPathComponent)
    exit(0)
}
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
assert((1...6).map { catalog.examPool($0).count } == [20,20,50,50,40,40])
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
assert(p.sessions["d/daily/1"]?.score == 1 && p.best["d/themes/1"] == 9)
assert(p.review == ["d/daily/1/2","d/themes/1/3","d/user-v1-0/1/1"])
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

let before = p
let reviewRefs = p.review.compactMap { QuestionRef($0) }
p.sessions["r"] = Round(items: reviewRefs)
p.current = "r"
p.remove("themes", bundled: library)
assert(p.sessions["r"] == nil && p.review == ["d/daily/1/2","d/user-v1-0/1/1"])
assert(p.best["d/themes/1"] == nil && p.total == 7 && p.sessions[p.current] != nil)
p.restore("themes", bundled: library)
assert(Catalog(bundled: library, progress: p).lessons["d/themes/1"] != nil)
print("OK: v1 migration, custom progress, mixed review cleanup, restore")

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

var blank = Progress.initial(library)
for pack in library { blank.remove(pack.id, bundled: library) }
blank = try Progress.decode(encoder.encode(blank), library: library)
assert(blank.current.isEmpty && blank.sessions.isEmpty)
blank.restore("daily", bundled: library)
assert(blank.current == "d/daily/1")
let migrated = try Progress.decode(encoder.encode(blank), library: library.filter { $0.id != "daily" })
assert(migrated.current.isEmpty)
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
try encoder.encode(personal).write(to: export)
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
}
var malformed = try JSONSerialization.jsonObject(with: encoder.encode(copy)) as! [String: Any]
try JSONSerialization.data(withJSONObject: oldPacks[0]).write(to: export)
let oldBook = try Workbook.read(export)
assert(oldBook.schema == v1 && oldBook.version == SemanticVersion(7, 0, 0))
let invalidVersions: [Any?] = [nil, NSNull(), "1", "1.0", "01.0.0", "1.00.0", "1.0.-1", "1.0.0.0",
                               "1.0.0-beta", "+1.0.0", "1.0.0 ", "0.0.0", 0, -1, 1.5, true]
for invalid in invalidVersions {
    malformed["version"] = invalid
    try JSONSerialization.data(withJSONObject: malformed).write(to: export)
    rejects { _ = try Workbook.read(export) }
}
malformed["version"] = "1.0.1"
for invalid in invalidVersions + ["1.0.1", "1.1.0", "2.0.0"] {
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

let anchor = UUID(), local = UUID(), remote = UUID()
func checkSync(_ from: UUID?, _ to: UUID?, since base: UUID?, creating: Bool = false, expect: DriveAction) throws {
    let result = try DriveAction.decide(local: from, remote: to, anchor: base, creating: creating)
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
rejects { _ = try DriveAction.decide(local: local, remote: nil, anchor: anchor, creating: false) }
rejects { _ = try DriveAction.decide(local: local, remote: nil, anchor: nil, creating: false) }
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
