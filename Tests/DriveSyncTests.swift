import Foundation

// Run the app's sync extensions without SwiftUI or a security-scoped bookmark.
@MainActor final class Study {
    let books: [Workbook]
    let store: LocalStore
    let driveFolder: TestFolder
    var drive: DriveLink?
    var state: Progress
    var conflict: Progress?
    var driveConflictBytes: Data?
    var driveWarning: String?
    var cloudText = ""
    var cloudTask: Task<Void, Never>?
    var recovery: LocalStore.Recovery?
    var writing: Int?
    var saved = true, checking = false, loading = false, syncing = false
    var cloudEnabled = false, resyncNeeded = false
    var syncEnabled: Bool { drive != nil || cloudEnabled }

    init(_ directory: URL, _ library: [Workbook], _ folder: TestFolder, _ link: DriveLink) {
        books = library
        store = LocalStore(directory: directory)
        driveFolder = folder
        drive = link
        let launch = store.open(library: library, linked: true)
        assert(launch.recovery == nil)
        state = launch.record
    }

    func replace(with progress: Progress, imported: Bool) throws {
        assert(!imported)
        try store.replace(progress.encoded(for: "test"), library: books)
        state = progress
    }
}

@MainActor final class TestFolder {
    var bytes: Data
    var writes = 0
    var loseReply = false

    init(_ data: Data) { bytes = data }

    func select(_ url: URL) async throws -> DriveLink { fatalError("Already linked") }
    func read(_ link: DriveLink) async throws -> (DriveLink, Data?) { (link, bytes) }

    func write(_ data: Data, to link: DriveLink, replacing expected: Data?) async throws -> DriveLink {
        assert(bytes == expected)
        writes += 1
        bytes = data
        if loseReply {
            loseReply = false
            throw AppProblem("応答なし")
        }
        return link
    }
}

@MainActor func checkPendingConflict(in directory: URL, library: [Workbook]) async throws {
    let device = Progress.initial(library).asImport()
    var full = device
    full.sessions[full.current]?.draft = "안녕하세요"
    let original = try full.encoded(for: "test")
    let link = DriveLink(bookmark: Data(), name: "V9", anchor: device.revision, file: .current)
    let folder = TestFolder(original)
    let store = LocalStore(directory: directory)
    try store.store(device.encoded(for: "test"))
    let first = Study(directory, library, folder, link)
    await first.sync()
    assert(first.conflict == full && folder.writes == 0)
    let pendingAnchor = try store.syncAnchor(link.anchor)
    assert(pendingAnchor == nil && first.drive?.anchor == nil)
    first.state.sound.toggle()
    first.state = first.state.asImport()
    let edited = try first.state.encoded(for: "test")
    try store.store(edited, pendingConflict: true)
    await first.sync()
    assert(folder.writes == 0)

    // Restart with even the original bookmark, as if defaults had not been flushed.
    let restarted = Study(directory, library, folder, link)
    await restarted.sync()
    assert(folder.writes == 0 && folder.bytes == original && restarted.conflict == full)
    assert(restarted.state == first.state)

    folder.loseReply = true
    await restarted.sync(preferLocal: true)
    assert(folder.writes == 1 && restarted.driveWarning != nil)
    let uploaded = folder.bytes
    let published = try Progress.decode(uploaded, library: library)
    assert(published == first.state)
    let unconfirmed = try store.syncAnchor(link.anchor)
    assert(unconfirmed == nil)
    await restarted.sync(preferLocal: true)
    assert(restarted.conflict == nil && restarted.driveWarning == nil)
    assert(folder.writes == 1 && folder.bytes == uploaded && restarted.state == published)
    let anchor = try store.syncAnchor(restarted.drive?.anchor)
    assert(anchor == published.revision)

    // A failed marker must not leave a new revision paired with the old anchor.
    try store.store(device.encoded(for: "test"))
    try FileManager.default.createDirectory(at: store.syncReview, withIntermediateDirectories: false)
    let remote = TestFolder(original)
    let blocked = Study(directory, library, remote, link)
    await blocked.sync()
    assert(blocked.driveWarning != nil && blocked.conflict == full && blocked.drive?.anchor == nil)
    rejects { try store.store(edited, pendingConflict: true) }
    rejects { try store.replace(edited, library: library, pendingConflict: true) }
    assert(store.open(library: library, linked: true).record == device)
    try FileManager.default.removeItem(at: store.syncReview)
    blocked.state = first.state
    try store.store(edited, pendingConflict: true)
    await blocked.sync()
    assert(remote.writes == 0 && blocked.driveWarning != nil)
    let retry = Study(directory, library, remote, link)
    await retry.sync()
    assert(remote.writes == 0 && retry.conflict == full)

    // A changed destination still requires a fresh choice.
    full.sessions[full.current]?.draft += "!"
    remote.bytes = try full.encoded(for: "test")
    await retry.sync(preferLocal: true)
    assert(remote.writes == 0 && retry.conflict == full && retry.state == first.state)
    await retry.syncDrive(choice: .download)
    assert(retry.conflict == nil && retry.state == full && remote.writes == 0)
    assert(store.open(library: library, linked: true).record == full)
    let restoredAnchor = try store.syncAnchor(retry.drive?.anchor)
    assert(restoredAnchor == full.revision)
}
