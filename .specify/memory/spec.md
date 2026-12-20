<!-- speckit-memory:start -->
# ちょこっとパダスギの現行仕様

対象はiPad版1.1.2（ビルド5）。日本語で韓国語を学ぶ個人が、音声を聞いてハングルを再現し、間違えた問題を復習する。端末で学習を続けられ、記録の持ち出しとフォルダ連携は任意である。E00012 (ChocoPada.swiftpm/Package.swift)、E00002 (ChocoPada.swiftpm/App.swift)、E00080

愛称は「ちょこパダ」。ロゴの読み上げは「ヘッドホンをつけた板チョコと『받아』」。設定ではアプリの版と学習記録の保存形式を確認できる。E00002 (ChocoPada.swiftpm/App.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)

## ホームと今日の一問

- ホームから初回の学習、途中の入力、答え合わせ、前回結果を開ける。教材が空なら問題集の管理へ進める。今日の解答数と連続日数からカレンダーを開ける。E00010 (ChocoPada.swiftpm/Home.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)
- 今日の一問は通常・復習・級テストの途中位置や最高点を変えず、日別履歴と復習一覧を共有する。同日・同一教材で結果を開き直しても重複加算しない。出題は開いた日、集計は確定日の現地日付による。日付越えや正答変更で一日に複数の出題枠を解ける場合がある。E00023 (ChocoPada.swiftpm/Study.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)、E00080
- 吹き出しは韓国語の日付と台詞を順に再生し、アヒルを押すと別の台詞があれば切り替わる。端末ごとに自動読み上げと声を選択できる。未収録部分は標準音声で補う。ホームの声は学習記録や教材の移行対象に含まれない。E00008 (ChocoPada.swiftpm/DuckGreeting.swift)、E00010 (ChocoPada.swiftpm/Home.swift)、E00022 (ChocoPada.swiftpm/SpeechSequence.swift)、E00025 (ChocoPada.swiftpm/VoiceSettings.swift)

## 教材と音声

同梱の初期構成は2冊、22レッスン、220問。全問に録音の指定がなく、端末の読み上げで練習できる。E00019 (ChocoPada.swiftpm/Resources/daily.pack.json)、E00020 (ChocoPada.swiftpm/Resources/themes.pack.json)、E00023 (ChocoPada.swiftpm/Study.swift)

| 問題集 | レッスン | 問題 | 根拠 |
| --- | ---: | ---: | --- |
| 日常 | 12 | 120 | E00019 (ChocoPada.swiftpm/Resources/daily.pack.json) |
| テーマ別 | 10 | 100 | E00020 (ChocoPada.swiftpm/Resources/themes.pack.json) |

- 通常と「ゆっくり」で1問分だけ聞き直せる。音声付き問題集では、レッスンごとに出題言語やテーマを指定できる。別表記が登録されていればキーボードでも受理し、答え合わせで別表記と注記を確認できる。E00002 (ChocoPada.swiftpm/App.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)
- 録音はトラックごとにネットから取得し、直近の1本を再利用する。取得・再生に失敗した場合や録音のない教材では端末の音声を使う。自動読み上げと正解音は個別に切り替えられる。全音声のオフライン収録はない。E00017 (ChocoPada.swiftpm/Recording.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)

## 学習、復習、級テスト

- 未完了のレッスンを再開するか、最初からやり直せる。手書きは左右のマスで1文字ずつ判定し、子音・母音・パッチムの違いを示す。一画戻す、消去、ペン専用、手動・時間指定の判定に対応する。キーボードでは空白と所定の句読点を除いて全文を照合する。E00014 (ChocoPada.swiftpm/Paper.swift)、E00016 (ChocoPada.swiftpm/Recognition.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)
- 練習中の再試行は解答数に含めない。ヒントなしの正解で得点し、復習から外す。ヒント使用、答えの表示、テストの誤答・パスは復習に残す。カレンダーで日別正解数・解答数、累計、連続日数を確認できる。E00023 (ChocoPada.swiftpm/Study.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)
- ヒントは今の1文字だけを表示する。隠したり再開したりしても同じ問題では使用履歴が残る。分かち書きは確定部分と入力中の下書きを分けて表示する。E00002 (ChocoPada.swiftpm/App.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)
- 級テストは1〜6級。登録中の同じ級の問題から無作為に10問を選び、8問以上で合格。ヒントと自動判定は使えない。級を指定した追加教材も対象になり、10問未満の級は受験できない。E00013 (ChocoPada.swiftpm/Panels.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)

## 追加・更新・削除

「問題集 → 管理」でJSONを選び、問題集名、教材の版、スキーマ、件数、音声取得先を確認して登録する。アプリ、問題集の形式、教材ごとの版、学習記録の形式は個別にメジャー・マイナー・パッチで管理する。未対応の形式は登録前に拒否する。「…」から1冊単位で書き出し・削除ができる。自作は「自作」で名前と韓国語・訳を1行1組、縦棒またはタブ区切りで登録する。1〜200問、各欄150文字まで。登録後は同じ管理操作を使える。E00027 (ChocoPada.swiftpm/WorkbookManager.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)

| 操作 | 学習記録への影響 |
| --- | --- |
| 新しいIDを追加 | 既存の教材と併用できる。 |
| 同じIDの新版を取り込む | 現在の版より大きい版番号が必要。問題IDの並びと解答が同じレッスンは進捗と最高点を引き継ぐ。構成や解答が変わったレッスンは最初からになる。 |
| 削除 | その教材の進捗・レッスン最高点・復習項目と、削除した問題を含む途中のテストや復習回を取り除く。ほかの教材と日別履歴は残る。 |
| 再追加 | 同梱版は管理画面から戻せる。外部教材・自作の再登録には書き出したJSONを使う。全教材を削除しても問題集と設定を開ける。 |

復習は固定IDで追跡する。別の問題にIDを使い回すと以前の復習対象を引き継ぎ得る。同梱教材の更新でも問題IDの並びと解答が同じレッスンの進捗と最高点を引き継ぐ。旧版の内容を確認できないレッスンは最初からになる。同じIDの端末追加版があればそちらを優先する。E00015 (ChocoPada.swiftpm/Progress.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)、E00002 (ChocoPada.swiftpm/App.swift)、E00034 (README.md)

### 問題集を再利用する場合

1冊の上限は4 MiB。1.1.2では整形で超過すると字下げや改行を省き、読込処理で再検証して全項目が一致したデータだけを書き出しに渡す。なおも超過すれば中止し、削除確認時にも警告する。実ファイルの保存成功を確認してから整理する。単体のJSONには学習の進捗や、読込時に無視された未知の項目は含まれない。E00026 (ChocoPada.swiftpm/Workbook.swift)、E00027 (ChocoPada.swiftpm/WorkbookManager.swift)、E00034 (README.md)

## 学習記録の保護と同期

旧版からは学習開始前に同期先を選び直すか、旧版で書き出した記録を読み込む。設定で学習記録全体を持ち出し、追加教材・筆跡・履歴・設定をまとめて復元できる。学習データは32 MiBまでで、手動出力では復元後の保存可否も検査する。共有先には筆跡も渡る。E00034 (README.md)、E00013 (ChocoPada.swiftpm/Panels.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)

起動時に記録を読めない間は学習、自動保存、同期を止める。正常な退避分があれば件数と日時を確認し、外部バックアップの選択や独立した確認を伴う初期化もできる。読めなかった原本は端末で別に残す。保管やアクセスに失敗したら再試行する。キャンセルすると自動保存と同期を止めたまま選び直せる。通常の退避分は直前の入れ替え一世代。復元時に更新情報を加えると上限を超える記録は正常な退避分に使わず、入れ替えを中止する。E00068、E00011 (ChocoPada.swiftpm/LocalStore.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)

標準版では端末保存と選択フォルダを利用できる。新規は ChocoPada.json、従来の連携は旧名を継続し、新旧が併存すると連携を保留する。復旧後に相手と異なる場合や双方を変更した場合は残す記録全体を選ぶ。取消と連携解除で双方を残す。フォルダ保存は他端末への反映を保証しない。CloudKit は対応版限定でフォルダと併用できない。E00004 (ChocoPada.swiftpm/CloudSync.swift)、E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00006 (ChocoPada.swiftpm/DriveFolder.swift)、E00007 (ChocoPada.swiftpm/DriveSync.swift)

### 1.1.2の再レビュー

指摘番号は今回のレビュー（E00075）のもの。以前のレビューの同じ番号とは区別する。検証の範囲は次のとおりである。

| 指摘 | 状態と利用者への影響 |
|---|---|
| DR-001 | 検出済みの競合を保留中に編集して再起動しても、内容が異なれば残す側を選ぶ。保留の印を作れない間は保存済みの記録を守り、未保存を知らせる。E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00011 (ChocoPada.swiftpm/LocalStore.swift)、E00038 (Tests/DriveSyncTests.swift) |
| DR-002 | 再レビューでは4,194,304バイトで教材を再取込し、220問の全項目が一致した。旧形式の版番号変換で上限を超える場合の拒否も検証した。E00041 (Tests/main.swift)、E00075 |
| DR-006 | **未解決・優先度高**。同じ更新IDでフォルダだけに下書きがある場合、最初の比較より先に正解音を変更すると、競合を検出せずに下書きを上書きし得る。比較前の保護は未実装。E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00075 |
| DR-003〜DR-005 | 暦日ごとの回数制限、教材録音の転送量・転送先、競合時の筆跡の区別と読み上げは未決または提案段階。E00075 |

iPad実機での認識精度、実際の再生とファイル保存、別端末への反映、支援技術を使う学習者の操作は未確認。E00075、E00078

### Evidence references

- E00002: `ChocoPada.swiftpm/App.swift`
- E00004: `ChocoPada.swiftpm/CloudSync.swift`
- E00005: `ChocoPada.swiftpm/DriveFile.swift`
- E00006: `ChocoPada.swiftpm/DriveFolder.swift`
- E00007: `ChocoPada.swiftpm/DriveSync.swift`
- E00008: `ChocoPada.swiftpm/DuckGreeting.swift`
- E00010: `ChocoPada.swiftpm/Home.swift`
- E00011: `ChocoPada.swiftpm/LocalStore.swift`
- E00012: `ChocoPada.swiftpm/Package.swift`
- E00013: `ChocoPada.swiftpm/Panels.swift`
- E00014: `ChocoPada.swiftpm/Paper.swift`
- E00015: `ChocoPada.swiftpm/Progress.swift`
- E00016: `ChocoPada.swiftpm/Recognition.swift`
- E00017: `ChocoPada.swiftpm/Recording.swift`
- E00019: `ChocoPada.swiftpm/Resources/daily.pack.json`
- E00020: `ChocoPada.swiftpm/Resources/themes.pack.json`
- E00022: `ChocoPada.swiftpm/SpeechSequence.swift`
- E00023: `ChocoPada.swiftpm/Study.swift`
- E00025: `ChocoPada.swiftpm/VoiceSettings.swift`
- E00026: `ChocoPada.swiftpm/Workbook.swift`
- E00027: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00034: `README.md`
- E00038: `Tests/DriveSyncTests.swift`
- E00041: `Tests/main.swift`
- E00068: Supplementary intent summarized in this document (implementation status stated above).
- E00075: Supplementary intent summarized in this document (implementation status stated above).
- E00078: Supplementary intent summarized in this document (implementation status stated above).
- E00080: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
