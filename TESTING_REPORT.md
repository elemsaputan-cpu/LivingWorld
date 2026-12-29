# Testing Report - 0.7.0

## Previous version (reported by owner)
0.6.0 passed the phone checklist: 75 FPS (especially idle) to 100.

## Performed now (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, ZIP against source | pass |
| Character model: nothing visible remains near the first-person camera (geometry check) | pass |

No society behaviour was executed or simulated.

## Written for CI, not yet run
All earlier tests (with daily society events held still), plus: calendar, weather changes, day and night, storm travel, tax changes, birth, household ending, newcomers, construction, disaster, festival, six game months with consistency and balanced books, save/load, offline cap, no double replay, reopening, backwards clock.

## Not verified
Compilation, APK, appearance of weather and lighting, real Android pause, close and reopen behaviour, performance.

## Phone checklist
1. Your save loads; Menu > Save.
2. First person shows no circle. Menu and panels are clear and not cut off.
3. Watch a day pass: night, morning, date changing, rain.
4. Play to midnight; read the news under Life.
5. Press Home for two minutes, return: a catch-up message appears.
6. Swipe the app away, wait, reopen: it resumes where you were, later in time.
7. Report FPS idle and moving, and any pause at midnight or on reopening.

---
Earlier reports for reference:

# Testing Report - 0.6.0

## Previous version (reported by owner)
0.5.2 built, installed and passed the phone checklist at 110 FPS.

## Performed now (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, ZIP against source | pass |
| Character file structure (accessors, animation key counts, buffer sizes) | pass |
| Software render of idle, walk, run and sit poses and four hairstyles | looks correct; **not Godot's importer or renderer** |

## Written for CI, not yet run
All earlier tests, plus: skeleton, four animations, appearance parts, creation, camera switching, walk/idle animation, needs and consequences, town hall and school in every settlement, Find, renting, sleep, wash, drink, daily rent, relaxing, buying a meal, chat, collapse, DRIVE button, lane spacing, save/load, balanced books.

## Not verified
Compilation, model import, APK, touch comfort, different screen shapes and notches, performance.

## Phone checklist
1. Create a character (or Load first, then create). Check it looks right and walks and runs.
2. View switches first and third person.
3. Buy a scooter, close the panel, press DRIVE, then PARK.
4. Find > Town hall, then School: follow the beam.
5. Rent a home; sleep, wash, eat and drink.
6. Watch two buses or cars meet: they pass side by side.
7. Check no buttons overlap or hide behind the screen's edges.
8. Save, close, reopen, Load.
9. Report FPS in the same Talisay spot.

---
Earlier reports for reference:

# Testing Report - 0.5.2

## Actual CI result for 0.5.1 (Godot 4.7.2, log supplied by owner)
The code compiled. All checks passed except two, both faults in the tests:
- the no-money purchase test ran with the player indoors, so the game refused for that reason;
- the station-emptying loop left some staff employed.

Confirmed by that run: 160 routes reach their destination, none cross water off a road or pass through another building; 459 of 459 workers reached work over two days; books balanced; ten days of trips included walking, jeep, bus, scooter and car; 100 of 100 emergencies resolved.
The APK was not exported.

## 0.5.2
Static validator and ZIP comparison pass. The corrected tests are **not yet run**.

---
Earlier reports for reference:

# Testing Report - 0.5.1

## Performed (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, workflow shell syntax, ZIP against source | pass |
| Python copy of 0.5.0 same-settlement routes, 1,500 samples | 7 cross water; 0 pass through other buildings |
| Python copy of 0.5.0 lane drawing | sideways position alternates between +2.2 and -2.2 m |

The 0.5.1 route and drawing fixes have **not** been re-measured: the road-graph fallback is not reproduced outside Godot.

## Written for CI, not yet run
All earlier tests, plus: every bus leg connected; 40 homes to work, shop, hospital and school checked for arrival, water and buildings; one driver per car; overnight repair; no indoor driving; legal and illegal parking; selling; skipped bus; restaffing; distant patients; workers reaching work.

## Not verified
Compilation, APK, appearance of traffic, phone performance.

## Phone checklist
1. Vehicles passing you move smoothly in one lane.
2. Drive: you cannot enter buildings; water stalls you.
3. Park at a yellow post: no fine. Park on a highway: fine.
4. Take a bus; sell and rebuy a vehicle.
5. Watch residents near the river in Marisol: they cross on bridges.
6. Save, reopen, Load.
7. Report FPS at the same Talisay spot, slowest population minute and any pauses.

---
Earlier reports for reference:

# Testing Report - 0.5.0

## Previous version (reported by owner)
0.4.1 built and passed the phone checklist at 80 FPS, books balanced.

## Performed now (no Godot available)
tools/validate_project.py (including transport data), manual code review, workflow shell syntax and ZIP comparison: pass. **No transport or service behaviour was executed or simulated.**

## Written for CI, not yet run
All earlier tests, plus: staffed stations; resident mode choice and charges; vehicle purchase; driving with real input; fuel, repair and parking; a full bus journey; theft, fire and medical response; schools with and without teachers; enrolment; ten days of resident trips; money flows; balanced books; vehicle save/load.

## Phone checklist
1. Earlier features work; your save loads.
2. Buy a scooter, Drive, Park; fuel and condition fall; refuel and repair at a yellow post.
3. Take a bus from Talisay to Bagong Silang; fare charged once; you arrive.
4. See residents on vehicles and buses passing.
5. Enrol at a school; register at a town hall.
6. Watch the Travel panel for emergencies being resolved.
7. Save, reopen, Load: vehicle, fuel and money unchanged.
8. Report FPS (same Talisay spot), slowest build, slowest population minute and any midnight pause.

---
Earlier reports for reference:

# Testing Report - 0.4.1

## Performed (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, ZIP against source | pass |
| Python mirror of daily economy, 365 days, 265 households | sum of accounts 0; no negative balance or stock at any day; 5 households with loans at the end; 35 layoffs |

The mirror does not cover the ledger guards, arrears, save validation or interest, and is not a test of the game code.

## Written for CI, not yet run
All earlier tests, plus attacks: unknown recipient, unknown actor, outside-account borrowing, overdraft, self-transfer, assigning a balance, client changes, no records from failed actions, tax at charged price, price elasticity, inventory, arrears, back pay, full storage, loan reconciliation, eight further weeks, save/load comparison, edited books and a tampered save file.

## Phone checklist
1. Earlier features work; your save loads.
2. Money panel shows "Books balanced: yes" before and after several days.
3. Buy a business, raise prices a lot, and check its takings fall over the following days.
4. Save, close, reopen, Load: balances, loan, job and ownership match.
5. Report FPS, any pause at midnight and slowest population minute.

---
Earlier reports for reference:

# Testing Report - 0.4.0

## Previous version (reported by owner)
0.3.2 built and passed the phone checklist.

## Performed now (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, ZIP against source | pass |
| Python mirror of daily economy, 120 days, 265 households | all accounts sum to zero; 2 households with loans at the end; 26 layoffs; unemployment rounds to 0% |

The mirror is a simplified reimplementation (one step per day), not a test of the game code.

## Written for CI, not yet run
All earlier tests, plus: deposits and withdrawals, overdraft and negative refusal, unauthorised and duplicate payment refusal, loans, buying, ownership, prices, hiring and dismissal, job application and salary, single daily close, five weeks of balanced books with no negative stock, money flow of each kind, save/load, migration of older saves.

## Phone checklist
1. Earlier features work; your 0.3.2 save loads with residents intact.
2. Money panel opens; "Books balanced: yes" stays yes.
3. Deposit, withdraw, borrow, repay change balances correctly.
4. Apply for a nearby vacancy, stay inside during work hours, Skip 1 hour (in People) past midnight: salary arrives once.
5. Buy food in a shop. Buy a business, change prices, hire, dismiss.
6. Save, close, reopen, Load: balances, job and ownership unchanged.
7. Report FPS, startup time, any pause at midnight and the slowest population minute.

---
Earlier reports for reference:

# Testing Report - 0.3.2

## Actual CI result for 0.3.1 (Godot 4.7.2, log supplied by owner)
The code compiled. All checks passed except one: household/family consistency after the damaged-save repair. The APK was therefore not exported.
On the CI machine: 723 residents 0.31 ms per game minute (worst 1.7 ms); 1916 residents 0.99 ms (worst 6.2 ms); slowest chunk build 21 ms. These are not phone figures.

## 0.3.2
Static validator and ZIP comparison pass. The fix and its new test are **not yet run**.

---
Earlier report for reference:

# Testing Report - 0.3.1

## Performed (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py, ZIP against source | pass |
| Python mirror, 0.3.0 rules, 120 days | 174/552 far residents sick; cleanliness 0; update gap 932 min |
| Python mirror, 0.3.1 rules, 120 days | none of 552 sick; cleanliness about 50; gap 60 min; ledger error 0.00 |
| Python mirror, 0.3.1 routine watch after 60 days | 461/461 workers slept at home, ate and worked |

The mirror is a separate reimplementation, not a test of the game code.

## Written for CI, not yet run
All earlier tests, plus: three-day routine watch, two-week health, cleaning and debt, money ledger, household/family/job consistency, no stale residents, damaged-save repair, timing at two population sizes.

## Not verified
Compilation, scene execution, APK, phone performance, memory, save size and visual behaviour.

## Phone checklist
1. Earlier features work; a 0.3.0 save loads.
2. Follow one worker with People and Skip 1 hour: leaves home before the shift, works, eats, returns, sleeps.
3. A young child stays at home.
4. Save, close, reopen, Load: same name, job, money and friends.
5. Note FPS, startup time, "Slowest population minute" and pauses.
