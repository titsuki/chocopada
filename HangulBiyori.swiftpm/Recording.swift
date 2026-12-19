import Foundation
import AVFoundation

private final class Track {
    let url: URL
    let file: AVAudioFile
    private let local: URL

    init(url: URL, download: URL) throws {
        self.url = url
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp3")
        try FileManager.default.moveItem(at: download, to: path)
        local = path
        do { file = try AVAudioFile(forReading: path) }
        catch {
            try? FileManager.default.removeItem(at: path)
            throw error
        }
    }

    deinit { try? FileManager.default.removeItem(at: local) }
}


/// Reuse the last downloaded track. Segment playback stops at an audio frame
/// boundary even if the UI is busy recognizing pencil strokes.
@MainActor final class Recording {
    private var cached: Track?
    private var engine: AVAudioEngine?
    private var playbackID: UUID?

    func clear() {
        stop()
        cached = nil
    }

    func stop() {
        playbackID = nil
        engine?.stop()
        engine = nil
    }

    func play(_ url: URL, start: Double, end: Double, slow: Bool) async throws {
        let file: AVAudioFile
        if let cached, cached.url == url {
            file = cached.file
        } else {
            let request = URLRequest(url: url, timeoutInterval: 12)
            let (temp, response) = try await URLSession.shared.download(for: request)
            defer { try? FileManager.default.removeItem(at: temp) }
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.scheme == "https" else { throw AppProblem("音声を取得できません。") }
            let track = try Track(url: url, download: temp)
            cached = track
            file = track.file
        }
        try Task.checkCancellation()
        let format = file.processingFormat
        let first = AVAudioFramePosition(start * format.sampleRate)
        let last = min(file.length, AVAudioFramePosition(end * format.sampleRate))
        guard first < last, let count = AVAudioFrameCount(exactly: last - first) else {
            throw AppProblem("音声の区間が不正です。")
        }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let pitch = AVAudioUnitTimePitch()
        pitch.rate = slow ? 0.72 : 1
        engine.attach(player)
        engine.attach(pitch)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
        let id = UUID()
        playbackID = id
        player.scheduleSegment(file, startingFrame: first, frameCount: count, at: nil,
                               completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                if self?.playbackID == id { self?.stop() }
            }
        }
        player.play()
    }
}
