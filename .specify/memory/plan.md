<!-- speckit-memory:start -->
# ちょこっとパダスギの実装構成

1.1.2（ビルド5）。iPad向けiOS 17以上、Swift tools 5.9、言語モード5。ChocoPada.swiftpm の AppModule が唯一の実行ターゲット。SwiftUIの ChocoPadaApp がメインアクター上の Study を所有し、Desk が入力と答え合わせ、Panels が教材・復習・テスト・履歴・設定・結果を扱う。E00012 (ChocoPada.swiftpm/Package.swift)、E00002 (ChocoPada.swiftpm/App.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)、E00023 (ChocoPada.swiftpm/Study.swift)

## 起動と画面遷移

ChocoPadaApp が起動時の復旧待ちを検出すると RecoveryView を出す。通常時は Desk が Home と学習画面を切り替える。再開先は Progress.homeAction で決まる。Study.boot は認識の準備に失敗したらキーボードを有効にし、読み込み中の表示を解除して連携先を確認する。E00002 (ChocoPada.swiftpm/App.swift)、E00010 (ChocoPada.swiftpm/Home.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)

## 問題集の読み込みと管理

1. Files.workbooks がバンドルのルートと Resources から末尾が `*.pack.json` のファイルを列挙し、ファイル名順に読む。検査に失敗したファイルや重複IDは警告にまとめ、他の問題集を利用できる。E00009 (ChocoPada.swiftpm/Files.swift)
2. Workbook は Lesson の配列、Lesson は Question の配列を持つ。Catalog は同梱版から非表示分と端末追加版に置き換わる分を除き、追加版を連結する。出題順と固定IDによる検索を分離し、級別の候補と同一問題集内の次レッスンを求める。E00026 (ChocoPada.swiftpm/Workbook.swift)
3. WorkbookManager はファイルの読込・確認・書き出しと削除を担当する。変更は Progress のコピーで行い、Study.replace が直前の記録を一時保管し、新しい記録の保存と退避確定の後に録音キャッシュを消去して Catalog と画面状態を再構築する。自作も PersonalLesson から1レッスンの Workbook に変換する。E00027 (ChocoPada.swiftpm/WorkbookManager.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)、E00023 (ChocoPada.swiftpm/Study.swift)

### JSONの契約

- 問題集の単体取込は4 MiB以下。形式の版は `schema`（現行は `Workbook.currentSchema` の1.0.0、定義は `Schemas/workbook-v1.0.0.schema.json`）、教材ごとの版は `version`。どちらも `SemanticVersion` で数値比較し、X.Y.Z の文字列で書き出す。旧形式の正の整数 N は N.0.0 として読む。バックアップ内を含め、問題集のデコード時に対応する形式かを先に確認する。1冊1〜500レッスン、各1〜200問。IDは英数字・ハイフン・下線・ピリオドの1〜80文字で、各階層内で一意にする。レッスンの `level` は任意で1〜6。E00026 (ChocoPada.swiftpm/Workbook.swift)、E00021 (ChocoPada.swiftpm/SemanticVersion.swift)、E00036 (Schemas/workbook-v1.0.0.schema.json)
- 各問に `answer` と `prompt` が必要。手書きの対象はハングル音節。キーボードでは正規化し、空白と「。！？.,?!」を除いて解答または任意の `original` と照合する。音声はレッスンのHTTPSの `audioURL` と各問の秒数 `start`、`end` を組にし、0 ≤ start < end ≤ 86400 を検査する。E00026 (ChocoPada.swiftpm/Workbook.swift)

- DR-002の修正で導入した Workbook.exportData は整形を優先し、超過時だけ整形を外す。Workbook.read と同じ復号・検証を行い、元の Workbook と一致した Data を BackupFile に渡す。WorkbookManager は保存コールバックの成功時にだけ完了を示し、削除前も同じ検査を行う。E00026 (ChocoPada.swiftpm/Workbook.swift)、E00027 (ChocoPada.swiftpm/WorkbookManager.swift)、E00003 (ChocoPada.swiftpm/Backup.swift)

## 音声の再生経路

- Study.listen が前の再生を止め、Recording が URLSession でトラックを取得する。直近の音声ファイルを一時保持し、AVAudioPlayerNode で指定フレーム範囲を再生する。AVAudioUnitTimePitch の速度は通常1、低速0.72。録音のない問題と再生処理の失敗時は AVSpeechSynthesizer が韓国語の解答、または `japaneseAudio` 指定時に日本語の出題文を読む。E00017 (ChocoPada.swiftpm/Recording.swift)、E00023 (ChocoPada.swiftpm/Study.swift)
- ホームの音声は DuckGreeting が日付と当日の件数から選び、SpeechSequence が400 msの間隔を空けて行ごとに録音または音声合成を使う。VoiceStore は目録512 KiB、音声1件2 MiB、合計128 MiBの範囲で一時領域に取り込み、検査後に移動する。教材トラックにはこの上限が適用されない。E00008 (ChocoPada.swiftpm/DuckGreeting.swift)、E00022 (ChocoPada.swiftpm/SpeechSequence.swift)、E00024 (ChocoPada.swiftpm/VoicePack.swift)、E00025 (ChocoPada.swiftpm/VoiceSettings.swift)

## 判定と記録

Paper が PencilKit の筆跡と幅を渡す。手書きの自動判定は初期値820 ms。Recognizer が Core ML の主モデルで初声・中声・終声を評価し、ラベルから得た既知集合にない構成要素には補助モデルを使う。認識準備の失敗時はキーボードに切り替える。Study.select が学習回を復元または生成し、grade が入力を判定、finish が一度だけ得点・復習・日別履歴と最終問の最高点を更新する。next で次問または結果へ進む。E00014 (ChocoPada.swiftpm/Paper.swift)、E00016 (ChocoPada.swiftpm/Recognition.swift)、E00018 (ChocoPada.swiftpm/Resources/Labels.json)、E00023 (ChocoPada.swiftpm/Study.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)

判定要求のUUID、書き込み状態、ストローク数で古い結果を除外する。Round はヒントの表示と使用を分離し、後者だけを保存する。キーボード切替では下書きが空なら確定済みの部分を空白付きで入れる。E00002 (ChocoPada.swiftpm/App.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)

日替わり画面では Study.round が Progress.daily の一問を参照する。通常回とは位置・結果を分離し、finish は日替わりのとき最高点を更新しない。教材更新時は出題参照と正答が互換でなければ解答済みでも枠を破棄する。E00015 (ChocoPada.swiftpm/Progress.swift)、E00023 (ChocoPada.swiftpm/Study.swift)

### 学習記録の版と互換性

- 問題集の形式とは独立に、`Progress.currentVersion` は2.0.0。旧整数の1と2を読み込み、保存時に同梱教材の版や追加教材の版も X.Y.Z 形式に統一する。レッスンキーは `d/問題集ID/レッスンID`、QuestionRef は末尾に問題IDを追加した文字列。Round は出題順、位置、解答状況と筆跡を保持する。版1の配列位置は先頭12件を日常、次の10件をテーマ別、残りを自作に変換し、現在位置・学習回・最高点・復習を移行する。E00015 (ChocoPada.swiftpm/Progress.swift)、E00026 (ChocoPada.swiftpm/Workbook.swift)
- install は同一IDの同版・旧版を拒否する。reconcile は参照が消えた復習項目を除去し、途中の学習回は参照先と解答、通常レッスンはさらにID順を検査する。同梱版の版番号が変わると、端末追加版が優先される教材を除き、保存した bundleAnswers（初版は BundleAnswers-1.0.0.json も参照）を使って同じ判定を行う。旧版の内容を確認できない場合は該当する回とレッスン最高点を無効化する。現在の回が消えれば利用可能なレッスンを開き、空なら教材追加画面への導線を示す。E00015 (ChocoPada.swiftpm/Progress.swift)、E00002 (ChocoPada.swiftpm/App.swift)

### 保存と復旧

- 端末保存、選択フォルダ、手動出力、対応版のクラウド、読み込みの学習記録上限は32 MiB。Progress.backup は出力を再び読み込み、同梱版の整合と更新情報付与後の容量を確認する。手動取込や復旧は新しい更新識別子と秒単位の日時を付ける。E00015 (ChocoPada.swiftpm/Progress.swift)、E00013 (ChocoPada.swiftpm/Panels.swift)、E00003 (ChocoPada.swiftpm/Backup.swift)
- LocalStore.open は端末記録を検査し、退避・別保管・同期の形跡がない未作成時は初期状態で始める。読めない記録を別保管し、アクセス・保全の失敗時は再試行を求める。候補の内容を再照合し、復旧時は置換先も比較する。通常置換では Progress.restorable で旧記録の再取込後の容量も検査し、一時保管後に端末を更新し、退避確定前の中断は次回起動で巻き戻す。E00011 (ChocoPada.swiftpm/LocalStore.swift)
- Study は筆跡とキーボード下書きを350 ms後にまとめて保存し、通常の設定変更は直ちに保存する。復旧待ちでは学習画面を復旧案内に切り替え、起動処理・保存・同期・教材変更を保留する。初期化や復元の確定後は端末に再比較の印が残り、同期完了まで以前の基準を無効扱いにする。E00002 (ChocoPada.swiftpm/App.swift)、E00023 (ChocoPada.swiftpm/Study.swift)、E00011 (ChocoPada.swiftpm/LocalStore.swift)

### フォルダ同期と競合の境界

- 変更後の同期予約は2.5秒。フォルダと CloudKit は排他で、対応版はアカウント変更時に同期を停止する。新旧両ファイルがあればフォルダ選択を保留し、旧連携は旧名を継続する。E00004 (ChocoPada.swiftpm/CloudSync.swift)、E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00006 (ChocoPada.swiftpm/DriveFolder.swift)
- 通常は双方の更新識別子と最終同期の基準を比較する。両側の変更時は記録全体を選び、送信時は端末を先に保存する。フォルダ更新前に既存内容を照合し、新規作成は一時ファイルを使う。E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00004 (ChocoPada.swiftpm/CloudSync.swift)

1. DriveAction.decide は同一IDの内容差と相手の移行要否を確認する。違うIDなら最終同期の基準で方向を決める。新規作成は明示的な連携開始で基準がない場合だけ許す。DriveFolder が権限とファイル調停を管理し、DriveFile は書き込み直前に既存バイト列を照合する。E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00006 (ChocoPada.swiftpm/DriveFolder.swift)
2. DR-001の修正により、競合を検出したら同期基準を消し、LocalStore.requireSyncReview で端末に ReviewSync を残す。候補そのものはメモリにあり、再起動後は再読込して比較する。保留中の端末保存・手動取込も印を再確認し、作成失敗時に新しい版を確定しない。E00004 (ChocoPada.swiftpm/CloudSync.swift)、E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00011 (ChocoPada.swiftpm/LocalStore.swift)、E00023 (ChocoPada.swiftpm/Study.swift)
3. 選択時は相手のバイト列と読込中の端末更新を確認する。送信応答が失われても既に同一なら再送しない。比較完了後に基準を更新して印を消す。V9では模擬フォルダへの書き込みが選択前0回、選択時1回、再試行時の追加0回。E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00038 (Tests/DriveSyncTests.swift)、E00075

### 再レビューで確認した不足

**DR-006**　端末・フォルダ・基準がAで相手にしか完全な下書きがないとする。読込前または読込中の編集で端末がBになると、明示的な選択を伴わない比較はBとAを使う。相手は依然Aなので送信が選ばれ、バイト列の再照合も通る。検出前には印がない。模擬試験では各条件で書き込みが1回あり、下書きが5文字から0文字になった。最後に一致した内容を検証し、根拠がなければ選択を求める案は未実装。逆方向、オフライン編集、正常な片側更新と併せて検証する。E00005 (ChocoPada.swiftpm/DriveFile.swift)、E00007 (ChocoPada.swiftpm/DriveSync.swift)、E00075

- DR-003では日付越えと教材更新後の再出題を確認する。V12では同日の復元後に Home が古い挨拶を再利用しないか、表示と読み上げを照合する。E00010 (ChocoPada.swiftpm/Home.swift)、E00015 (ChocoPada.swiftpm/Progress.swift)、E00075
- DR-004では教材録音の転送量・リダイレクトと平文バックアップ共有の注意、DR-005では同じ件数で筆跡だけ異なる候補の区別を確認する。現状の詳細表示は同一ID時の文字下書き件数などに限られる。E00013 (ChocoPada.swiftpm/Panels.swift)、E00017 (ChocoPada.swiftpm/Recording.swift)、E00075

## 検証範囲と資料の差異

旧資料の「競合はメモリのみ」「教材出力の上限検査なし」は1.1.2で変更された。教材は4 MiB、記録は32 MiBのまま。V10は注記を含む上限ちょうどの教材を空の学習環境に取り込み全問題を照合し、旧版変換で超過する場合の拒否も検査する。E00073、E00074、E00001 (CHANGELOG.md)、E00041 (Tests/main.swift)

リリース時の記録ではSwiftテスト、Python 13件、iOS型検査が成功した。古い検証手順のSwift未実行は当時の環境に限る。フォルダ試験では同期処理に模擬の端末状態と保存先を組み合わせる。端末での強制終了、音声、認識遅延、実際のファイル共有は別途確認が必要。現行仕様にはタスク一覧がなく、要件とタスクの対応は未評価。E00075、E00078、E00038 (Tests/DriveSyncTests.swift)、E00039 (Tests/VoiceTests.swift)、E00043 (Tests/run.sh)、E00044 (Tests/test_release.py)、E00045 (Tests/test_voice_schema.py)、E00046 (Tests/test_workbook_schema.py)

### Evidence references

- E00001: `CHANGELOG.md`
- E00002: `ChocoPada.swiftpm/App.swift`
- E00003: `ChocoPada.swiftpm/Backup.swift`
- E00004: `ChocoPada.swiftpm/CloudSync.swift`
- E00005: `ChocoPada.swiftpm/DriveFile.swift`
- E00006: `ChocoPada.swiftpm/DriveFolder.swift`
- E00007: `ChocoPada.swiftpm/DriveSync.swift`
- E00008: `ChocoPada.swiftpm/DuckGreeting.swift`
- E00009: `ChocoPada.swiftpm/Files.swift`
- E00010: `ChocoPada.swiftpm/Home.swift`
- E00011: `ChocoPada.swiftpm/LocalStore.swift`
- E00012: `ChocoPada.swiftpm/Package.swift`
- E00013: `ChocoPada.swiftpm/Panels.swift`
- E00014: `ChocoPada.swiftpm/Paper.swift`
- E00015: `ChocoPada.swiftpm/Progress.swift`
- E00016: `ChocoPada.swiftpm/Recognition.swift`
- E00017: `ChocoPada.swiftpm/Recording.swift`
- E00018: `ChocoPada.swiftpm/Resources/Labels.json`
- E00021: `ChocoPada.swiftpm/SemanticVersion.swift`
- E00022: `ChocoPada.swiftpm/SpeechSequence.swift`
- E00023: `ChocoPada.swiftpm/Study.swift`
- E00024: `ChocoPada.swiftpm/VoicePack.swift`
- E00025: `ChocoPada.swiftpm/VoiceSettings.swift`
- E00026: `ChocoPada.swiftpm/Workbook.swift`
- E00027: `ChocoPada.swiftpm/WorkbookManager.swift`
- E00036: `Schemas/workbook-v1.0.0.schema.json`
- E00038: `Tests/DriveSyncTests.swift`
- E00039: `Tests/VoiceTests.swift`
- E00041: `Tests/main.swift`
- E00043: `Tests/run.sh`
- E00044: `Tests/test_release.py`
- E00045: `Tests/test_voice_schema.py`
- E00046: `Tests/test_workbook_schema.py`
- E00073: Supplementary intent summarized in this document (implementation status stated above).
- E00074: Supplementary intent summarized in this document (implementation status stated above).
- E00075: Supplementary intent summarized in this document (implementation status stated above).
- E00078: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
