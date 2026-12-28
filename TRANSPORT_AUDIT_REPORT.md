# Transport and Public Services Audit - 0.5.0 to 0.5.1
Done by the same assistant that wrote the code, so not truly independent. **No GDScript was executed**; Godot was not available.

## Verdict: NOT PASSED YET
It passes when the CI tests are green and the phone checks succeed.

## Update: first CI run (0.5.1)
The game code compiled and passed every behaviour check. Two tests were wrong and are corrected in 0.5.2. Phone testing is still required.

## Found and fixed
| Severity | Problem in 0.5.0 | Evidence | Fix |
|---|---|---|---|
| High | Passing vehicles would shake 2.2 m side to side | Python copy of the drawing maths | lane taken from the route |
| High | Some routes crossed water | 7 of 1,500 sampled routes in a Python copy | road graph used over water and between settlements |
| High | Police, fire and hospital posts could drain as staff retired or left | code | refilled daily, schools too |
| High | One household car could be used by two people at once, from anywhere | code | one driver, from where it is parked |
| Medium | Broken household vehicles could never be repaired | code | overnight repair when affordable |
| Medium | Skipping time could put the player on a long-gone bus | code | waits for the next one |
| Medium | Distant patients left hospital immediately | code | stay until treated |
| Medium | Early commuters slept through their departure | code | wake for the journey; early arrivals are not paid |
| Medium | Parking at the garage could be fined | code | forecourt is legal |
| Medium | Vehicles could be driven through doorways; driven on water | code | blocked; stalls |
| Medium | Responders travelled in straight lines through buildings | code | follow routes |
| Medium | Long routes were re-measured for every figure every frame | code | distances stored once |
| Low | No way to sell a vehicle; pooled figures could freeze; repeated parking tickets | code | fixed |

## Coverage
| Area | Status |
|---|---|
| Walking, running | earlier tests; no change |
| Ownership, purchase, sale, fuel, repair | CI tests |
| Traffic | visual faults fixed; still no junctions or collisions; not testable without a screen |
| Navigation | CI samples homes to work, shops, hospitals and schools |
| Buses, fares, parking | CI tests |
| Police, fire, hospitals, schools, town hall | CI tests (town hall counter not tested) |
| Resident travel and schedules | CI: workers reaching work over two days |
| Economy | ledger audit in CI |
| Android performance | one costly pattern removed; **not measured** |
