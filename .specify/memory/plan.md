<!-- speckit-memory:start -->
# ハングル日和の実装構成

## アプリと学習状態

iOS 17以上のiPad向けで、Swift tools 5.9、Swift言語モード5、AppModuleの単一実行ターゲット。SwiftUIのアプリがStudyを所有し、Deskと各シートから操作する。E00003 (HangulBiyori.swiftpm/Package.swift)、E00001 (HangulBiyori.swiftpm/App.swift)、E00004 (HangulBiyori.swiftpm/Panels.swift)

Studyはメインアクターで教材、発話、手書き、採点、保存を調整する。selectで学習回を復元または生成し、gradeで入力を評価、finishで確定済みの重複を防ぎながら復習・日別履歴・最終問の最高点を更新する。nextで次問または結果へ進む。E00008 (HangulBiyori.swiftpm/Study.swift)

## C4 レベル3と実装の対応

iPadアプリの8つの責務を、画面と入力（Desk、Panels、Paper）、学習進行と判定（Study、Recognizer）、記録と同期（Progress、LocalStore、CloudSync）に分けて読む。CloudSyncはStudyの拡張として実装されている。LocalStoreはアプリ内でファイルを扱う処理で、保存先の「端末の学習記録」は別のコンテナとして図に表す。E00012、E00001 (HangulBiyori.swiftpm/App.swift)、E00004 (HangulBiyori.swiftpm/Panels.swift)、E00005 (HangulBiyori.swiftpm/Paper.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)、E00007 (HangulBiyori.swiftpm/Recognition.swift)、E00006 (HangulBiyori.swiftpm/Progress.swift)、E00002 (HangulBiyori.swiftpm/CloudSync.swift)

## 入力と認識

PaperがPencilKitの筆跡と描画幅を受け渡す。手書きの自動判定は初期値820 ms。RecognizerはCore MLの主モデルで初声・中声・終声を評価し、正答の構成要素がラベル由来の既知集合にない位置には補助モデルを使う。起動時の認識準備に失敗するとキーボードに切り替える。E00005 (HangulBiyori.swiftpm/Paper.swift)、E00007 (HangulBiyori.swiftpm/Recognition.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)、E00010 (HangulBiyori.swiftpm/Resources/Labels.json)

## 保存と制約

- Progressの版1に学習回、現在位置、下書き、筆跡、履歴、最高点、復習、自作教材、学習設定を保持する。問題の参照は同梱教材に自作教材を連結した配列の冊番号と問題番号。並べ替え時には復元後の参照先がずれ得る。E00006 (HangulBiyori.swiftpm/Progress.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)
- LocalStoreで記録全体を原子的に書く。読込時には32 MiBの上限と各参照を検査するが、保存側に同じ容量検査はない。起動時の読込失敗と取込前の退避が同じファイルを使うため、退避した正常なデータが失われる可能性がある。E00006 (HangulBiyori.swiftpm/Progress.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)、E00011
- CLOUD_SYNCの条件付き実装はCloudKitの個人用データベースに保存する。現在の版、クラウド版、最終同期版を比較し、両側の更新で競合を提示する。アカウント変更時は停止する。E00002 (HangulBiyori.swiftpm/CloudSync.swift)
- 自動テストターゲットは宣言されていない。設計資料に記載の実機確認、認識精度、同期対応版の動作は未検証。容量超過や教材変更時の互換性を保証する実装は確認できない。E00003 (HangulBiyori.swiftpm/Package.swift)、E00013、E00015

### Evidence references

- E00001: `HangulBiyori.swiftpm/App.swift`
- E00002: `HangulBiyori.swiftpm/CloudSync.swift`
- E00003: `HangulBiyori.swiftpm/Package.swift`
- E00004: `HangulBiyori.swiftpm/Panels.swift`
- E00005: `HangulBiyori.swiftpm/Paper.swift`
- E00006: `HangulBiyori.swiftpm/Progress.swift`
- E00007: `HangulBiyori.swiftpm/Recognition.swift`
- E00008: `HangulBiyori.swiftpm/Study.swift`
- E00010: `HangulBiyori.swiftpm/Resources/Labels.json`
- E00011: Supplementary intent summarized in this document (implementation status stated above).
- E00012: Supplementary intent summarized in this document (implementation status stated above).
- E00013: Supplementary intent summarized in this document (implementation status stated above).
- E00015: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
