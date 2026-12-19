<!-- speckit-memory:start -->
# ちょこっとパダスギの現行仕様

愛称は「ちょこパダ」。角丸の正方形ロゴはヘッドホンをつけた板チョコと「받아」の2段組みで、学習画面の上部に40pt角で表示します。板チョコの右下のひとかけに赤と青の太極模様を入れています。設定画面には84pt角のロゴと「毎日ちょこっと、韓国語を聴いて書く。」を表示します。

iPadで音声を聞き、ハングルを手書きまたはキーボードで再現する個人学習アプリ。学習者は「問題集」で教材を選び、「管理」で1冊ずつ入れ替えられる。E00001 (ChocoPada.swiftpm/App.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)、E00017 (ChocoPada.swiftpm/WorkbookManager.swift)

## 教材と音声

同梱の初期構成は2冊、22レッスン、220問。以前の「日常12冊・テーマ別10冊」は現在の2冊に含まれるレッスン数に相当する。E00025

| 問題集 | レッスン | 問題 | 根拠 |
| --- | ---: | ---: | --- |
| 日常 | 12 | 120 | E00012 (ChocoPada.swiftpm/Resources/daily.pack.json) |
| テーマ別 | 10 | 100 | E00014 (ChocoPada.swiftpm/Resources/themes.pack.json) |

- 通常と「ゆっくり」で1問分だけ聞き直せる。音声付き問題集では、レッスンごとに出題言語やテーマを指定できる。別表記が登録されていればキーボードでも受理し、答え合わせで別表記と注記を確認できる。E00001 (ChocoPada.swiftpm/App.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)
- 録音はトラックごとにネットから取得し、直近の1本を再利用する。取得・再生に失敗した場合や録音のない教材では端末の音声を使う。自動読み上げと正解音は個別に切り替えられる。全音声のオフライン収録はない。E00010 (ChocoPada.swiftpm/Recording.swift)、E00015 (ChocoPada.swiftpm/Study.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)

## 追加・更新・削除

「問題集 → 管理」でJSONを選び、問題集名、教材の版、スキーマ、件数、音声取得先を確認して登録する。アプリ、問題集の形式、教材ごとの版、学習記録の形式は個別にメジャー・マイナー・パッチで管理する。未対応の形式は登録前に拒否する。「…」から1冊単位で書き出し・削除ができる。自作は「自作」で名前と韓国語・訳を1行1組、縦棒またはタブ区切りで登録する。1〜200問、各欄150文字まで。登録後は同じ管理操作を使える。E00017 (ChocoPada.swiftpm/WorkbookManager.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)

| 操作 | 学習記録への影響 |
| --- | --- |
| 新しいIDを追加 | 既存の教材と併用できる。 |
| 同じIDの新版を取り込む | 現在の版より大きい版番号が必要。問題IDの並びと解答が同じレッスンは進捗と最高点を引き継ぐ。構成や解答が変わったレッスンは最初からになる。 |
| 削除 | その教材の進捗・レッスン最高点・復習項目と、削除した問題を含む途中のテストや復習回を取り除く。ほかの教材と日別履歴は残る。 |
| 再追加 | 同梱版は管理画面から戻せる。外部教材・自作の再登録には書き出したJSONを使う。全教材を削除しても問題集と設定を開ける。 |

復習は固定IDで追跡する。別の問題にIDを使い回すと以前の復習対象を引き継ぎ得る。アプリ同梱版の差し替えでは、端末側の追加版が優先されていない場合、版番号の変更で当該教材の進捗とレッスン最高点がリセットされる。E00008 (ChocoPada.swiftpm/Progress.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)、E00001 (ChocoPada.swiftpm/App.swift)、E00018 (README.md)

## 学習、復習、級テスト

- 未完了のレッスンを再開するか、最初からやり直せる。手書きは左右のマスで1文字ずつ判定し、子音・母音・パッチムの違いを示す。一画戻す、消去、ペン専用、手動・時間指定の判定に対応する。キーボードでは空白と所定の句読点を除いて全文を照合する。E00007 (ChocoPada.swiftpm/Paper.swift)、E00009 (ChocoPada.swiftpm/Recognition.swift)、E00015 (ChocoPada.swiftpm/Study.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)
- 練習中の再試行は解答数に含めない。ヒントなしの正解で得点し、復習から外す。ヒント使用、答えの表示、テストの誤答・パスは復習に残す。カレンダーで日別正解数・解答数、累計、連続日数を確認できる。E00015 (ChocoPada.swiftpm/Study.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)
- 級テストは1〜6級。登録中の同じ級の問題から無作為に10問を選び、8問以上で合格。ヒントと自動判定は使えない。級を指定した追加教材も対象になり、10問未満の級は受験できない。E00006 (ChocoPada.swiftpm/Panels.swift)、E00015 (ChocoPada.swiftpm/Study.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)

## 保存と確認範囲

Bundle ID の変更前のアプリから移る場合は、学習を始める前に旧版の同期フォルダを選び直すか、旧版で書き出した学習データのJSONを読み込む。端末内の記録とフォルダのアクセス権は自動移行されない。

「設定」のバックアップでは進捗、下書き・筆跡、追加教材と自作問題、同梱版の表示状態、履歴、設定をまとめて書き出し、確認後に一括置換する。旧形式は読込時に移行する。整数の版番号にしか対応しない旧アプリでは、新しいファイルを開けない。標準版では端末内に保存し、選択したフォルダとも同期できる。空のフォルダでは `ChocoPada.json` を新規作成し、旧版で連携したファイルは引き続き同じ名前で使う。競合時は残す側を選択する。E00002 (ChocoPada.swiftpm/Backup.swift)、E00003 (ChocoPada.swiftpm/CloudSync.swift)、E00008 (ChocoPada.swiftpm/Progress.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)

旧設計の学習・復習・合格判定・記録移行の要件はコード上で確認できる。教材数、級の出題元、端末の韓国語音声だけを想定した説明は現行仕様と異なる。実機での認識精度、録音の区切り、低速再生、通信失敗時の動作、複数端末での競合解決は未確認。E00025、E00026、E00019 (Tests/main.swift)、E00018 (README.md)

### Evidence references

- E00001: `ChocoPada.swiftpm/App.swift`
- E00002: `ChocoPada.swiftpm/Backup.swift`
- E00003: `ChocoPada.swiftpm/CloudSync.swift`
- E00006: `ChocoPada.swiftpm/Panels.swift`
- E00007: `ChocoPada.swiftpm/Paper.swift`
- E00008: `ChocoPada.swiftpm/Progress.swift`
- E00009: `ChocoPada.swiftpm/Recognition.swift`
- E00010: `ChocoPada.swiftpm/Recording.swift`
- E00012: `ChocoPada.swiftpm/Resources/daily.pack.json`
- E00014: `ChocoPada.swiftpm/Resources/themes.pack.json`
- E00015: `ChocoPada.swiftpm/Study.swift`
- E00016: `ChocoPada.swiftpm/Workbook.swift`
- E00017: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00018: `README.md`
- E00019: `Tests/main.swift`
- E00025: Supplementary intent summarized in this document (implementation status stated above).
- E00026: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
