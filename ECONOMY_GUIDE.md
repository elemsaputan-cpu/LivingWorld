# Economy Guide

## On the phone
Press **Money**. Buttons act on your own accounts, the listed vacancy, or the building you are standing in.

| To | Do this |
|---|---|
| Bank | Deposit / Withdraw 500, Borrow 1000, Repay 500 (limit 10,000) |
| Give money | stand near residents, Give 100 |
| Work | Next job, Apply, then be **inside** that building 08:00-17:00 (distance shown). Paid at midnight. Five days absent ends the job |
| Shop | stand in a shop or restaurant, Buy food / goods |
| Own a business | stand in it, Buy business; then Price -/+, Hire, Dismiss, Invest, Take |

Bought meals and goods are counted only; the player has no needs yet. You start with 1,000 in hand and 4,000 in the bank.

## Money rules
Every movement is a ledger transfer between two accounts; all accounts sum to zero. Real accounts cannot go negative. Unpaid bills and wages are recorded as debts and collected later. Loans reconcile against the ledger plus interest and debts carried from old saves. A save whose books do not balance is refused. `world`, `gov`, `bank`, `utility` and `landlords` stand for everything outside the simulation and may. Payments with a key cannot repeat, and a day closes only once. The last 400 records are kept, plus permanent totals per account and per kind.

## Daily close (midnight)
1. Farms and factories turn worked hours into stock. Food factories buy farm produce.
2. Shops buy from local producers (demand falls sharply when prices rise), pay transport to warehouses, and import shortfalls. Surplus is exported.
3. Households not individually simulated buy as one total per shop. Offices, warehouses and clinics earn service income.
4. Wages are paid with 10% income tax. Pensions (300) and unemployment benefit (150) are paid.
5. Households pay rent and utilities (savings, then loan), repay, save and spend.
6. Businesses pay overheads, 5% sales tax and 15% profit tax, change prices, lay off after repeated losses and pay dividends to owner households.

A 28-day cycle with random shocks changes demand and export value; harvests vary weekly.

## Files
`src/economy/ledger.gd`, `business.gd`, `economy.gd`; `src/ui/economy_ui.gd`.
