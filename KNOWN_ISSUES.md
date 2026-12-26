# Known Issues
1. Nothing has been compiled or run in Godot, or tried on a phone.
2. Without the `DEBUG_KEYSTORE_BASE64` secret each build has a new signing key; updating requires uninstalling, **which deletes saves**.
3. No autosave. Closing the app or pressing Android Back loses unsaved progress.
4. HUD does not account for notches or rounded corners.
5. No joystick graphic. Buttons may not respond while another finger is down.
6. The licence text is long and may be slow to open the first time.
7. INTERNET permission is off; Android networking is disabled until milestone 0.7.
8. A save from a newer game version is not loaded and would be overwritten by Save.
9. Checksums are verified only if the release provides SHA512-SUMS.txt; otherwise the run shows a warning. Actions are pinned to major tags, not commit hashes.
10. Godot and templates are downloaded on every run.
11. The Android SDK is free but under Google's proprietary licence, not open source. Godot's Android export requires it.
12. No project licence chosen. Until you add one, others get no reuse rights.
13. Package ID `org.livingworld.game` is a placeholder. Debug APK only; no Play Store AAB.
14. Placeholder graphics, no audio. The editor may add `.uid`/`.import` files; commit them.
