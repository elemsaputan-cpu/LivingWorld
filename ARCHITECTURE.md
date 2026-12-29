# Architecture

## Principles
1. **Data is separate from visuals.** Residents, households and businesses are plain data that can be simulated without a 3D node. Nodes are only views of nearby entities.
2. **One authority.** The offline device or the host owns the world. Clients send requests; the authority validates and applies them.
3. **Simulation runs on GameClock ticks**, not on render frames.
4. **Stable string IDs** for every persistent entity; never node paths.

## Modules
| Module | Folder | Now | Planned responsibility |
|---|---|---|---|
| Core | src/core | GameClock | time, shared events, ID registry |
| World | src/world | test block | chunk streaming, settlements, farms, industry |
| NPCs and households | src/npc | none | resident records, needs, schedules |
| Economy and businesses | src/economy | none | money ledger, jobs, goods, prices |
| Transportation | src/transport | none | road graph, vehicles, transit |
| Player life | src/player | movement | needs, skills, housing, career |
| Autonomous simulation | src/simulation | none | tiered updates: near (full), town (coarse), far (statistical) |
| Networking | src/net | NetSession | replication, interest management, accounts |
| Mobile UI | src/ui | HUD | menus, inventory, settings |
| Persistence | src/persistence | SaveManager | migrations, per-region files |
| Audio and visual | src/av | none | audio buses, LOD, day/night, quality presets |

Folders marked "none" are created when their first file is written.

## World generation (0.2.0)
`world.json` -> WorldData (heights, roads) -> SettlementLayout (records) and RoadNetwork (routes) -> World streams pooled WorldChunk nodes. Records exist for the whole map at start-up, so simulation does not depend on loaded visuals. See WORLD_GUIDE.md.

## Population (0.3.0)
`src/population` owns residents as plain data; crowd.gd only draws nearby ones. It uses BuildingServices for homes, jobs and stock, RoadNetwork for trips and GameClock for time. This folder replaces the planned `src/npc` and `src/simulation`; economy logic lives there until it warrants `src/economy`.

## Economy (0.4.0)
`src/economy/ledger.gd` is the only code that changes balances. Household money in the population is a read-only view of its ledger account. Population decides who works and shops; the economy moves money and stock, and its daily close is called by the population so order is fixed.

## Transport and services (0.5.0)
`src/transport` owns vehicles and buses; `src/services` owns incidents and counters. Population asks transport how long a trip takes and pays for it there. All charges use the economy ledger. transport_view.gd only draws.

## Player life (0.6.0)
`src/life` owns the character's identity, needs, home and friendships and calls the economy and building services. `src/player/avatar.gd` shows the model in `assets/characters`, built by `tools/make_character.py`. HUD widgets live in `src/ui`.

## Society (0.7.0)
`src/society` holds weather, government, the daily society update and resume-from-absence. The economy's daily close calls society, so there is one ordered daily sequence. `src/world/calendar.gd` is the only definition of dates.

## Entry point
`scenes/main/main.tscn` runs `src/main/main.gd`, which builds world, HUD, player and world UI. Autoloads: GameClock, SaveManager, NetSession.

## Save contract
Files with damaged content fall back to `.bak`. Only sections of loaded nodes are written, so before world streaming is added, saves must merge or store unloaded regions. The single player uses the ID `player`; per-account IDs need a migration before multiplayer.

Join the `persist` group and implement `save_id()`, `get_save_data()`, `apply_save_data()`. Bump `SAVE_VERSION` and add a migration when a format changes. Only the authority may load a world save.

## Known gaps before multiplayer
Player input is read inside `player.gd` (needs an input/intent layer), `main.gd` spawns exactly one player, and nothing is replicated.

## Performance targets (goals, not measured)
30 FPS on a mid-range ARM64 phone. "Highly realistic" must be balanced against mobile memory, heat and battery; use LOD, streaming, baked lighting and simulation tiers.
