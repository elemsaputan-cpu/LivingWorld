# Development Roadmap
Each milestone needs a green CI build and a phone test before the next starts.

1. **0.1 Foundation**: project, CI, APK installs, walk, save/load.
2. **0.2 World generation**: streamed map, settlements, roads, buildings, map.
2b. **0.2.x Polish**: performance on phone, main menu, settings, joystick, day/night.
3. **0.3 Player life**: needs, money, inventory, home.
4. **0.4 Residents**: households, schedules, simulation tiers.
5. **0.5 Economy**: jobs, shops, goods, farms, industry.
6. **0.6 Transport**: roads, vehicles, buses.
7. **0.7 LAN multiplayer**: replication, join UI, authority checks.
8. **0.8 Online**: dedicated server, accounts, security.
9. **0.9+ Scale and polish**: towns, cities, public services, art, audio, optimisation.

Multiplayer rules apply from 0.3 onward: every state change goes through an authority function, so LAN support is not a rewrite.
