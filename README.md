# Unequal Burden and Unequal Access — analysis code

Code and documentation for:

> **Unequal Burden and Unequal Access: Socioeconomic Disparities in
> Tuberculosis Diagnosis and Out-of-Pocket Expenditures in South Africa and
> Lesotho.** *PLOS Global Public Health* (in revision; manuscript
> PGPH-D-25-03762R1). DOI: `<to be added on acceptance>`

This repository is linked from that article's Data Availability Statement.

**It contains no participant data and no participant identifiers.** Code,
documentation and derived results tables only.

---

## The study

A socioeconomic sub-study nested in the TB TRIAGE+ trial, conducted in South
Africa and Lesotho. It asks whether socioeconomic status is associated with
(i) how a person arrives at a tuberculosis diagnosis — through active case
finding or by presenting to care themselves — and (ii) whether they are
documented as linked to care afterwards; and it describes the out-of-pocket
costs TB-affected households carry.

Socioeconomic status is measured with the asset-based International Wealth
Index, cut into country-specific Low / Middle / High categories.

### Related publications

| | Reference |
|---|---|
| **This paper** | *PLOS Global Public Health*, in revision. DOI `<to be added on acceptance>` |
| **Parent trial** | *The Lancet Infectious Diseases* (2026). doi:[10.1016/S1473-3099(26)00222-7](https://doi.org/10.1016/S1473-3099(26)00222-7) |
| **Companion costing paper** | *PLOS Global Public Health* 2026;6(9):e0007341 |

---

## The data are not here

The analysis dataset (`SES_clean.dta`) and the raw trial exports are **not**
included, and are not publicly depositable. The trial's ethics approvals cover
sharing of individual participant data only on request and under a data
transfer agreement; the consent participants gave does not extend to open
publication of their records. The dataset is small, drawn from two defined
study sites, and carries household asset, income, HIV and TB variables
together, so it would be re-identifiable in the open.

**To request the data, follow the route set out in the Data Availability
Statement of the published article.**

Two further files are also absent, for the same reason:

- `exclusions_local.do` — the participant-level exclusions and corrections.
  Ships here as [`code/exclusions_local.do.template`](code/exclusions_local.do.template),
  with the same structure and placeholder identifiers. What it holds, in counts
  and reasons, is in [`docs/exclusions.md`](docs/exclusions.md).
- `TBTRIAGETrialv50_STATA_partII.do` — a variable-relabelling script belonging
  to the parent trial, which `01_cleaning.do` calls. It is not ours to
  redistribute.

---

## What is here

```
code/
  01_cleaning.do                 Stata   build the analysis dataset
  02_analysis.do                 Stata   descriptives + originally submitted models
  03_figures.R                   R       published figures
  04_final_models.py             Python  regression models in the revised paper
  exclusions_local.do.template   Stata   template for the file that is not shipped
docs/
  codebook.md                    every variable used in a model, table or figure
  derived_variables.md           the non-obvious derivations, in full
  exclusions.md                  exclusion counts and reasons, no identifiers
outputs/
  table2.csv                     revised Table 2
  table_s4.csv                   revised Supplementary Table S4 (South Africa)
  table_s5.csv                   revised Supplementary Table S5 (Lesotho)
```

---

## The pipeline is mixed-language, and split

This matters for anyone trying to reproduce a specific number, so it is worth
being plain about.

**The Stata scripts produced the cleaned dataset, Table 1 and the descriptive
supplementary tables. The Python script produced the regression
models reported in Table 2 and Supplementary Tables S4–S5 of the revised
manuscript.**

The regressions were originally fitted in Stata, in `02_analysis.do`. During
revision the specification changed, and the revised models were fitted in
Python instead. The two are **not** the same model:

| | `02_analysis.do` (as submitted) | `04_final_models.py` (revised) |
|---|---|---|
| Models | 5 | 2, plus a comparison run |
| Sample | whole analysis sample | restricted by study group |
| Country | not in the model | adjusted for |
| Outcomes | linkage, ACF TB+, PCF, on treatment, NCD | linkage, PCF |

So the Stata regression output in `02_analysis.do` does **not** reproduce the
revised Table 2, and is not meant to. It is kept because it is the record of
what was originally submitted. The revised numbers come from
`04_final_models.py` alone.

`04_final_models.py` re-implements the data preparation it needs — the Stata
missing-value semantics, the derived variables, and a Stata-equivalent
treatment of perfect prediction — directly from `01_cleaning.do` and
`02_analysis.do`. It reads `SES_clean.dta` and does not call Stata.

---

## Run order

Each script writes what the next one needs. `ROOT` is set at the top of each
file and is the only path you should have to change.

| Order | Script | Reads | Writes | Manuscript elements |
|---|---|---|---|---|
| 1 | `code/01_cleaning.do` | raw trial + PCF exports; `exclusions_local.do`; the parent-trial relabelling script | `Data/SES_clean_OG.dta`, `Data/SES_clean.dta` | — |
| 2 | `code/02_analysis.do` | `Data/SES_clean.dta` | console output; `intermediate/graph*_data_triage.csv` | Table 1, Supplementary Tables S1–S3 and S6–S10 |
| 3 | `code/03_figures.R` | `intermediate/graph*_data_triage.csv` | `Results/*.png` | Figures 2, 3, 4, S1, S2 |
| 4 | `code/04_final_models.py` | `Data/SES_clean.dta` | `outputs/table2.*`, `outputs/table_s4.csv`, `outputs/table_s5.csv`, `outputs/final_models_output.txt`, `outputs/final_models_results.json` | Table 2, Supplementary Tables S4, S5 |

Steps 3 and 4 are independent of each other; both need step 2 and step 1
respectively.

The files in `outputs/` are the ones step 4 produces. Running it against the
real dataset should overwrite them with identical content.

> **The `intermediate/` CSVs written by step 2 are participant-level.** They
> are written outside this repository on purpose. Do not commit or share them.

### Running step 4

```bash
pip install -r requirements.txt
python code/04_final_models.py
```

It looks for the dataset at `<repository root>/Data/SES_clean.dta`. If your
copy lives elsewhere:

```bash
TBTRIAGE_ROOT=/path/to/your/data/parent python code/04_final_models.py
```

where that directory contains `Data/SES_clean.dta`. The script exits with a
clear message if it cannot find the file.

---

## Software

| | Version |
|---|---|
| Stata | 18 |
| R | 4.4.1 |
| Python | 3.13 |

Python package versions are pinned in [`requirements.txt`](requirements.txt).

`01_cleaning.do` needs the user-written Stata command `dummieslab`
(`ssc install dummieslab`). `vl` is official in Stata 16 and later.

`03_figures.R` needs `ggplot2`, `ggalt`, `tidyr`, `dplyr`, `patchwork`,
`cowplot` and `DescTools`. Their versions are **not** pinned — see below.

---

## Known limitations of this code

Things a reader should know before trying to reuse or reproduce any of it.

1. **Step 1 cannot run as published.** `01_cleaning.do` calls
   `TBTRIAGETrialv50_STATA_partII.do`, which belongs to the parent trial and is
   not redistributable, and `exclusions_local.do`, which holds identifiers.
   Without both, and without the raw exports, the cleaning step cannot be
   executed from this repository. Steps 2–4 run given `SES_clean.dta`.

2. **R package versions are not pinned.** Only R 4.4.1 itself is recorded. The
   figures were not produced under `renv` or any other lockfile, so exact
   visual reproduction is not guaranteed.

3. **The currency conversion rate is hard-coded without a date.** A single
   rate, `0.05424`, converts ZAR and LSL to USD throughout. Neither the date
   nor the source is recorded in the code.

4. **Parametric and non-parametric tests are mixed across comparisons.**
   `02_analysis.do` uses one-way ANOVA (`oneway`, with Bonferroni) for some
   comparisons of skewed cost, burden and income data, and Kruskal–Wallis
   (`kwallis`) with rank-sum follow-ups for others — in places, both on the
   same outcome. Where the Methods describe a non-parametric test and the code
   runs `oneway`, the code has been left as it was run and flagged in place,
   **with two documented exceptions** — see "Differences from the submitted
   script" below. No other statistical choice has been changed.

5. **`travel_cat` has a latent gap, and is defined twice — neither affects any
   published number.** The categories leave travel times above 1 and below 2
   hours, and above 3 and below 5 hours, unassigned. In this dataset
   `travtimehrs` only ever takes the values 0.25, 0.5, 1, 2, 3, 5, 6, 7, 8, 9
   and 10, so **no participant falls in either gap**. A second definition
   later in `02_analysis.do` omits the `& travtimehrs != .` guard, which in
   Stata would code a missing travel time as "Long"; every participant in
   that block has a recorded travel time, so **no observation is affected**.
   Both are fragilities that would bite on re-collected data, not errors in
   the published results. See
   [`docs/derived_variables.md`](docs/derived_variables.md).

6. **Missing HIV status is recoded to negative**, not left missing, and the
   manuscript does not describe this. See
   [`docs/codebook.md`](docs/codebook.md).

7. **`d1oop` is zero-filled** for participants who reported seeking care but
   left every cost field blank. A zero cost may mean "spent nothing" or
   "reported nothing", and the two cannot be distinguished downstream. This
   propagates into `burden` and `che`.

8. **Supplementary table numbering differs between the code and the paper.**
   The section comments in `02_analysis.do` call the country-stratified
   regression tables `T S3` (South Africa) and `T S4` (Lesotho). The manuscript
   numbers them S4 and S5. The code comments have been annotated with the
   manuscript numbers; the section labels themselves are unchanged.

9. **Ten manual corrections to the wealth index have no recorded reason.**
   See [`docs/exclusions.md`](docs/exclusions.md) §6.

---

## Differences from the submitted script

`code/02_analysis.do` is the script as it was run for the submitted analysis,
with **two exceptions**, both in the comparison of relative financial burden by
diagnostic pathway:

```stata
* submitted version
oneway  burden pcf if d1oop > 0 & country == 1, bon
oneway  burden pcf if d1oop > 0 & country == 2, bon

* this repository
kwallis burden if d1oop > 0 & country == 1, by(pcf)
kwallis burden if d1oop > 0 & country == 2, by(pcf)
```

The submitted script used one-way ANOVA here, and the supplement reports the
resulting F statistics (F = 0.14, p = 0.71 for South Africa; F = 0.54, p = 0.48
for Lesotho). The Methods describe Kruskal–Wallis and Wilcoxon rank-sum tests
throughout, so these two calls have been brought into line with the Methods.

**No reported conclusion changes.** Under Kruskal–Wallis the same comparisons
give χ²(1) = 0.53, p = 0.465 (South Africa) and χ²(1) = 1.91, p = 0.167
(Lesotho). Both are non-significant, as the supplement states. Note that the
ACF group contains only 2 participants in each country, so neither test has
meaningful power.

Consequence for a reader: running this script reproduces the supplement's
*conclusion* for those two comparisons but **not the two F statistics printed
in the supplement text**, which came from the `oneway` calls above.

Every other statistical choice in the script is unchanged, including the
remaining `oneway` calls on burden across SES groups and on travel-time
categories.

---

## Reusing this code

Licensed under the MIT Licence — see [LICENSE](LICENSE). If you use it, please
cite the article; [CITATION.cff](CITATION.cff) has the metadata.

Nothing here should be read as a validated, general-purpose implementation of
the International Wealth Index or of catastrophic-cost measurement. It is the
analysis for one study, published so that the analysis can be checked.
