# Derived variables

The derivations a reader would otherwise have to reverse-engineer from the
code. Everything here is read off `code/01_cleaning.do` and
`code/02_analysis.do`; nothing is inferred from the manuscript.

For level coding and which table each variable feeds, see
[codebook.md](codebook.md).

---

## 1. The International Wealth Index (`iwi`)

### Construction

`iwi` is a fixed-weight linear score. The weights are not estimated from this
sample; they are the published IWI weights, hard-coded in `01_cleaning.do`:

```
iwi = 25.00447
    + 8.612657 * television         + 8.429076 * refrigerator
    + 7.127699 * telephone          + 4.651382 * car
    + 1.846860 * bicycle            + 4.118394 * cheap utensils
    + 6.507283 * expensive utensils + 8.056664 * electricity
    - 6.306477 * unprotected water  - 2.302023 * public water
    + 7.952443 * piped water
    - 7.558471 * earth floor        + 1.227531 * cement floor
    + 6.107428 * parquet floor
    - 7.439841 * pit latrine        - 1.090393 * shared toilet
    + 8.140637 * private flush toilet
    - 3.699681 * 0-1 sleeping rooms + 0.384050 * 2 sleeping rooms
    + 3.445009 * 3+ sleeping rooms
```

Three of the inputs are themselves composites built just above the formula:

- **cheap utensils** — 1 if any of `pos1`–`pos4` or `pos16` is owned; 0 if
  `pos1`–`pos4` are all 0. Note the asymmetry: `pos16` can set the indicator to
  1 but is not consulted when setting it to 0, so a participant who owns only
  `pos16` is 1, while a participant who owns none of `pos1`–`pos4` and has
  `pos16` missing is 0.
- **expensive utensils** — 1 if any of `pos8`, `pos9`, `pos11`–`pos14` is
  owned; 0 if all six are 0.
- **sleeping rooms** — three mutually exclusive indicators from `ws1_bedr`:
  0 or 1 rooms, exactly 2, and 3 or more.

Water, toilet and floor categories are expanded from the categorical survey
items into indicator variables by `dummieslab`, then lower-cased.

### One classification judgement

```stata
replace unprotected = 1 if ws7_wsourceot == "Jojo tank"
```

A Jojo tank (a rainwater storage tank) is classified as an **unprotected**
water source, which carries the −6.31 weight. The original script marks this
with a question mark in the comment, so it was an open question at the time of
writing and was resolved this way. It has been left as it was run.

### Manual corrections

Fourteen participants had their computed `iwi` overridden by hand: ten
recomputed from their asset responses, four set to missing as internally
inconsistent or incomputable. These are keyed to participant identifiers and so
live in `exclusions_local.do`, which is not distributed. Counts and reasons are
in [exclusions.md](exclusions.md).

### Participants with no IWI

`drop if iwi==.` removes anyone with no computable index. They have no SES
group and so could not appear in any SES-stratified result.

---

## 2. SES categories (`asset_index`) — and the tertile block that was removed

This is the single most important thing to understand about the pipeline,
because the original script computes the SES groups **twice** and only the
second computation survives.

### What the original script did first

Around line 250 of the original `1. SES_cleaning.do`:

```stata
xtile asset_index_sa = iwi if country == 1, nq(3)
xtile asset_index_ls = iwi if country == 2, nq(3)
...
gen asset_index = asset_index_ls if country == 2
replace asset_index = asset_index_sa if country == 1
```

These are **sample tertiles**: each country's participants split into equal
thirds by their own IWI distribution.

### What overwrites it

Near the end of the same script:

```stata
drop asset_index asset_index_sa asset_index_ls
```

and the three variables are rebuilt from fixed cut-offs:

| Country | Low | Middle | High |
|---|---|---|---|
| South Africa | `iwi <= 58.1` | `iwi > 58.1 & iwi <= 73.9` | `iwi > 73.9` |
| Lesotho | `iwi <= 30.6` | `iwi > 30.6 & iwi <= 46.9` | `iwi > 46.9` |

These are external Global Data Lab estimates for each country, not properties
of this sample. The boundaries are contiguous, with no gap and no overlap: a
participant exactly at 73.9 is Middle, and anything above it is High.

**The `xtile` results therefore never reached any published number.** The block
has been removed from `code/01_cleaning.do` and replaced with a comment saying
so. This is the only code deleted from any script in this repository.

### A note on how this is reported

The supplement originally described the South African high group as `≥80.0` and
the Lesotho high group as `≥50.0`. Neither matches the code, which cuts at
`>73.9` and `>46.9`. The revised supplement reports the cut-offs as the code
applies them.

---

## 3. Study groups (`groupid`)

Assigned in `02_analysis.do` in four steps. Each step after the first is
conditional on `groupid` still being missing, so **an earlier rule wins**:

```stata
gen groupid = .
replace groupid = 1 if inlist(xpures, 1, 2, 3, 4)
replace groupid = 3 if missing(groupid) & pcf == 1
replace groupid = 4 if missing(groupid) & tbpos == 0
replace groupid = 2 if missing(groupid) & (susptbyn == 1 | (symp3_coughexpyn == 2 & d56tbtrtyn == 1))
```

| Value | Label | Who |
|---|---|---|
| 1 | ACF TB+ | Any Xpert Ultra positive found by active case finding, **trace results included** |
| 3 | PCF TB+ | Presented to care themselves, and was not already claimed by group 1 |
| 4 | ACF TB− | Xpert Ultra negative |
| 2 | ACF suspected TB | Whatever is left that meets the symptom or treatment criteria |

Two consequences worth stating plainly:

- Group 1 uses `xpures in {1,2,3,4}`, which **includes trace** results. This is
  a wider definition than `tbpos`, which excludes trace unless the participant
  was on TB treatment at day 56. The group variable and the case-definition
  variables do not agree, by design.
- Group 2 is residual. It is defined last and takes only what the first three
  rules leave behind. Reordering the four statements would change the groups.

### Where the groups are used

- **Model 1** (documented linkage to care) is fitted on `groupid == 1` only.
  Linkage is undefined for anyone who was not found by active case finding.
- **Model 2** (diagnosis through PCF) is fitted on `groupid in {1, 3}`, i.e.
  all TB-positive participants. Within that sample, group 1 has `pcf == 0` and
  group 3 has `pcf == 1`, so the model is predicting which of the two
  pathways a TB-positive participant arrived through.

The Stata models in `02_analysis.do` apply **neither** restriction: they are
fitted on the whole analysis sample. That is the main reason the revised Table 2
differs from the originally submitted one.

---

## 4. The `d1oop` zero-fill

`d1oop` is the sum of ten out-of-pocket components for the most recent
TB-related facility visit at day 1 (seven medical, three non-medical). It is a
plain sum, so **a single missing component makes the whole total missing**.

`02_analysis.do` then does this:

```stata
replace d1oop = 0 if viscostseekcare == 1 & d1oop == .
```

A participant who said they sought care but left every cost field blank is
treated as having spent **zero**, not as missing.

This is an assumption, not an observation, and it propagates:

- into `burden`, which is `d1oop / hhinctot_der * 100`
- into `che`, which thresholds `burden`
- into the mean out-of-pocket figures in Supplementary Table S6 and Figure 2

A zero in any of those may mean "reported spending nothing" or "reported
nothing". The two cannot be distinguished downstream.

---

## 5. Catastrophic expenditure (`che`)

```stata
gen che = .
replace che = 0 if burden != .
replace che = 1 if burden >= 20 & burden != .
```

`che` is `burden >= 20`: costs **at or above** 20% of monthly household income.
The threshold is inclusive, so a participant at exactly 20% is a case.

Two cautions:

- This is a **short-term, single-visit** measure against **monthly** income. It
  is not the WHO end-TB catastrophic-cost indicator, which is defined against
  annual household income and over a whole treatment episode. The manuscript
  keeps both and separates them in the Methods; they are not comparable.
- `burden` inherits the zero-fill above, so `che == 0` includes participants who
  reported no cost data at all.

---

## 6. Travel time categories (`travel_cat`)

```stata
gen travel_cat = .
replace travel_cat = 1 if travtimehrs <= 1
replace travel_cat = 2 if inrange(travtimehrs, 2, 3)
replace travel_cat = 3 if travtimehrs >= 5 & travtimehrs != .
```

| Level | Label | Rule |
|---|---|---|
| 1 | Short | `travtimehrs <= 1` |
| 2 | Moderate | `2 <= travtimehrs <= 3` |
| 3 | Long | `travtimehrs >= 5` |

**The categories are not exhaustive.** Two ranges match no rule and stay
missing:

- above 1 hour and below 2 hours
- above 3 hours and below 5 hours

Anyone in those ranges would be silently dropped from every `travel_cat`
analysis. **Checked against the analysis dataset: nobody is.** `travtimehrs`
takes only the values 0.25, 0.5, 1, 2, 3, 5, 6, 7, 8, 9 and 10 across the 90
participants for whom it is recorded, so neither gap contains an observation.
The gap is a fragility that would bite if travel time were ever re-collected
at finer resolution, not an error in the published results. The code has been
left as it was run.

The supplement describes the categories as short (≤1 hour), moderate (1–3
hours) and long (>3 hours), which is not what the code computes — the code
uses [2, 3] for moderate and ≥5 for long. Because no observed value falls
between 1 and 2 or between 3 and 5, the two rules assign every participant
to the same category, so the description is accurate about the result even
though it does not match the code.

### A second, non-identical definition

`travel_cat` is defined again inside a `preserve` block later in
`02_analysis.do`, for the "interplay of income and OOP" analyses. That version
omits the guard:

```stata
replace travel_cat = 3 if travtimehrs >= 5      /* note: no "& travtimehrs != ." */
```

In Stata, missing compares as **greater than** any number, so in the second
block a participant with a missing travel time would be coded **"Long"**,
while in the first block they are left missing. The two definitions are not
equivalent in general.

**Checked against the analysis dataset: no observation is affected.** That
block first runs `keep if !missing(burden)`, leaving 81 participants, and all
81 have a recorded travel time. The two definitions therefore produce
identical categories here (55 short, 14 moderate, 12 long), and all four tests
in the block give identical results either way. Both are left exactly as they
were run.

---

## 7. The three TB case definitions

`01_cleaning.do` builds three TB-positive variables. They are **not**
interchangeable, and the difference is trace results.

`trace` is `xpures == 4`, an Xpert Ultra trace-positive result.

### `tbpos` — ACF only, trace excluded unless treated

```stata
gen tbpos = 1 if xpures == 1 | xpures == 2 | xpures == 3
replace tbpos = 0 if tbpos == .
replace tbpos = . if xpures == 4 | pcf == 1
...
replace tbpos = 1 if trace == 1 & tbrectbtyn == 1
```

Starts as "Ultra positive, not trace". Trace participants and all PCF
participants are then set to **missing**, not to zero. A trace participant is
pulled back in as positive only if they were on TB treatment at day 56
(16 participants, by the comment in the script). Finally `tbpos` is set missing
wherever `tbneg` is missing, which restricts it to participants with day-1 data.

### `tbpos_acf` — ACF only, trace counted as positive

```stata
gen tbpos_acf = 1 if xpures == 1 | xpures == 2 | xpures == 3 | xpures == 4
replace tbpos_acf = 0 if tbpos_acf == .
```

Trace is positive unconditionally. Everyone else, PCF participants included,
is 0 — so this variable asks "was this participant found TB-positive by active
case finding", and a PCF-diagnosed case correctly answers no.

### `tbpos_all` — anyone with TB, by either pathway

```stata
gen tbpos_all = 1 if xpures == 1 | xpures == 2 | xpures == 3 | xpures == 4 | pcf == 1
replace tbpos_all = 0 if tbpos_all == .
```

Trace positive, plus every PCF participant. This is the denominator for the
out-of-pocket analyses in Supplementary Table S3.

### Which to use

| Question | Variable |
|---|---|
| Did ACF find TB in this participant? | `tbpos_acf` |
| Does this participant have TB, by any route? | `tbpos_all` |
| Confirmed ACF TB, trace treated conservatively | `tbpos` |
| Which diagnostic pathway, among TB-positives? | `groupid` |

The final models use `groupid`, not these three, for sample restriction.

---

## 8. Other derivations worth knowing

### Household income: two versions, one used

`01_cleaning.do` rebuilds household income as `hhinc_new` by summing the nine
income components plus other income, then raising it to `hhlabinctot` where the
sum falls short. **`hhinc_new` is not used in the published analysis.** Every
income figure, and `burden`, uses `hhinctot_der`, the REDCap-derived total.

### HIV status: missing becomes negative

```stata
replace hiv_pos = 0 if hiv_pos == .
```

Participants of unknown HIV status are assigned to HIV-negative rather than
left missing. This keeps them in every model that adjusts for HIV, and it
inflates the negative group. The manuscript reports HIV as a binary covariate
and does not describe this step.

### Opportunity cost of time

```stata
gen cost_time = labinc/(8*20)
replace cost_time = 27.58 if country == 1 & cost_time == . & d1curr != .   // SA minimum wage
replace cost_time = 10.45 if country == 2 & cost_time == . & d1curr != .   // LS minimum wage
gen opp_cost = (travtimehrs + vistimehrs) * cost_time
```

Hourly wage from reported labour income over a 160-hour month, falling back to
the national minimum wage. `opp_cost` and `total_cost` are computed but do not
appear in the revised manuscript's main results.

### Two single-value data corrections

```stata
replace d1moop1_day = 150 if d1moop1_day == 1500
replace d56tbfudur  = 4   if d56tbfudur  == 40
```

Two presumed data-entry errors, corrected by value rather than by participant.
No reason is recorded in the code for either.

### Currency conversion

A single rate, `0.05424`, converts ZAR and LSL to USD throughout
`02_analysis.do` and `03_figures.R`. The rate is hard-coded; its date and
source are not recorded in the code.
