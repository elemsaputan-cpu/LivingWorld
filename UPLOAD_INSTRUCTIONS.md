# Upload Instructions

## Updating to 0.5.1 (from 0.4.1 or 0.5.0)
1. Extract the ZIP.
2. In your repository: **Add file -> Upload files**. Drag in **everything inside** the extracted folder, keeping folders.
3. Commit to `main`. Same-named files are replaced; delete nothing.
4. Confirm `src/transport/` (3 files), `src/services/public_services.gd` and `data/world/transport.json` exist, and the workflow contains `timeout 1500`. If not, edit the workflow on GitHub and paste in the new contents.
5. Open **Actions**. The build takes longer. If red, send the lines containing `FAIL`, `SCRIPT ERROR`, `Parse Error`, `routes` or `trips`.

## First upload
The ZIP's top level is the repository root: `project.godot` must end up at the top of your repository, not inside a folder.

1. Download and **extract** the ZIP. Do not upload the ZIP itself; GitHub will not unpack it.
2. Create an empty GitHub repository (with a README is fine).
3. On a **computer**, turn on "show hidden files" (Windows: View → Show → Hidden items; macOS: Cmd+Shift+.). `.github`, `.gitignore` and `.gitattributes` start with a dot and are easy to miss.
4. In the repository choose **Add file → Upload files**, select everything *inside* the extracted folder, drag it in, and commit to `main`.
5. Confirm `.github/workflows/android-build.yml` exists in the repository. Without it no build runs.
6. If it is missing, use **Add file → Create new file**, type `.github/workflows/android-build.yml` as the name, paste the contents of that file from the extracted folder, and commit.
7. Open **Actions** and watch "Android build".

Phone browsers often lose folder structure, so use a computer for this step if you can.

Every file and its destination is listed in FILE_MANIFEST.md.
