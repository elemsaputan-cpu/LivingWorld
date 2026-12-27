# World Generation Audit - 0.2.0 to 0.2.1
Done by the same assistant that wrote the code, so not truly independent. Godot was not available: **no scene or script was executed.** Findings come from reading code and from a Python copy of the geometry (with substitute terrain noise).

## Verdict: NOT PASSED YET
Verification needs a green CI run (which executes the scenes) and a phone test. Do not start the next phase before both.

## Found and fixed
| Severity | Finding in 0.2.0 | Fix |
|---|---|---|
| High | Mountain road grade about 35% | 12% limit (measured 12% in Python) |
| High | 5 buildings off the ground by up to 1.6 m (river banks) | whole footprint must be on flat ground; 0 in Python |
| High | Functional data was only static numbers | homes, hiring, production, stock and saving added |
| Medium | Highways could cut the blocks meant to guarantee services | essential blocks skip road-crossed cells |
| Medium | No route node where highways cross streets | graph is split at crossings |
| Medium | Building IDs shifted when roads changed | position-based IDs |
| Medium | Map redrew all roads every frame | 4 times per second |
| Low | Distant chunks used several draw calls and cast shadows | one mesh, no building shadows |
| Low | Map picked the first nearby settlement, not the nearest | nearest |

## By area
| Area | Assessment |
|---|---|
| Terrain, environment | reviewed; runtime unverified |
| Connectivity, roads, navigation | fixed; route tests in CI |
| Building placement | fixed; footprint test in CI |
| Functional data | real operations and persistence, **but nothing in play uses them yet**. Shops do not sell to the player; farms and factories produce only once staffed |
| Interiors | ground floors only; walk-in and wall test written |
| Streaming, LOD, pooling, occluders | tests written; occlusion benefit unmeasured |
| Android performance | **not measured**. FPS and slowest chunk build are now shown on screen |
| Phase 0 compatibility | earlier tests kept; save format still version 1 |
