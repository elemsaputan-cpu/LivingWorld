# Population Guide

## Seeing it on the phone
- Figures with a name and activity are residents; a box shape means they are riding.
- **People** shows the nearest resident: needs, job, money, family, acquaintances and history. **Next person** cycles the 20 nearest. **Skip 1 hour** advances time (expect a brief pause).
- One game minute is now 2 real seconds (48 minutes per day).

## Who is simulated
Up to 30 households in each of the 10 settlements are individuals (fewer where homes are scarce, several hundred people). All other households are statistics only: numbers and food demand, no names or lives.

| Level | Who | Update |
|---|---|---|
| Full | within 160 m (at most 80) | every game minute, shown (at most 30 figures) |
| Simplified | within 900 m | every 10 minutes |
| Statistical | farther individuals | hourly averages |

## Routine
Needs, work or school hours, mealtimes, sleep, money and personality decide each activity: sleep, eat, drink, wash, work, school, buy food, clean, see a doctor, socialise, study, relax. People leave early enough to reach work on time. Young children stay home. Two days off in seven. One member per household does the food shopping.

## Economy and households
Wages go to the household. Rent (100) and bills (40 per person) are daily; elders get a pension. Households buy food and household goods, and spend part of savings above 5000 according to thrift. Farm and food-factory output restocks shops; any shortfall is "imported". Debt is capped at 5000 and the excess recorded as forgiven. A ledger tracks all money. Promotions come with work time; study raises education; adults sometimes move to better paid jobs.

## Transportation
Trips follow the street grid from door to door and use roads between settlements. Trips over 180 m are ridden. There are no real vehicles, traffic or bus stops yet.

## Saving
Identities, ages, households, homes, jobs, money, needs, friendships, partnerships, skills and the last 20 life events are saved.

## Files
`src/population/`: person, household, generator, routine, travel, population, crowd. UI: `src/ui/people_ui.gd`.
