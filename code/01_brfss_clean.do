********************************************************************************
* 01_brfss_clean.do
* Flynn, Pesko, and Saenz (2026)
* "Do State Laws Add Value Under a Federal Floor? Evidence from Tobacco 21"
*
* PURPOSE:
*   Imports and cleans raw BRFSS survey data (2009-2024) for the adult sample
*   analysis (ages 18-20). Produces the cleaned analysis file brfss_t21.dta.
*
* INPUTS:
*   data\CDBRFS09.XPT, data\CDBRFS10.XPT  -- BRFSS public use files, 2009-2010
*   data\LLCP[year].XPT                   -- BRFSS public use files, 2011-2024
*   (Raw XPT files available from CDC: https://www.cdc.gov/brfss/annual_data)
*
* OUTPUTS:
*   data\brfss_t21.dta   -- Cleaned, appended BRFSS panel (2009-2024),
*                           restricted to adults ages 18-20, with harmonized
*                           smoking and e-cigarette variables
*
* NOTES:
*   - BRFSS file naming conventions changed after 2010 (CDBRFS -> LLCP);
*     the two loops handle each format separately.
*   - The e-cigarette question (ecignow) is missing in some years; it is
*     created as missing where absent so the append does not fail.
*   - Survey weight variable also changed over time (_finalwt -> _llcpwt);
*     both are retained and harmonized at the end.
*   - The e-cigarette response code 4 is recoded to 3 to align response
*     categories consistently across survey years.
********************************************************************************

cd "C:\Users\flynn\Dropbox\Miami University\Research\"

foreach year in 09 10 {
clear
import sasxport data\CDBRFS`year'.XPT

keep _state iday imonth iyear age educa income race sex smokday smoke100 _smoker _finalwt

destring iday imonth iyear, replace
keep if age >= 18 & age <= 20

save data\brfss_20`year'.dta, replace
}

forvalues year = 2011(1)2024 {
clear
import sasxport data\LLCP`year'.XPT

*if ecignow is missing, this creates it and logs it as missing
cap gen ecignow = .

cap rename _age80 age
cap rename _race race
cap rename _race1 race

keep _state iday imonth iyear age educa income race sex smokday smoke100 _smoker _llcpwt ecignow*

destring iday imonth iyear, replace
keep if age >= 18 & age <= 20

save Tobacco21\data\brfss_`year'.dta, replace
}



clear 
forvalues year = 2009(1)2024{
append using Tobacco21\data\brfss_`year'.dta
}

rename iyear year 
rename iday day
rename imonth month
rename _state state

drop if year == 2025
keep if age >= 18 & age <= 20

destring month year, replace

*coordinate variables across years
gen byte sex_h = sex if inlist(sex, 1, 2)
replace sex_h = sex1 if missing(sex_h) & inlist(sex1, 1, 2)
replace sex_h = sexvar if missing(sex_h) & inlist(sexvar, 1, 2)

drop if year == 2025
drop if state > 57

*drop if missing smoke100 or smokday2
drop if smoke100 == 7 | smoke100 == 9
drop if smokday == 7 | smokday == 9

*smoking participation variable
gen smoker = 0
replace smoker = 1 if inlist(smokday,1,2) & smoke100 == 1
tab smoker

*smokes every day
gen smoke_every_day = 0
replace smoke_every_day = 1 if smokday == 1

save Tobacco21\data\brfss_t21.dta, replace


clear 
forvalues year = 2016(1)2024{
append using Tobacco21\data\brfss_`year'.dta
}

rename iyear year 
rename iday day
rename imonth month
rename _state state

destring month year, replace

*coordinate variables across years
gen byte sex_h = sex if inlist(sex, 1, 2)
replace sex_h = sex1 if missing(sex_h) & inlist(sex1, 1, 2)
replace sex_h = sexvar if missing(sex_h) & inlist(sexvar, 1, 2)

* Harmonize status: 0 = no current use, 1 = some days, 2 = every day.
tempvar ecig_status
generate byte `ecig_status' = .

* 2016–2018 and 2020: never-users skip the follow-up question.
replace `ecig_status' = 0 if inlist(year, 2016, 2017, 2018, 2020) ///
    & (ecigaret == 2 | (ecigaret == 1 & ecignow == 3))
replace `ecig_status' = 1 if inlist(year, 2016, 2017, 2018, 2020) ///
    & ecigaret == 1 & ecignow == 2
replace `ecig_status' = 2 if inlist(year, 2016, 2017, 2018, 2020) ///
    & ecigaret == 1 & ecignow == 1

* 2019: leave missing.

* 2021
replace `ecig_status' = 0 if year == 2021 & inlist(ecignow1, 3, 4)
replace `ecig_status' = 1 if year == 2021 & ecignow1 == 2
replace `ecig_status' = 2 if year == 2021 & ecignow1 == 1

* 2022–2023
replace `ecig_status' = 0 if inlist(year, 2022, 2023) & inlist(ecignow2, 1, 4)
replace `ecig_status' = 1 if inlist(year, 2022, 2023) & ecignow2 == 3
replace `ecig_status' = 2 if inlist(year, 2022, 2023) & ecignow2 == 2

* 2024
replace `ecig_status' = 0 if year == 2024 & inlist(ecignow3, 1, 4)
replace `ecig_status' = 1 if year == 2024 & ecignow3 == 3
replace `ecig_status' = 2 if year == 2024 & ecignow3 == 2

generate byte non_user     = (`ecig_status' == 0) if !missing(`ecig_status')
generate byte daily_user   = (`ecig_status' == 2) if !missing(`ecig_status')
generate byte current_user = inlist(`ecig_status', 1, 2) if !missing(`ecig_status')

label variable non_user     "No current e-cigarette use (never or former)"
label variable daily_user   "Uses e-cigarettes every day"
label variable current_user "Uses e-cigarettes every day or some days"

* Check coverage and consistency.
tabulate year current_user, missing
assert non_user + current_user == 1 if !missing(current_user)
assert daily_user <= current_user if !missing(current_user)

keep if age >= 18 & age <= 20
tabstat non_user, by(year)
tabstat current_user, by(year)
tabstat daily_user, by(year)
drop if year == 2025
drop if state > 57

save Tobacco21\data\brfss_t21_ecig.dta, replace
