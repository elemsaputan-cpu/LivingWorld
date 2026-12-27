# Release Notes and Change Report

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
