# Release Notes and Change Report

## 0.7.0 - 28 December 2026 (autonomous society)
Feedback fixes:
- First person: the circle was the inside of your own nose. The whole head is now hidden.
- Status text is hidden behind menus and panels.
- Panels have a solid background and side padding (adjustable in hud.gd).
- Distant figures draw less detail.

New: calendar, weather, day and night, government, population change, construction, disasters, festivals, automatic save and offline progress.

- **Added:** src/world/calendar.gd, src/society/ (weather, government, society, resume), WORLD_SOCIETY_GUIDE.md. **Removed:** none.
- **Modified:** see FILE_MANIFEST.md. The character model was regenerated.
- Ageing and the calendar now share one 60-day year. 0.6.0 saves load. Android version code 14.

## 0.6.0 - 28 December 2026 (player life, first part)
Feedback fixes:
- Vehicles and buses use opposite lanes and queue behind one another.
- Driving: large DRIVE button, a Drive / Park button in Travel, and on-screen messages.
- Town halls and schools exist in every settlement; Find marks them; buildings carry name boards.

New: character model and creator, first/third person, needs, renting, chat, touch HUD.

- **Added:** assets/characters/person.glb, tools/make_character.py, src/player/avatar.gd, src/life/life.gd, src/transport/lanes.gd, src/ui/{signs,creator_ui,player_ui}.gd, PLAYER_GUIDE.md.
- **Removed:** no files. **Removed behaviour:** capsule figures; Save, Load and Licences buttons moved into Menu; the old floating Drive button.
- **Modified:** see FILE_MANIFEST.md. 0.5.x saves load. Android version code 13.

## 0.5.2 - 27 December 2026 (build fix)
- Fixed two faulty CI tests. **No game code changed.**
- **Added:** none. **Removed:** none. **Modified:** see FILE_MANIFEST.md. Android version code 12.

## 0.5.1 - 27 December 2026 (transport audit)
- Fixes listed in TRANSPORT_AUDIT_REPORT.md. New: sell vehicle.
- **Added:** TRANSPORT_AUDIT_REPORT.md. **Removed:** none. **Modified/replaced:** see FILE_MANIFEST.md.
- 0.4.1 and 0.5.0 saves load. Android version code 11. CI time limits raised for longer tests.

## 0.5.0 - 27 December 2026 (transport and public services)
- **Added:** data/world/transport.json, src/transport/ (3 scripts), src/services/public_services.gd, src/ui/transport_ui.gd, TRANSPORT_GUIDE.md.
- **Removed:** no files. **Removed behaviour:** the free Drive speed, replaced by owned vehicles.
- **Changed:** 13 central shops become police, fire and hospital buildings. Residents pay to travel and trip times differ by mode.
- 0.4.1 saves load; vehicles and stations are set up afresh. Android version code 10.

## 0.4.1 - 27 December 2026 (economic audit)
- Fixes listed in ECONOMY_AUDIT_REPORT.md.
- **Added:** ECONOMY_AUDIT_REPORT.md. **Removed:** none. **Modified/replaced:** see FILE_MANIFEST.md.
- Changed behaviour: shops with high prices sell much less to the town; producers only make stock from worked hours.
- 0.4.0 saves with balanced books load. Android version code 9.

## 0.4.0 - 27 December 2026 (economy)
- **Added:** src/economy/ (3 scripts), src/ui/economy_ui.gd, ECONOMY_GUIDE.md. **Removed:** no files.
- **Modified:** see FILE_MANIFEST.md.
- **Replaced behaviour:** the 0.3.x household money rules (instant wages, fixed bills, simple food pool) are now handled by the economy. Wages are paid daily.
- Household money cannot go below zero; debts are loans. Producer stock limit raised to 5000. Smaller top-bar buttons.
- 0.3.x saves load: saved household money becomes the opening balance, debts become loans. Android version code 8.

## 0.3.2 - 27 December 2026 (build fix)
- Fixed: repairing a damaged save could leave a partnership recorded on one side only. Parent and child links are restored the same way.
- **Added:** none. **Removed:** none. **Modified:** see FILE_MANIFEST.md. Saves unchanged. Android version code 7.

## 0.3.1 - 27 December 2026 (NPC audit)
- Fixes listed in NPC_AUDIT_REPORT.md.
- **Added:** NPC_AUDIT_REPORT.md. **Removed:** none. **Modified/replaced:** see FILE_MANIFEST.md.
- 0.3.0 saves load; the money ledger starts from the loaded balances. Android version code 6.
- CI: longer time limits for long-term and scale tests.

## 0.3.0 - 27 December 2026 (population)
- **Added:** src/population/ (7 scripts), src/ui/people_ui.gd, POPULATION_GUIDE.md. **Removed:** none. **Modified:** see FILE_MANIFEST.md.
- Changed behaviour: game time runs at half speed (2 s per game minute) so walking looks plausible; People button added.
- Small extensions: building services can release jobs; saves run a reconnect step; one full-screen panel at a time.
- Saves from 0.2.x load and keep position, clock and building state; residents start fresh. Android version code 5.

## 0.2.1 - 27 December 2026 (world audit)
- Fixes listed in WORLD_AUDIT_REPORT.md. Some buildings and streets move compared with 0.2.0.
- **Added:** src/world/building_services.gd, WORLD_AUDIT_REPORT.md. **Removed:** none. **Modified/replaced:** see FILE_MANIFEST.md.
- Saves remain compatible. Android version code 4.

## 0.2.0 - 26 December 2026 (world generation)
- Generated 8 km world: 10 settlements, highways, local roads, streets, bridges, river, coast, mountain.
- About 2,300 buildings with purpose data; enterable ground floors.
- Streaming, detail levels, pooling, occluders, fog.
- Map, road directions, travel speeds, location readout.
- Smoke test extended. APK check for the world data file. Android version code 3.
- **Removed:** no files. The test village is replaced in game by the generated world.
- **Compatibility:** save/load, clock, licences and controls kept. Old saves respawn at Talisay.

## 0.1.1 - 26 December 2026 (audit)
**Added:** THIRD_PARTY_NOTICES.md, AUDIT_REPORT.md, tools/validate_project.py. **Removed:** none. **Replaced/modified:** see FILE_MANIFEST.md. Save format unchanged (version 1). Android version code 2.

## 0.1.0 - 26 December 2026
First delivery. **Added:** every file listed in FILE_MANIFEST.md. **Replaced, modified, removed:** none (no earlier project was provided).

- Godot 4.7.2 project, mobile renderer, landscape.
- Placeholder village block, third-person walking, touch controls.
- Game clock, versioned save/load, session stub.
- Android ARM64 preset and GitHub Actions APK workflow with smoke test.

4.7.2 was chosen over 4.8 (released 10 December 2026) because it has had maintenance fixes. An upgrade can follow a 4.8 patch release.
