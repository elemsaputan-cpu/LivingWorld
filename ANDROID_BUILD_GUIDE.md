# Android Build Guide

## Build on GitHub (no PC tools needed)
1. Upload the project (see UPLOAD_INSTRUCTIONS.md).
2. Open **Actions → Android build**. It runs on push to `main`, or press **Run workflow**.
3. When green, open the run and download the **living-world-debug-apk** artifact (a ZIP).
4. Extract it, copy the APK to the phone, open it and allow installs from that source.

If it fails, open the red step and send me its log.

## Optional: keep the same signing key
This lets new builds install over old ones. On any computer with Java:

    keytool -genkeypair -keystore debug.keystore -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
    base64 -w0 debug.keystore

(macOS: `base64 -i debug.keystore`.) Save the output as a repository secret named `DEBUG_KEYSTORE_BASE64` under Settings → Secrets and variables → Actions. Never commit the keystore. This key is for testing only, not for releases.

## Local build (optional)
Godot 4.7.2 standard (not .NET), its export templates, JDK 17, Android SDK platform 35, build-tools 35.0.1 and platform-tools. Set the SDK and JDK paths in Editor Settings → Export → Android, then export with the "Android" preset.
