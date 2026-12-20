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
