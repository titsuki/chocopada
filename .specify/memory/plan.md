<!-- speckit-memory:start -->
# ちょこっとパダスギの実装構成

iPad向けiOS 17以上、Swift tools 5.9、言語モード5。ChocoPada.swiftpm の AppModule が唯一の実行ターゲット。SwiftUIの ChocoPadaApp がメインアクター上の Study を所有し、Desk が入力と答え合わせ、Panels が教材・復習・テスト・履歴・設定・結果を扱う。E00009 (ChocoPada.swiftpm/Package.swift)、E00001 (ChocoPada.swiftpm/App.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)、E00019 (ChocoPada.swiftpm/Study.swift)

## 問題集の読み込みと管理

1. Files.workbooks がバンドルのルートと Resources から末尾が `*.pack.json` のファイルを列挙し、ファイル名順に読む。検査に失敗したファイルや重複IDは警告にまとめ、他の問題集を利用できる。E00007 (ChocoPada.swiftpm/Files.swift)
2. Workbook は Lesson の配列、Lesson は Question の配列を持つ。Catalog は同梱版から非表示分と端末追加版に置き換わる分を除き、追加版を連結する。出題順と固定IDによる検索を分離し、級別の候補と同一問題集内の次レッスンを求める。E00020 (ChocoPada.swiftpm/Workbook.swift)
3. WorkbookManager はファイルの読込・確認・書き出しと削除を担当する。変更は Progress のコピーで行い、Study.replace が直前の記録を一時保管し、新しい記録の保存と退避確定の後に録音キャッシュを消去して Catalog と画面状態を再構築する。自作も PersonalLesson から1レッスンの Workbook に変換する。E00021 (ChocoPada.swiftpm/WorkbookManager.swift)、E00012 (ChocoPada.swiftpm/Progress.swift)、E00019 (ChocoPada.swiftpm/Study.swift)

### JSONの契約

- 問題集の単体取込は4 MiB以下。形式の版は `schema`（現行は `Workbook.currentSchema` の1.0.0、定義は `Schemas/workbook-v1.0.0.schema.json`）、教材ごとの版は `version`。どちらも `SemanticVersion` で数値比較し、X.Y.Z の文字列で書き出す。旧形式の正の整数 N は N.0.0 として読む。バックアップ内を含め、問題集のデコード時に対応する形式かを先に確認する。1冊1〜500レッスン、各1〜200問。IDは英数字・ハイフン・下線・ピリオドの1〜80文字で、各階層内で一意にする。レッスンの `level` は任意で1〜6。E00020 (ChocoPada.swiftpm/Workbook.swift)、E00018 (ChocoPada.swiftpm/SemanticVersion.swift)、E00024 (Schemas/workbook-v1.0.0.schema.json)
- 各問に `answer` と `prompt` が必要。手書きの対象はハングル音節。キーボードでは正規化し、空白と「。！？.,?!」を除いて解答または任意の `original` と照合する。音声はレッスンのHTTPSの `audioURL` と各問の秒数 `start`、`end` を組にし、0 ≤ start < end ≤ 86400 を検査する。E00020 (ChocoPada.swiftpm/Workbook.swift)

## 音声の再生経路

- Study.listen が前の再生を止め、Recording が URLSession でトラックを取得する。直近の音声ファイルを一時保持し、AVAudioPlayerNode で指定フレーム範囲を再生する。AVAudioUnitTimePitch の速度は通常1、低速0.72。録音のない問題と再生処理の失敗時は AVSpeechSynthesizer が韓国語の解答、または `japaneseAudio` 指定時に日本語の出題文を読む。E00014 (ChocoPada.swiftpm/Recording.swift)、E00019 (ChocoPada.swiftpm/Study.swift)

## 判定と記録

Paper が PencilKit の筆跡と幅を渡す。手書きの自動判定は初期値820 ms。Recognizer が Core ML の主モデルで初声・中声・終声を評価し、ラベルから得た既知集合にない構成要素には補助モデルを使う。認識準備の失敗時はキーボードに切り替える。Study.select が学習回を復元または生成し、grade が入力を判定、finish が一度だけ得点・復習・日別履歴と最終問の最高点を更新する。next で次問または結果へ進む。E00011 (ChocoPada.swiftpm/Paper.swift)、E00013 (ChocoPada.swiftpm/Recognition.swift)、E00015 (ChocoPada.swiftpm/Resources/Labels.json)、E00019 (ChocoPada.swiftpm/Study.swift)、E00012 (ChocoPada.swiftpm/Progress.swift)

判定要求のUUID、書き込み状態、ストローク数で古い結果を除外する。Round はヒントの表示と使用を分離し、後者だけを保存する。キーボード切替では下書きが空なら確定済みの部分を空白付きで入れる。E00001 (ChocoPada.swiftpm/App.swift)、E00012 (ChocoPada.swiftpm/Progress.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)

### 学習記録の版と互換性

- 問題集の形式とは独立に、`Progress.currentVersion` は2.0.0。旧整数の1と2を読み込み、保存時に同梱教材の版や追加教材の版も X.Y.Z 形式に統一する。レッスンキーは `d/問題集ID/レッスンID`、QuestionRef は末尾に問題IDを追加した文字列。Round は出題順、位置、解答状況と筆跡を保持する。版1の配列位置は先頭12件を日常、次の10件をテーマ別、残りを自作に変換し、現在位置・学習回・最高点・復習を移行する。E00012 (ChocoPada.swiftpm/Progress.swift)、E00020 (ChocoPada.swiftpm/Workbook.swift)
- install は同一IDの同版・旧版を拒否する。reconcile は参照が消えた復習項目を除去し、途中の学習回は参照先と解答、通常レッスンはさらにID順を検査する。同梱版の版番号が変わると、端末追加版が優先される教材を除き、保存した bundleAnswers（初版は BundleAnswers-1.0.0.json も参照）を使って同じ判定を行う。旧版の内容を確認できない場合は該当する回とレッスン最高点を無効化する。現在の回が消えれば利用可能なレッスンを開き、空なら教材追加画面への導線を示す。E00012 (ChocoPada.swiftpm/Progress.swift)、E00001 (ChocoPada.swiftpm/App.swift)

### 保存と復旧

- 端末保存、選択フォルダ、手動出力、対応版のクラウド、読み込みの学習記録上限は32 MiB。Progress.backup は出力を再び読み込み、同梱版の整合と更新情報付与後の容量を確認する。手動取込や復旧は新しい更新識別子と秒単位の日時を付ける。E00012 (ChocoPada.swiftpm/Progress.swift)、E00010 (ChocoPada.swiftpm/Panels.swift)、E00002 (ChocoPada.swiftpm/Backup.swift)
- LocalStore.open は端末記録を検査し、退避・別保管・同期の形跡がない未作成時は初期状態で始める。読めない記録を別保管し、アクセス・保全の失敗時は再試行を求める。候補の内容を再照合し、復旧時は置換先も比較する。通常置換では Progress.restorable で旧記録の再取込後の容量も検査し、一時保管後に端末を更新し、退避確定前の中断は次回起動で巻き戻す。E00008 (ChocoPada.swiftpm/LocalStore.swift)
- Study は通常の入力変更を350 ms後にまとめて保存する。復旧待ちでは学習画面を復旧案内に切り替え、起動処理・保存・同期・教材変更を保留する。初期化や復元の確定後は端末に再比較の印が残り、同期完了まで以前の基準を無効扱いにする。E00001 (ChocoPada.swiftpm/App.swift)、E00019 (ChocoPada.swiftpm/Study.swift)、E00008 (ChocoPada.swiftpm/LocalStore.swift)

### 同期経路

- 変更後の同期予約は2.5秒。フォルダと CloudKit は排他で、対応版はアカウント変更時に同期を停止する。新旧両ファイルがあればフォルダ選択を保留し、旧連携は旧名を継続する。E00003 (ChocoPada.swiftpm/CloudSync.swift)、E00004 (ChocoPada.swiftpm/DriveFile.swift)、E00005 (ChocoPada.swiftpm/DriveFolder.swift)
- 通常は双方の更新識別子と最終同期の基準を比較する。両側の変更時は記録全体を選び、送信時は端末を先に保存する。フォルダ更新前に既存内容を照合し、新規作成は一時ファイルを使う。E00006 (ChocoPada.swiftpm/DriveSync.swift)、E00004 (ChocoPada.swiftpm/DriveFile.swift)、E00003 (ChocoPada.swiftpm/CloudSync.swift)

## 設計と検証範囲

旧設計の学習・教材・同期の役割分担は引き継ぐ。端末処理の所在と読み込み失敗後の挙動は変わった。E00031、E00032、E00008 (ChocoPada.swiftpm/LocalStore.swift)

Swift 検査は両ビルド条件の構文、教材、移行、同期判定、破損起動、別保管失敗、置換中断、容量境界を扱う。更新情報を加えると上限を超える場合、現在のファイルと以前の退避分を残す検査を含む。Apple SDK がある場合のみアプリの型を検査する。Python の対象は版管理と教材スキーマ。端末での強制終了、実際の外部保存と同期の結果はこの収集資料からは分からない。E00026 (Tests/main.swift)、E00027 (Tests/run.sh)、E00028 (Tests/test_release.py)、E00029 (Tests/test_workbook_schema.py)

### Evidence references

- E00001: `ChocoPada.swiftpm/App.swift`
- E00002: `ChocoPada.swiftpm/Backup.swift`
- E00003: `ChocoPada.swiftpm/CloudSync.swift`
- E00004: `ChocoPada.swiftpm/DriveFile.swift`
- E00005: `ChocoPada.swiftpm/DriveFolder.swift`
- E00006: `ChocoPada.swiftpm/DriveSync.swift`
- E00007: `ChocoPada.swiftpm/Files.swift`
- E00008: `ChocoPada.swiftpm/LocalStore.swift`
- E00009: `ChocoPada.swiftpm/Package.swift`
- E00010: `ChocoPada.swiftpm/Panels.swift`
- E00011: `ChocoPada.swiftpm/Paper.swift`
- E00012: `ChocoPada.swiftpm/Progress.swift`
- E00013: `ChocoPada.swiftpm/Recognition.swift`
- E00014: `ChocoPada.swiftpm/Recording.swift`
- E00015: `ChocoPada.swiftpm/Resources/Labels.json`
- E00018: `ChocoPada.swiftpm/SemanticVersion.swift`
- E00019: `ChocoPada.swiftpm/Study.swift`
- E00020: `ChocoPada.swiftpm/Workbook.swift`
- E00021: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00024: `Schemas/workbook-v1.0.0.schema.json`
- E00026: `Tests/main.swift`
- E00027: `Tests/run.sh`
- E00028: `Tests/test_release.py`
- E00029: `Tests/test_workbook_schema.py`
- E00031: Supplementary intent summarized in this document (implementation status stated above).
- E00032: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
