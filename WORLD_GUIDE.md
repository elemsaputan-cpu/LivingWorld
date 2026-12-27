# World Guide
The world is about 8 km x 8 km, built at runtime from `data/world/world.json` with a fixed seed.

## Using it
- You start in Talisay. **Walk / Run / Drive** cycles speed (Drive is a placeholder, not a vehicle).
- **Map**: tap a settlement for road directions; tap Map again to close.
- Walk into any building through its doorway. The bottom-left text shows the place and building purpose.

## Settlements
Marisol City (metropolis), San Isidro (provincial city), Talisay (town), Bagong Silang (village), Villa Verde (subdivision), Palayan (farming), Kalawang (industrial), Sentro Exchange (commercial), Port Amihan (coastal), Mataas (mountain).

## Adding a location
Add an entry to `settlements` (unique `id`, `type`, `x`, `z`, `radius`, `elevation`) and at least one entry to `roads` joining it to the network. Keep settlements apart, inside +/-4000 m and away from the river. A new type needs an entry in `types`. No code change is needed, but the smoke test expects exactly ten settlements and types: update those two counts.

Building IDs come from settlement and position. Changing a settlement or the seed can change them and orphan saved building state.

## How it works
| File | Role |
|---|---|
| world_data.gd | terrain height, rivers, coast, road geometry |
| settlement_layout.gd | streets, zones, building records (homes, jobs, product) |
| road_network.gd | A* route graph, joined at crossings |
| building_services.gd | homes, jobs, production, stock; saved |
| world.gd | streaming, pooling, sky, water |
| world_chunk.gd | terrain, roads, bridges, trees, occluders |
| building_builder.gd | exteriors, enterable ground floors, furniture |

Detail levels by distance in 128 m chunks: ring 0-1 full (collision, interiors), 2-3 simple buildings, 4-5 terrain, highways and buildings over 12 m.
