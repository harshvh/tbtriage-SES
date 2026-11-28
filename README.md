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

## Reusing this code

Licensed under the MIT Licence — see [LICENSE](LICENSE). If you use it, please
cite the article; [CITATION.cff](CITATION.cff) has the metadata.

Nothing here should be read as a validated, general-purpose implementation of
the International Wealth Index or of catastrophic-cost measurement. It is the
analysis for one study, published so that the analysis can be checked.
