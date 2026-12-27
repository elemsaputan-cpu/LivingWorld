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
