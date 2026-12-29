# Known Issues
## World
1. Not compiled or run; frame rate, load time and memory are unmeasured.
2. Chunks build on the main thread. Expect stutter when crossing chunk edges, especially driving in the city.
3. Buildings appear and change detail visibly; settlements are hidden beyond about 700 m.
4. Only ground floors can be entered; no stairs or usable doors. Furniture is not interactive.
5. Run is faster than realistic; driving needs an owned vehicle.
6. Navigation is a road graph; there is no off-road or indoor pathfinding.
7. Occlusion culling likely gains little: only upper floors of tall buildings occlude.
8. Homes and jobs are unbalanced between settlements (e.g. Talisay has few jobs).
9. Layouts are grid-based; highways can leave gaps in street blocks.
10. Water is a flat plane; you float on it, with no swimming animation.
11. Moving a settlement changes its building IDs and orphans their saved state.
12. `src/world/test_world.gd` is no longer loaded; it is kept so nothing is removed silently.

## General
13. Without `DEBUG_KEYSTORE_BASE64`, installing a new APK needs an uninstall, which deletes saves.
14. No autosave; Android Back loses unsaved progress. Travel mode and route are not saved.
15. Saves from 0.1.x keep the clock but move the player to the new spawn.
16. HUD ignores notches. Map and buttons respond to the first finger only.
17. INTERNET permission off. Android SDK is free but not open source. No project licence chosen.
18. The player cannot talk to residents.
19. A grade-limited road can sit in a cutting or on an embankment with steep sides.

## Population (0.3.0)
20. Unrun; phone CPU cost, memory, save size and startup time are unmeasured.
21. Only several hundred residents are individuals; the rest are totals.
22. Figures have no collision or walk animation, can overlap, and may clip walls at park edges or across river gaps in streets.
23. Far residents change location instantly. Skip 1 hour and returning to an area can make figures jump.
24. No births, deaths, moving house or household merging after partnerships. A year passes every 60 game days.
25. Prices, wages and bills are untuned; imports and food relief mean nobody starves. Surplus spending leaves the economy (businesses keep no accounts).
26. Shops and schools have no opening hours.
27. 77 ms area builds from 0.2.1 are not improved in this release.
28. Career moves are rare; skills do not affect pay; acquaintances never fade.
29. Residents do not coordinate: adults do not escort children, and partners keep separate homes.
30. Far-tier sleep, hygiene and fun are averaged, not acted out.
31. The extended CI tests add several minutes to each build.

## Economy (0.4.0)
Observed in CI: total household money rose from about 1.8 to 5.9 million in five weeks, because town sales bring in money from outside the simulation. This needs balancing.
32. Unrun in Godot; daily-close cost on a phone is unmeasured (possible pause at midnight).
33. Prices and wages are not tuned. In the mirror there was almost no unemployment, and shops relied heavily on imports and on sales to unsimulated households.
34. Money outside the simulation (town sales, imports, exports, rent) is unlimited; government and bank can run large deficits.
35. Arrears past the loan limit can grow without bound. No bankruptcy or eviction.
36. Only the newest 400 transactions are listed; older ones survive as totals.
37. Restaurants are shop buildings selling meals; no seating or menus. Player cannot found a new business.
38. Player employment uses one shift (08:00-17:00) and accepts any vacancy.
39. Profit is cash-based, so a large restock can show as a loss day and count toward layoffs.
40. A tampered save with internally consistent books (all accounts still summing to zero) is not detected. Saves are not signed or encrypted.
41. Price elasticity applies to town sales only; individually simulated households buy at any price they can afford.

## Transport and services (0.5.0)
42. Unrun; phone cost and balance are unmeasured.
43. Vehicles are plain boxes with no collision. The player can drive through traffic and off-road, and clips into walls like walking.
44. No traffic lights, junction priority or vehicle-to-vehicle avoidance.
45. Parked vehicles do not take physical space; lot capacity is a count.
46. The forecourt rule (20 m around each centre) is invisible in the world.
47. Buses have unlimited seats; residents' bus rides are not tied to a specific scheduled bus.
48. Station staff are on duty around the clock; responders have no visible crew.
49. Fires have no flames and patients no ambulance interior; effects are money, health and messages.
50. Station sites are shops converted at world generation.
51. Household vehicles return home at midnight wherever they were left.
52. Route calculation happens when a figure first appears on a trip; many at once may cause a brief pause.

## Player life (0.6.0)
53. Unrun. Phone cost of animated figures is unmeasured; on-screen residents are limited to 18 (was 30).
54. The character is stylised and low-poly; no facial animation, fingers or clothing shapes beyond colour.
55. Residents have idle and walk only; riders appear as vehicle blocks.
56. Needs do not run until a character is created.
57. Sleeping and relaxing jump the clock; the game pauses briefly.
58. Vehicles keep lanes and spacing visually; crossing traffic at junctions still overlaps, and there are no traffic lights.
59. The first-person view hides hair and face only.
60. In a save from 0.5.x, converted town halls and schools replace some shops.

## Society (0.7.0)
61. Unrun. Cost of weather, rain and a midnight update on a phone is unmeasured.
62. Offline progress is capped at two game days and uses averaged behaviour. Changing the phone clock can trigger it.
63. Replay and automatic saving take a moment and may stutter.
64. Construction only upgrades houses; no scaffolding is drawn, just a sign.
65. Rain falls inside buildings near you.
66. Festivals and disasters appear only as news and effects.
67. Government rules are simple and not balanced; household money still tends to grow.
68. Only the elderly die; partners formed outside a home never move in together, so births come from couples sharing a home.
