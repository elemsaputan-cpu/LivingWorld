# Testing Report - 0.1.1

## Performed in a sandbox without Godot
- tools/validate_project.py passes, and fails when given a broken resource path.
- Workflow YAML parses; every `run` block passes `bash -n`.
- The "Configure Godot and signing key" step ran locally with a stand-in SDK path and produced settings and a keystore.
- ZIP integrity, root layout and contents compared with the source tree.

## Written but never run
`tests/smoke_test.tscn`: ground contact, clock, save round trip, damaged save, backup, bad values, fall recovery, host/join authority, licence text.

## Not verified
GDScript compilation, Godot import, Android preset acceptance, CI run, APK export and signing, phone behaviour, two-device networking.

## Phone checklist after a green build
1. Installs and opens in landscape.
2. Ground, road and buildings are visible.
3. Left drag walks, right drag turns the camera, buildings block you.
4. Clock advances.
5. Save, walk away, Load: position and time return.
6. Close, reopen, Load: save is still there.
7. Licences opens, scrolls and closes.
8. Walk off the edge of the ground: you return to the start.
