# Project Status
Version 0.3.2 (build fix), 27 December 2026. The NPC system has **not passed verification**. Engine: Godot 4.7.2.

- 0.2.1: build and full phone checklist **passed** (reported by owner): 79-87 FPS, slowest area build 77 ms in Marisol City and Talisay.
- 0.3.1: ran in CI; all checks passed except one (damaged-save repair).
- 0.3.2: that fix; **awaiting CI and phone test**.

| Area | State |
|---|---|
| World generation | verified on phone at 0.2.1 |
| Residents, routines, 3 levels, persistence | implemented, unrun |
| Jobs, wages, food supply, households | basic, unrun |
| Vehicles, traffic, full economy, player interaction with residents | not started |
| Multiplayer | unchanged stub; residents are not replicated |
