# NPC System Audit - 0.3.0 to 0.3.1
Done by the same assistant that wrote the code, so not truly independent. **No GDScript was executed**; Godot was not available.

## Verdict: NOT PASSED YET
It passes only when the CI tests are green and the phone checks succeed. Do not start the next phase before that.

## Update: first CI run (0.3.1)
The code compiled and all checks but one passed, including routines, two-week health, cleaning, debt and the money ledger. The failure was a real defect in save repair (one-sided partnership), fixed in 0.3.2 and awaiting a re-run.

## Method
Code review, plus a Python copy of the decision rules run for up to 120 days (753 residents, fixed tiers, substitute random numbers and terrain). It approximates behaviour; it does not prove the GDScript works.

## Found and fixed
| Severity | Finding in 0.3.0 | Evidence | Fix |
|---|---|---|---|
| High | Far residents never recovered from illness | mirror: 174 of 552 below 30 health after 120 days | recovery in the far tier |
| High | Far households never cleaned | mirror: cleanliness 0 | chores in the far tier |
| High | Re-sorting changed update slots, starving residents | mirror gap up to 932 minutes | stable slots |
| Medium | Far students did not learn | code | added |
| Medium | Workers left home only when the shift began; last block could be paid past shift end | code | leave early; block ends with shift |
| Medium | Young children went out alone | code | they stay home |
| Medium | Education never led to a better job | code | career moves (rare: jobs are similar) |
| Medium | Only food was bought; savings grew without limit | mirror | household goods, rent, surplus spending |
| Medium | No way to check money consistency | code | ledger and test |
| Medium | A damaged save could leave broken references | code | repair on load |
| Low | Friendship recorded in only one history | code | both |
| Low | All residents sorted every retier | code | only the nearby ones |

## Mirror results with 0.3.1 rules (60 days)
All 461 employed residents slept at home, ate and worked at their job over three watched days. Ledger error 0.00. One resident below 30 health. Update gap at most 60 minutes.

## By area
| Area | Status |
|---|---|
| Identities, duplicates, save/load | repair added; CI tests |
| Routines, needs, daily activities | mirror passes; CI test |
| Households, family | consistency test; no births, deaths or moving |
| Jobs, income, finances | ledger balances in mirror; prices untuned |
| Social | friendships and partnerships; no decay |
| Education, skills | learning works; skills do not yet affect pay |
| Long term | mirror 120 days; CI 17 days |
| Scale | CI measures about 30 and 90 households per settlement; phone unmeasured |
