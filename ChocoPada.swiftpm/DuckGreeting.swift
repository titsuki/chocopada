import Foundation

struct DuckGreeting {
    // Swift Playground can launch the editor preview alongside the running app.
    // Each has independent settings and progress, even when both scenes are active.
    static func allowsAutomaticSpeech(bundleID: String?) -> Bool {
        bundleID?.hasPrefix("swift-playgrounds-dev-previews.") != true
    }

    let day: String
    let language: String
    let dateLine: DuckPhrase
    private let spokenDate: String
    var comment: DuckPhrase
    var speech: [SpokenLine] {
        [SpokenLine(text: spokenDate, clip: dateLine.clip), SpokenLine(text: comment.korean, clip: comment.clip)]
    }
    var utterances: [String] { speech.map(\.text) }

    init(at date: Date, today: StudyDay, voice: VoicePack? = nil) {
        let dayKey = StudyDay.key(date)
        day = dayKey
        language = voice?.manifest.language ?? "ko-KR"
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .weekday], from: date)
        let year = parts.year!, month = parts.month!, number = parts.day!, weekday = parts.weekday! - 1
        let korean = ["일", "월", "화", "수", "목", "금", "토"][weekday]
        let japanese = ["日", "月", "火", "水", "木", "金", "土"][weekday]
        dateLine = DuckPhrase(
            korean: "오늘은 \(year)년 \(month)월 \(number)일 \(korean)요일이에요.",
            japanese: "今日は\(year)年\(month)月\(number)日、\(japanese)曜日です。",
            clip: voice.flatMap { $0.clip($0.manifest.dates[dayKey]) }
        )
        // Show digits, but give the voice the exact Korean reading, including June and October.
        let monthName = month == 6 ? "유월" : month == 10 ? "시월" : Self.numeral(month) + "월"
        spokenDate = "오늘은 \(Self.numeral(year)) 년 \(monthName) \(Self.numeral(number)) 일, \(korean)요일이에요."
        comment = DuckPhrase.greeting(count: today.count, at: date, voice: voice)
    }

    private static func numeral(_ value: Int) -> String {
        guard (1...9999).contains(value) else { return String(value) }
        let digits = ["", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구"]
        var text = ""
        for (place, unit) in [(1000, "천"), (100, "백"), (10, "십"), (1, "")] {
            let digit = value / place % 10
            guard digit > 0 else { continue }
            if digit != 1 || place == 1 { text += digits[digit] }
            text += unit
        }
        return text
    }
}

struct DuckPhrase {
    let korean: String
    let japanese: String

    var clip: URL? = nil

    private static func greetingOptions(_ event: VoiceManifest.Event, in voice: VoicePack?) -> [Self] {
        guard let voice else { return [] }
        return voice.manifest.phrases.filter { $0.event == event }.map {
            Self(korean: $0.korean, japanese: $0.japanese, clip: voice.clip($0.audio))
        }
    }

    static func greeting(count: Int, at date: Date, voice: VoicePack?) -> Self {
        if count > 1 {
            return Self(korean: "오늘 벌써 \(count)문제나 풀었네요!", japanese: "今日はもう\(count)問も解きましたね！",
                        clip: voice.flatMap { $0.clip($0.manifest.counts[String(count)]) })
        }
        let event: VoiceManifest.Event
        let fallback: Self
        if count == 1 {
            event = .first
            fallback = Self(korean: "오늘 첫 문제를 풀었네요!", japanese: "今日の一問目を解きましたね！")
        } else {
            switch Calendar.current.component(.hour, from: date) {
            case 5..<11:
                event = .morning
                fallback = Self(korean: "좋은 아침이에요!", japanese: "おはようございます！")
            case 11..<17:
                event = .day
                fallback = Self(korean: "오늘도 반가워요!", japanese: "今日も会えてうれしいです！")
            case 17..<22:
                event = .evening
                fallback = Self(korean: "오늘 하루 어땠어요?", japanese: "今日はどんな一日でしたか？")
            default:
                event = .night
                fallback = Self(korean: "우리 조용히 해요. 꽥!", japanese: "静かにしましょう。グワッ！")
            }
        }
        return greetingOptions(event, in: voice).first ?? fallback
    }

    private static let lines = [
        Self(korean: "제 헤드폰 어때요?", japanese: "僕のヘッドホン、どうですか？"),
        Self(korean: "오리도 귀가 있어요!", japanese: "アヒルにも耳はありますよ！"),
        Self(korean: "딱 한 문제만 해 볼까요?", japanese: "一問だけやってみませんか？"),
        Self(korean: "천천히 해도 괜찮아요.", japanese: "ゆっくりでも大丈夫です。"),
        Self(korean: "한강에서 수영하고 싶어요.", japanese: "漢江で泳ぎたいです。"),
        Self(korean: "저도 받아쓰기 연습 중이에요.", japanese: "僕も書き取りの練習中です。")
    ]

    static func next(after phrase: Self, voice: VoicePack? = nil) -> Self {
        let alternatives = greetingOptions(.tap, in: voice)
        return (alternatives.isEmpty ? lines : alternatives).filter { $0.korean != phrase.korean }.randomElement() ?? phrase
    }
}
