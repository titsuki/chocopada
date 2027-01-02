# New in 1.4.0:

+ Improvements:
    + Import the original themes.pack.json (1.0.0) to restore saved lesson progress, best scores and review items for テーマ別. Back up your data and update all devices before syncing. [0fc9423]
+ Removals:
    + テーマ別 is now optional. The app ships with 日常 (12 lessons, 120 questions). Finish any tests or review sessions that include テーマ別 before upgrading, as those sessions will end. [0fc9423]
+ Additions:
    + None.
+ Fixes:
    + None.

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.2.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.4.0

# New in 1.3.1:

+ Improvements:
    + The updated on-device handwriting model supports 610 Hangul syllables, up from 520. The 90 additions include 꽃, 읽 and 맑. [fbc5f33]
+ Removals:
    + None.
+ Additions:
    + None.
+ Fixes:
    + None.

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.2.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.3.1

# New in 1.3.0:

+ Improvements:
    + YouTube clips now have extra space above and below the video to help keep captions visible. Turn off 字幕余白 for more writing room. The app remembers your choice on this iPad. [5fb526d]
+ Removals:
    + None.
+ Additions:
    + Follow the blue section of the playback bar to hear the words you need to write. It turns green and shows 今ここ when the clip reaches those words, including during slow playback and repeats. [15b722b]
    + Workbook authors can keep the surrounding conversation and mark the target phrase with the optional `youtube.focus` field in schema 1.2.0. Existing workbooks still work. Update all devices before syncing or exporting workbooks with this field, since older apps drop it when saving. [939ae31]
+ Fixes:
    + None.

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.2.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.3.0

# New in 1.2.0:

+ Improvements:
    + None.
+ Removals:
    + None.
+ Additions:
    + Import a YouTube workbook and write the Korean you hear with Apple Pencil. Video exercises open in handwriting mode, and you can switch to the keyboard at any time. Try the three questions in the [Sobangcha workbook](https://github.com/titsuki/chocopada/blob/1.2.0/docs/youtube-lastnight.pack.json). [d9413d8]
    + Replay a clip, loop it or slow it down when the video supports it. If YouTube playback is unavailable, use the iPad’s Korean voice to hear the answer. [d9413d8]
    + YouTube workbooks use schema 1.1.0. Update all devices before syncing or re-exporting them. Older versions discard video IDs and timestamps when saving. Keep the original workbook file. [d9413d8]
+ Fixes:
    + None.

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.1.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.2.0

# New in 1.1.2:

+ Improvements:
    + The README now shows how to write consecutive syllables in a short demo. [d338a76] [cef338e]
+ Removals:
    + None.
+ Additions:
    + None.
+ Fixes:
    + If you edit a record and restart the app during a sync conflict, the app still waits for you to choose which copy to keep. Retrying a completed upload leaves matching records unchanged. [c3cd178]
    + Workbook exports now omit indentation when needed to fit the 4 MiB import limit. The app checks that it can read the same content back and warns you before deletion if it cannot create a reusable copy. [48100f5]

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.1.2

# New in 1.1.1:

+ Improvements:
    + None.
+ Removals:
    + None.
+ Additions:
    + None.
+ Fixes:
    + Settings now shows the installed app version at the top of the screen. [35cdb9b]

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.1.1

# New in 1.1.0:

+ Improvements:
    + Return to a draft, check your last answer or reopen your results from the home screen. You can also see today's question count, your streak and how many questions need review. [978cbf9]
+ Removals:
    + None.
+ Additions:
    + Try one question a day from your workbooks. You can resume it or check the answer later that day. Your regular lessons, tests and high scores stay intact. [978cbf9]
    + Hear the duck say the date and a short message in Korean. Tap the speech bubble to listen again or tap the duck for a different message. [978cbf9]
    + Add a voice pack in Settings by selecting the extracted folder containing `voice.json`. Your iPad reads any missing lines aloud. Voice packs stay on the device and use the new home voice schema 1.0.0. [664c276] [c5a2e1f]
+ Fixes:
    + The duck waits for startup to finish before speaking. Swift Playground's editor preview stays quiet during automatic playback so it won't talk over the running app. [309a66f] [fa8cd4f]

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.1.0

# New in 1.0.1:

+ Improvements:
    + If two conflicting records have the same update ID, you can compare counts of drafts, high scores and review items before choosing which record to keep. [f13c144]
+ Removals:
    + None.
+ Additions:
    + None.
+ Fixes:
    + If a bundled workbook needed by your saved record is missing, ChocoPada pauses saving and syncing to protect your progress. Once the workbook is available, retry loading from the recovery screen. [f13c144]
    + ChocoPada now checks that records with matching update IDs have the same content before marking them as synced. It also assigns a new ID when a bundled workbook update changes your progress. [f13c144]

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.0.1

# New in 1.0.0:

+ Improvements:
    + Reveal one character at a time and see word spacing as you write. Questions you answer with a hint stay on your review list. [87867c7] [4b846e4]
    + Keep lesson progress and high scores when a workbook update changes only titles or translations. [4cbe32c] [0988726]
+ Removals:
    + None.
+ Additions:
    + Practice Korean dictation on iPad with Apple Pencil or a keyboard. The two included workbooks cover 220 questions across 22 lessons. [963376d] [4cbe32c]
    + Import and export individual JSON workbooks. Let your iPad read each question aloud or play a clip from a lesson recording. [4cbe32c]
    + Back up your learning records to JSON or sync them through a folder you choose in iCloud Drive. [963376d] [42a71d6]
    + **Moving from an earlier build?** The new bundle ID gives ChocoPada separate storage. Export your records from the old app and keep it until you verify your progress and workbooks in ChocoPada. [898e686] [5cf37ec]
        + Update all devices before resuming sync. Older builds that require integer version numbers cannot read new backups. [966ff36]
        + Before you start studying, import the backup or reconnect your original iCloud Drive folder. [42a71d6] [5cf37ec]
+ Fixes:
    + If your records cannot be opened at startup, ChocoPada pauses saving and syncing. You can retry, recover a previous copy, or choose an external backup. [e86fd5b]
    + ChocoPada checks the file type and size each time it reads your records, even if a file at the same path has been replaced by a symbolic link. [edb08de]

## Compatibility

- Workbook schemas: 1.x.x (new workbooks: 1.0.0)
- Progress format: 2.0.0
- Legacy imports: workbook schema 1 (integer), progress versions 1 and 2 (integers)
- Minimum iPadOS: 17.0

https://github.com/titsuki/chocopada/tree/1.0.0
