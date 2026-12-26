# Testing Report - 0.2.0

## Previous version
0.1.1: build, install and phone checklist passed (reported by owner).

## Performed for 0.2.0 (no Godot available here)
- tools/validate_project.py: passes (references, brackets, indentation, world data cross-references).
- Manual review of GDScript for type and layout errors.
- A Python approximation of the layout rules (terrain noise omitted): every settlement has homes and jobs, about 2,350 buildings, no overlapping settlements, four road links cross the river. This is not a test of the GDScript.
- ZIP integrity and contents compared with the source tree.

## Written for CI, not yet run
All earlier smoke checks, plus: settlement types, homes/jobs, above water, road route to each, old-save migration, standing after streaming, full-detail chunk count, bridge deck, chunk pooling.

## Not verified
GDScript compilation, the APK, rendering, occlusion culling, performance, map and touch behaviour.

## Phone checklist
1. Starts in Talisay on a street; no falling through ground.
2. Enter a house and a shop; walls block you; the label names them.
3. Map opens; choose Marisol City; directions appear and lead there (use Drive).
4. Cross a river bridge.
5. Visit the coast, Mataas and a farm.
6. Save far from spawn, move, Load: you return and the ground is there.
7. Note stutter, frame rate feel, heat and load time on your phone.
8. Licences still opens.
