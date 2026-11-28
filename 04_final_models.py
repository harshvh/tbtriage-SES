#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TB TRIAGE+  --  Socioeconomic analysis
04_final_models.py

Purpose : Fit the two logistic regression models reported in Table 2 of the
          revised manuscript, and the country-stratified versions reported in
          Supplementary Tables S4 and S5.

          Model 1  documented linkage to care (tbrecyn), ACF TB-positive
                   participants only (groupid == 1)
          Model 2  diagnosis through PCF (pcf), all TB-positive participants
                   (groupid in {1, 3})

          Both adjust for SES category, age, sex, education, previous TB,
          HIV status and country. A comparison run of Model 1 without the
          country term is reported alongside, to show the attenuation.

Inputs  : $ROOT/Data/SES_clean.dta   (restricted, written by 01_cleaning.do)

Outputs : $ROOT/outputs/final_models_output.txt     full console transcript
          $ROOT/outputs/table2.csv   / table2.md
          $ROOT/outputs/table_s4.csv / table_s5.csv / table_s4_s5.md
          $ROOT/outputs/final_models_results.json   machine-readable dump

Feeds   : Table 2, Supplementary Tables S4 and S5 of the revised manuscript.

Software: Python 3. See requirements.txt for pinned versions.

Scope   : this script does NOT reproduce Table 1, Table 3 or the other
          supplementary tables. Those come from 02_analysis.do.

AGGREGATE OUTPUT ONLY. Direct identifier columns are dropped from the data
frame immediately after loading, before any analysis, so this script cannot
emit a participant identifier. Nothing here modifies the source data.
"""
import os, sys, json
import numpy as np
import pandas as pd
import pyreadstat
import statsmodels.api as sm
from scipy import stats

# ---- Paths -------------------------------------------------------------------
# ROOT must point at the directory that holds Data/ (the restricted dataset).
# It defaults to the parent of code/, i.e. the repository root, so that running
#     python code/04_final_models.py
# from the repository root works once Data/SES_clean.dta is in place.
# Override with the TBTRIAGE_ROOT environment variable if your data lives
# somewhere else.
HERE   = os.path.dirname(os.path.abspath(__file__))
ROOT   = os.path.abspath(os.environ.get("TBTRIAGE_ROOT",
                                        os.path.join(HERE, os.pardir)))
DTA    = os.path.join(ROOT, "Data", "SES_clean.dta")
OUTDIR = os.path.join(ROOT, "outputs")
os.makedirs(OUTDIR, exist_ok=True)
OUTTXT = os.path.join(OUTDIR, "final_models_output.txt")

if not os.path.exists(DTA):
    sys.exit(
        f"Analysis dataset not found at:\n    {DTA}\n\n"
        "SES_clean.dta is not distributed with this repository. See the Data\n"
        "Availability Statement in the manuscript for how to request it, then\n"
        "either place it at <root>/Data/SES_clean.dta or set TBTRIAGE_ROOT to\n"
        "the directory that contains Data/."
    )

# Direct identifiers. Dropped from the data frame before any analysis runs.
FORBIDDEN = ("record_id", "subject_id", "subjectidman_1", "hhidscan",
             "hhidmanual_3")


class Tee:
    def __init__(self, path):
        self.f = open(path, "w", encoding="utf-8")
        self.stdout = sys.stdout
    def write(self, s):
        self.stdout.write(s); self.f.write(s)
    def flush(self):
        self.stdout.flush(); self.f.flush()
    def close(self):
        self.f.close()

TEE = Tee(OUTTXT)
sys.stdout = TEE


def sub(title):
    print(f"\n--- {title} ---")

# --------------------------------------------------------------------------- #
# Stata semantics
# --------------------------------------------------------------------------- #
# In Stata, missing (.) sorts ABOVE every number, so `x <= 1` is FALSE for
# missing but `x >= 5` and `x > 0` are TRUE for missing. pandas gives False for
# every comparison against NaN. The helpers below make the Stata behaviour
# explicit so it can never happen by accident.
def st_eq(s, v):   return (s == v) & s.notna()
def st_le(s, v):   return (s <= v) & s.notna()          # Stata: missing excluded
def st_lt(s, v):   return (s <  v) & s.notna()          # Stata: missing excluded
def st_ge(s, v):   return (s >= v) | s.isna()           # Stata: missing INCLUDED
def st_gt(s, v):   return (s >  v) | s.isna()           # Stata: missing INCLUDED
def st_inrange(s, lo, hi): return (s >= lo) & (s <= hi) & s.notna()

def st_div(num, den):
    """Stata division: x/0 and 0/0 are missing, not +/-inf or NaN-by-accident."""
    out = num / den.replace(0, np.nan)
    return out.replace([np.inf, -np.inf], np.nan)

def st_pctile(v, p):
    """
    Stata's `summarize, detail` percentile convention (inverse empirical CDF
    with averaging on exact ranks). numpy's default linear interpolation gives
    materially different IQRs at small n, so the published IQRs cannot be
    checked against np.percentile.
    """
    v = np.sort(np.asarray(v, dtype=float))
    n = len(v)
    if n == 0:
        return np.nan
    k = n * p / 100.0
    if abs(k - round(k)) < 1e-9 and 1 <= round(k) < n:
        return (v[int(round(k)) - 1] + v[int(round(k))]) / 2.0
    i = int(np.floor(k)) + 1
    return v[min(max(i, 1), n) - 1]



# --------------------------------------------------------------------------- #
# Load
# --------------------------------------------------------------------------- #
print("=" * 78)
print("TB TRIAGE+ SES sub-study - final models for the revised Table 2 and Tables S4/S5")
print("=" * 78)
print(f"pandas {pd.__version__} | numpy {np.__version__} | statsmodels {sm.__version__} "
      f"| scipy {stats.__name__.split('.')[0]} {__import__('scipy').__version__} "
      f"| pyreadstat {pyreadstat.__version__}")
print(f"Dataset : {os.path.relpath(DTA, ROOT)}")

df, meta = pyreadstat.read_dta(DTA)

# pyreadstat returns Stata byte/int columns that contain missings as object
# dtype holding Python ints. Comparisons on object dtype are unreliable, so
# every non-string column is coerced to float64 up front.
_coerced = []
cols = {}
for c in df.columns:
    s = df[c]
    if s.dtype == object and meta.readstat_variable_types.get(c) != "string":
        cols[c] = pd.to_numeric(s, errors="coerce"); _coerced.append(c)
    else:
        cols[c] = s
df = pd.DataFrame(cols)

# ---- Identifier guard ------------------------------------------------------
# Drop every direct identifier before anything else touches the data, so no
# downstream line of this script can print one even by accident.
_ids = [c for c in FORBIDDEN if c in df.columns]
df = df.drop(columns=_ids)
print(f"Guard   : dropped {len(_ids)} identifier column(s) before analysis")
print(f"Loaded  : {df.shape[0]} rows x {df.shape[1]} columns "
      f"({len(_coerced)} object->float coercions)")


# --------------------------------------------------------------------------- #
# Derive variables  (1. Analysis.do lines 14-49, 96)
# --------------------------------------------------------------------------- #
df["d1moop34"] = df["d1moop3_imag"] + df["d1moop4_lab"]

# groupid, AS CODED (Group 4 before Group 2) - Analysis.do L16-23
g = pd.Series(np.nan, index=df.index)
g[df["xpures"].isin([1, 2, 3, 4])] = 1                      # L17  Group 1 ACF TB+
g[g.isna() & st_eq(df["pcf"], 1)] = 3                       # L19  Group 3 PCF
g[g.isna() & st_eq(df["tbpos"], 0)] = 4                     # L21  Group 4 ACF TB-
G2CRIT = st_eq(df["susptbyn"], 1) | (st_eq(df["symp3_coughexpyn"], 2) &
                                     st_eq(df["d56tbtrtyn"], 1))
g[g.isna() & G2CRIT] = 2                                    # L23  Group 2 suspected
df["groupid"] = g

# groupid_alt - Group 2 evaluated BEFORE Group 4
ga = pd.Series(np.nan, index=df.index)
ga[df["xpures"].isin([1, 2, 3, 4])] = 1
ga[ga.isna() & st_eq(df["pcf"], 1)] = 3
ga[ga.isna() & G2CRIT] = 2
ga[ga.isna() & st_eq(df["tbpos"], 0)] = 4
df["groupid_alt"] = ga

# L28 zero-fill
ZEROFILL = st_eq(df["viscostseekcare"], 1) & df["d1oop"].isna()
N_ZEROFILL = int(ZEROFILL.sum())
df["d1oop_raw"] = df["d1oop"].copy()
df.loc[ZEROFILL, "d1oop"] = 0

df["income_baseline"] = df["hhinctot_der"] * 0.05424        # L29
df["income_followup"] = df["d56labinctot_der"] * 0.05424    # L30
df["income_change"]   = df["income_followup"] - df["income_baseline"]  # L31
df["burden"]          = st_div(df["d1oop"], df["hhinctot_der"]) * 100  # L32
df["burden_naive"]    = df["d1oop"] / df["hhinctot_der"] * 100         # for divergence block

tc = pd.Series(np.nan, index=df.index)                      # L33-36
tc[st_le(df["travtimehrs"], 1)] = 1
tc[st_inrange(df["travtimehrs"], 2, 3)] = 2
tc[(df["travtimehrs"] >= 5) & df["travtimehrs"].notna()] = 3   # L36 has explicit != . guard
df["travel_cat"] = tc

df["fincome"] = np.where(df["income_followup"].notna(), 1.0, 0.0)      # L39-40
df["d56supplcost_usd"] = df["d56supplcost"] * 0.05424
df["loan_usd"] = df["d56loan"] * 0.05424

che = pd.Series(np.nan, index=df.index)                     # L43-45
che[df["burden"].notna()] = 0
che[(df["burden"] >= 20) & df["burden"].notna()] = 1
df["che"] = che

df["age5"] = df["age"] / 5                                  # L96
df["country2"] = (df["country"] == 2).astype(float)         # LS vs SA indicator
df["ad1oop"] = df["d1oop"] * 0.05424                        # L385

COV   = ["age5", "female", "high_educ", "prevtbyn", "hiv_pos"]
ORDER = ["2.asset_index", "3.asset_index"] + COV
CNAME = {1: "South Africa", 2: "Lesotho"}


# --------------------------------------------------------------------------- #
# Model machinery
# --------------------------------------------------------------------------- #
def build(y, data, extra=None):
    """Listwise-complete design matrix, i.asset_index base=Low, 1.prevtbyn."""
    extra = extra or []
    d = data[["asset_index"] + COV + [y] + extra].copy()
    # `1.prevtbyn` = indicator for prevtbyn==1, base 0 (missing stays missing)
    d["prevtbyn"] = (d["prevtbyn"] == 1).astype(float).where(d["prevtbyn"].notna())
    d = d.dropna()
    X = pd.DataFrame(index=d.index)
    X["2.asset_index"] = (d["asset_index"] == 2).astype(float)
    X["3.asset_index"] = (d["asset_index"] == 3).astype(float)
    for v in COV + extra:
        X[v] = d[v].astype(float)
    return X, d[y].astype(float)


def separation_flags(X, y):
    """Complete / quasi-complete separation: a binary term with an empty cell."""
    out = []
    for c in X.columns:
        v = X[c]
        if not set(np.unique(v)) <= {0.0, 1.0}:
            a, b = v[y == 1], v[y == 0]
            if len(a) and len(b) and (a.min() > b.max() or b.min() > a.max()):
                out.append((c, "continuous: no overlap between outcome groups"))
            continue
        t = pd.crosstab(v, y).reindex(index=[0.0, 1.0], columns=[0.0, 1.0], fill_value=0)
        if (t.values == 0).any():
            lev = 1.0 if (t.loc[1.0] == 0).any() else 0.0
            outc = 1.0 if t.loc[lev, 0.0] == 0 else 0.0
            out.append((c, f"{c}{'!=0' if lev else '==0'} predicts "
                           f"{'success' if outc else 'failure'} perfectly "
                           f"(cells y0/y1 at x={int(lev)}: "
                           f"{int(t.loc[lev,0.0])}/{int(t.loc[lev,1.0])})"))
    return out


def stata_drop(X, y, order=None):
    """
    Emulate Stata `logit`: iteratively drop a perfectly-predicting regressor
    together with the observations it predicts, until none remain.
    Returns (X, y, dropped, notes).
    """
    order = order or list(X.columns)
    X, y = X.copy(), y.copy()
    dropped, notes = [], []
    while True:
        hit = None
        for c in [c for c in order if c in X.columns]:
            v = X[c]
            if not set(np.unique(v)) <= {0.0, 1.0}:
                continue
            for lev in (1.0, 0.0):
                m = (v == lev)
                if m.sum() and y[m].nunique() == 1:
                    hit = (c, lev, int(m.sum()), float(y[m].iloc[0])); break
            if hit: break
        if not hit:
            break
        c, lev, n, outc = hit
        notes.append(f"{c} {'!=0' if lev else '==0'} predicts "
                     f"{'success' if outc else 'failure'} perfectly; "
                     f"{c} dropped and {n} obs not used")
        dropped.append(c)
        keep = ~(X[c] == lev)
        X = X.loc[keep].drop(columns=[c]); y = y.loc[keep]
        for cc in list(X.columns):
            if X[cc].nunique() <= 1:
                X = X.drop(columns=[cc]); dropped.append(cc)
                notes.append(f"{cc} dropped (constant after observation removal)")
    return X, y, dropped, notes


def fit(X, y):
    try:
        return sm.Logit(y, sm.add_constant(X)).fit(disp=0, method="newton",
                                                   maxiter=500, tol=1e-10), None
    except Exception as e:
        return None, f"{type(e).__name__}: {e}"


def joint_ses(res, X):
    """testparm i.asset_index -> Wald chi2(2) with an explicit restriction matrix."""
    names = ["const"] + list(X.columns)
    terms = [t for t in ("2.asset_index", "3.asset_index") if t in names]
    if not terms:
        return None
    R = np.zeros((len(terms), len(names)))
    for i, t in enumerate(terms):
        R[i, names.index(t)] = 1
    w = res.wald_test(R, scalar=False)
    return (float(np.ravel(w.statistic)[0]), len(terms), float(np.ravel(w.pvalue)))


def report(label, y, data, extra=None, handle_separation=True, quiet=False):
    """Fit, detect separation, print ORs + joint SES test. Returns a dict."""
    extra = extra or []
    X, yy = build(y, data, extra)
    N0, EV0 = len(yy), int(yy.sum())
    flags = separation_flags(X, yy)

    if not quiet:
        sub(label)
        print(f"  estimation sample : N = {N0}, events = {EV0}, non-events = {N0-EV0}")

    res, err = fit(X, yy)
    dropped, notes, Nf, EVf = [], [], N0, EV0
    if flags and handle_separation:
        if not quiet:
            print("  *** SEPARATION DETECTED ***")
            for c, msg in flags:
                print(f"      {msg}")
        Xs, ys, dropped, notes = stata_drop(X, yy, ORDER + extra)
        Nf, EVf = len(ys), int(ys.sum())
        if not quiet:
            print("  Stata would report:")
            for n_ in notes:
                print(f"      note: {n_}")
            print(f"  after Stata-equivalent drops: N = {Nf}, events = {EVf}, "
                  f"omitted terms = {dropped or 'none'}")
        res, err = fit(Xs, ys)
        X = Xs

    if res is None:
        if not quiet:
            print(f"  UNVERIFIED - model could not be fitted ({err})")
        return dict(label=label, N=N0, events=EV0, res=None, dropped=dropped,
                    flags=flags, err=err)

    conv = res.mle_retvals.get("converged", True)
    big  = bool((np.abs(res.params) > 15).any() or (res.bse > 15).any())
    if not quiet:
        if not conv or big:
            print(f"  WARNING converged={conv}  max|beta|={np.abs(res.params).max():.2f}  "
                  f"max SE={res.bse.max():.3g}  -> estimates unreliable")
        p, ci = res.params, res.conf_int()
        print(f"    {'term':16s} {'OR':>10s}  {'[95% CI]':>24s}   {'p':>8s}")
        for t in ORDER + extra:
            if t in dropped or t not in res.params.index:
                print(f"    {t:16s} {'Omitted (perfect prediction)':>45s}")
            else:
                print(f"    {t:16s} {np.exp(p[t]):10.3f}  "
                      f"[{np.exp(ci.loc[t,0]):10.3f}, {np.exp(ci.loc[t,1]):10.3f}]   "
                      f"{res.pvalues[t]:8.4f}")
        j = joint_ses(res, X)
        if j:
            print(f"    joint SES (testparm i.asset_index): chi2({j[1]}) = {j[0]:.4f}, "
                  f"p = {j[2]:.4f}" + ("" if j[1] == 2 else "   <-- NOT 2 df: a SES term was omitted"))
        else:
            print("    joint SES: UNVERIFIED - both SES terms omitted")
    return dict(label=label, N=N0, events=EV0, Nfit=Nf, eventsfit=EVf,
                res=res, X=X, dropped=dropped, flags=flags, err=None,
                joint=joint_ses(res, X))


def ORstr(r, t):
    if r["res"] is None or t not in r["res"].params.index:
        return "Omitted"
    p, ci = r["res"].params, r["res"].conf_int()
    return f"{np.exp(p[t]):.2f} [{np.exp(ci.loc[t,0]):.2f}, {np.exp(ci.loc[t,1]):.2f}]"




def banner(t):
    print("\n" + "=" * 78); print(f"=== {t} ==="); print("=" * 78)


# --------------------------------------------------------------------------- #
# Final specifications
# --------------------------------------------------------------------------- #
BASE = ["2.asset_index", "3.asset_index", "age5", "female",
        "high_educ", "prevtbyn", "hiv_pos"]
COUNTRY = "country2"

LABEL = {
    "2.asset_index": "SES, Middle vs Low",
    "3.asset_index": "SES, High vs Low",
    "age5":          "Age, per 5 years",
    "female":        "Female vs male",
    "high_educ":     "Education ≥7 years vs <7 years",
    "prevtbyn":      "Previous TB vs none",
    "hiv_pos":       "HIV positive vs negative",
    COUNTRY:         "Country, Lesotho vs South Africa",
}

M1_SET = st_eq(df["groupid"], 1)                   # ACF TB-positive
M2_SET = df["groupid"].isin([1, 3])                # all TB-positive (ACF + PCF)

H1 = "Documented linkage to care (ACF TB-positive participants)"
H2 = "Diagnosis through PCF (TB-positive participants)"


def pfmt(p):
    if p is None:
        return "-"
    return "<0.001" if p < 0.001 else f"{p:.3f}"


def psig(p):
    if p is None:
        return "p = -"
    return "p < 0.001" if p < 0.001 else f"p = {p:.3f}"


def extract(r, terms, label, note):
    """Pull a complete, printable results table out of a report() dict."""
    out = {"label": label, "note": note,
           "N": r["N"], "events": r["events"],
           "Nfit": r.get("Nfit", r["N"]), "eventsfit": r.get("eventsfit", r["events"]),
           "rows": [], "joint": None, "warnings": []}

    res = r["res"]
    if r.get("flags"):
        for c, msg in r["flags"]:
            out["warnings"].append(f"SEPARATION: {msg}")
    if r.get("dropped"):
        out["warnings"].append(
            "Stata-equivalent drops applied; omitted term(s): "
            + ", ".join(dict.fromkeys(r["dropped"]))
            + f"; model fitted on N = {out['Nfit']}, events = {out['eventsfit']}")
    if res is None:
        out["warnings"].append(f"MODEL NOT ESTIMABLE - UNVERIFIED ({r.get('err')})")
        for t in terms:
            out["rows"].append({"term": t, "label": LABEL[t], "status": "not estimable",
                                "or": None, "lo": None, "hi": None, "p": None})
        return out

    if not res.mle_retvals.get("converged", True):
        out["warnings"].append("CONVERGENCE FAILURE - estimates unreliable")
    if bool((np.abs(res.params) > 15).any() or (res.bse > 15).any()):
        out["warnings"].append(
            f"Numerically extreme fit (max|beta| = {np.abs(res.params).max():.2f}, "
            f"max SE = {res.bse.max():.3g}) - estimates unreliable")

    pr, ci = res.params, res.conf_int()
    for t in terms:
        if t in r.get("dropped", []) or t not in pr.index:
            out["rows"].append({"term": t, "label": LABEL[t],
                                "status": "omitted (perfect prediction)",
                                "or": None, "lo": None, "hi": None, "p": None})
        else:
            out["rows"].append({"term": t, "label": LABEL[t], "status": "ok",
                                "or": float(np.exp(pr[t])),
                                "lo": float(np.exp(ci.loc[t, 0])),
                                "hi": float(np.exp(ci.loc[t, 1])),
                                "p": float(res.pvalues[t])})

    j = r.get("joint")
    if j:
        out["joint"] = {"chi2": j[0], "df": j[1], "p": j[2]}
        if j[1] != 2:
            out["warnings"].append(
                f"Joint SES test has {j[1]} df, not 2 - an SES term was omitted")
    else:
        out["warnings"].append("Joint SES test UNVERIFIED - both SES terms omitted")
    return out


def run(label, y, data, with_country, note):
    extra = [COUNTRY] if with_country else []
    print(f"\n### {label}")
    print(f"    {note}")
    r = report(label, y, data, extra=extra)
    rec = extract(r, BASE + extra, label, note)
    print(f"    observations in model      : {rec['Nfit']}")
    print(f"    participants with outcome  : {rec['eventsfit']}")
    if rec["joint"]:
        j = rec["joint"]
        print(f"    joint SES Wald chi2({j['df']}) = {j['chi2']:.4f}, p = {j['p']:.4f}")
    if rec["warnings"]:
        for w in rec["warnings"]:
            print(f"    WARNING: {w}")
    else:
        print("    no convergence or separation warning")
    return rec


R = {}

banner("PART A - FINAL MODELS")
print("""
Model 1  outcome tbrecyn (documented linkage to care), restricted to groupid == 1
         (ACF TB-positive participants)
Model 2  outcome pcf (diagnosis through PCF), restricted to groupid in (1, 3)
         (all TB-positive participants)
Covariates in both: i.asset_index (base = Low) + age5 + female + high_educ
         + prevtbyn + hiv_pos + country (Lesotho vs South Africa)
Estimator: logistic regression, maximum likelihood, Wald 95% CIs on the log-odds
         scale, exponentiated.  Listwise deletion on all model variables.
""")

R["model1"] = run("MODEL 1 - documented linkage to care (+ country)",
                  "tbrecyn", df[M1_SET], True,
                  "outcome tbrecyn | groupid == 1 | country IN the model")

R["model2"] = run("MODEL 2 - diagnosis through PCF (+ country)",
                  "pcf", df[M2_SET], True,
                  "outcome pcf | groupid in (1, 3) | country IN the model")

banner("COMPARISON RUN - MODEL 1 WITHOUT COUNTRY (for the attenuation statement)")
R["model1_nocountry"] = run("MODEL 1 COMPARISON - linkage, WITHOUT country",
                            "tbrecyn", df[M1_SET], False,
                            "outcome tbrecyn | groupid == 1 | country NOT in the model")

banner("COUNTRY-STRATIFIED MODELS (Tables S4 / S5)")
print("""
Fitted separately within each country.  The country term is NOT included: it is
constant within each stratum by construction and is not estimable there.  All
other covariates are unchanged.  Separation is handled by emulating Stata's
rule (drop the perfectly-predicting covariate AND the observations it predicts,
then iterate); any term so dropped is reported as "Omitted" and is
uninformative, not null.
""")
for ck, cn in ((1, "South Africa"), (2, "Lesotho")):
    R[f"m1_{ck}"] = run(f"MODEL 1 - documented linkage to care [{cn}]",
                        "tbrecyn", df[M1_SET & st_eq(df["country"], ck)], False,
                        f"outcome tbrecyn | groupid == 1 | country == {cn} | "
                        f"country term omitted by construction")
    R[f"m2_{ck}"] = run(f"MODEL 2 - diagnosis through PCF [{cn}]",
                        "pcf", df[M2_SET & st_eq(df["country"], ck)], False,
                        f"outcome pcf | groupid in (1, 3) | country == {cn} | "
                        f"country term omitted by construction")


# --------------------------------------------------------------------------- #
# Descriptive checks the manuscript quotes
# --------------------------------------------------------------------------- #
banner("DESCRIPTIVE FIGURES TO CONFIRM")
g1 = st_eq(df["groupid"], 1)
g3 = st_eq(df["groupid"], 3)
n_g1, n_g3 = int(g1.sum()), int(g3.sum())
link_nonmiss = int(df.loc[g1, "tbrecyn"].notna().sum())
link_yes = int(st_eq(df.loc[g1, "tbrecyn"], 1).sum())
tbpos = n_g1 + n_g3
DESC = {
    "group1_n": n_g1, "group3_n": n_g3, "tbpos_n": tbpos,
    "link_denom_nonmissing": link_nonmiss, "link_events": link_yes,
    "link_pct": 100.0 * link_yes / link_nonmiss if link_nonmiss else None,
    "pcf_pct": 100.0 * n_g3 / tbpos if tbpos else None,
}
print(f"  Group 1 (ACF TB-positive)                 : n = {n_g1}")
print(f"  Group 3 (PCF)                             : n = {n_g3}")
print(f"  TB-positive (Group 1 + Group 3)           : n = {tbpos}")
print(f"  tbrecyn non-missing within Group 1        : n = {link_nonmiss}")
print(f"  documented linkage within Group 1         : {link_yes}/{link_nonmiss} "
      f"= {DESC['link_pct']:.1f}%   (manuscript: 70.6% (77/109))")
print(f"  diagnosed through PCF among TB-positive   : {n_g3}/{tbpos} "
      f"= {DESC['pcf_pct']:.1f}%   (manuscript: 57.8% (149/258))")
R["_descriptives"] = DESC


# --------------------------------------------------------------------------- #
# PART B - tables
# --------------------------------------------------------------------------- #
def cell(row):
    if row["status"] != "ok":
        return "Omitted (perfect prediction)" if "omitted" in row["status"] else "Not estimable"
    return f"{row['or']:.2f} ({row['lo']:.2f}–{row['hi']:.2f}); {psig(row['p'])}"


def cell_csv(row):
    if row["status"] != "ok":
        return "Omitted (perfect prediction)" if "omitted" in row["status"] else "Not estimable"
    return f"{row['or']:.2f} ({row['lo']:.2f} to {row['hi']:.2f}); {psig(row['p'])}"


def table(recs, heads, terms):
    """recs/heads parallel lists -> (markdown rows, csv rows) sharing one term order."""
    md = [["Covariate"] + list(heads)]
    for t in terms:
        line = [LABEL[t]]
        for rec in recs:
            row = next((x for x in rec["rows"] if x["term"] == t), None)
            line.append("-" if row is None else cell(row))
        md.append(line)
    md.append(["Observations in model"] + [str(r["Nfit"]) for r in recs])
    md.append(["Participants with the outcome"] + [str(r["eventsfit"]) for r in recs])

    csv = [r[:] for r in md]
    for i, t in enumerate(terms, start=1):
        for j, rec in enumerate(recs, start=1):
            row = next((x for x in rec["rows"] if x["term"] == t), None)
            csv[i][j] = "-" if row is None else cell_csv(row)
    return md, csv


def write_md(path, title, grid, footnotes):
    w = [len(c) for c in grid[0]]
    for r in grid:
        for i, c in enumerate(r):
            w[i] = max(w[i], len(c))
    L = [f"## {title}", ""]
    L.append("| " + " | ".join(c.ljust(w[i]) for i, c in enumerate(grid[0])) + " |")
    L.append("|" + "|".join("-" * (w[i] + 2) for i in range(len(w))) + "|")
    for r in grid[1:]:
        L.append("| " + " | ".join(c.ljust(w[i]) for i, c in enumerate(r)) + " |")
    L += [""] + footnotes + [""]
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(L))
    return "\n".join(L)


def write_csv(path, grid):
    pd.DataFrame(grid[1:], columns=grid[0]).to_csv(path, index=False)


T2_FOOT = [
    "Logistic regression; odds ratios with 95% confidence intervals and Wald p-values. "
    "SES is the asset-based International Wealth Index category, Low as reference.",
    "",
    "Both models are adjusted for country, age, sex, HIV status, education and "
    "previous TB history.",
]

banner("PART B - TABLE 2 (REVISED)")
md2, csv2 = table([R["model1"], R["model2"]], [H1, H2], BASE + [COUNTRY])
txt = write_md(os.path.join(OUTDIR, "table2.md"), "Table 2 (revised)", md2, T2_FOOT)
write_csv(os.path.join(OUTDIR, "table2.csv"), csv2)
print(txt)

banner("PART B - TABLES S4 / S5 (REVISED, COUNTRY-STRATIFIED)")
S_FOOT_COMMON = (
    "Logistic regression fitted within this country only; the country term is "
    "omitted by construction. Odds ratios with 95% confidence intervals and Wald "
    "p-values. SES is the asset-based International Wealth Index category, Low as "
    "reference. Education is dichotomised at ≥7 years. \"Omitted (perfect "
    "prediction)\" marks a covariate that separation makes uninformative; it is not "
    "a null result."
)
sparts = []
for ck, cn, tno in ((1, "South Africa", "S4"), (2, "Lesotho", "S5")):
    mdS, csvS = table([R[f"m1_{ck}"], R[f"m2_{ck}"]], [H1, H2], BASE)
    foot = [S_FOOT_COMMON]
    wn = []
    for key, lab in ((f"m1_{ck}", "linkage"), (f"m2_{ck}", "PCF")):
        for w_ in R[key]["warnings"]:
            wn.append(f"{lab}: {w_}")
    if wn:
        foot += ["", "Model notes:"] + [f"- {x}" for x in wn]
    p = os.path.join(OUTDIR, f"table_{tno.lower()}_part.md")
    sparts.append(write_md(p, f"Table {tno} (revised) — {cn}", mdS, foot))
    os.remove(p)
    write_csv(os.path.join(OUTDIR, f"table_{tno.lower()}.csv"), csvS)

with open(os.path.join(OUTDIR, "table_s4_s5.md"), "w", encoding="utf-8") as fh:
    fh.write("\n\n".join(sparts))
print("\n\n".join(sparts))

with open(os.path.join(OUTDIR, "final_models_results.json"), "w", encoding="utf-8") as fh:
    json.dump(R, fh, indent=1, default=float)

banner("DONE")
print(f"written to outputs/: final_models_output.txt, table2.md/.csv, "
      f"table_s4_s5.md, table_s4.csv, table_s5.csv, "
      f"final_models_results.json")
sys.stdout = TEE.stdout
TEE.close()
