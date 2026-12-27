# Known Issues
## World
1. Not compiled or run; frame rate, load time and memory are unmeasured.
2. Chunks build on the main thread. Expect stutter when crossing chunk edges, especially driving in the city.
3. Buildings appear and change detail visibly; settlements are hidden beyond about 700 m.
4. Only ground floors can be entered; no stairs or usable doors. Furniture is not interactive.
5. Drive is a speed mode, not a vehicle. Run/Drive are for testing travel.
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
18. The player cannot yet shop, work or interact with residents.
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
