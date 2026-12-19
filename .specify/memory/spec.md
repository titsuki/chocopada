<!-- speckit-memory:start -->
# ちょこっとパダスギの現行仕様

愛称は「ちょこパダ」。学習画面に40pt角、設定に84pt角でロゴを表示する。ロゴの読み上げは「ヘッドホンをつけた板チョコと『받아』」。設定には「毎日ちょこっと、韓国語を聴いて書く。」を表示する。E00001 (ChocoPada.swiftpm/App.swift)、E00010 (ChocoPada.swiftpm/Panels.swift) 旧資料ではロゴの右下に赤と青の太極模様があると記載されていた。画像の細部は今回の収集対象外。

iPadで音声を聞き、ハングルを手書きまたはキーボードで再現する個人学習アプリ。学習者は「問題集」で教材を選び、「管理」で1冊ずつ入れ替えられる。E00001 (ChocoPada.swiftpm/App.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)、E00021 (ChocoPada.swiftpm/WorkbookManager.swift)

## 教材と音声

同梱の初期構成は2冊、22レッスン、220問。全問に録音の指定がなく、端末の読み上げで練習できる。E00016 (ChocoPada.swiftpm/Resources/daily.pack.json)、E00017 (ChocoPada.swiftpm/Resources/themes.pack.json)、E00019 (ChocoPada.swiftpm/Study.swift)

| 問題集 | レッスン | 問題 | 根拠 |
| --- | ---: | ---: | --- |
| 日常 | 12 | 120 | E00016 (ChocoPada.swiftpm/Resources/daily.pack.json) |
| テーマ別 | 10 | 100 | E00017 (ChocoPada.swiftpm/Resources/themes.pack.json) |

- 通常と「ゆっくり」で1問分だけ聞き直せる。音声付き問題集では、レッスンごとに出題言語やテーマを指定できる。別表記が登録されていればキーボードでも受理し、答え合わせで別表記と注記を確認できる。E00001 (ChocoPada.swiftpm/App.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)
- 録音はトラックごとにネットから取得し、直近の1本を再利用する。取得・再生に失敗した場合や録音のない教材では端末の音声を使う。自動読み上げと正解音は個別に切り替えられる。全音声のオフライン収録はない。E00014 (ChocoPada.swiftpm/Recording.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)

## 追加・更新・削除

「問題集 → 管理」でJSONを選び、問題集名、教材の版、スキーマ、件数、音声取得先を確認して登録する。アプリ、問題集の形式、教材ごとの版、学習記録の形式は個別にメジャー・マイナー・パッチで管理する。未対応の形式は登録前に拒否する。「…」から1冊単位で書き出し・削除ができる。自作は「自作」で名前と韓国語・訳を1行1組、縦棒またはタブ区切りで登録する。1〜200問、各欄150文字まで。登録後は同じ管理操作を使える。E00021 (ChocoPada.swiftpm/WorkbookManager.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)

| 操作 | 学習記録への影響 |
| --- | --- |
| 新しいIDを追加 | 既存の教材と併用できる。 |
| 同じIDの新版を取り込む | 現在の版より大きい版番号が必要。問題IDの並びと解答が同じレッスンは進捗と最高点を引き継ぐ。構成や解答が変わったレッスンは最初からになる。 |
| 削除 | その教材の進捗・レッスン最高点・復習項目と、削除した問題を含む途中のテストや復習回を取り除く。ほかの教材と日別履歴は残る。 |
| 再追加 | 同梱版は管理画面から戻せる。外部教材・自作の再登録には書き出したJSONを使う。全教材を削除しても問題集と設定を開ける。 |

復習は固定IDで追跡する。別の問題にIDを使い回すと以前の復習対象を引き継ぎ得る。同梱教材の更新でも問題IDの並びと解答が同じレッスンの進捗と最高点を引き継ぐ。旧版の内容を確認できないレッスンは最初からになる。同じIDの端末追加版があればそちらを優先する。E00012 (ChocoPada.swiftpm/Progress.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)、E00001 (ChocoPada.swiftpm/App.swift)、E00023 (README.md)

## 学習、復習、級テスト

- 未完了のレッスンを再開するか、最初からやり直せる。手書きは左右のマスで1文字ずつ判定し、子音・母音・パッチムの違いを示す。一画戻す、消去、ペン専用、手動・時間指定の判定に対応する。キーボードでは空白と所定の句読点を除いて全文を照合する。E00011 (ChocoPada.swiftpm/Paper.swift)、E00013 (ChocoPada.swiftpm/Recognition.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)
- 練習中の再試行は解答数に含めない。ヒントなしの正解で得点し、復習から外す。ヒント使用、答えの表示、テストの誤答・パスは復習に残す。カレンダーで日別正解数・解答数、累計、連続日数を確認できる。E00019 (ChocoPada.swiftpm/Study.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)
- ヒントは今の1文字だけを表示する。隠したり再開したりしても同じ問題では使用履歴が残る。分かち書きは確定部分と入力中の下書きを分けて表示する。E00001 (ChocoPada.swiftpm/App.swift)、E00012 (ChocoPada.swiftpm/Progress.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)
- 級テストは1〜6級。登録中の同じ級の問題から無作為に10問を選び、8問以上で合格。ヒントと自動判定は使えない。級を指定した追加教材も対象になり、10問未満の級は受験できない。E00010 (ChocoPada.swiftpm/Panels.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)

## 保存と確認範囲

旧版からは学習開始前に同期先を選び直すか、旧版で書き出した記録を読み込む。設定で学習記録全体を持ち出し、追加教材・筆跡・履歴・設定をまとめて復元できる。学習データは32 MiBまでで、手動出力では復元後の保存可否も検査する。共有先には筆跡も渡る。E00023 (README.md)、E00010 (ChocoPada.swiftpm/Panels.swift)、E00012 (ChocoPada.swiftpm/Progress.swift)

起動時の読み込み失敗でそのまま初期状態から始める旧設計は変更された。正常な退避分があれば件数と日時を確認し、外部バックアップの選択や独立した確認を伴う初期化もできる。読めなかった原本は端末で別に残す。保管やアクセスに失敗したら再試行する。キャンセルすると自動保存と同期を止めたまま選び直せる。通常の退避分は直前の入れ替え一世代。復元時に更新情報を加えると上限を超える記録は正常な退避分に使わず、入れ替えを中止する。E00033、E00008 (ChocoPada.swiftpm/LocalStore.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)

標準版では端末保存と選択フォルダを利用できる。新規は ChocoPada.json、従来の連携は旧名を継続し、新旧が併存すると連携を保留する。復旧後に相手と異なる場合や双方を変更した場合は残す記録全体を選ぶ。取消と連携解除で双方を残す。フォルダ保存は他端末への反映を保証しない。CloudKit は対応版限定でフォルダと併用できない。E00003 (ChocoPada.swiftpm/CloudSync.swift)、E00004 (ChocoPada.swiftpm/DriveFile.swift)、E00005 (ChocoPada.swiftpm/DriveFolder.swift)、E00006 (ChocoPada.swiftpm/DriveSync.swift)

旧教材の移行、途中位置の保持、復旧と保存失敗時の保護はコードとテストに対応する。実機の認識精度、音声の区間、共有先の障害時の動作、端末間の反映は未確認。E00033、E00026 (Tests/main.swift)

### Evidence references

- E00001: `ChocoPada.swiftpm/App.swift`
- E00003: `ChocoPada.swiftpm/CloudSync.swift`
- E00004: `ChocoPada.swiftpm/DriveFile.swift`
- E00005: `ChocoPada.swiftpm/DriveFolder.swift`
- E00006: `ChocoPada.swiftpm/DriveSync.swift`
- E00008: `ChocoPada.swiftpm/LocalStore.swift`
- E00010: `ChocoPada.swiftpm/Panels.swift`
- E00011: `ChocoPada.swiftpm/Paper.swift`
- E00012: `ChocoPada.swiftpm/Progress.swift`
- E00013: `ChocoPada.swiftpm/Recognition.swift`
- E00014: `ChocoPada.swiftpm/Recording.swift`
- E00016: `ChocoPada.swiftpm/Resources/daily.pack.json`
- E00017: `ChocoPada.swiftpm/Resources/themes.pack.json`
- E00019: `ChocoPada.swiftpm/Study.swift`
- E00020: `ChocoPada.swiftpm/Workbook.swift`
- E00021: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00023: `README.md`
- E00026: `Tests/main.swift`
- E00033: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
