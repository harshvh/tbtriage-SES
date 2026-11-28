# Codebook

Every variable used in a published model, table or figure of the TB TRIAGE+
socioeconomic analysis. Entries are derived from the code in `code/`, not from
the manuscript text; where the two disagree, the disagreement is stated.

The analysis dataset (`SES_clean.dta`) is not distributed. See the Data
Availability Statement in the manuscript.

Three kinds of variable appear here:

- **Source** — comes from the REDCap export as-is.
- **REDCap-derived** — a `_der` variable computed inside the trial database,
  upstream of this repository. The derivation is not in this code.
- **Derived here** — built by `01_cleaning.do` or `02_analysis.do`.

Missing-value handling follows Stata conventions throughout. Note in particular
that in Stata a missing value compares as **greater than** any number, so
`x >= 5` is true for missing. This matters in two places, both flagged below.

---

## Socioeconomic status

### `iwi`
- **Type** — continuous, roughly 0–100
- **Kind** — derived here (`01_cleaning.do`)
- **Derivation** — International Wealth Index. A fixed-weight linear score over
  asset ownership (television, refrigerator, telephone, car, bicycle, cheap and
  expensive utensils), electricity, water source, toilet type, floor material
  and number of sleeping rooms, with intercept 25.00447. The weights are the
  published IWI weights and are hard-coded in the script. Full construction in
  [derived_variables.md](derived_variables.md).
- **Corrections** — 14 participants had their computed value overridden by
  hand: 10 recomputed, 4 set to missing. See [exclusions.md](exclusions.md).
- **Missing** — participants with no computable `iwi` are dropped from the
  analysis dataset entirely.
- **Feeds** — `asset_index`; mean IWI per SES group in Table 1 and
  Supplementary Tables S1 and S2.

### `asset_index`
- **Type** — categorical, 3 levels
- **Kind** — derived here (`01_cleaning.do`)
- **Coding** — `1` Low (reference), `2` Middle, `3` High
- **Derivation** — `iwi` cut at fixed, country-specific thresholds:

  | Country | Low | Middle | High |
  |---|---|---|---|
  | South Africa | `iwi <= 58.1` | `58.1 < iwi <= 73.9` | `iwi > 73.9` |
  | Lesotho | `iwi <= 30.6` | `30.6 < iwi <= 46.9` | `iwi > 46.9` |

  The boundaries are contiguous: there is no gap and no overlap. Thresholds are
  Global Data Lab estimates for each country, not sample tertiles. An earlier
  block in the original script assigned sample tertiles with `xtile` and was
  overwritten; it has been removed from `01_cleaning.do`. See
  [derived_variables.md](derived_variables.md).
- **Companion variables** — `asset_index_sa` and `asset_index_ls` hold the same
  categories restricted to one country, and are used for the country-stratified
  rows of Table 1.
- **Feeds** — Table 1, Table 2 (as `i.asset_index`), Supplementary Tables
  S1–S10, Figures 2, 3, 4 and S1.

---

## Study group and diagnostic pathway

### `groupid`
- **Type** — categorical, 4 levels
- **Kind** — derived here (`02_analysis.do`)
- **Coding** — `1` ACF TB+, `2` ACF suspected TB, `3` PCF TB+, `4` ACF TB−
- **Derivation** — assigned in a fixed order, each step conditional on
  `groupid` still being missing:
  1. `1` if `xpures` is 1, 2, 3 or 4 (any Xpert Ultra positive, trace included)
  2. `3` if still missing and `pcf == 1`
  3. `4` if still missing and `tbpos == 0`
  4. `2` if still missing and (`susptbyn == 1` or (`symp3_coughexpyn == 2` and
     `d56tbtrtyn == 1`))

  **The order is load-bearing.** Group 2 takes only what the first three rules
  leave behind, so reordering the statements changes the groups.
- **Feeds** — the sample restrictions for both final models; group rows of
  Table 1 and Supplementary Tables S1 and S2.

### `pcf`
- **Type** — binary
- **Kind** — source, adjusted here
- **Coding** — `0` ACF (active case finding), `1` PCF (passive case finding)
- **Derivation** — carried in from the PCF dataset that is appended to the
  trial data. `01_cleaning.do` then forces `pcf = 0` for anyone with
  `tbpos == 1`, so an ACF-identified TB-positive participant is never counted
  as PCF.
- **Note** — in Model 2 the estimation sample is `groupid in {1, 3}`, where
  group 1 has `pcf == 0` and group 3 has `pcf == 1`. The model is therefore
  predicting which of those two groups a TB-positive participant falls into.
- **Feeds** — outcome of Model 2 (Table 2, Supplementary Tables S4 and S5);
  Supplementary Table S3; Figures S1 and S2.

### `tbrecyn`
- **Type** — binary
- **Kind** — source, recoded here
- **Coding** — `0` no, `1` yes
- **Definition** — a documented TB record was found at a health facility at the
  day-56 follow-up. This is the manuscript's *documented linkage to care*.
- **Recoding** — `2` becomes `0`; `97` and `98` (refused, unknown) become
  missing.
- **Feeds** — outcome of Model 1 (Table 2, Supplementary Tables S4 and S5);
  linkage rows of Table 1 and Supplementary Table S1.

---

## Model covariates

### `age5`
- **Type** — continuous
- **Kind** — derived here (`02_analysis.do`, and in `04_final_models.py`)
- **Derivation** — `age / 5`. Age in years, taken from `agescr_der` and filled
  from `agefinal` where the screening value is missing.
- **Interpretation** — the odds ratio is per five years of age.
- **Feeds** — Table 2, Supplementary Tables S4 and S5.

### `female`
- **Type** — binary
- **Kind** — derived here (`01_cleaning.do`)
- **Coding** — `1` Female, `0` Male. `sex == 1` becomes 1; `sex` 2 or 3 becomes 0.
- **Feeds** — Table 1, Table 2, Supplementary Tables S1–S5.

### `high_educ`
- **Type** — binary
- **Kind** — derived here (`01_cleaning.do`)
- **Coding** — `1` if `educ` is 3 or 4; `0` if `educ` is 1 or 2
- **Definition** — the Stata variable label reads "More than 6 years of
  education", i.e. **at least 7 years**. The revised manuscript and
  supplement render this as `≥7 years`.
- **Feeds** — Table 1, Table 2, Supplementary Tables S1–S5.

### `hiv_pos`
- **Type** — binary
- **Kind** — derived here (`01_cleaning.do`)
- **Coding** — `1` if `hivstatus_current` is 1 or 2; `0` if 3 or 4
- **Missing** — **recoded to `0`.** Near the end of `01_cleaning.do`,
  `replace hiv_pos = 0 if hiv_pos == .` assigns everyone of unknown status to
  HIV-negative. This keeps them in every model that adjusts for HIV. It is an
  imputation, and the manuscript does not describe it.
- **Feeds** — Table 1, Table 2, Supplementary Tables S1–S5.

### `prevtbyn`
- **Type** — binary
- **Kind** — source, recoded here
- **Coding** — `0` no, `1` yes
- **Recoding** — `2` becomes `0`; `3` (refused, which this item codes as 3
  rather than the usual 97) becomes missing; `97` and `98` become missing.
- **Note** — entered in the Stata models as `1.prevtbyn`, and as a plain binary
  in `04_final_models.py`. The two are equivalent for a 0/1 variable.
- **Feeds** — Table 1, Table 2, Supplementary Tables S1–S5.

### `country`
- **Type** — binary
- **Kind** — source
- **Coding** — `1` South Africa, `2` Lesotho
- **Note** — `04_final_models.py` enters it as `country2`, an indicator for
  Lesotho versus South Africa, so the odds ratio reads Lesotho vs South Africa.
  The Stata models in `02_analysis.do` do **not** adjust for country; they
  stratify by it instead.
- **Feeds** — Table 2 (as a covariate, revised analysis only); the stratum
  definition for Supplementary Tables S4 and S5.

---

## Comorbidity

### `ncd_any`
- **Type** — binary
- **Kind** — derived here (`01_cleaning.do`)
- **Coding** — `1` if any of `ncd1_diabyn`, `ncd2_hyptenyn` or `ncd3_hdyn`
  equals 1; `0` if all three equal 0; missing otherwise
- **Scope** — diabetes, hypertension and heart disease only. No other
  non-communicable disease contributes, despite the name.
- **Feeds** — Table 1, Supplementary Tables S1 and S2. It was the outcome of
  Model 5 in the originally submitted Table 2; that column is removed from the
  revised Table 2.

---

## Economic variables

### `d1oop`
- **Type** — continuous, local currency (ZAR or LSL, which are at parity)
- **Kind** — derived here (`01_cleaning.do`)
- **Derivation** — the sum of ten components, seven medical and three
  non-medical, for the most recent TB-related facility visit at day 1:
  medication for the day, consultation, imaging, laboratory, other, TB
  medication, other medication; plus travel, food and other.
- **Missing** — the sum is a plain addition, so if any single component is
  missing the total is missing. `02_analysis.do` then sets `d1oop = 0` for
  anyone who reported seeking care (`viscostseekcare == 1`) but whose total
  came out missing. See [derived_variables.md](derived_variables.md).
- **Feeds** — `burden`, `che`; Figure 2; Supplementary Tables S3, S6 and S7
  and Figure S1.

### `hhinctot_der`
- **Type** — continuous, local currency per month
- **Kind** — **REDCap-derived.** Total household income, computed inside the
  trial database. No script in this repository creates it; `01_cleaning.do`
  and `02_analysis.do` only read it.
- **Caution** — `01_cleaning.do` separately rebuilds household income as
  `hhinc_new`, by summing the nine income components plus other income and
  taking the larger of that and `hhlabinctot`. `hhinc_new` is **not** what the
  published analysis uses. `burden` and every income figure use
  `hhinctot_der`.
- **Feeds** — `burden`, `income_baseline`, `equiv_income`;
  Figures 4 and S2; Supplementary Tables S8 and S9.

### `burden`
- **Type** — continuous, percent
- **Kind** — derived here (`02_analysis.do`)
- **Derivation** — `d1oop / hhinctot_der * 100`. Day-1 out-of-pocket cost as a
  share of monthly household income.
- **Missing** — missing wherever either input is missing. Because `d1oop` has
  been zero-filled for care-seekers, a zero burden may mean "spent nothing" or
  "reported nothing".
- **Feeds** — the catastrophic expenditure proportion reported in the
  Abstract, Results and Discussion; Supplementary Tables S7 and S11.

### `che`
- **Type** — binary
- **Kind** — derived here (`02_analysis.do`)
- **Coding** — `1` if `burden >= 20`, `0` if `burden` is non-missing and below
  20, missing if `burden` is missing
- **Definition** — catastrophic health expenditure, defined here as costs of
  **at least** 20% of monthly household income. The threshold is inclusive.
- **Note** — this is a short-term, single-visit descriptive measure against
  *monthly* income. It is not the WHO end-TB catastrophic-cost indicator, which
  is defined against *annual* household income. The manuscript keeps both and
  distinguishes them in the Methods.
- **Feeds** — the catastrophic expenditure proportion reported in the Abstract,
  Results and Discussion.

### `travel_cat`
- **Type** — categorical, 3 levels
- **Kind** — derived here (`02_analysis.do`)
- **Coding** — `1` Short, `2` Moderate, `3` Long
- **Derivation** — from `travtimehrs`: `1` if `<= 1`; `2` if within [2, 3];
  `3` if `>= 5`.
- **Gap** — the categories are **not exhaustive**. A travel time above 1 and
  below 2 hours, or above 3 and below 5 hours, matches no rule and stays
  missing. See [derived_variables.md](derived_variables.md).
- **Second definition** — `travel_cat` is defined a second time inside a
  `preserve` block later in `02_analysis.do`, without the `& travtimehrs != .`
  guard used the first time. In Stata missing compares as larger than any
  number, so in that second block a **missing travel time is coded "Long"**.
  The two definitions are not equivalent. Both are left as they were run.
- **Feeds** — the geographic access analyses in Supplementary Table S7.

---

## Variables used for sample definition

### `tbpos`, `tbpos_acf`, `tbpos_all`
Three different TB case definitions, all derived in `01_cleaning.do` from the
Xpert Ultra result `xpures` and the PCF flag. They are not interchangeable;
see [derived_variables.md](derived_variables.md) for what each one counts.

### `unreach`
- **Type** — binary
- **Kind** — derived here (`01_cleaning.do`), via `exclusions_local.do`
- **Coding** — `1` ACF TB-negative participant who could not be reached for the
  household questionnaire; `0` reached but ineligible
- **Status** — created and saved into `SES_clean.dta`, but **never read again**
  by any script in this repository.
