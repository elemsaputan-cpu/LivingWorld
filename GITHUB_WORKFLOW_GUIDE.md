# GitHub Workflow Guide
File: `.github/workflows/android-build.yml`

Steps: checkout → static checks → JDK 17 → Android SDK packages → Godot 4.7.2 and templates → signing key → import → smoke test → export APK → verify signature and ARM64 library → upload artifact.

- Runs on pushes to `main`, pull requests, or manually.
- To upgrade Godot, change `GODOT_VERSION` and `config/features` in project.godot together, and re-test.
- Standard runners are free for public repositories; private repositories have a monthly free minute allowance. Check your account's current limits.
- Safer updates: upload to a new branch, open a pull request, merge only when the check is green.
