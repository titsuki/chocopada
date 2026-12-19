<!-- speckit-memory:start -->
# ハングル日和の現行仕様

iPadで日本語訳を見て韓国語を聞き、書き取りを練習する。以下はコード上の挙動をまとめたもの。実機の受入結果は未確認（E00014、E00015）。

## 学習と採点

- 同梱22冊220問から日常12冊・テーマ別10冊を選ぶ。レッスンを再開したり、初めからやり直したりできる。通常・低速の韓国語音声と自動読み上げを使える。E00009 (HangulBiyori.swiftpm/Resources/Books.json)、E00004 (HangulBiyori.swiftpm/Panels.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)
- 左右のマスに交互に1文字ずつ書く。練習では手動と自動の判定を選び、子音、母音、パッチムの誤りを確認できる。キーボードは空白と所定の句読点を除いて全文を照合する。E00001 (HangulBiyori.swiftpm/App.swift)、E00005 (HangulBiyori.swiftpm/Paper.swift)、E00007 (HangulBiyori.swiftpm/Recognition.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)
- 練習の再試行は解答数に加算しない。ヒントなしで正解すれば得点し、復習対象から外す。ヒント使用や答えの表示、テストの誤答・パスは復習対象にする。カレンダーで日別件数、累計、連続日数が分かる。E00008 (HangulBiyori.swiftpm/Study.swift)、E00004 (HangulBiyori.swiftpm/Panels.swift)
- 独自の1〜6級の各テストは同じ級の同梱教材から無作為に10問出題する。ヒントなし、手動判定で8問以上正解なら合格。E00004 (HangulBiyori.swiftpm/Panels.swift)、E00008 (HangulBiyori.swiftpm/Study.swift)

## 教材と記録

- 自作は名前と1〜200組の韓国語・訳を登録する。1行1問、縦棒またはタブ区切り、各欄150文字以内。E00004 (HangulBiyori.swiftpm/Panels.swift)、E00006 (HangulBiyori.swiftpm/Progress.swift)
- 標準版は端末保存と手動の書き出し・確認後の置換に対応する。同期対応版では有効化した場合に記録全体を同期し、競合時にはどちらかを選ぶ。旧版の移行と端末間の競合処理は未検証。E00002 (HangulBiyori.swiftpm/CloudSync.swift)、E00004 (HangulBiyori.swiftpm/Panels.swift)、E00013

### Evidence references

- E00001: `HangulBiyori.swiftpm/App.swift`
- E00002: `HangulBiyori.swiftpm/CloudSync.swift`
- E00004: `HangulBiyori.swiftpm/Panels.swift`
- E00005: `HangulBiyori.swiftpm/Paper.swift`
- E00006: `HangulBiyori.swiftpm/Progress.swift`
- E00007: `HangulBiyori.swiftpm/Recognition.swift`
- E00008: `HangulBiyori.swiftpm/Study.swift`
- E00009: `HangulBiyori.swiftpm/Resources/Books.json`
- E00013: Supplementary intent summarized in this document (implementation status stated above).
- E00014: Supplementary intent summarized in this document (implementation status stated above).
- E00015: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
