<!-- speckit-memory:start -->
# Design Review Index

These reviews describe design intent. Verify implementation and approval separately.

## E00052

- Summary: Japanese-speaking learners listen to Korean, write or type answers and resume on another iPad. This review covers tag `1.0.0` (`ac2caac`, build 1), including 22 bundled lessons, 220 questions, added workbooks and saved handwriting.
- Decision: DD-001 One snapshot for resume, export and optional sync
- Decision: DD-002 Per-letter ink and whole-answer text
- Decision: DD-003 Stable references and versioned workbooks
- Decision: DD-004 Compare revisions and choose a whole record
- Finding: Protect existing work first. Decide whether an incomplete catalog may ever replace the last complete record. Suggested owners and priorities follow.

## E00063

- Summary: A learner can recover a whole record from a verified local copy or an external file after a failed launch.
- Decision: DD-001 Preserve the last usable record
- Decision: DD-002 Pause and compare again
- Decision: DD-003 Validate the whole export
- Finding: Protect both sides before reporting recovery. The following owners are proposed.

## E00075

- Summary: The original DR-001 and DR-002 regressions pass. A separate high-impact case remains. In DR-006 an edit before the first comparison erased the only complete draft in a simulated folder.
- Decision: DD-001 Whole-record sync
- Decision: DD-002 Replacement and export
- Decision: DD-003 Input and daily state
- Decision: DD-004 Audio sources
- Finding: Prioritize DR-006. Severity for DR-001 and DR-002 records the original impact. Documented means the scoped fix was verified in controlled tests. Owners are proposed roles. This review grants no approval.

### Evidence references

- E00052: Supplementary intent summarized in this document (implementation status stated above).
- E00063: Supplementary intent summarized in this document (implementation status stated above).
- E00075: Supplementary intent summarized in this document (implementation status stated above).
<!-- speckit-memory:end -->
