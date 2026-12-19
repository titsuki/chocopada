<!-- speckit-memory:start -->
# ちょこっとパダスギの実装構成

プロジェクトは `ChocoPada-iPad`、Swiftパッケージは `ChocoPada.swiftpm`、Bundle ID は `app.chocopada.pencil.local`。iPad向け、iOS 17以上。Swift tools 5.9、Swift言語モード5、単一の実行ターゲット AppModule。SwiftUIのアプリがメインアクターの Study を所有し、Desk が入力と答え合わせ、Panels が教材・復習・テスト・履歴・設定・結果を扱う。E00005 (ChocoPada.swiftpm/Package.swift)、E00001 (ChocoPada.swiftpm/App.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)、E00015 (ChocoPada.swiftpm/Study.swift)

## 問題集の読み込みと管理

1. Files.workbooks がバンドルのルートと Resources から末尾が `*.pack.json` のファイルを列挙し、ファイル名順に読む。検査に失敗したファイルや重複IDは警告にまとめ、他の問題集を利用できる。E00004 (ChocoPada.swiftpm/Files.swift)
2. Workbook は Lesson の配列、Lesson は Question の配列を持つ。Catalog は同梱版から非表示分と端末追加版に置き換わる分を除き、追加版を連結する。出題順と固定IDによる検索を分離し、級別の候補と同一問題集内の次レッスンを求める。E00016 (ChocoPada.swiftpm/Workbook.swift)
3. WorkbookManager はファイルの読込・確認・書き出しと削除を担当する。変更は Progress のコピーで行い、Study.replace が直前の記録を退避し、新しい記録の保存後に録音キャッシュを消去して Catalog と画面状態を再構築する。自作も PersonalLesson から1レッスンの Workbook に変換する。E00017 (ChocoPada.swiftpm/WorkbookManager.swift)、E00008 (ChocoPada.swiftpm/Progress.swift)、E00015 (ChocoPada.swiftpm/Study.swift)

### JSONの契約

- 問題集ファイルは4 MiB以下。形式の版は `schema`（現行は `Workbook.currentSchema` の1.0.0、定義は `Schemas/workbook-v1.0.0.schema.json`）、教材ごとの版は `version`。どちらも `SemanticVersion` で数値比較し、X.Y.Z の文字列で書き出す。旧整数 N は N.0.0 として読む。バックアップ内を含め、問題集のデコード時に対応する形式かを先に確認する。1冊1〜500レッスン、各1〜200問。IDは英数字・ハイフン・下線・ピリオドの1〜80文字で、各階層内で一意にする。レッスンの `level` は任意で1〜6。E00016 (ChocoPada.swiftpm/Workbook.swift)
- 各問に `answer` と `prompt` が必要。手書きの対象はハングル音節。キーボードでは正規化し、空白と「。！？.,?!」を除いて解答または任意の `original` と照合する。音声はレッスンのHTTPSの `audioURL` と各問の秒数 `start`、`end` を組にし、0 ≤ start < end ≤ 86400 を検査する。E00016 (ChocoPada.swiftpm/Workbook.swift)

## 音声の再生経路

- Study.listen が前の再生を止め、Recording が URLSession でトラックを取得する。直近の音声ファイルを一時保持し、AVAudioPlayerNode で指定フレーム範囲を再生する。AVAudioUnitTimePitch の速度は通常1、低速0.72。録音のない問題と再生処理の失敗時は AVSpeechSynthesizer が韓国語の解答、または `japaneseAudio` 指定時に日本語の出題文を読む。E00010 (ChocoPada.swiftpm/Recording.swift)、E00015 (ChocoPada.swiftpm/Study.swift)

## 判定と記録

Paper が PencilKit の筆跡と幅を渡す。手書きの自動判定は初期値820 ms。Recognizer が Core ML の主モデルで初声・中声・終声を評価し、ラベルから得た既知集合にない構成要素には補助モデルを使う。認識準備の失敗時はキーボードに切り替える。Study.select が学習回を復元または生成し、grade が入力を判定、finish が一度だけ得点・復習・日別履歴と最終問の最高点を更新する。next で次問または結果へ進む。E00007 (ChocoPada.swiftpm/Paper.swift)、E00009 (ChocoPada.swiftpm/Recognition.swift)、E00011 (ChocoPada.swiftpm/Resources/Labels.json)、E00015 (ChocoPada.swiftpm/Study.swift)、E00008 (ChocoPada.swiftpm/Progress.swift)

### 学習記録の版と互換性

- 問題集の形式とは独立に、`Progress.currentVersion` は2.0.0。旧整数の1と2を読み込み、保存時に同梱教材の版や追加教材の版も X.Y.Z 形式に統一する。レッスンキーは `d/問題集ID/レッスンID`、QuestionRef は末尾に問題IDを追加した文字列。Round は出題順、位置、解答状況と筆跡を保持する。版1の配列位置は先頭12件を日常、次の10件をテーマ別、残りを自作に変換し、現在位置・学習回・最高点・復習を移行する。E00008 (ChocoPada.swiftpm/Progress.swift)、E00016 (ChocoPada.swiftpm/Workbook.swift)
- install は同一IDの同版・旧版を拒否する。reconcile は参照が消えた復習項目を除去し、途中の学習回は参照先と解答、通常レッスンはさらにID順を検査する。端末に追加した版がない同梱教材では起動時の版番号変更で該当する回とレッスン最高点を無効化する。現在の回が消えれば利用可能なレッスンを開き、空なら教材追加画面への導線を示す。E00008 (ChocoPada.swiftpm/Progress.swift)、E00001 (ChocoPada.swiftpm/App.swift)
- 学習記録全体の読込と LocalStore の書込は32 MiBまで。端末ファイルは原子的に更新する。起動時に読めない場合は退避を試み、警告して初期状態で始める。退避は直前の1世代で、次の置換で上書きされ得る。E00002 (ChocoPada.swiftpm/Backup.swift)、E00008 (ChocoPada.swiftpm/Progress.swift)、E00015 (ChocoPada.swiftpm/Study.swift)
- フォルダの選択時に DriveFile が新旧の保存名を確認し、DriveLink に選んだ名前を保存する。旧版の連携情報にはファイル名がないため、旧名を使う。新旧両方があるフォルダは新規連携を保留する。`ChocoPada.swiftpm/DriveFile.swift`、`ChocoPada.swiftpm/DriveFolder.swift`
- CLOUD_SYNC 有効時に Study の拡張が CloudKit の個人用データベースと記録全体を同期する。現在・リモート・最終同期の版を比較し、双方の変更時は利用者が一方を選ぶ。アカウント変更時は同期を停止する。E00003 (ChocoPada.swiftpm/CloudSync.swift)、E00006 (ChocoPada.swiftpm/Panels.swift)

## 設計資料との差分と検証範囲

従来のC4図は画面、判定、端末保存、同期の責務を示す。現行実装には図に未記載の WorkbookManager、Catalog、Recording、外部の音声配信元が加わる。教材を固定配列で扱う旧設計は版1の移行処理に残る。E00023、E00024、E00016 (ChocoPada.swiftpm/Workbook.swift)、E00017 (ChocoPada.swiftpm/WorkbookManager.swift)、E00010 (ChocoPada.swiftpm/Recording.swift)

テスト用の独立したスクリプトは全Swiftファイルの構文を検査し、教材と記録のモデルをコンパイルして検証する。対象は音声URLと再生区間の検査、別表記の採点、級別問題数、旧形式移行、更新と削除、空の一覧、不正ファイルの拒否、自作の書き出しと再読込。iPad向けビルドや実機での描画・音声・認識精度・同期の受入結果はこの検査からは分からない。E00019 (Tests/main.swift)、E00020 (Tests/run.sh)、E00026

### Evidence references

- E00001: `ChocoPada.swiftpm/App.swift`
- E00002: `ChocoPada.swiftpm/Backup.swift`
- E00003: `ChocoPada.swiftpm/CloudSync.swift`
- E00004: `ChocoPada.swiftpm/Files.swift`
- E00005: `ChocoPada.swiftpm/Package.swift`
- E00006: `ChocoPada.swiftpm/Panels.swift`
- E00007: `ChocoPada.swiftpm/Paper.swift`
- E00008: `ChocoPada.swiftpm/Progress.swift`
- E00009: `ChocoPada.swiftpm/Recognition.swift`
- E00010: `ChocoPada.swiftpm/Recording.swift`
- E00011: `ChocoPada.swiftpm/Resources/Labels.json`
- E00015: `ChocoPada.swiftpm/Study.swift`
- E00016: `ChocoPada.swiftpm/Workbook.swift`
- E00017: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00019: `Tests/main.swift`
- E00020: `Tests/run.sh`
- E00023: Supplementary intent summarized in this document (implementation status stated above).
- E00024: Supplementary intent summarized in this document (implementation status stated above).
- E00026: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
