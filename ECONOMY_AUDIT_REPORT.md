# Economic Integrity Audit - 0.4.0 to 0.4.1
Done by the same assistant that wrote the code, so not truly independent. **No GDScript was executed**; Godot was not available.

## Verdict: NOT PASSED YET
It passes when the CI tests are green and the phone checks succeed. Do not start the next phase before that.

## Problems found by code review and fixed
None were reproduced in Godot. Each fix has a CI test unless marked.

| Severity | Problem in 0.4.0 | Fix |
|---|---|---|
| High | A save with edited balances loaded without any check | books audited before anything loads; backup used otherwise |
| High | Money could be sent to an account that does not exist | recipient must exist |
| High | Wages one employer could not pay were later paid by the next | debt stays with that employer |
| High | Bills beyond the loan limit were silently dropped | recorded as arrears and collected |
| High | Raising shop prices never reduced revenue | demand falls with the square of price |
| Medium | Sales tax used the price at midnight, not the price charged | taxed on recorded takings |
| Medium | Factories paid for inputs that a full store discarded | limited to free space |
| Medium | Staffed producers also made free stock without the economy | disabled while the economy runs |
| Medium | A client could create business capital, or move money by resigning | authority checks |
| Medium | A debt household with no account could have its loan reset on loading | account always created |
| Medium | Player loans charged no interest; loans could not be reconciled | interest and a loan reconciliation |
| Low | Closed shops still imported; household goods bought with savings vanished | fixed (no dedicated test) |

## By area
| Area | Status |
|---|---|
| Wallets, banks, transfers | guarded; CI tests |
| Salaries, employment | employer-specific arrears; CI tests |
| Ownership, pricing, inventory | CI tests |
| Supply, production, distribution | stock limits checked; balance not tuned |
| Taxes, rent, bills | recorded, including unpaid |
| Profit and loss | cash basis (stock counts as a cost when bought) |
| Save/load | validated; field-by-field comparison test |
| Extended run | mirror 365 days; CI about 13 weeks |
