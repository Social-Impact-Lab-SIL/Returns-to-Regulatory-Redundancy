********************************************************************************
* 02_brfss_analysis.do
* Flynn, Pesko, and Saenz (2026)
* "Do State Laws Add Value Under a Federal Floor? Evidence from Tobacco 21"
*
* PURPOSE:
*   Constructs outcome variables, assigns treatment, merges controls, and runs
*   all BRFSS-based analyses for the adult sample (ages 18-20). Produces
*   Figures 1A, 2A, 3A, 4A, and 5A from the paper and appendix.
*
* INPUTS:
*   data\brfss_t21.dta              -- Cleaned BRFSS panel from 01_brfss_clean.do
*   data\hansen_extend_controls.dta -- Time-varying policy controls (Hansen et al.
*                                      specification)
*   data\our_controls.dta           -- Full set of time-varying controls from
*                                      Section 3.2 (taxes, bans, economic vars)
*   data\nytcovid.dta               -- State-quarter COVID infection and death
*                                      rates from the New York Times
*
* OUTPUTS:
*   regressions\smoker_[spec].dta / ecig_[spec].dta  -- Saved regression results
*                                                        for each robustness spec
*   Figures 1A, 2A, 3A, 4A, 5A                       -- Displayed/exported graphs
*
* STRUCTURE:
*   1. Define global control variable lists
*   2. Construct smoking and vaping outcome variables
*   3. Figure 1A: National descriptive trends (2009-2024)
*   4. Assign treatment groups (never-treated, early-treated, post-2020 treated)
*   5. Figure 2A: Trends by treatment status (2016-2024)
*   6. Assign month-precise T21 treatment indicators by state
*   7. Build stacked DiD dataset (main specification)
*   8. Table 1 / Figure 3A: Main stacked DiD results and event studies
*   9. Figure 4A: Robustness checks (TWFE, Hansen model, wild bootstrap,
*      continuous treatment, no weights, age trends, no controls, T21 grades,
*      COVID controls)
*  10. Figure 5A: Leave-one-out analysis dropping each treated state
*
* NOTES:
*   - Treatment dates are assigned at the state-month level using effective
*     dates from Tobacco21.org (see Table A1 of the paper).
*   - Kansas (state==20) is dropped because it passed its law in 2023, at the
*     edge of the analysis window.
*   - Early-treated states (pre-2020 state laws) are dropped from the main
*     estimation sample; they appear only in the descriptive figures.
*   - Standard errors are clustered at the state-stack level throughout.
********************************************************************************

cd ""

global state_con demo_earnings_st econ_unemploy_st
global tobacco_con cig_tax_total cig_TreatEfW_st cig_TreatEfR_st cig_TreatEfB_st
global ecig_con ecig_taxstandTC_v2_st
global alc_marij_con alc_beer_tax_st marij_mml_st marij_receffect_st

global our_controls cig_tax_total ecig_taxstandTC_v2_st ///
    cigar_tax_large_total cigar_tax_little_total cig_ban_avg ecig_ban_avg ///
    cig_flavm_st ecig_flav_st cigar_flav_st alc_beer_tax_st marij_mml_st ///
    marij_receffect_st econ_unemploy_st demo_income_st demo_edu_HSorMore

*****************
*SMOKING RESULTS*
*****************

use "data/brfss_t21.dta", clear

gen int time = ym(year, month)
format time %tm
gen int time_linear = time - ym(2016, 1)

* State treatment groups
gen byte never_treat = inlist(state, 2, 4, 29, 30, 37, 45, 54, 55)

gen byte early_treat = ///
    inlist(state, 6, 9, 10, 11, 15, 17, 23, 24, 25, 34, 36, 39, 41, 48, 50, 51)

*quit variable
gen quit = .
replace quit = 0 if smoke100 == 1 & inlist(smokday,1,2)
replace quit = 1 if smoke100 == 1 & smokday == 3	
	
* First treated calendar month under the existing coding rules.
* Arkansas (5) and Washington (53) share the January 2020 cohort.
gen int adoption_month = .
replace adoption_month = ym(2020,  1) if inlist(state, 5, 53)
replace adoption_month = ym(2020,  4) if inlist(state, 46, 56)
replace adoption_month = ym(2020,  5) if state == 21
replace adoption_month = ym(2020,  7) if inlist(state, 27, 40)
replace adoption_month = ym(2020,  8) if inlist(state, 8, 18, 19, 28, 42, 49)
replace adoption_month = ym(2020,  9) if inlist(state, 13, 33)
replace adoption_month = ym(2020, 10) if inlist(state, 31, 35)

replace adoption_month = ym(2021,  2) if state == 47
replace adoption_month = ym(2021,  7) if state == 32
replace adoption_month = ym(2021,  8) if state == 44
replace adoption_month = ym(2021,  9) if inlist(state, 1, 22, 38)
replace adoption_month = ym(2021, 11) if state == 12

replace adoption_month = ym(2022,  8) if state == 16
replace adoption_month = ym(2022,  9) if state == 26

gen byte post_treat = !missing(adoption_month)
assert early_treat + post_treat + never_treat <= 1

replace _llcpwt = _finalwt if year < 2011

***********
*Figure 1A*
***********
preserve 
collapse smoker quit smoke_every_day [pweight=_llcpwt], by(year)
twoway (line quit year, lcolor(black) lpattern(solid)) (line smoker year, lcolor(black) lpattern(dash)) ///
	   (line smoke_every year, lcolor(black) lpattern(dot)), xtitle("") xticks(2009(2)2023) xlabels(2009(2)2023) ///
		legend(label(1 "Quit") label(2 "Smoker") label(3 "Daily Smoker")rows(1)) ///
		ytitle("Smoking Activity in the Last 30 Days") ///
		xline(2019.5,lpattern(dot)) ///
		yline(.2 .4 .6, lcolor(gs14)) ///
		yticks(0(.2).6) ylabels(0(.2).6) ///
		graphregion(color(white) lcolor(none)) ///
		plotregion(lcolor(none))
restore

keep if year >= 2016 & !missing(year)


***********
*Figure 2A*
***********
preserve 
keep if year >= 2016
gen treat_time = 1
replace treat_time = 2 if post_treat == 1
replace treat_time = 3 if never_treat == 1
collapse smoker smoke_every quit [pweight=_llcpwt], by(year treat_time)
label define ttime_l 1 "Early Law" 2 "Post-2020 State Law" 3 "No State Law"
label values treat_time ttime_l
twoway (line smoker year if treat_time == 3, lcolor(black) lpattern(dot)) ///
	   (line smoker year if treat_time == 1, lpatter(dash) lcolor(black)) ///
	   (line smoker year if treat_time == 2, lcolor(black) lpattern(solid)), ///
	    yline(.04 .08 .12, lcolor(gs14)) ///
		xline(2019.5,lpatter(dash)) xtitle("") ytitle("% Smokers") ///
		yticks(0(.04).12) ylabels(0(.04).12) ///
		legend(label(1 "Never Treated") label(2 "Early Treated") label(3 "Late Treated") rows(1)) ///
		graphregion(color(white) lcolor(none)) ///
		plotregion(lcolor(none))
restore


* Save state classifications. Kansas is classified here and excluded below.
preserve
collapse (max) never_treat early_treat post_treat, by(state)
gen str20 group = ""
replace group = "Never Treated" if never_treat
replace group = "Pre-2020 Law" if early_treat
replace group = "Treated Post 2020" if post_treat | state == 20
keep state group
rename state fips
save "data/state_treat.dta", replace
restore

drop if state == 20

gen byte treat_period = .
replace treat_period = 1 if early_treat
replace treat_period = 2 if post_treat
replace treat_period = 3 if never_treat

gen byte t21 = !missing(adoption_month, time) & time >= adoption_month

* Retain BRFSS interview rows in each merge.
merge m:1 state year using "data/controls/hansen_extend_controls.dta", ///
    keep(master match) nogen
merge m:1 state year using "data/controls/our_controls.dta", ///
    keep(master match) nogen

drop if treat_period == 1

* Unstacked TWFE
reghdfe smoker t21 $our_controls [pweight=_llcpwt], ///
    absorb(age state month year sex_h race) vce(cluster state)
regsave using smoker_twfe, ci replace

reghdfe smoke_every t21 $our_controls [pweight=_llcpwt], ///
    absorb(age state month year sex_h race) vce(cluster state)
regsave using daily_twfe, ci replace

save "data/regression_data.dta", replace

* Build one stack per policy adoption month.
levelsof adoption_month if post_treat, local(cohorts)
local ncohorts : word count `cohorts'
if `ncohorts' != 14 {
    display as error "Expected 14 adoption-month cohorts; found `ncohorts'."
    exit 459
}

tempfile stacked
local nstacks = 0

foreach cohort of local cohorts {
    preserve

    local cohort_year = year(dofm(`cohort'))
    keep if adoption_month == `cohort' | never_treat
    keep if inrange(year, `cohort_year' - 4, `cohort_year' + 2)

    gen int stack = `cohort'
    format stack %tm
    gen byte treat_group = adoption_month == `cohort'
    gen int event_year = year - `cohort_year'

    display as text "Treated states in stack " %tm `cohort'
    tabulate state if treat_group

    * Event year -1 is the omitted reference period.
    forvalues event = 2/4 {
        gen byte lead`event' = treat_group & event_year == -`event'
    }
    forvalues event = 0/2 {
        gen byte lag`event' = treat_group & event_year == `event'
    }

    if `nstacks' > 0 {
        append using "`stacked'"
    }
    quietly save "`stacked'", replace
    local ++nstacks

    restore
}

use "`stacked'", clear

egen long stack_year_fe  = group(stack year)
egen long stack_state_fe = group(stack state)

* Wing et al. stack-weight correction using the BRFSS survey weights.
rename _llcpwt weight

bysort stack: egen double popD_a = total(weight * (treat_group == 1))
bysort stack: egen double popC_a = total(weight * (treat_group == 0))
egen double popD = total(weight * (treat_group == 1))
egen double popC = total(weight * (treat_group == 0))

assert popD_a > 0 & popC_a > 0
gen double Q = 1
replace Q = (popD_a / popD) / (popC_a / popC) if treat_group == 0
gen double stack_weight = weight * Q

bysort stack: egen double chkD = total(stack_weight * (treat_group == 1))
bysort stack: egen double chkC = total(stack_weight * (treat_group == 0))
egen double chkD_all = total(stack_weight * (treat_group == 1))
egen double chkC_all = total(stack_weight * (treat_group == 0))
gen double share_diff = chkD / chkD_all - chkC / chkC_all
assert abs(share_diff) < 1e-8

save "data/stack_regression_data.dta", replace

* Stacked DiD
local stack_fe age month sex_h race stack_year_fe stack_state_fe

reghdfe smoker t21 $our_controls [pweight=stack_weight], ///
    absorb(`stack_fe') vce(cluster state)
regsave using smoker_trimmed, ci replace

reghdfe smoke_every t21 $our_controls [pweight=stack_weight], ///
    absorb(`stack_fe') vce(cluster state)
regsave using daily_trimmed, ci replace

* Stacked event studies
reghdfe smoker lead4 lead3 lead2 lag0 lag1 lag2 $our_controls ///
    [pweight=stack_weight], absorb(`stack_fe') vce(cluster state)
regsave using smoker_trimmed_event, ci replace

reghdfe smoke_every lead4 lead3 lead2 lag0 lag1 lag2 $our_controls ///
    [pweight=stack_weight], absorb(`stack_fe') vce(cluster state)
regsave using smoke_every_trimmed_event, ci replace

****************************************
*FIGURE 3A - COMBINED EVENT-STUDY GRAPH*
****************************************
preserve
clear
use smoker_trimmed_event.dta
gen spec = 1 
append using smoke_every_trimmed_event.dta
replace spec = 2 if missing(spec)
keep if strpos(var, "lead") | strpos(var, "lag")

set obs 14
replace coef = 0 if missing(coef)
replace var = "-1" if missing(var)
bysort spec: gen count = _n
replace spec = count if missing(spec)
drop count
replace var = subinstr(var,"lead","-",.)
replace var = subinstr(var,"lag","",.)

destring var, replace
sort spec var

replace var = var -.1 if spec == 1
replace var = var +.1 if spec == 2

twoway (scatter coef var if spec == 1,ms(circle)mc(black)) ///
	   (rcap ci_lower ci_upper var if spec == 1,lc(black)) ///
	   (scatter coef var if spec == 2,ms(triangle)mc(black)) ///
	   (rcap ci_lower ci_upper var if spec == 2,lc(black)), ///
	   xline(-.5,lp(dash)) ///
	   ylabel(-.15 -.1 -.05 0 .05 .1 .15) ///
       yline(-.15 -.1 -.05 0 .05 .1 .15, lcolor(gs14)) ///
       yline(0, lp(dash) lc(black)) ///
       ytitle("Change in outcome") ///
       xtitle("Event time (annual)") ///
       legend(order(1 "Current use" 3 "Daily use") ///
       rows(1) position(11) ring(0) colgap(2) ///
	   region(lcolor(black) lwidth(medthick))) ///
       plotregion(lcolor(none)) ///
	   graphregion(color(white)) ///
	   xscale(lcolor(black) lwidth(medthick)) ///
	   yscale(lcolor(black) lwidth(medthick))
restore

*LEAVE-ONE-OUT ANALSYS
set matsize 800
foreach st in 0 1 5 8 12 13 16 18 19 21 22 26 27 28 31 32 33 35 38 40 42 44 46 47 49 53 56{
preserve

drop if state == `st'

local output regressions
local fixed_effects age month sex_h race stack_year_fe stack_state_fe
foreach outcome in smoker {
    reghdfe `outcome' t21 $our_controls [pweight=stack_weight], ///
        absorb(`fixed_effects') vce(cluster state)
    if e(N) < _N {
        display as text "DiD used " e(N) " of " _N " stacked observations."
    }
    regsave using "`output'/`outcome'_loo_`st'.dta", ci replace
}
restore
}


*********************
*E-CIGARETTE RESULTS*
*********************

clear all
set more off
cd ""

local brfss "data/brfss_t21_ecig.dta"
local hansen "data/controls/hansen_extend_controls.dta"
local policies "data/controls/our_controls.dta"
local output "results_ecig"

local controls cig_tax_total ecig_taxstandTC_v2_st cigar_tax_large_total ///
    cigar_tax_little_total cig_ban_avg ecig_ban_avg cig_flavm_st ///
    ecig_flav_st cigar_flav_st alc_beer_tax_st marij_mml_st ///
    marij_receffect_st econ_unemploy_st demo_income_st demo_edu_HSorMore

foreach command in reghdfe regsave {
    capture which `command'
    if _rc {
        display as error "Install `command' and its dependencies before running this do-file."
        exit 199
    }
}
capture mkdir "`output'"

* State policy months. Arkansas (5) and Washington (53) share January 2020.
* Florida retains its October 2021 cohort and November 2021 exposure cutoff.
tempfile adoption stacked
input byte state int start_year byte start_month
 1 2021  9
 5 2020  1
 8 2020  8
12 2021 11
13 2020  9
16 2022  8
18 2020  8
19 2020  8
21 2020  5
22 2021  9
26 2022  9
27 2020  7
28 2020  8
31 2020 10
32 2021  7
33 2020  9
35 2020 10
38 2021  9
40 2020  7
42 2020  8
44 2021  8
46 2020  4
47 2021  2
49 2020  8
53 2020  1
56 2020  4
end

isid state
gen int exposure_month = ym(start_year, start_month)
gen int cohort_month = exposure_month
replace cohort_month = ym(2021, 10) if state == 12

* Read numeric cohort IDs from the policy table before sample restrictions.
levelsof cohort_month, local(cohorts)
local ncohorts : word count `cohorts'
assert `ncohorts' == 14

format exposure_month cohort_month %tm
keep state exposure_month cohort_month
save "`adoption'"

use "`brfss'", clear
keep if inrange(year, 2016, 2024) & inrange(state, 1, 56)
assert inrange(month, 1, 12)

* Remove a leftover temporary variable if present.
capture drop __000000
capture drop __00

gen post_treat = inlist(state, 1, 8, 12, 13, 16, 18, 19, 21, 22, 26, 27, 28, 31, 32, 33, 35, 38, 40, 42, 44, 46, 47, 49, 56)
gen early_treat = inlist(state, 5, 6, 9, 10, 15, 17, 19, 23, 24, 25, 34, 36, 39, 41, 48, 50, 51, 53, 11)
gen never_treat = post_treat == 0 & early_treat == 0

rename current_user any_user

preserve 
gen treat_time = 1
replace treat_time = 2 if post_treat == 1
replace treat_time = 3 if never_treat == 1
collapse any_user [pweight=_llcpwt], by(year treat_time)
label define ttime_l 1 "Early Law" 2 "Post-2020 State Law" 3 "No State Law"
label values treat_time ttime_l
twoway (line any_user year if treat_time == 3, lpatter(dot) lcolor(black)) ///
	   (line any_user year if treat_time == 1, lcolor(black) lpattern(dash)) ///
	   (line any_user year if treat_time == 2, lcolor(black) lpattern(solid)), ///
		xline(2019.5) xtitle("") ytitle("Current use") ///
		yline(.05 .1 .15 .2 .25, lcolor(gs14)) ///
		yticks(0(.05).25) ylabels(0(.05).25) ///
		legend(label(1 "Never Treated") label(2 "Early Treated") label(3 "Late Treated") rows(1)) ///
		graphregion(color(white) lcolor(none)) ///
		plotregion(lcolor(none))
restore

* Use the harmonized sex variable if it is already in the input.
capture confirm numeric variable sex_h
if _rc {
    gen byte sex_h = sex if inlist(sex, 1, 2)
    replace sex_h = sex1 if missing(sex_h) & inlist(sex1, 1, 2)
    replace sex_h = sexvar if missing(sex_h) & inlist(sexvar, 1, 2)
}

* Retain the original cigarette-response exclusions and smoking indicator.
* Resolve the exact smoking-frequency variable name before using it.
local smoking_day smokday2
capture confirm numeric variable `smoking_day', exact
if _rc {
    local smoking_day smokday
    confirm numeric variable `smoking_day', exact
}

drop if inlist(smoke100, 7, 9)
drop if inlist(`smoking_day', 7, 9)

gen byte smoker = inlist(`smoking_day', 1, 2) & smoke100 == 1
tabulate smoker

merge m:1 state using "`adoption'", keep(master match) nogen

gen byte control_state = inlist(state, 2, 4, 29, 30, 37, 45, 54, 55)
keep if control_state | !missing(cohort_month)
assert missing(cohort_month) == control_state

gen int interview_month = ym(year, month)
gen byte t21 = !missing(exposure_month) & interview_month >= exposure_month

* Consecutive vaping survey waves, preserving the original calendar year.
drop if year == 2019
gen int survey_wave = year - (year >= 2020)

foreach file in "`hansen'" "`policies'" {
    merge m:1 state year using "`file'", keep(master match)
    display as text "Coverage of `file' controls"
    tabulate _merge
    drop _merge
}

* Common complete-case sample for current and daily vaping.
rename any_user current_user
drop if missing(current_user, daily_user, age, sex_h, race, _llcpwt)
drop if _llcpwt <= 0
foreach covariate of local controls {
    confirm numeric variable `covariate'
    drop if missing(`covariate')
}
assert inlist(current_user, 0, 1) & inlist(daily_user, 0, 1)

* Preserve existing backups on reruns.
foreach stem in regression_data_ecig stack_regression_data_ecig {
    capture confirm file "data/smoking_`stem'.dta"
    if _rc {
        capture confirm file "data/`stem'.dta"
        if !_rc {
            preserve
            use "data/`stem'.dta", clear
            capture confirm numeric variable smoker
            if !_rc {
                copy "data/`stem'.dta" "data/smoking_`stem'.dta"
            }
            restore
        }
    }
}

capture confirm variable time_linear
if _rc {
    gen int time_linear = interview_month - ym(2016, 1)
}

preserve
* West Virginia is ineligible as a control in 2024.
drop if state == 54 & year == 2024
save "data/regression_data_ecig.dta", replace
restore

* Build one stack per adoption month with usable treated and control data.
local nstacks = 0
foreach cohort of local cohorts {
    preserve

    local adoption_year = year(dofm(`cohort'))
    local adoption_wave = `adoption_year' - (`adoption_year' >= 2020)

    keep if cohort_month == `cohort' | control_state

    * Exclude West Virginia from stacks whose windows reach 2024.
    if `adoption_year' + 2 >= 2024 {
        drop if state == 54
    }

    gen byte cohort_treated = cohort_month == `cohort'
    gen int event_wave = survey_wave - `adoption_wave'
    keep if inrange(event_wave, -3, 2)

    * Require an observed reference wave and at least one full post year.
    bysort state: egen byte has_base = max(event_wave == -1)
    bysort state: egen byte has_post = max(inrange(event_wave, 1, 2))
    keep if has_base & has_post
    drop has_base has_post

    if `cohort' == ym(2020, 1) {
        foreach fips in 5 53 {
            quietly count if state == `fips' & cohort_treated
            display as text "January 2020 cohort: FIPS `fips' has " ///
                as result r(N) as text " eligible interviews."
        }
    }

    quietly count if cohort_treated
    local ntreated = r(N)
    quietly count if !cohort_treated
    local ncontrols = r(N)

    if `ntreated' > 0 & `ncontrols' > 0 {
        gen int stack = `cohort'
        format stack %tm

        gen byte lead3 = cohort_treated & event_wave == -3
        gen byte lead2 = cohort_treated & event_wave == -2
        * Wave -1 is the reference. Wave 0 is the adoption year.
        forvalues k = 0/2 {
            gen byte lag`k' = cohort_treated & event_wave == `k'
        }

        if `nstacks' > 0 {
            append using "`stacked'"
        }
        quietly save "`stacked'", replace
        local ++nstacks
    }
    else {
        display as text "Skipping cohort " %tm `cohort' ///
            ": no eligible treated or control observations."
    }

    restore
}

if `nstacks' == 0 {
    display as error "No stack has both treated and control observations."
    exit 2000
}

display as text "Retained `nstacks' of `ncohorts' candidate stacks."

use "`stacked'", clear
egen long stack_year_fe = group(stack year)
egen long stack_state_fe = group(stack state)

* Count distinct states by stack and wave before singleton drops.
egen byte state_wave_tag = tag(stack cohort_treated event_wave state)
display as text "Treated states by event wave and stack"
tabulate event_wave stack if state_wave_tag & cohort_treated
display as text "Control states by event wave and stack"
tabulate event_wave stack if state_wave_tag & !cohort_treated

* Survey-weight share correction across the retained stacks.
bysort stack: egen double popD_a = total(_llcpwt * cohort_treated)
bysort stack: egen double popC_a = total(_llcpwt * (1 - cohort_treated))
egen double popD = total(_llcpwt * cohort_treated)
egen double popC = total(_llcpwt * (1 - cohort_treated))

gen double stack_weight = _llcpwt
replace stack_weight = _llcpwt * (popD_a / popD) / (popC_a / popC) ///
    if !cohort_treated
assert stack_weight > 0 & !missing(stack_weight)

bysort stack: egen double chkD = total(stack_weight * cohort_treated)
bysort stack: egen double chkC = total(stack_weight * (1 - cohort_treated))
egen double chkD_all = total(stack_weight * cohort_treated)
egen double chkC_all = total(stack_weight * (1 - cohort_treated))
assert abs(chkD / chkD_all - chkC / chkC_all) < 1e-8

save "data/stack_regression_data_ecig.dta", replace

* Stacked DiD and survey-wave event studies.
local fixed_effects age month sex_h race stack_year_fe stack_state_fe
foreach outcome in current_user daily_user {
    reghdfe `outcome' t21 `controls' [pweight=stack_weight], ///
        absorb(`fixed_effects') vce(cluster state)
    if e(N) < _N {
        display as text "DiD used " e(N) " of " _N " stacked observations."
    }
    regsave using "`output'/`outcome'_trimmed.dta", ci replace

    reghdfe `outcome' lead3 lead2 lag0 lag1 lag2 `controls' ///
        [pweight=stack_weight], absorb(`fixed_effects') vce(cluster state)
    if e(N) < _N {
        display as text "Event study used " e(N) " of " _N " stacked observations."
    }
    regsave using "`output'/`outcome'_event_trimmed.dta", ci replace
}

* Combined event-study graph using this run's saved estimates.
preserve

use "`output'/current_user_event_trimmed.dta", clear
gen byte spec = 1
append using "`output'/daily_user_event_trimmed.dta"
replace spec = 2 if missing(spec)

keep if inlist(var, "lead3", "lead2", "lag0", "lag1", "lag2")
keep if !missing(coef, ci_lower, ci_upper) & ci_lower < ci_upper

gen double plot_wave = .
replace plot_wave = -real(substr(var, 5, .)) if substr(var, 1, 4) == "lead"
replace plot_wave =  real(substr(var, 4, .)) if substr(var, 1, 3) == "lag"

* Add the omitted reference point explicitly for each outcome.
forvalues outcome_spec = 1/2 {
    local next = _N + 1
    set obs `next'
    replace spec = `outcome_spec' in `next'
    replace plot_wave = -1 in `next'
    replace coef = 0 in `next'
}

replace plot_wave = plot_wave - .1 if spec == 1
replace plot_wave = plot_wave + .1 if spec == 2

twoway ///
    (scatter coef plot_wave if spec == 1, ms(circle) mc(black)) ///
    (rcap ci_lower ci_upper plot_wave if spec == 1, lc(black)) ///
    (scatter coef plot_wave if spec == 2, ms(triangle) mc(black)) ///
    (rcap ci_lower ci_upper plot_wave if spec == 2, lc(black)), ///
    xline(-.5, lp(dash)) ///
    xlabel(-3(1)2) ///
    ylabel(-.15 -.1 -.05 0 .05 .1 .15) ///
    yline(-.15 -.1 -.05 0 .05 .1 .15, lcolor(gs14)) ///
    yline(0, lp(dash) lc(black)) ///
    ytitle("Change in outcome") ///
    xtitle("Event time (annual)") ///
    legend(order(1 "Current use" 3 "Daily use") ///
        rows(1) position(11) ring(0) colgap(2) ///
        region(lcolor(black) lwidth(medthick))) ///
    plotregion(lcolor(none)) graphregion(color(white)) ///
    xscale(lcolor(black) lwidth(medthick)) ///
    yscale(lcolor(black) lwidth(medthick))

restore



set matsize 800
foreach st in 0 1 5 8 12 13 16 18 19 21 22 26 27 28 31 32 33 35 38 40 42 44 46 47 49 53 56{
preserve

drop if state == `st'

local output regressions
local fixed_effects age month sex_h race stack_year_fe stack_state_fe
foreach outcome in current_user {
    reghdfe `outcome' t21 `controls' [pweight=stack_weight], ///
        absorb(`fixed_effects') vce(cluster state)
    if e(N) < _N {
        display as text "DiD used " e(N) " of " _N " stacked observations."
    }
    regsave using "`output'/`outcome'_loo_`st'.dta", ci replace
}
restore
}


local i = 1
clear
gen state = .
gen spec = .
gen model = .

foreach st in 0 1 5 8 12 13 16 18 19 21 22 26 27 28 31 32 33 35 38 40 42 44 46 47 49 53 56{
append using regressions\smoker_loo_`st'
replace model = 1 if missing(model)
append using regressions\current_user_loo_`st'
replace model = 2 if missing(model)
replace state = `st' if missing(state)
replace spec = `i' if missing(spec)
local i = `i' + 1
}


keep if var == "t21"

label define state_l 1 "Main" 2 "AL" 3 "AR" 4 "CO" 5 "FL" 6 "GA" 7 "ID" 8 "IN" 9 "IA" 10 "KY" 11 "LA" 12 "MI" ///
 13 "MN" 14 "MS" 15 "NE" 16 "NV" 17 "NH" 18 "NM" 19 "ND" 20 "OK" 21 "PA" 22 "RI" 23 "SD" 24 ///
 "TN" 25 "UT" 26 "WA" 27 "WV"
label values spec state_l

replace spec = spec - .15 if model == 1
replace spec = spec + .15 if model == 2

twoway (scatter coef spec if model == 1,msymbol(circle) mcolor(gs2) mlabel("")) ///
	(rcap ci_lower ci_upper spec if model == 1, lcolor(gs2) lwidth(thin)) ///
	(scatter coef spec if model == 2,msymbol(diamond) msize(small) mcolor(gs2) mlabel("")) ///
	(rcap ci_lower ci_upper spec if model == 2, lcolor(gs2) lwidth(thin)), ///
    ylabel(-.1 -.05 .00 .05 .1) ///
    yline(-.1 -.05 .00 .05 .1, lcolor(gs14)) ///
	yticks(-.1(.05).1) ylabels(-.1(.05).1) ///
	yline(0,lp(dash)) xticks(1(1)27) xlabels(1(1)27) ///
    xlabel(, valuelabel labsize(small)) ///
	xtitle("Omitted States") ///
    legend(order(1 "Current smoking" 3 "Current vaping")) ///
    graphregion(color(white)) ///
    plotregion(color(white)) ///
	xsize(20) ysize(6.67)
		 
		   
**************************
*ROBUSTNESS CHECKS FIGURE*
**************************

* Adult BRFSS robustness figure for current smoking and current vaping.
* Run work_on_revisions_ajhe_ecig.do first, from the project root.
clear all
set more off

local output "regressions"
local smoking_pre "data/smoking_regression_data.dta"
local smoking_stack "data/smoking_stack_regression_data.dta"
local vaping_pre "data/regression_data_ecig.dta"
local vaping_stack "data/stack_regression_data_ecig.dta"
* Optional variables can come from the existing inputs or from a supplemental
* state-year-month dataset (unique on state year month). Set its path here.
* Graded treatment is constructed below using the original state scores.
local supplemental ""
local intensity tob21_cntywt
local grade t21_cont
local covid_file "data/nytcovid.dta"
local covid cases_avg_per covid_death_rate

local controls cig_tax_total ecig_taxstandTC_v2_st cigar_tax_large_total ///
    cigar_tax_little_total cig_ban_avg ecig_ban_avg cig_flavm_st ///
    ecig_flav_st cigar_flav_st alc_beer_tax_st marij_mml_st ///
    marij_receffect_st econ_unemploy_st demo_income_st demo_edu_HSorMore
local hansen demo_earnings_st econ_unemploy_st cig_tax_total ///
    cig_TreatEfW_st cig_TreatEfR_st cig_TreatEfB_st ecig_taxstandTC_v2_st ///
    alc_beer_tax_st marij_mml_st marij_receffect_st

foreach cmd in reghdfe boottest {
    capture which `cmd'
    if _rc {
        display as error "Install `cmd' and its dependencies before running this do-file."
        exit 199
    }
}
foreach path in "`smoking_pre'" "`smoking_stack'" "`vaping_pre'" "`vaping_stack'" {
    capture confirm file "`path'"
    if _rc {
        display as error "Missing `path'. Run the preparation script or set the input paths above."
        exit 601
    }
}
capture mkdir "`output'"

* Prepare a unique state-quarter lookup from the original NYT data.
tempfile covid_lookup
local have_covid_lookup 0
capture confirm file "`covid_file'"
if !_rc {
    use fips yq COVIDDeathsPerCap cases_avg_per using "`covid_file'", clear
    isid fips yq
    rename fips state
    rename COVIDDeathsPerCap covid_death_rate
    save "`covid_lookup'"
    local have_covid_lookup 1
}
else {
    display as text "NYT file missing at `covid_file'. Trying rates already in the stacked inputs."
}

tempname results ci predictions prediction_vce
tempfile estimates
postfile `results' str16 spec str16 outcome byte spec_num byte point ///
    double coef ci_lower ci_upper N using "`estimates'"

foreach series in smoking vaping {
    local outcome smoker
    local sex sex
    if "`series'" == "vaping" {
        local outcome current_user
        local sex sex_h
    }
    local demo age month `sex' race

    use "``series'_pre'", clear
    regress `outcome' t21 `controls' i.age i.month i.`sex' i.race ///
        i.year i.state [pweight=_llcpwt], vce(cluster state)
    local b = _b[t21]
    local halfwidth = invttail(e(df_r), .025) * _se[t21]
    post `results' ("twfe") ("`series'") (9) (1) ///
        (`b') (`b' - `halfwidth') (`b' + `halfwidth') (e(N))

    use "``series'_stack'", clear
    if "`supplemental'" != "" {
        merge m:1 state year month using "`supplemental'", keep(master match)
        tabulate _merge
        drop _merge
    }
    if `have_covid_lookup' {
        capture drop yq
        gen int yq = yq(year, ceil(month / 3))
        format yq %tq
        foreach rate of local covid {
            capture drop `rate'
        }
        merge m:1 state yq using "`covid_lookup'", keep(master match) gen(covid_merge)
        display as text "NYT COVID merge coverage for `series' by interview year"
        tabulate year covid_merge
        drop covid_merge
    }
    foreach rate of local covid {
        capture confirm numeric variable `rate'
        if !_rc {
            replace `rate' = 0 if missing(`rate')
        }
    }
    * Reproduce the original unweighted mean-ratio normalization on this
    * outcome's full stacked input, before regression-specific exclusions.
    * Use the original smoking grade variable if that file already has it.
    if "`series'" == "vaping" {
        capture drop `grade'
    }
    capture confirm numeric variable `grade'
    if _rc {
        gen double `grade' = t21
        replace `grade' = 2 if inlist(state, 1, 13, 16, 21, 32, 33, 42, 47, 49, 54) & t21 == 1
        replace `grade' = 3 if inlist(state, 18, 20, 22, 44) & t21 == 1
        replace `grade' = 4 if inlist(state, 8, 27) & t21 == 1
        quietly summarize t21, meanonly
        local binary_mean = r(mean)
        quietly summarize `grade', meanonly
        if r(mean) > 0 & !missing(r(mean)) {
            local grade_scale = `binary_mean' / r(mean)
            replace `grade' = `grade' * `grade_scale'
            quietly summarize `grade', meanonly
            assert abs(r(mean) - `binary_mean') < 1e-10
        }
    }
    local survey_weight _llcpwt
    if "`series'" == "smoking" {
        capture confirm numeric variable weight
        if !_rc {
            local survey_weight weight
        }
    }
    capture confirm numeric variable time_linear
    if _rc {
        gen int time_linear = ym(year, month) - ym(2016, 1)
    }
    local stack_fes stack_year_fe stack_state_fe
    local indicators i.age i.month i.`sex' i.race i.stack_year_fe i.stack_state_fe

    if "`series'" == "vaping" {
        reghdfe `outcome' t21 `controls' [pweight=stack_weight], ///
            absorb(`demo' `stack_fes') vce(cluster state)
    }
    else {
        regress `outcome' t21 `controls' `indicators' ///
            [pweight=stack_weight], vce(cluster state)
    }
    gen byte preferred_sample = e(sample)
    local b = _b[t21]
    local halfwidth = invttail(e(df_r), .025) * _se[t21]
    post `results' ("preferred") ("`series'") (10) (1) ///
        (`b') (`b' - `halfwidth') (`b' + `halfwidth') (e(N))

    * Bootstrap the same preferred sample with explicit fixed effects.
    regress `outcome' t21 `controls' `indicators' if preferred_sample ///
        [pweight=stack_weight], vce(cluster state)
    local b = _b[t21]
    local n = e(N)
    boottest t21=0, reps(10001) seed(260411) bootcluster(state) level(95) nograph
    matrix `ci' = r(CI)
    * Keep each component of the confidence set, including disconnected sets.
    local segments = rowsof(`ci')
    forvalues j = 1/`segments' {
        post `results' ("wild_cb") ("`series'") (7) (`j' == 1) ///
            (`b') (`ci'[`j',1]) (`ci'[`j',2]) (`n')
    }

    * Retain Hansen's stack-state clustering and original survey weights.
    * Compare average predicted probabilities at t21 = 1 and t21 = 0.
    local hansen_missing ""
    foreach x of local hansen {
        capture confirm numeric variable `x'
        if _rc {
            local hansen_missing "`hansen_missing' `x'"
        }
    }
    if "`hansen_missing'" == "" {
        logit `outcome' ib0.t21 `hansen' c.time_linear##i.age ///
            i.month i.`sex' i.race i.stack_year_fe i.stack_state_fe ///
            [pweight=`survey_weight'], vce(cluster stack_state_fe)
        if e(converged) != 1 | missing(_se[1.t21]) | _se[1.t21] <= 0 {
            display as error "Skipping `series' Hansen model. Logit did not converge or t21 is not estimable."
        }
        else {
            local n = e(N)
            margins, at(t21=(0 1)) post
            matrix `predictions' = e(b)
            matrix `prediction_vce' = e(V)
            assert colsof(`predictions') == 2
            local effect = `predictions'[1,2] - `predictions'[1,1]
            * Delta-method variance for the difference of the two margins.
            local variance = `prediction_vce'[2,2] + `prediction_vce'[1,1] ///
                - 2 * `prediction_vce'[1,2]
            local se = sqrt(`variance')
            if missing(`effect', `se') | `se' <= 0 {
                display as error "Skipping `series' Hansen model. The probability contrast has no usable standard error."
            }
            else {
                local halfwidth = invnormal(.975) * `se'
                post `results' ("hansen") ("`series'") (8) (1) ///
                    (`effect') (`effect' - `halfwidth') (`effect' + `halfwidth') (`n')
            }
        }
    }
    else {
        display as error "Skipping `series' Hansen model. Missing:`hansen_missing'"
    }

    foreach spec in continuous unweighted asltrends nocontrols grades covid {
        local treatment t21
        local rhs `controls'
        local weights "[pweight=stack_weight]"
        local extra ""
        local row 6
        if "`spec'" == "continuous" {
            local treatment `intensity'
        }
        if "`spec'" == "unweighted" {
            local weights ""
            local row 5
        }
        if "`spec'" == "asltrends" {
            local extra c.time_linear##i.age
            local row 4
        }
        if "`spec'" == "nocontrols" {
            local rhs ""
            local row 3
        }
        if "`spec'" == "grades" {
            local treatment `grade'
            local row 2
        }
        if "`spec'" == "covid" {
            local rhs `controls' `covid'
            local row 1
        }

        local available 1
        foreach x in `treatment' `rhs' {
            capture confirm numeric variable `x'
            if _rc {
                display as error "Skipping `series' `spec'. Missing variable: `x'"
                local available 0
            }
        }
        if !`available' {
            continue
        }
        quietly summarize `treatment' if !missing(`outcome'), meanonly
        if r(N) == 0 | r(min) == r(max) {
            display as error "Skipping `series' `spec'. Treatment has no usable variation."
            continue
        }

        regress `outcome' `treatment' `rhs' `indicators' `extra' ///
            `weights', vce(cluster state)
        local b = _b[`treatment']
        local halfwidth = invttail(e(df_r), .025) * _se[`treatment']
        post `results' ("`spec'") ("`series'") (`row') (1) ///
            (`b') (`b' - `halfwidth') (`b' + `halfwidth') (e(N))
    }
}
postclose `results'

use "`estimates'", clear
assert !missing(coef, ci_lower, ci_upper) & ci_lower <= coef & ///
    coef <= ci_upper if spec != "wild_cb"
gen str16 dv = cond(outcome == "smoking", "Current smoking", "Current vaping")
gen double plot_y = spec_num + cond(outcome == "smoking", .11, -.11)
label define robustness 10 "Preferred specification [1]" ///
    9 "Two-way fixed effects" 8 "Hansen et al. (2023) model" ///
    7 "[1] with alternative SEs" 6 "[1] with local T21 coverage" ///
    5 "[1] without survey weights" 4 "[1] with age-specific trends" ///
    3 "[1] with no controls" 2 "[1] with T21 score card" ///
    1 "[1] with COVID controls"
label values spec_num robustness
label values plot_y robustness
levelsof spec_num if !missing(coef), local(ticks)
sort spec_num outcome
save "`output'/robustness_coefficients.dta", replace

* Infinite or unavailable CI endpoints remain missing in the saved results.
* Draw finite intervals and show their point estimates where available.
count if spec == "wild_cb" & missing(ci_lower, ci_upper)
if r(N) {
    display as text "Bootstrap segments with unbounded or missing endpoints are omitted from the plot."
}

replace spec_num = spec_num + .1 if dv == "Current smoking"
replace spec_num = spec_num - .1 if dv == "Current vaping"

set scheme s1mono
graph set window fontface "Times New Roman"
graph set eps fontface Timestwoway 

twoway (scatter spec_num coef if dv == "Current smoking", mcolor(black)) ///
	   (rcap ci_upper ci_lower spec_num if dv == "Current smoking", horizontal lcolor(black)) ///
	   (scatter spec_num coef if dv == "Current vaping", mcolor(black) ms(diamond)) ///
	   (rcap ci_upper ci_lower spec_num if dv == "Current vaping", horizontal lcolor(black)), ///
       xline(0,lpattern(solid)lc(black)) ylabel(1 2 3 4 5 6 7 8 9 10,valuelabel angle(horizontal) noticks) ///
	   xticks(-.1(.05).1) xlabels(-.1(.05).1) xtitle("Change in outcome") xscale(alt) /// ///
	   legend(order(1 "Current smoking" 3 "Current vaping")position(6) ring(1) row(1)) ///
	   ytitle("") graphregion(color(white) lstyle(none)) ///
	   plotregion(lcolor(none) fcolor(none)) yscale(noline) /// 
	   xsize(10) ysize(15) scale(0.85)

graph export "`output'/robustness_figure.pdf", replace
graph save "`output'/robustness_figure.gph", replace

	
