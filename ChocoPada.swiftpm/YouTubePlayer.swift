import SwiftUI
import WebKit

// Study can request automatic playback before SwiftUI has mounted the new question.
@MainActor final class VideoPlayback: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published private(set) var notice: String?
    @Published private(set) var failed = false
    @Published var looping = false {
        didSet { if ready { webView?.evaluateJavaScript("looping = \(looping)") } }
    }
    private weak var webView: WKWebView?
    private var ready = false
    private var current: YouTubeClip?
    private var pending: (clip: YouTubeClip, slow: Bool)?

    func attach(_ view: WKWebView) {
        webView = view
        ready = false
        current = nil
        guard let bundle = Bundle.main.bundleIdentifier,
              let origin = URL(string: "https://\(bundle.lowercased())/"),
              let resource = try? Files.resource("YouTubePlayer", "js"),
              let script = try? String(contentsOf: resource, encoding: .utf8) else {
            Task { self.fail("プレーヤーを読み込めません。") }
            return
        }
        // YouTube uses the app's bundle identifier as its HTTP Referer.
        let html = """
        <!doctype html>
        <html lang="ja">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <style>
          html,body,#player { margin:0; width:100%; height:100%; border:0; background:black }
        </style>
        <div id="player"></div>
        <script>
          const notify = message => window.webkit.messageHandlers.playback.postMessage(message);
          \(script)
        </script>
        <script src="https://www.youtube.com/iframe_api" onerror="fail('offline')"></script>
        </html>
        """
        view.loadHTMLString(html, baseURL: origin)
    }

    func detach(_ view: WKWebView) {
        guard webView === view else { return }
        webView = nil
        current = nil
        ready = false
    }

    func prepare(_ clip: YouTubeClip) {
        guard current != clip, clip.isValid else { return }
        current = clip
        if ready { cue(clip) }
    }

    private func cue(_ clip: YouTubeClip) {
        // Only a validated ASCII identifier and two bounded numbers enter the page.
        let request = pending?.clip == clip ? pending : nil
        pending = nil
        let args = "'\(clip.videoID)', \(clip.start), \(clip.end), \(request != nil), \(request?.slow ?? false)"
        webView?.evaluateJavaScript("prepare(\(args))")
        if looping { webView?.evaluateJavaScript("looping = true") }
    }

    func play(_ clip: YouTubeClip, slow: Bool) {
        guard ready, webView != nil, current == clip else {
            pending = (clip, slow)
            return
        }
        pending = nil
        webView?.evaluateJavaScript("replay(\(slow))")
    }

    func pause() {
        pending = nil
        looping = false
        if ready {
            notice = nil
            failed = false
            webView?.evaluateJavaScript("pause()")
        }
    }

    func retry() {
        guard let view = webView, let clip = current else { return }
        pause()
        attach(view)
        prepare(clip)
        play(clip, slow: false)
    }

    private func fail(_ message: String) {
        pending = nil
        looping = false
        failed = true
        notice = message
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.webView === webView,
              let status = message.body as? String else { return }
        switch status {
        case "ready":
            ready = true
            failed = false
            notice = nil
            if let current { cue(current) }
        case "ended": break
        case "playing":
            failed = false
            notice = nil
        case "101", "150": fail("埋め込み再生が許可されていません。")
        case "100": fail("削除済みまたは非公開の動画です。")
        case "offline": fail("YouTube に接続できません。")
        case "blocked":
            looping = false
            notice = "動画内の再生ボタンを押してください。"
        case "normal": notice = "この動画は等速で再生します。"
        default: fail("YouTube 再生エラー（\(status)）")
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        fail("プレーヤーが停止しました。")
    }
}

@MainActor private struct YouTubePlayer: UIViewRepresentable {
    let clip: YouTubeClip
    let playback: VideoPlayback

    func makeCoordinator() -> VideoPlayback { playback }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.userContentController.add(playback, name: "playback")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = playback
        view.scrollView.isScrollEnabled = false
        playback.attach(view)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        playback.prepare(clip)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: VideoPlayback) {
        coordinator.detach(view)
        view.navigationDelegate = nil
        view.configuration.userContentController.removeScriptMessageHandler(forName: "playback")
        view.pauseAllMediaPlayback(completionHandler: nil)
        view.stopLoading()
    }
}

@MainActor struct VideoHeader: View {
    let study: Study
    @ObservedObject var playback: VideoPlayback
    let clip: YouTubeClip
    let prompt: String
    let width: CGFloat
    let height: CGFloat

    private func clock(_ seconds: Double) -> String {
        let tenths = Int((seconds * 10).rounded())
        return String(format: "%d:%02d.%d", tenths / 600, tenths / 10 % 60, tenths % 10)
    }

    var body: some View {
        let stacked = width < 520
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 14))
        let playerHeight = stacked ? 200 : height
        let playerWidth = stacked ? width : min(width - 214, playerHeight * 16 / 9)
        layout {
            YouTubePlayer(clip: clip, playback: playback)
                .frame(width: max(200, playerWidth), height: playerHeight)
            VStack(alignment: .leading, spacing: 6) {
                Text(prompt)
                    .font(.headline).lineLimit(stacked ? 1 : 2).minimumScaleFactor(0.7)
                Text(playback.notice ?? "YouTube　\(clock(clip.start)) 〜 \(clock(clip.end))")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .lineLimit(2).minimumScaleFactor(0.8)
                let controls = stacked ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(spacing: 6))
                controls {
                    HStack {
                        Button { study.listen() } label: { Label("再生", systemImage: "play.fill") }
                            .buttonStyle(CardButton(filled: true))
                        Button { study.listen(slow: true) } label: { Label("ゆっくり", systemImage: "tortoise") }
                            .buttonStyle(CardButton())
                    }
                    HStack {
                        if playback.failed {
                            Button { playback.retry() } label: {
                                Label("再試行", systemImage: "arrow.clockwise")
                            }
                        } else {
                            Toggle(isOn: $playback.looping) {
                                Label("リピート", systemImage: "repeat")
                            }.toggleStyle(.button)
                        }
                        Button { study.readVideoAnswer() } label: {
                            Label("読み上げ", systemImage: "speaker.wave.2")
                        }
                    }
                    .font(.subheadline.bold()).foregroundStyle(Color.royal)
                    .frame(minHeight: 44)
                }
                .lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: width, height: height)
    }
}

// A software keyboard or a narrow split view may leave less room than the player requires.
struct VideoWorkspace: ViewModifier {
    let height: CGFloat?
    @ViewBuilder func body(content: Content) -> some View {
        if let height {
            ScrollView { content.frame(height: height) }.scrollBounceBehavior(.basedOnSize)
        } else {
            content
        }
    }
}
