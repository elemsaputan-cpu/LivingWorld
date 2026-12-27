# Testing Report - 0.2.1

## Performed (no Godot available)
| Check | Result |
|---|---|
| tools/validate_project.py | pass |
| Python geometry mirror, 0.2.0 rules | 5 of 2345 buildings off ground; steepest road 35% |
| Python geometry mirror, 0.2.1 rules | 0 of 2163 off ground; steepest road 12% |
| Python: homes, shops, public building per settlement | civic and shop present in all ten |
| Workflow shell syntax; ZIP against source | pass |

The mirror uses substitute noise and is not a test of the GDScript.

## Written, runs in CI, not yet run
Earlier smoke checks, plus: building footprints, unique IDs, homes/shops/public buildings, farm fields, factories, road grade, street junctions, detail level by distance, collision, occluders, chunk reuse, walking through a door, wall collision, occupancy, hiring, production, stock, save/load, client refusal (session).

## Not verified
Compilation, scene execution, APK, rendering, occlusion gain, Android performance and touch behaviour.

## Phone checklist
1. Starts on a street in Talisay; earlier features (save, load, licences, look, walk) work.
2. Enter a house and a shop; labels show vacancies or jobs; walls block.
3. Map: route to Mataas, use Drive; climb the mountain road.
4. Route to Marisol; cross a bridge.
5. Look for floating or sunken buildings near rivers.
6. Record the on-screen FPS and slowest build time in Talisay and Marisol, walking and driving.
7. Save far from spawn, restart, Load.
