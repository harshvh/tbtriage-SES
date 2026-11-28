********************************************************************************
*  TB TRIAGE+  --  Socioeconomic analysis
*  01_cleaning.do
*
*  Purpose : Build the analysis dataset from the trial and PCF data exports.
*            Derives the International Wealth Index (IWI), the country-specific
*            SES tertiles, the TB case definitions and the economic variables.
*
*  Inputs  : $DATA/TBTRIAGE_TRIAL_DATA.dta   (restricted, not in this repo)
*            $DATA/TBTRIAGE_PCF_DATA.dta     (restricted, not in this repo)
*            $CODE/TBTRIAGETrialv50_STATA_partII.do  (parent-trial relabelling
*                                             script, NOT in this repo)
*            $CODE/exclusions_local.do       (participant identifiers, NOT in
*                                             this repo -- see the .template)
*
*  Outputs : $DATA/SES_clean_OG.dta  intermediate, before post-hoc corrections
*            $DATA/SES_clean.dta     the analysis dataset used by every
*                                    downstream script
*
*  Feeds   : everything. 02_analysis.do and 04_final_models.py both read
*            SES_clean.dta.
*
*  Software: Stata 18. Requires the user-written commands -dummieslab- and
*            -vl- (vl is official in Stata 16+).
*
*  Participant identifiers: all exclusions and manual corrections that are
*  keyed to an individual have been moved into exclusions_local.do, which is
*  not distributed. Counts and reasons are in docs/exclusions.md.
********************************************************************************

clear
version 18
set more off

* ---- Paths ------------------------------------------------------------------
* ROOT is the only path you need to set. It must point at the directory that
* contains Data/ (the restricted dataset) and Code/. Nothing here writes
* outside ROOT.
global ROOT "."
global DATA "$ROOT/Data"
global CODE "$ROOT/Code"

* ---- Participant-level exclusions and corrections ---------------------------
* Defines the ses_* programs called below. Not distributed: it contains direct
* participant identifiers. See code/exclusions_local.do.template to rebuild it,
* and docs/exclusions.md for the counts and reasons.
include "$CODE/exclusions_local.do"


********************************************************************************
*	LOAD AND MERGE PRIMARY DATA
********************************************************************************
*qui do "Code/TBTRIAGETrialv50_STATA_partI.do" 
*qui do "Code/TBTRIAGE_PCF.do"

use "$DATA/TBTRIAGE_TRIAL_DATA.dta"
append using "$DATA/TBTRIAGE_PCF_DATA.dta"

* Data cleaning
collapse (firstnm) redcap_repeat_instrument-pcf, by(record_id)
* NOT IN THIS REPOSITORY: this relabelling script belongs to the parent
* trial and is not ours to redistribute. 01_cleaning.do cannot run without
* it. See the "Known limitations" section of README.md.
do "$CODE/TBTRIAGETrialv50_STATA_partII.do" // relabel variables again after collapse


********************************************************************************
*	CREATE, CLEAN, AND DROP VARIABLES
********************************************************************************
label variable tbrecstart "Looking back, how many weeks before the TB diagnosis did you first start showing symptoms for this episode of TB?"
gen age = agescr_der 
replace age = agefinal if age == . 

* Compare TB neg that could not be reached with those that could 
* Flag ACF TB-negatives who could not be reached for the household questionnaire.
* Defined in exclusions_local.do (not distributed).
ses_flag_unreachable
* NOTE: -unreach- is created here but is never read again by any script
* in this repository. It is kept because it is saved into SES_clean.dta.
keep if pcf == 1 | hhqtneligyn == 1 | hhqtneligyn == 2

* drop additional TB negatives and Ultra participants and PCF records 
* Drop additional TB-negatives, Xpert Ultra trace records and PCF records not in the final sample.
* Defined in exclusions_local.do (not distributed).
ses_drop_excluded
 
// 425 observations left - 115 TB positive - 160 TB negative - 150 PCF
replace hhidscan = hhidmanual_3 if hhidscan == ""
replace subject_id = subjectidman_1 if subject_id == "."
label define lab1 1 "Positive" 2 "Negative"
lab val hivstatus_final lab1

tab hhqtnyn if d1curr == . // two household questionnaires were missed in error
* One participant agreed to the questionnaire then refused the next day.
* Defined in exclusions_local.do (not distributed).
ses_fix_questionnaire_status

* Vars for the descriptive tables
gen tbpos = 1 if xpures == 1 | xpures == 2 | xpures == 3 
replace tbpos = 0 if tbpos == .
replace tbpos = . if xpures == 4 | pcf == 1

gen tbpos_acf = 1 if xpures == 1 | xpures == 2 | xpures == 3 | xpures == 4
replace tbpos_acf = 0 if tbpos_acf == .

gen tbpos_all = 1 if xpures == 1 | xpures == 2 | xpures == 3 | xpures == 4 | pcf==1
replace tbpos_all = 0 if tbpos_all == .

lab def tbpos 0 "No" 1 "Yes"
lab val tbpos tbpos
lab val tbpos_acf tbpos
lab val tbpos_all tbpos

gen trace = 1 if xpures == 4 
replace trace = 0 if tbpos == 1 

tab trace tbrectbtyn // 16 trace on treatment at D56
replace tbpos = 1 if trace == 1 & tbrectbtyn == 1 

gen tbneg = 1 if d1curr != . &  tbpos == 0 & pcf != 1
replace tbneg = 0 if d1curr!= . & tbpos == 1 
lab val tbneg tbpos
replace tbpos = . if tbneg == .
replace pcf = 0 if tbpos == 1

lab var tbpos "TB positive, ACF only no trace"
lab var cd4res "CD4 count"
lab var tblamres "TB LAM result"
lab var cragres "CrAg result"

encode hypertens_der, gen(htn_der)
recode htn_der (2 = 1 "Yes") (1 = 0 "No"), gen(htn_new)
encode hba1cref_der, gen(diab_der)
recode diab_der (2 = 1 "Yes") (1 = 0 "No"), gen(diab_new)

lab var htn_new "Is hypertension indicated for this participant?"
lab var diab_new "Is diabetes indicated for this participant?"
label define bin 0 "No" 1 "Yes" 98 "Unknown"
//recode risk1_mineryn (2 = 0 "No") (1 = 1 "Yes") (97 98 = .), gen(miner)

replace ncd3_hdyn=. if ncd3_hdyn==97
vl create bin = (bcgvacyn prevtbyn ncd1 ncd2 ncd3_hdyn)
foreach var of varlist $bin {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}

mvdecode hivstatus_current $bin, mv(97 98)
replace prevtbyn = . if prevtbyn == 3 // refused to say has code 3 instead of 97 

recode age ( min/24 = 1 "18-24") ( 25/34 = 2 "25-34") ( 35/44 = 3 "35-44") ( 45/54 = 4 "45-54") ( 55/64 = 5 "54-64") (65/max = 6 "65+"), gen(age_cat)
recode age (min/64 = 0 "Under 65")  (65/max = 1 "Over 65"), gen(old_age)

* recode variables
replace ecgloc = 2 if ecglocot == "Hospital (St.charles)" | ecglocot == "Seboche hospital "
replace empl = 6 if emplot == "Pensioner"

gen insurtyp = 1 if insurtyp___1 == 1 
replace insurtyp = 2 if insurtyp___2 == 1
replace insurtyp = 97 if insurtyp___97 == 1
replace insurtyp = 98 if insurtyp___98 == 1
replace insurtyp = 99 if insurtyp___99 == 1
label define insurtyp_ 1 "Private insurance" 2 "National health insurance" 97 "Refused to answer" 98 "Unknown" 99 "Other"
label values insurtyp insurtyp_
label var insurtyp "Which of the following health insurance types do you have?"

recode hheadrel (1 = 1 "Household head") (2 3 4 5 99 = 0 "Not household head"), gen(hhead)
label var hhead "Household head"

gen trtstop_reas = 1 if d56trtstoprs___1 == 1
replace trtstop_reas = 2 if d56trtstoprs___2 == 1
replace trtstop_reas = 3 if d56trtstoprs___3 == 1
replace trtstop_reas = 4 if d56trtstoprs___4 == 1
replace trtstop_reas = 97 if d56trtstoprs___97 == 1
replace trtstop_reas = 99 if d56trtstoprs___99 == 1
label define trtstop_ 1 "Financial reasons" 2 "Side effects from treatment" 3 "No more TB symptoms" 4 "Not eligible for treatment" 97 "Refused to say" 99 "Other"
label val trtstop_reas trtstop_
tab d56trtstoprsot // all participants say they have not stopped treatment 
replace trtstop_reas = . if trtstop_reas == 99
label var trtstop_reas "Reason for stopping or interrupting treatment"

gen dotprov = 1 if d56dottyp___1 == 1 
replace dotprov = 2 if d56dottyp___2 == 1
replace dotprov = 3 if d56dottyp___3 == 1
replace dotprov = 4 if d56dottyp___4 == 1 
replace dotprov = 99 if d56dottyp___99 == 1  
label define dotprov_ 1 "Health facility" 2 "Community health worker/volunteer" 3 "Workplace" 4 "Family/household member" 99 "Other"
lab val dotprov dotprov_
lab var dotprov "Who is the DOT provider/supported?"
tab dotprov

* categories unknown or refused to say to missing 
vl create binaryvars = (bankaccyn insuryn hhinchighyn hhfoodgrowyn d1fsq1_worry d1fsq2_healthy d1fsq3_divers d1fsq4_skip d1fsq5_quant d1fsq6_nofood d1fsq7_hungry d1fsq8_nofoodday ws3_landown ws4_houseown ws5_elec pos1-pos16)
foreach var of varlist $binaryvars {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}
replace increg = . if empl == 1 & increg == 98 
replace increg = . if empl == 7 & increg == 98 & workw == 98
replace workw = . if workw == 98 & (empl == 6 | empl == 1 | empl == 7)

* replace income variables to missing if corresponding refused or unknown variable has a value 
replace hhinc_1 = . if hhinc_1 == 0 & (hhincrefyn_spec___1 == 1 | hhincdkyn_spec___1 == 1) // 3
replace hhinc_2 = . if hhinc_2 == 0 & (hhincrefyn_spec___2 == 1 | hhincdkyn_spec___2 == 1) // 1
replace hhinc_3 = . if hhinc_3 == 0 & (hhincrefyn_spec___3 == 1 | hhincdkyn_spec___3 == 1) // 1
replace hhinc_4 = . if hhinc_4 == 0 & (hhincrefyn_spec___4 == 1 | hhincdkyn_spec___4 == 1) // 1
replace hhinc_5 = . if hhinc_5 == 0 & (hhincrefyn_spec___5 == 1 | hhincdkyn_spec___5 == 1) // 1
replace hhinc_6 = . if hhinc_6 == 0 & (hhincrefyn_spec___6 == 1 | hhincdkyn_spec___6 == 1) // 1 - pension rate SA : 1780 - 1800; LS: 550 
replace hhinc_7 = . if hhinc_7 == 0 & (hhincrefyn_spec___7 == 1 | hhincdkyn_spec___7 == 1) // 2
replace hhinc_8 = . if hhinc_8 == 0 & (hhincrefyn_spec___8 == 1 | hhincdkyn_spec___8 == 1) // 1
replace hhinc_9 = . if hhinc_9 == 0 & (hhincrefyn_spec___9 == 1 | hhincdkyn_spec___9 == 1) // 4
replace hhinc_ot = . if hhinc_ot == 0 & (hhincrefyn_spec___10 == 1 | hhincdkyn_spec___10 == 1) // 4

replace hhinc_1 = hhinc_1 + labinc if hhinc_1 < labinc & labinc != . & (labinc != hhinc_7 | labinc != hhinc_9) 
* replace hhinc_1 = labinc if hhinc_1 == . & labinc != .
egen hhinc_new = rowtotal(hhinc_1 hhinc_2 hhinc_3 hhinc_4 hhinc_5 hhinc_6 hhinc_7 hhinc_8 hhinc_9 hhinc_ot)
replace hhinc_new = hhlabinctot if hhinc_new < hhlabinctot & hhlabinctot != . 
egen max_inc = rowmax(hhinc_1 hhinc_2 hhinc_3 hhinc_4 hhinc_5 hhinc_6 hhinc_7 hhinc_8 hhinc_9 hhinc_ot) // identify if main income source is labour income 
gen lab_max = 1 if max_inc == hhinc_1 & max_inc != 0
replace lab_max = 0 if max_inc != hhinc_1 
replace lab_max = . if d1curr == . 

* Generate HIV+ and high EDU binaries
gen hiv_pos = . 
replace hiv_pos = 1 if hivstatus_current==1 | hivstatus_current==2
replace hiv_pos = 0 if hivstatus_current==3 | hivstatus_current==4
label variable hiv_pos "HIV positive"
gen high_educ = .
replace high_educ = 1 if educ==3 | educ==4
replace high_educ = 0 if educ==1 | educ==2
label variable high_educ "More than 6 years of education"
label define binary 0 "No" 1 "Yes"
label values hiv_pos binary
label values high_educ binary


********************************************************************************
*	GENERATE CUMULATIVE SCORES AND INDICES
********************************************************************************
* Food insecurity index
mvdecode d1fsq1_worry d1fsq2_healthy d1fsq3_divers d1fsq4_skip d1fsq5_quant d1fsq6_nofood d1fsq7_hungry d1fsq8_nofoodday, mv(97 98)
egen food_ins = rowtotal(d1fsq1_worry d1fsq2_healthy d1fsq3_divers d1fsq4_skip d1fsq5_quant d1fsq6_nofood d1fsq7_hungry d1fsq8_nofoodday) 
replace food_ins = . if d1curr == . 
label var food_ins "Food insecurity score (derived)"

* Wealth index
mvdecode bankaccyn ws3_landown ws4_houseown ws5_elec ws8_toilet pos1-pos16, mv(97 98)
vl create wash = (ws6_wsource ws8_toilet ws10_floor)
foreach var of varlist $wash {
  dummieslab `var', word(1)
}
foreach var of varlist Piped-Earth {
  rename `var' `= strlower("`var'")'
}

// IWI: tv (pos6), fridge (pos15), phone (pos5), bike (pos7), car (pos10), cheap utensils (pos1, pos2, pos3, pos4), expensive utensils (pos8 or pos9)
// water : low quality (unprotected) intermediate quality (public) high quality (piped)
// electricity
// toilet: bucket (low quality) shared (intermediate), private flush (high)
// flooring: earth (low) cement (intermediate) parquet (high)
// number of sleeping rooms
gen cheap_utensil = 1 if pos1 == 1 | pos2 == 1 | pos3 == 1 | pos4 == 1 | pos16 == 1
replace cheap_utensil = 0 if pos1 == 0 & pos2 == 0 & pos3 == 0 & pos4 == 0
gen expensive_utensil = 1 if pos8 == 1 | pos9 == 1 | pos11 == 1 | pos12 == 1 | pos13 == 1 | pos14 == 1 
replace expensive_utensil = 0 if pos8 == 0 & pos9 == 0 & pos11 == 0 & pos12 == 0 & pos13 == 0 & pos14 == 0
lab val cheap_utensil bin
lab val expensive_utensil bin

gen bedr_lq = 1 if ws1_bedr == 0 | ws1_bedr == 1
replace bedr_lq = 0 if ws1_bedr > 1 & ws1_bedr != . 
gen bedr_iq = 1 if ws1_bedr == 2 
replace bedr_iq = 0 if ws1_bedr != . & (ws1_bedr < 2 | ws1_bedr > 2)
gen bedr_hq = 1 if ws1_bedr >= 3
replace bedr_hq = 0 if ws1_bedr < 3 & ws1_bedr != . 
replace bedr_hq = . if ws1_bedr == . 
replace unprotected = 1 if ws7_wsourceot == "Jojo tank" // classify jojo tank as improved water source?

gen iwi = 25.00447 + (8.612657 * pos6) + (8.429076 * pos15) + (7.127699 * pos5) + (4.651382 * pos10) + (1.84686 * pos7) + (4.118394 * cheap_utensil) + (6.507283 * expensive_utensil) + (8.056664 * ws5_elec) + (-6.306477 * unprotected) + (-2.302023 * public) + (7.952443 * piped) + (-7.558471 * earth) + (1.227531 * cement) + (6.107428 * parquet) + (-7.439841 * pit) + (-1.090393 * shared) + (8.140637 * private) + (-3.699681 * bedr_lq) + (0.38405 * bedr_iq) + (3.445009 * bedr_hq) 

* Manual IWI corrections: 10 recomputed values and 4 set to missing as inconsistent or incomputable.
* Defined in exclusions_local.do (not distributed).
ses_override_iwi

* ---- REMOVED: empirical tertile assignment ---------------------------------
* The original script assigned SES tertiles here with -xtile ..., nq(3)-, then
* dropped asset_index, asset_index_sa and asset_index_ls further down and
* rebuilt them from fixed country-specific IWI cut-offs. The xtile results
* therefore never reached any published result. The block has been removed;
* the cut-offs that are actually applied are below, and are documented in
* docs/derived_variables.md.

********************************************************************************
*	CLEAN HE VARS
********************************************************************************
* Who is answering the HH questionnaire
replace hhqtnyn = . if hhqtneligyn == 3 
recode hhqtnyn (1 = 1 "Yes") (2 = 0 "No") (97 = 0 "No"), gen(ecqyn)
// Note: at D1 the question is "Will this participant be answering the HHWECQ?" yes/no/refused; 
// at D56 the question is "Does the pp agre to the HEQ?" yes/no

vl create d1vis = (viscostseekcare hospcompyn)
foreach var of varlist $d1vis {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}

* Day 56 follow-up vars
gen job_loss = 0 if d56joblossyn___3 == 1 
replace job_loss = 1 if d56joblossyn___1 == 1
replace job_loss = 1 if d56joblossyn___2 == 1 
lab def jobls 0 "No" 1 "Yes, my main job" 2 "Yes, one/several of my side jobs"
lab val job_loss jobls
lab var job_loss "Have you lost any jobs since being diagnosed with TB?"

gen socwel = 0 if d56hhsocwelyn___1 == 1
replace socwel = 1 if d56hhsocwelyn___2 == 1
replace socwel = 2 if d56hhsocwelyn___3 == 1 
replace socwel = 3 if d56hhsocwelyn___4 == 1
replace socwel = 4 if d56hhsocwelyn___5 == 1 
replace socwel = . if d56hhsocwelyn___98 == 1 
lab def socwel_ 0 "No" 1 "Yes, aid sick leave" 2 "Yes, disability grant" 3 "Yes, cash transfer for poor families" 4 "Yes, other cash transfer" 
lab val socwel socwel_
lab var socwel "Did you or your household receive any social welfare payment after you were diagnosed with TB?"

gen voucher = 0 if d56vougoodyn___7 == 1 //no
replace voucher = 1 if d56vougoodyn___1 == 1 // travel voucher monthly 
replace voucher = 2 if d56vougoodyn___2 == 1 // travel voucher once 
replace voucher = 3 if d56vougoodyn___3 == 1 // food support monthly
replace voucher = 4 if d56vougoodyn___4 == 1 // food support once 
replace voucher = 5 if d56vougoodyn___5 == 1 // other, enablers etc monthly
replace voucher = 6 if d56vougoodyn___6 == 1 // other, enablers etc once
replace voucher = . if d56vougoodyn___98 == 1 // unknown 
lab def voucher_ 0 "No" 1 "Yes, travel voucher (monthly)" 2 "Yes, travel voucher (once)" 3 "Yes, food support (monthly)" 4 "Yes, food support (once)" 5 "Yes, other, enablers etc. (monthly)" 6 "Yes, other, enablers etc. (once)" 
lab val voucher voucher_
lab var voucher "Do you currently receive vouchers or goods in kind to cope with TB illnes?"

gen vouch_source = 1 if d56vougoodsource___1 == 1 
replace vouch_source = 2 if d56vougoodsource___2 == 1
replace vouch_source = 3 if d56vougoodsource___2 == 1
replace vouch_source = 4 if d56vougoodsource___2 == 1
replace vouch_source = 99 if d56vougoodsource___2 == 1
lab def vouch_source_ 1 "Government" 2 "NGO" 3 "Employer" 4 "Private donation" 99 "Other"
lab val vouch_source vouch_source_
lab var vouch_source "From whom do you receive the voucher/goods"

gen socaff = 0 if d56socaffyn___1 == 1
replace socaff = 1 if d56socaffyn___2 == 1 
replace socaff = 2 if d56socaffyn___3 == 1 
replace socaff = 3 if d56socaffyn___4 == 1 
replace socaff = 4 if d56socaffyn___5 == 1 
replace socaff = 5 if d56socaffyn___6 == 1 
replace socaff = 99 if d56socaffyn___99 == 1 
lab def socaff_ 0 "No" 1 "Food insecurity" 2 "Divorce or separation from spouse/partner" 3 "Loss of job" 4 "Interrupted schooling" 5 "Social exclusion" 99 "Other"
lab val socaff socaff_
lab var socaff "Has the TB ilness affected your social or private life in any way?"

gen hhsocaff = 0 if d56hhsocaffyn___1 == 1
replace hhsocaff = 1 if d56hhsocaffyn___2 == 1
replace hhsocaff = 2 if d56hhsocaffyn___3 == 1
replace hhsocaff = 3 if d56hhsocaffyn___4 == 1
replace hhsocaff = 4 if d56hhsocaffyn___5 == 1
replace hhsocaff = 5 if d56hhsocaffyn___6 == 1
replace hhsocaff = 6 if d56hhsocaffyn___7 == 1
replace hhsocaff = 7 if d56hhsocaffyn___8 == 1
replace hhsocaff = 99 if d56hhsocaffyn___99 == 1
lab def hhsocaff_ 0 "No" 1 "Food insecurity" 2 "Divorce or separation from spouse/partner" 3 "Loss of job" 4 "Additional job to offset income loss of ill person" 5 "Interrupted schooling" 6 "Social exclusion" 7 "Someone moved out of the household" 99 "Other"
lab val hhsocaff hhsocaff_
lab var hhsocaff "Has TB illness affected the social or private life of any of the household members?"

gen socaffmove = 1 if d56socaffmove___1 == 1 
replace socaffmove = 2 if d56socaffmove___2 == 1
replace socaffmove = 3 if d56socaffmove___3 == 1
replace socaffmove = 4 if d56socaffmove___4 == 1
replace socaffmove = 5 if d56socaffmove___5 == 1
replace socaffmove = 6 if d56socaffmove___6 == 1
lab def socaffmove_ 1 "Spouse" 2 "Child" 3 "Sibling" 4 "Parent" 5 "Other relative" 6 "Other person"
lab val socaffmove socaffmove_
lab var socaffmove "If someone moved out what is your relation to this person?"

gen socaffjob = 1 if d56hhsocaff___1 == 1 
replace socaffjob = 2 if d56hhsocaff___2 == 1 
replace socaffjob = 3 if d56hhsocaff___3 == 1 
replace socaffjob = 4 if d56hhsocaff___4 == 1 
replace socaffjob = 5 if d56hhsocaff___5 == 1 
replace socaffjob = 6 if d56hhsocaff___6 == 1 
lab val socaffjob socaffmove_
lab var socaffjob "If additional job to offset income loss, what is your relation to this person?"

gen loan_source = 1 if d56loansource___1 == 1 
replace loan_source = 2 if d56loansource___2 == 1
replace loan_source = 3 if d56loansource___3 == 1
replace loan_source = 4 if d56loansource___4 == 1
replace loan_source = 5 if d56loansource___5 == 1
replace loan_source = 6 if d56loansource___6 == 1
replace loan_source = 7 if d56loansource___7 == 1
replace loan_source = 99 if d56loansource___99 == 1
lab def loan_source_ 1 "Family" 2 "Neighbors/friends" 3 "Commercial bank" 4 "Cooperative" 5 "Employer (salary advance)" 6 "Religious institution" 7 "Unofficial lender (black market)" 99 "Other"
lab val loan_source loan_source_
lab var loan_source "From whom did you borrow/receive?"

gen propsell = 1 if d56propsell___1 == 1 
replace propsell = 2 if d56propsell___2 == 1
replace propsell = 3 if d56propsell___3 == 1
replace propsell = 4 if d56propsell___4 == 1
replace propsell = 5 if d56propsell___5 == 1
replace propsell = 6 if d56propsell___6 == 1
replace propsell = 99 if d56propsell___99 == 1
lab def propsell_ 1 "Land" 2 "Livestock" 3 "Transport/vehicle" 4 "Household item" 5 "Farm produce" 6 "Gold/Jewelry" 99 "Other"
lab val propsell propsell_
lab var propsell "If yes, what did you sell?"

recode d56labhrspwk (6 = 0 "0 hours") (1 = 1 "1-10 hours") (2 = 2 "11-20 hours") (3 = 3 "21-40 hours") (4 = 4 "41-60 hours") (5 = 5 "60+ hours"), gen(d56workw)
replace d56workw = . if empl == 1 // unemployed
replace d56inclossdays = . if empl == 1 // unemployed to missing? 

* Two participants gave a repayment amount but no repayment count.
* Defined in exclusions_local.do (not distributed).
ses_fix_loan_payments
replace d56fac = . if d56tbtrtyn == 0 & tbrectbtyn == 0
gen d56loan_pb = d56loanpayeach * d56loanpayno
gen loan_int = (d56loan_pb - d56loan) / d56loan
gen loss_inc = 1 if d56labinctot_der < hhinctot_der & d56labinctot_der != . & hhinctot_der !=.
replace loss_inc = 0 if loss_inc == . & d56labinctot_der != . & hhinctot_der != .

* replace income variables to missing if corresponding refused or unknown variable has a value 
replace d56labinc_sal = . if d56labinc_sal != . & d56labinc_sal == 0 & (d56labincrefyn_spec___1 == 1 | d56labincdkyn_spec___1 == 1) // 1
replace d56labinc_grant = . if d56labinc_grant != . & d56labinc_grant == 0 & (d56labincrefyn_spec___2 == 1 | d56labincdkyn_spec___2 == 1) // 
replace d56labinc_welf = . if d56labinc_welf != . & d56labinc_welf == 0 & (d56labincrefyn_spec___3 == 1 | d56labincdkyn_spec___3 == 1) // 
replace d56labinc_gift = . if d56labinc_gift != . & d56labinc_gift == 0 & (d56labincrefyn_spec___4 == 1 | d56labincdkyn_spec___4 == 1) // 
replace d56labinc_alim = . if d56labinc_alim != . & d56labinc_alim == 0 & (d56labincrefyn_spec___5 == 1 | d56labincdkyn_spec___5 == 1) // 
replace d56labinc_pens = . if d56labinc_pens != . & d56labinc_pens == 0 & (d56labincrefyn_spec___6 == 1 | d56labincdkyn_spec___6 == 1) // 
replace d56labinc_businc = . if d56labinc_businc != . & d56labinc_businc == 0 & (d56labincrefyn_spec___7 == 1 | d56labincdkyn_spec___7 == 1) // 
replace d56labinc_rent = . if d56labinc_rent != . & d56labinc_rent == 0 & (d56labincrefyn_spec___8 == 1 | d56labincdkyn_spec___8 == 1) // 
replace d56labinc_prod = . if d56labinc_prod != . & d56labinc_prod == 0 & (d56labincrefyn_spec___9 == 1 | d56labincdkyn_spec___9 == 1) // 
replace d56labinc_ot = . if d56labinc_ot != . & d56labinc_ot == 0 & (d56labincrefyn_spec___10 == 1 | d56labincdkyn_spec___10 == 1) // 

replace d56labinc_sal = d56labinc_sal + d56netinclab if d56labinc_sal < d56netinclab & d56netinclab != . & (d56netinclab != d56labinc_businc | d56netinclab != d56labinc_prod) 
egen d56inc_new = rowtotal(d56labinc_alim d56labinc_businc d56labinc_gift d56labinc_grant d56labinc_pens d56labinc_ot d56labinc_rent d56labinc_welf d56labinc_prod d56labinc_sal)
replace d56inc_new = d56labinctot if d56inc_new < d56labinctot & d56labinctot != . 
egen d56max_inc = rowmax(d56labinc_alim d56labinc_businc d56labinc_gift d56labinc_grant d56labinc_pens d56labinc_ot d56labinc_rent d56labinc_welf d56labinc_prod d56labinc_sal) // identify if main income source is labour income 
gen d56lab_max = 1 if d56max_inc == d56labinc_sal & d56max_inc != 0
replace d56lab_max = 0 if d56max_inc != d56labinc_sal 
replace d56lab_max = . if d56curr == . 

vl create d56ecq = (d56ecqyn tbtphtbtxtintyn d56dotvislscompyn d56dotviscostyn d56medpyn d56medpfeeyn d56medpcompyn d56tbfucompyn d56fsq1_worry d56fsq2_healthy d56fsq3_divers d56fsq4_skip d56fsq5_quant d56fsq6_nofood d56fsq7_hungry d56fsq8_nofoodday d56supplyn d56foodaddyn d56loanyn d56loanretyn d56loanintyn d56propsellyn d56propselltaxyn tbrectbtyn tbrecyn d56tbtrtyn)
foreach var of varlist $d56ecq {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}

mvdecode d56labhrspwk d56dotcompinclossyn d56fsq1_worry d56fsq2_healthy d56fsq3_divers d56fsq4_skip d56fsq5_quant d56fsq6_nofood d56fsq7_hungry d56fsq8_nofoodday, mv(97 98)
egen d56food_ins = rowtotal(d56fsq1_worry d56fsq2_healthy d56fsq3_divers d56fsq4_skip d56fsq5_quant d56fsq6_nofood d56fsq7_hungry d56fsq8_nofoodday)
replace d56food_ins = . if d56curr == .
lab var d56food_ins "Food insecurity score (derived)"

vl create d56hosp = (d56hosptbyn d56hospcompyn)
foreach var of varlist $d56hosp {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}

* Total OOPs at D56
egen d56exp = rowtotal(d56dotvislscosttot_der d56medpfee d56medpccosttot_der d56tbfucosttot_der), missing // total for DOT visit + total pickup drugs + cost last outpatient visit; mostly travel and food exp (non medical)

* 
egen d56fucost = rowtotal(d56tbfucost1_travel d56tbfucost3_cons d56tbfucost4_food d56tbfucost5_imag d56tbfucost8_medtb d56tbfucost9_medot d56tbfucost6_tests d56tbfucost7_procot d56tbfucost10_ot) if tbpos == 1 & d56tbfucosttot_der != . // excluding accomodation to make comparable to d1? 

********************************************************************************
*	REGRESSION VARIABLES
********************************************************************************
gen cost_time = labinc/(8*20)
replace cost_time = 27.58 if country == 1 & cost_time == . & d1curr != . // minimum wage SA
replace cost_time = 10.45 if country == 2 & cost_time == . & d1curr != . // minimum wage LS
gen opp_cost = (travtimehrs + vistimehrs) * cost_time
gen total_cost = d1oopgross_der + opp_cost 

gen female = 1 if sex == 1 
replace female = 0 if sex == 2 | sex == 3 
label def female_ 0 "Male" 1 "Female"
label val female female_
recode empl (1 = 1 "Unemployed") (2 3 4 5 6 7 8 99 = 0 "Employed"), gen(unemployed)
gen no_educ = 1 if educ == 1 
replace no_educ = 0 if educ == 2 | educ == 3 | educ == 4 
egen hh_size = rowtotal(hh18orover hhb5tot hh5to17tot), missing
gen equiv_income = hhinctot_der / sqrt(hh_size)

vl create trtst = (tbrectbtyn tbrecyn d56tbtrtyn)
foreach var of varlist $trtst {
	replace `var' = 0 if `var' == 2
	label values `var' bin
}
mvdecode tbrectbtyn tbrecyn d56tbtrtyn, mv(97 98)


********************************************************************************
*	FINAL CLEAN DATASET
********************************************************************************
* Save dataset
save "$DATA/SES_clean_OG.dta", replace
 

* post-final changes
* Drop one person who should have been excluded from FAS
* Drop one participant who should not have been in the full analysis set.
* Defined in exclusions_local.do (not distributed).
ses_drop_post_fas

* NOTE: participants with no computable IWI are dropped here. They have no
* SES group, so they cannot enter any SES-stratified result. Count in
* docs/exclusions.md.
drop if iwi==.
gen ncd_any = .
replace ncd_any = 1 if ncd1_diabyn==1 | ncd2_hyptenyn==1 | ncd3_hdyn==1
replace ncd_any = 0 if ncd1_diabyn==0 & ncd2_hyptenyn==0 & ncd3_hdyn==0
* NOTE: missing HIV status is recoded to negative, not left missing. This is
* an analytic choice and it keeps participants of unknown status in every
* model that adjusts for HIV. The manuscript reports HIV as a binary
* positive/negative covariate and does not describe this imputation.
replace hiv_pos=0 if hiv_pos==.

replace d1moop1_day=150 if d1moop1_day==1500
gen d1oop_med = d1moop1_day + d1moop2_cons + d1moop3_imag + d1moop4_lab + d1moop5_ot + d1moop6_medtb + d1moop7_medot
gen d1oop_nomded = d1nmoop1_travel + d1nmoop2_food + d1nmoop3_ot
gen d1oop = d1oop_med + d1oop_nomded

* Recode empl
// Recode formal seasonal (4) into formal paid (2)
replace empl = 2 if empl == 4
// Recode informal seasonal (5) and "other" (99) into informal paid (3)
replace empl = 3 if inlist(empl, 5, 99)

*********
* ---- SES tertiles actually used --------------------------------------------
* Fixed country-specific IWI cut-offs, taken from Global Data Lab estimates.
* These overwrite the xtile tertiles that the original script computed earlier
* (that block has been removed). Boundaries are contiguous: low is <= the
* first cut-off, middle is above it and <= the second, high is above the
* second. See docs/derived_variables.md.
* Gen GDL-based tertiles (estimated)
gen iwi_quart_ls = .
replace iwi_quart_ls = 1 if iwi <= 30.6 & country==2
replace iwi_quart_ls = 2 if iwi > 30.6 & iwi <= 46.9 & country==2
replace iwi_quart_ls = 3 if iwi > 46.9 & country==2

gen iwi_quart_sa = .
replace iwi_quart_sa = 1 if iwi <= 58.1 & country==1
replace iwi_quart_sa = 2 if iwi > 58.1 & iwi <= 73.9 & country==1
replace iwi_quart_sa = 3 if iwi > 73.9 & country==1

tab iwi_quart_sa
tab iwi_quart_ls

drop asset_index asset_index_sa asset_index_ls

rename iwi_quart_sa asset_index_sa
rename iwi_quart_ls asset_index_ls
gen asset_index = .
replace asset_index = asset_index_sa if !missing(asset_index_sa)
replace asset_index = asset_index_ls if missing(asset_index) & !missing(asset_index_ls)

label define asset_index_lbl 1 "Low" 2 "Middle" 3 "High"
label values asset_index asset_index_lbl
label values asset_index_sa asset_index_lbl
label values asset_index_ls asset_index_lbl

* View mean IWI score for each tertile
tabstat iwi if country==1, by(asset_index_sa) stats(mean)
tabstat iwi if country==2, by(asset_index_ls) stats(mean)

label define pcfnew 0 "ACF" 1 "PCF" 
label values pcf pcfnew

gen d56oop = d56tbfucost1_travel+d56tbfucost2_acc+d56tbfucost3_cons+d56tbfucost4_food+d56tbfucost6_tests+d56tbfucost9_medot+d56tbfucost10_ot
replace d56tbfudur=4 if d56tbfudur==40

gen d1cons = .
replace d1cons=0 if d1moop2_cons==0
replace d1cons=1 if d1moop2_cons>0
replace d1cons=. if d1moop2_cons==.

* TB symptoms
gen anysymp = 0
replace anysymp = 1 if symp1_feverhyn==1 | symp2_coughyn==1 | symp3_coughexpyn==1 | symp4_coughbldyn==1 | symp5_shortbryn==1 | symp6_chestyn==1 


save "$DATA/SES_clean.dta", replace





 
*
