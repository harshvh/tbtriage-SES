********************************************************************************
*  TB TRIAGE+  --  Socioeconomic analysis
*  02_analysis.do
*
*  Purpose : All descriptive results and the originally submitted regression
*            models. Derives the analysis-stage variables (groupid, burden,
*            che, travel_cat, age5) and exports the participant-level extracts
*            that 03_figures.R plots.
*
*  Inputs  : $DATA/SES_clean.dta   (restricted, written by 01_cleaning.do)
*
*  Outputs : Stata console output for Table 1, Table 3 and Tables S1-S10
*            $INTERMEDIATE/graph*_data_triage.csv   RESTRICTED, participant-level
*
*  Feeds   : Table 1, Table 3, Supplementary Tables S1-S10, and the data behind
*            Figures 2, 3 and S1, S2.
*
*            It does NOT produce the regression numbers in the revised Table 2
*            or revised Tables S4-S5. Those come from 04_final_models.py, which
*            fits a different specification. See README.md.
*
*  Software: Stata 18.
*
*  WARNING: the graph*_data_triage.csv files written by this script are
*  participant-level. They are written to $INTERMEDIATE, outside this
*  repository, and must not be committed or shared.
********************************************************************************

clear
version 18
set more off

* ---- Paths ------------------------------------------------------------------
* ROOT is the only path you need to set. It must point at the directory that
* contains Data/ (the restricted dataset).
global ROOT         "."
global DATA         "$ROOT/Data"
global RESULTS      "$ROOT/Results"
* Participant-level extracts for the figures. Restricted: keep out of the repo.
global INTERMEDIATE "$ROOT/intermediate"
capture mkdir "$INTERMEDIATE"
use "$DATA/SES_clean.dta", clear

gen d1moop34 = d1moop3_imag+d1moop4_lab

* ---- Study groups ----------------------------------------------------------
* ORDER MATTERS. Each assignment below is conditional on groupid still being
* missing, so an earlier rule wins. Group 1 is claimed first, then PCF, then
* TB-negative, and "suspected TB" takes only what is left. Reordering these
* four lines changes the groups. See docs/derived_variables.md.
gen groupid = .
replace groupid = 1 if inlist(xpures, 1, 2, 3, 4)              
// Group 1: Xpert Ultra positive
replace groupid = 3 if missing(groupid) & pcf == 1            
 // Group 3: PCF
replace groupid = 4 if missing(groupid) & tbpos == 0           
// Group 4: TB-negative
replace groupid = 2 if missing(groupid) & (susptbyn == 1 | (symp3_coughexpyn == 2 & d56tbtrtyn == 1))  // Group 2: Suspected TB

label define group_lbl 1 "ACF TB+" 2 "ACF sus TB" 3 "PCF TB+" 4 "ACF TB-"
label values groupid group_lbl

* NOTE: participants who reported seeking care but left every out-of-pocket
* component blank are treated as having spent zero, not as missing. This
* zero-fill enters burden and che below. It is an assumption, not an
* observation. See docs/derived_variables.md.
replace d1oop=0 if viscostseekcare==1 & d1oop==.
gen income_baseline = hhinctot_der * 0.05424
gen income_followup = d56labinctot_der * 0.05424
gen income_change = income_followup-income_baseline
gen burden = d1oop/hhinctot_der*100	
* NOTE: these categories are NOT exhaustive. Travel times above 1 and below 2
* hours, and above 3 and below 5 hours, match no category and stay missing.
* The gap is in the original analysis and has been left as it is.
gen travel_cat = .
replace travel_cat = 1 if travtimehrs <= 1
replace travel_cat = 2 if inrange(travtimehrs, 2, 3)
replace travel_cat = 3 if travtimehrs >= 5 & travtimehrs != .
label define travel_lab 1 "Short" 2 "Moderate" 3 "Long"
label values travel_cat travel_lab
gen fincome = 0
replace fincome = 1 if income_followup!=.
gen d56supplcost_usd = d56supplcost*0.05424
gen loan_usd = d56loan*0.05424
gen che = .
replace che=0 if burden!=.
replace che=1 if burden>=20 & burden!=.
* NOTE: che is burden >= 20%, i.e. at or above the threshold, not above it.

**** INCOME SKEWED POST-LOG AS WELL:
gen log_income_followup = log(income_followup + 1)
gen log_income_baseline = log(income_baseline + 1)

ranksum income_baseline, by(tbpos)
kwallis income_baseline, by(groupid)


**************************************************
*	T1
**************************************************
* SA
tab asset_index if country==1
summ iwi if country==1
bys asset_index: summ iwi if country==1
tab female asset_index if country==1, col m
summarize age if country==1, detail
bys asset_index: summarize age if country==1, d
tab educ asset_index if country==1, col m
tab empl asset_index_sa if country==1, col m
tab ncd_any asset_index if country==1, col m 
* ncd_any is hypertension diab or heart disease only
tab hiv_pos asset_index if country==1, col m
tab groupid asset_index  if country==1, col m
tab tbpos_all asset_index if country==1
tab tbrecyn asset_index if country==1 & groupid==1, col m
tab tbrectbtyn asset_index if country==1 & groupid==1, col 

* LS
tab asset_index if country==2
summ iwi if country==2
bys asset_index: summ iwi if country==2
tab female asset_index if country==2, col m
summarize age if country==2, detail
bys asset_index: summarize age if country==2, d
tab educ asset_index if country==2, col m
tab empl asset_index_sa if country==2, col m
tab ncd_any asset_index if country==2, col m 
* ncd_any is hypertension diab or heart disease only
tab hiv_pos asset_index if country==2, col m
tab groupid asset_index  if country==2, col m
tab tbpos_all asset_index if country==2
tab tbrecyn asset_index if country==2 & groupid==1, col m
tab tbrectbtyn asset_index if country==2 & groupid==1, col 


**************************************************
*	T2
**************************************************
* ---- Table 2 as originally submitted ---------------------------------------
* SUPERSEDED. These five models are fitted on the whole analysis sample, with
* no country term and no restriction by study group. The revised manuscript
* reports two models only, restricted by groupid and adjusted for country;
* those are fitted in 04_final_models.py. Kept here as the record of what was
* originally submitted.
gen age5 = age / 5
* Model 1: TB record found
logit tbrecyn i.asset_index age5 female high_educ 1.prevtbyn hiv_pos, or
testparm i.asset_index
* Model 2: TB positive via ACF
logit tbpos_acf i.asset_index age5 female high_educ 1.prevtbyn hiv_pos, or
testparm i.asset_index
* Model 3: TB positive via PCF
logit pcf i.asset_index age5 female high_educ 1.prevtbyn hiv_pos, or
testparm i.asset_index
* Model 4: On TB treatment
logit tbrectbtyn i.asset_index age5 female high_educ 1.prevtbyn hiv_pos, or
testparm i.asset_index
* Model 5: NCD presence
logit ncd_any i.asset_index age5 female high_educ 1.prevtbyn hiv_pos, or
testparm i.asset_index


**************************************************
*	T3 OOP deets
**************************************************
*SA
tab viscostseekcare if tbpos_all==1 & country==1
bys viscostseekcare: summ iwi if tbpos_all==1 &  country==1
tab female viscostseekcare if tbpos_all==1 & country==1, col m
bys viscostseekcare: summarize age if tbpos_all==1 & country==1,d
tab educ viscostseekcare if tbpos_all==1 & country==1, col m
tab empl viscostseekcare if tbpos_all==1 & country==1, col m
tab ncd_any viscostseekcare if tbpos_all==1 & country==1, col m
tab hiv_pos viscostseekcare if tbpos_all==1 & country==1, col m
tab groupid viscostseekcare if tbpos_all==1 & country==1, col m

*LS
tab viscostseekcare if tbpos_all==1 & country==2
bys viscostseekcare: summ iwi if tbpos_all==1 &  country==2
tab female viscostseekcare if tbpos_all==1 & country==2, col m
bys viscostseekcare: summarize age if tbpos_all==1 & country==2,d
tab educ viscostseekcare if tbpos_all==1 & country==2, col m
tab empl viscostseekcare if tbpos_all==1 & country==2, col m
tab ncd_any viscostseekcare if tbpos_all==1 & country==2, col m
tab hiv_pos viscostseekcare if tbpos_all==1 & country==2, col m
tab groupid viscostseekcare if tbpos_all==1 & country==2, col m


* FINAL FIGS MADE IN R
**************************************************
*	F1 -  OOP D1
**************************************************
tab viscostseekcare asset_index if country==1
tab viscostseekcare asset_index if country==2

* Export data to R
preserve
	keep d1moop* d1nmoop* asset_index* country
	export delimited using "$INTERMEDIATE/graph1_data_triage.csv", replace
restore


**************************************************
*	F2 - OOP D56
**************************************************
preserve
	keep d56tbfucost* d56oop asset_index* country
	export delimited using "$INTERMEDIATE/graph2_data_triage.csv", replace
restore


**************************************************
*	F3 - HH INCOME
**************************************************
preserve
	keep if !missing(hhinctot_der) & !missing(d56labinctot_der)
	* record_id removed from this extract: 03_figures.R never uses it, and
	* exporting it would put a direct identifier in a CSV.
	keep income_baseline income_followup country tbpos asset_index*
	export delimited using "$INTERMEDIATE/graph3_data_triage.csv", replace
restore


**************************************************
*	HH INCOME ANALYSES
**************************************************
** WELFARE PAYMENTS 
tab hhinc_3 country if hhinc_3!=0
bys asset_index: summ hhinc_3 if country==1 & hhinc_3!=0,d
bys asset_index: summ hhinc_3 if country==2 & hhinc_3!=0,d

* Proportion of OOP on income
summ burden if pcf==0 & country==1 & d1oop>0,d
summ burden if pcf==1 & country==1 & d1oop>0,d
summ burden if pcf==0 & country==2 & d1oop>0,d
summ burden if pcf==1 & country==2 & d1oop>0,d

** FOLLOWUP INCOMES AND CHANGES
* Single t-test for change in incomes
ttest income_change = 0 if asset_index == 1 & country==1
ttest income_change = 0 if asset_index == 2 & country==1
ttest income_change = 0 if asset_index == 3 & country==1
ttest income_change = 0 if asset_index == 1 & country==2
ttest income_change = 0 if asset_index == 2 & country==2
ttest income_change = 0 if asset_index == 3 & country==2

* Income distribution (median, IQR)
bys country: summ income_baseline,d
bys country: summ income_followup,d

* Incomes among perceived financial loss
tab d56hhfinstat,m

* Income change by sex
ttest income_change = 0 if female == 0 & country==1
ttest income_change = 0 if female == 1 & country==1
ttest income_change = 0 if female == 0 & country==2
ttest income_change = 0 if female == 1 & country==2

**************************************************
*	ECONOMIC BURDEN + OTHER ANALYSES
**************************************************
** CHE
* NOTE ON TEST CHOICE: -oneway- is a one-way ANOVA, a parametric test on
* skewed cost and burden data. Elsewhere this script uses -kwallis- and
* -ranksum- on the same kind of outcome. Both appear in the submitted
* analysis. Every -oneway- call in this script has been left exactly as it
* was run, with the two documented exceptions below. See README.md.
oneway burden asset_index if d1oop > 0 & country == 1, bon
oneway burden asset_index if d1oop > 0 & country == 2, bon

bys asset_index: summ burden if d1oop > 0 & country==1,d
bys asset_index: summ burden if d1oop > 0 & country==2,d

* CHANGED FROM THE SUBMITTED SCRIPT ------------------------------------------
* These two comparisons were run as -oneway- (one-way ANOVA) in the version
* used for the submitted analysis, and the supplement reports their F
* statistics: F = 0.14, p = 0.71 (South Africa) and F = 0.54, p = 0.48
* (Lesotho). The Methods describe Kruskal-Wallis and Wilcoxon rank-sum
* throughout, so they are run as Kruskal-Wallis here.
*
* Neither conclusion changes. South Africa: chi2(1) = 0.53, p = 0.465.
* Lesotho: chi2(1) = 1.91, p = 0.167. Both non-significant, as reported.
*
* Note that the ACF group has n = 2 in both countries, so neither test has
* meaningful power either way. See README.md.
kwallis burden if d1oop > 0 & country == 1, by(pcf)
kwallis burden if d1oop > 0 & country == 2, by(pcf)

** GEOGRPAHIC ACCESS
oneway d1oop travel_cat if country == 1, bonferroni
oneway burden travel_cat if country == 1, bonferroni
oneway income_baseline travel_cat if country == 1, bonferroni

oneway d1oop travel_cat if country == 2, bonferroni
oneway burden travel_cat if country == 2, bonferroni
oneway income_baseline travel_cat if country == 2, bonferroni

** SUPPLEMENTS
tab d56supplyn country if fincome==1, col
summ d56supplcost_usd if  d56supplyn==1,d

** BORROWING
bys country: tab d56loanyn asset_index
summ loan_usd,d

**************************************************
*	Socioeconomic impact
**************************************************
* HH income differences by PCF
ttest hhinctot_der, by(pcf)
preserve
	label define pcf_lbl 0 "ACF" 1 "PCF"
	label values pcf pcf_lbl
		gen ahhinctot_der = hhinctot_der*0.05424
		gen include = ahhinctot_der <= 597

	graph box ahhinctot_der if include==1, over(pcf) ///
		ytitle("Household income ($)") ///
		title("Household income distribution by TB diagnosis pathway")

restore

* HH income differences by TB
ttest hhinctot_der, by(tbpos)
preserve
	*label define tbpos 0 "ACF" 1 "PCF"
	*label values pcf pcf_lbl
		gen ahhinctot_der = hhinctot_der*0.05424
		gen include = ahhinctot_der <= 597

	graph box ahhinctot_der if include==1, over(tbpos) ///
		ytitle("Household income ($)") ///
		title("Household income distribution by TB diagnosis pathway")

restore	
	
	
* Interplay of income and OOP
preserve
	keep d1oop hhinctot_der asset_index* country pcf unemployed travtimehrs hh18orover d56labinctot_der
	gen burden = d1oop/hhinctot_der*100
	keep if !missing(burden) 
	
	gen travel_cat = .
replace travel_cat = 1 if travtimehrs <= 1
replace travel_cat = 2 if inrange(travtimehrs, 2, 3)
replace travel_cat = 3 if travtimehrs >= 5
* NOTE: this second travel_cat block omits the "& travtimehrs != ." guard used
* at the top of the script. In Stata missing compares as larger than any
* number, so a missing travel time is coded "Long" here but left missing
* there. The two blocks are therefore not identical. Left as it was run.
label define travel_lab 1 "Short" 2 "Moderate" 3 "Long"
label values travel_cat travel_lab

oneway d1oop travel_cat if d1oop>0, bon
oneway burden travel_cat if d1oop>0, bon

oneway hhinctot_der travel_cat, bon
oneway d56labinctot_der travel_cat, bon

restore








**************************************************
*	SUPPLEMENT
**************************************************

**************************************************
*	T S1
**************************************************
* Overall descriptives
tab asset_index
summ iwi 
bys asset_index: summ iwi
tab female asset_index, col m
summarize age, detail
bys asset_index: summarize age, d
tab educ asset_index, col m
tab empl asset_index, col m
* ncd_any is hypertension diab or heart disease only
tab ncd_any asset_index, col m 
tab hiv_pos asset_index, col m
tab groupid asset_index, col m
tab tbpos_all asset_index
tab tbrecyn asset_index if groupid!=4, col m
tab tbrectbtyn asset_index if groupid!=4, col m


**************************************************
*	T S2
**************************************************
* Overall descriptives
tab groupid
bys groupid: summ iwi
tab female groupid, col m
bys groupid: summarize age, d
tab educ groupid, col m
tab empl groupid, col m
tab ncd_any groupid, col
tab hiv_pos groupid, col


**************************************************
*	T S3  -- numbered Supplementary Table S4 in the manuscript (South Africa)
**************************************************
* Country-wise (SA)
tab tbrecyn if country==1
tab tbpos_acf if country==1
tab pcf if country==1
tab tbrectbtyn if country==1
tab ncd_any if country==1

logit tbrecyn i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==1,or
testparm i.asset_index
logit tbpos_acf i.asset_index age5 female  high_educ  1.prevtbyn hiv_pos if country==1,or 
testparm i.asset_index
logit pcf i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==1,or  
testparm i.asset_index
logit tbrectbtyn i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==1,or 
testparm i.asset_index
logit ncd_any i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==1,or 
testparm i.asset_index


**************************************************
*	T S4  -- numbered Supplementary Table S5 in the manuscript (Lesotho)
**************************************************
* Country-wise (LS)
tab tbrecyn if country==2
tab tbpos_acf if country==2
tab pcf if country==2
tab tbrectbtyn if country==2
tab ncd_any if country==2

logit tbrecyn i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==2,or
testparm i.asset_index
logit tbpos_acf i.asset_index age5 female  high_educ  1.prevtbyn hiv_pos if country==2,or 
testparm i.asset_index
logit pcf i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==2,or  
testparm i.asset_index
logit tbrectbtyn i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==2,or 
testparm i.asset_index
logit ncd_any i.asset_index age5 female high_educ  1.prevtbyn hiv_pos if country==2,or 
testparm i.asset_index


**************************************************
*	T S6 Mean OOP expenditure among...
**************************************************
gen ad1oop = d1oop*0.05424



**************************************************
*	T S7 Mean OOP expenditure differences...
**************************************************
oneway ad1oop asset_index if country == 1, bonferroni
oneway ad1oop asset_index if country == 2, bonferroni
oneway ad1oop pcf if country == 1, bonferroni
oneway ad1oop pcf if country == 2, bonferroni

**SA OOP
* Kruskal–Wallis test
kwallis ad1oop if country==1 & d1oop > 0, by(asset_index)
* ranksum test
ranksum ad1oop if country==1 & d1oop > 0 & inlist(asset_index, 1, 2), by(asset_index)
scalar p1 = r(p_exact)
ranksum ad1oop if country==1 & d1oop > 0 & inlist(asset_index, 1, 3), by(asset_index)
scalar p2 = r(p_exact)
ranksum ad1oop if country==1 & d1oop > 0 & inlist(asset_index, 2, 3), by(asset_index)
scalar p3 = r(p_exact)
scalar adjp1 = min(p1*3, 1)
scalar adjp2 = min(p2*3, 1)
scalar adjp3 = min(p3*3, 1)
di "Low vs Middle: unadjusted p = " p1 ", Bonferroni-adjusted p = " adjp1
di "Low vs High:   unadjusted p = " p2 ", Bonferroni-adjusted p = " adjp2
di "Middle vs High: unadjusted p = " p3 ", Bonferroni-adjusted p = " adjp3

**LS OOP
* Kruskal–Wallis test
kwallis ad1oop if country==2 & d1oop > 0, by(asset_index)
* ranksum test
ranksum ad1oop if country==2 & d1oop > 0 & inlist(asset_index, 1, 2), by(asset_index)
scalar p1 = r(p_exact)
ranksum ad1oop if country==2 & d1oop > 0 & inlist(asset_index, 1, 3), by(asset_index)
scalar p2 = r(p_exact)
ranksum ad1oop if country==2 & d1oop > 0 & inlist(asset_index, 2, 3), by(asset_index)
scalar p3 = r(p_exact)
scalar adjp1 = min(p1*3, 1)
scalar adjp2 = min(p2*3, 1)
scalar adjp3 = min(p3*3, 1)
di "Low vs Middle: unadjusted p = " p1 ", Bonferroni-adjusted p = " adjp1
di "Low vs High:   unadjusted p = " p2 ", Bonferroni-adjusted p = " adjp2
di "Middle vs High: unadjusted p = " p3 ", Bonferroni-adjusted p = " adjp3

**SA PCF
ranksum ad1oop if country==1 & d1oop > 0, by(pcf)
ranksum ad1oop if country==2 & d1oop > 0, by(pcf)


**************************************************
*	T S8 INCOME DATA PROVIDED AMONG ACF
**************************************************
*SA
tab fincome if country==1
bys fincome: summ iwi if country==1
tab female fincome if country==1, col m
bys fincome: summarize age if country==1,d
tab educ fincome if country==1, col m
tab empl fincome if country==1, col m
tab ncd_any fincome if country==1, col m
tab hiv_pos fincome if country==1, col m

*LS
tab fincome if country==2
bys fincome: summ iwi if country==2
tab female fincome if country==2, col m
bys fincome: summarize age if country==2,d
tab educ fincome if country==2, col m
tab empl fincome if country==2, col m
tab ncd_any fincome if country==2, col m
tab hiv_pos fincome if country==2, col m


**************************************************
*	T S9 DIFF IN BASELINE INCOMES
**************************************************
** BASELINE INCOMES
* Kruskal–Wallis test
kwallis income_baseline if country==1, by(asset_index)
* ranksum test
ranksum income_baseline if country==1 & inlist(asset_index, 1, 2), by(asset_index)
scalar p1 = r(p_exact)
ranksum income_baseline if country==1 & inlist(asset_index, 1, 3), by(asset_index)
scalar p2 = r(p_exact)
ranksum income_baseline if country==1 & inlist(asset_index, 2, 3), by(asset_index)
scalar p3 = r(p_exact)
scalar adjp1 = min(p1*3, 1)
scalar adjp2 = min(p2*3, 1)
scalar adjp3 = min(p3*3, 1)
di "Low vs Middle: unadjusted p = " p1 ", Bonferroni-adjusted p = " adjp1
di "Low vs High:   unadjusted p = " p2 ", Bonferroni-adjusted p = " adjp2
di "Middle vs High: unadjusted p = " p3 ", Bonferroni-adjusted p = " adjp3

**LS OOP
* Kruskal–Wallis test
kwallis income_baseline if country==2, by(asset_index)
* ranksum test
ranksum income_baseline if country==2 & inlist(asset_index, 1, 2), by(asset_index)
scalar p1 = r(p_exact)
ranksum income_baseline if country==2 & inlist(asset_index, 1, 3), by(asset_index)
scalar p2 = r(p_exact)
ranksum income_baseline if country==2 & inlist(asset_index, 2, 3), by(asset_index)
scalar p3 = r(p_exact)
scalar adjp1 = min(p1*3, 1)
scalar adjp2 = min(p2*3, 1)
scalar adjp3 = min(p3*3, 1)
di "Low vs Middle: unadjusted p = " p1 ", Bonferroni-adjusted p = " adjp1
di "Low vs High:   unadjusted p = " p2 ", Bonferroni-adjusted p = " adjp2
di "Middle vs High: unadjusted p = " p3 ", Bonferroni-adjusted p = " adjp3

* By sex
ranksum income_baseline if country == 1, by(female)
ranksum income_baseline if country == 2, by(female)

* By diagnostic pathway (ACF vs PCF)
ranksum income_baseline if country == 1, by(pcf)
ranksum income_baseline if country == 2, by(pcf)

* By TB positivity (within ACF group)
ranksum income_baseline if country == 1, by(tbpos_acf)
ranksum income_baseline if country == 2, by(tbpos_acf)

*oneway income_baseline asset_index if country == 1, bonferroni
*oneway income_baseline asset_index if country == 2, bonferroni
*oneway income_baseline female if country == 1, bonferroni
*oneway income_baseline female if country == 2, bonferroni
*oneway income_baseline pcf if country == 1, bonferroni
*oneway income_baseline pcf if country == 2, bonferroni
*oneway income_baseline tbpos_acf if country == 1, bonferroni
*oneway income_baseline tbpos_acf if country == 2, bonferroni

**************************************************
*	T S10 PERCIEVED INCOME LOSS
**************************************************
tab d56hhfinstat if country

tabulate travel_cat asset_index if country==1, exact
tabulate travel_cat asset_index if country==2, exact
tabulate travel_cat visprov if country==1, exact
tabulate travel_cat visprov if country==2, exact


**************************************************
*	F S1
**************************************************
* Export data to R
preserve
	keep d1moop* d1nmoop* pcf country
	export delimited using "$INTERMEDIATE/graphS1_data_triage.csv", replace
restore


**************************************************
*	F S2
**************************************************
* Export data to R
preserve
	keep if !missing(pcf)
	* record_id removed from this extract (see the note at the F3 export).
	keep income_baseline country pcf
	export delimited using "$INTERMEDIATE/graphS2_data_triage.csv", replace
restore










**************************************************
*	EXTRA
**************************************************
* Descriptives TB outcomes if TB+
tab tbrecyn asset_index if country==1 & tbpos==1, col m
tab tbrecyn asset_index if country==2 & tbpos==1, col m
tab tbrectbtyn asset_index if country==1 & tbpos==1, col m
tab tbrectbtyn asset_index if country==2 & tbpos==1, col m

* Overall descriptives by PCF
tab female pcf, col m
bys pcf: summarize age, d
tab educ pcf, col m
tab empl pcf, col m
tab ncd_any pcf, col m 
tab hiv_pos pcf, col m
tab tbpos pcf, col m
tab tbrectbtyn pcf, col m

* Overall descriptives by TB status
tab female tbpos, col m
bys tbpos: summarize age, d
tab educ tbpos, col m
tab empl tbpos, col m
tab ncd_any tbpos, col m 
tab hiv_pos tbpos, col m


* STATA FIGURES (NOT FOR PUBLICATION)
* Exploratory only, superseded by 03_figures.R. Kept because it was part of
* the analysis as run. Output goes to $RESULTS.
preserve
	keep if country == 1

	collapse (mean) d1moop1_day d1moop2_cons d1moop34 d1nmoop1_travel d1nmoop2_food d1nmoop3_ot, by(asset_index)
	gen ad1moop1_day = d1moop1_day*0.05424
	gen ad1moop2_cons = d1moop2_cons*0.05424
	gen ad1moop34 = d1moop34*0.05424
	gen ad1nmoop1_travel = d1nmoop1_travel*0.05424
	gen ad1nmoop2_food = d1nmoop2_food*0.05424
	gen ad1nmoop3_ot = d1nmoop3_ot*0.05424

	gen order = .
	replace order = 1 if asset_index == 1
	replace order = 2 if asset_index == 2
	replace order = 3 if asset_index == 3
	
	graph bar ad1moop1_day ad1moop2_cons ad1moop34 ad1nmoop1_travel ad1nmoop2_food ad1nmoop3_ot, ///
		over(asset_index, sort(order)) stack ///
		subtitle("South Africa") ///
		legend(order(1 "Hospitalisation" 2 "Consultation" 3 "Lab" 4 "Travel" 5 "Food" 6 "Other") ///
			   position(6)) ///
		name(graph2, replace) ///
		ytitle("Mean Cost (USD)")
		graph save "graphSA.gph", replace
restore

preserve
	keep if country == 2

	collapse (mean) d1moop1_day d1moop2_cons d1moop34 d1nmoop1_travel d1nmoop2_food d1nmoop3_ot, by(asset_index)
	gen ad1moop1_day = d1moop1_day*0.05424
	gen ad1moop2_cons = d1moop2_cons*0.05424
	gen ad1moop34 = d1moop34*0.05424
	gen ad1nmoop1_travel = d1nmoop1_travel*0.05424
	gen ad1nmoop2_food = d1nmoop2_food*0.05424
	gen ad1nmoop3_ot = d1nmoop3_ot*0.05424

	gen order = .
	replace order = 1 if asset_index == 1
	replace order = 2 if asset_index == 2
	replace order = 3 if asset_index == 3
	
	graph bar ad1moop1_day ad1moop2_cons ad1moop34 ad1nmoop1_travel ad1nmoop2_food ad1nmoop3_ot, over(asset_index, sort(order)) stack ///
		subtitle("Lesotho") ///
		legend(order(1 "Hospitalisation" 2 "Consultation" 3 "Lab" 4 "Travel" 5 "Food" 6 "Other")) ///
		name(graph2, replace) ///
		legend(off)
		
		graph save "graphLS.gph", replace
restore

graph use "graphSA.gph", name(graph1, replace)
graph use "graphLS.gph", name(graph2, replace)
	
graph combine graph1 graph2, cols(2) ///
    ycommon imargin(zero) xsize(12) ysize(6)

*Save combined graph
graph export "$RESULTS/Graph1_combined.jpg", as(jpg) name("Graph") quality(100) replace


* By PCF
preserve
	*keep if country == 2
	collapse (mean) d1moop1_day d1moop2_cons d1moop34 d1nmoop1_travel d1nmoop2_food d1nmoop3_ot, by(pcf)
	gen ad1moop1_day = d1moop1_day*0.05424
	gen ad1moop2_cons = d1moop2_cons*0.05424
	gen ad1moop34 = d1moop34*0.05424
	gen ad1nmoop1_travel = d1nmoop1_travel*0.05424
	gen ad1nmoop2_food = d1nmoop2_food*0.05424
	gen ad1nmoop3_ot = d1nmoop3_ot*0.05424

	graph bar ad1moop1_day ad1moop2_cons ad1moop34 ad1nmoop1_travel ad1nmoop2_food ad1nmoop3_ot, over(pcf) stack ///
	ytitle("Expenditure ($)") ///
	title("Average OOP expenditure by diagnosis pathway") ///
	subtitle("For the most recent TB-related facility visit") ///
	legend(order(1 "Hospitalisation" 2 "Consultation" 3 "Lab" 4 "Travel" 5 "Food" 6 "Other"))
	
	*graph export "$RESULTS/Graph1_bypcf.jpg", as(jpg) replace
restore







