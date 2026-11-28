# Exclusions and manual corrections

Counts and reasons only. **No participant identifiers appear in this file, or
anywhere else in this repository.**

Every exclusion and correction that is keyed to an individual participant has
been moved out of `code/01_cleaning.do` into `exclusions_local.do`, which is
not distributed. The repository ships
[`code/exclusions_local.do.template`](../code/exclusions_local.do.template),
which has the same structure with placeholder identifiers.

Where the code records no reason for an action, this file says so rather than
supplying one. Those cases are collected in [§6](#6-actions-with-no-recorded-reason).

---

## 1. Sample size chain

Verified against the two datasets the cleaning script saves, not just against
the comments in the code.

| Step | Participants | Source |
|---|---|---|
| Trial data appended to PCF data, collapsed to one row per participant | not recorded | — |
| Keep PCF participants and those eligible or assessed for the household questionnaire | not recorded | `keep if pcf == 1 \| hhqtneligyn == 1 \| hhqtneligyn == 2` |
| Drop excluded participants (§2) | **425** | verified: `SES_clean_OG.dta` has 425 rows |
| Drop one participant not in the full analysis set (§3) | 424 | — |
| Drop participants with no computable IWI (§4) | **417** | verified: `SES_clean.dta` has 417 rows |

`425 − 1 − 7 = 417` reconciles exactly. The two intermediate counts marked "not
recorded" cannot be recovered from the code alone; they need the raw trial
export, which is not available here.

---

## 2. Participants dropped as out of scope

**37 participants**, in two statements.

| Count | Identifier type | Stated reason |
|---|---|---|
| 29 | `record_id` | "additional TB negatives and Ultra participants and PCF records" |
| 1 | `subject_id` | same statement |
| 7 | `subjectidman_1` | PCF records, covered by the same comment |

The comment gives three reasons — additional TB-negatives, Xpert Ultra
participants, and PCF records — for 30 identifiers in one statement, and does
not say which participant falls under which reason. **The per-reason breakdown
is not recoverable from the code.** The separate 7 are all PCF manual subject
identifiers, so the PCF-record reason is the only one that fits them.

---

## 3. Participant dropped after the intermediate save

**1 participant.**

Stated reason: "Drop one person who should have been excluded from FAS" (the
full analysis set). Dropped after `SES_clean_OG.dta` is written, so the
intermediate file still contains them.

---

## 4. Participants with no computable IWI

**7 participants**, dropped by `drop if iwi==.`.

No comment accompanies the line. The count is exact: `SES_clean_OG.dta`
contains 7 rows with a missing `iwi`, and all 7 are gone from
`SES_clean.dta`.

Of those 7, **4 were set to missing by hand** (§5) and the remaining 3 had no
computable index from the formula itself.

Participants dropped here have no SES group and so could not have appeared in
any SES-stratified result.

---

## 5. Manual corrections to the IWI

**14 participants**, all in one block of `01_cleaning.do`, applied immediately
after the index is computed.

### 5a. Values recomputed by hand — 10 participants

A corrected `iwi` value is assigned directly. **No reason is recorded in the
code for any of the ten.** The most likely explanation, given the block they
sit in and the four cases below, is that an asset response was recoverable by
hand where the automatic formula failed, but the code does not say this.

### 5b. Values set to missing — 4 participants

| Count | Stated reason |
|---|---|
| 3 | "invalid as car is yes but expensive utensil is no" |
| 1 | "5 unknowns; no value can be computed" |

The three internally inconsistent cases report owning a car but not owning any
expensive utensil, which the IWI treats as contradictory. All four feed into
the 7 dropped in §4.

---

## 6. Actions with no recorded reason

Flagged for the author. These are corrections, not exclusions, but they change
analysed values and the code gives no justification for any of them.

| Where | What | Participants |
|---|---|---|
| IWI block | 10 index values overwritten by hand (§5a) | 10 |
| Day-56 loan variables | `d56loanpayno` set to 1 | 2 |
| Day-1 out-of-pocket | `d1moop1_day` changed from 1500 to 150 | value-keyed, not identifier-keyed |
| Day-56 follow-up | `d56tbfudur` changed from 40 to 4 | value-keyed, not identifier-keyed |

The last two are corrected by matching on the value rather than on a
participant, so they are not in `exclusions_local.do` and remain visible in
`code/01_cleaning.do`. Both look like decimal-point or digit-entry errors, but
the code does not say so.

---

## 7. A flag, not an exclusion

**18 participants** are flagged by the `unreach` variable: ACF TB-negative
participants who could not be reached for the household questionnaire. Stated
reason: "Compare TB neg that could not be reached with those that could."

Seventeen are identified by `record_id` and one by `subject_id`.

Nobody is dropped by this statement. `unreach` is created, saved into
`SES_clean.dta`, and then **never read again** by any script in this
repository — so the comparison it was built for does not appear in the
published analysis.

---

## 8. A recode, not an exclusion

**1 participant.** Their household questionnaire status is set to 97
(refused). Stated reason: "participant was going to answer the questionnaire
but refused the next day."

A second code comment, now removed because it carried identifiers, recorded
that **two** household questionnaires were missed in error: one realised only
later, and one where the participant was mistakenly treated as ineligible.
Those two are not recoded or dropped; they simply have no questionnaire data.

---

## 9. What is not an exclusion

For completeness, two filters that shape the sample but are conditions rather
than participant lists:

- `keep if pcf == 1 | hhqtneligyn == 1 | hhqtneligyn == 2` — restricts to PCF
  participants plus those eligible or assessed for the household questionnaire.
- `drop if iwi == .` — covered in §4.

Neither involves an identifier, and both remain in `code/01_cleaning.do`.
