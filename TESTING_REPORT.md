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
