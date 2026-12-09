# Tower Defense

A hobby tower defense game for Android and the browser, built with [Godot 4](https://godotengine.org/).

## The idea

Classic tower defense with a twist: you defend **and** attack.

- **Defend.** Enemy troops march along a path toward your base. Build towers anywhere off the path (never on it) to stop them.
- **Attack.** Summon your own troops to march on your opponent's base.
- **Economy.** Gold drops on a fixed timer. Every troop you summon permanently raises how much gold each drop gives you, whether or not that troop survives. Towers that kill enemy troops pay out gold right away.
- **The tension.** Every coin goes to towers (stay alive now) or troops (hit back and grow your income).

The first opponent is a computer AI. Online multiplayer may come later.

## Status

Step 1 of 4: an empty project that runs in the browser. The current scene is a placeholder that draws a sample path and lets you tap to place circles off the path.

Roadmap:
1. Project setup, web build, auto-deploy. ← here
2. Prototype the core loop with placeholder shapes.
3. Depth and art.
4. Ship to Android (maybe Google Play).

## Play

Every push to `main` builds the web version and publishes it to GitHub Pages:
`https://namt3llum.github.io/tower-defense/`

### On an Android phone

Every push to `main` also builds a debug APK and attaches it to the
[Latest Android build](https://github.com/namt3llum/tower-defense/releases/tag/android-latest) release.

1. On the phone, open that link and tap `tower-defense.apk` to download it.
2. Open the downloaded file. Android will ask to allow installs from your browser (or Files app): allow it, go back, and tap **Install**.
3. If Play Protect warns about an unknown app, choose **Install anyway** (it's your own build).
4. Later builds install over the old one and keep its data, since they're all signed with the same debug key.

Needs a 64-bit (arm64) phone, which is nearly every Android phone from the last several years.

## Develop

1. Install Godot 4.7.1 (standard version, not .NET).
2. Open Godot, choose **Import**, and pick this folder's `project.godot`.
3. Press **F5** to run.

Exports: `Web` and `Android` presets are in `export_presets.cfg`. Android export needs the Android SDK set up in the Godot editor. `ci/debug.keystore` is a throwaway **debug-only** key (password `android`) shared so CI builds can update each other; it must never sign a Play Store build. Every other keystore file and `export_credentials.cfg` are git-ignored and must never be committed.

### Later: Google Play release

Not set up yet. When it's time:
- Create a private upload keystore once (`keytool -genkeypair ...`), back it up somewhere safe, and store it plus its passwords as GitHub Actions secrets. CI passes them through `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD`.
- Play requires an AAB, not an APK: turn on `gradle_build/use_gradle_build` and the AAB export format in the Android preset, and install the Android build template in CI.
- Bump `version/code` for every upload, and target the API level Play currently requires.
- Decide on the package id `com.namt3llum.towerdefense` before the first upload; it can't change afterwards.
- Play needs a privacy policy, store listing, screenshots, and a content rating.

The project uses the Compatibility renderer so the same build works on phones and in browsers.
