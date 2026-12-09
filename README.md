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

## Develop

1. Install Godot 4.7.1 (standard version, not .NET).
2. Open Godot, choose **Import**, and pick this folder's `project.godot`.
3. Press **F5** to run.

Exports: `Web` and `Android` presets are in `export_presets.cfg`. Android export needs the Android SDK and a keystore set up in the Godot editor; keystore files and `export_credentials.cfg` are git-ignored and must never be committed.

The project uses the Compatibility renderer so the same build works on phones and in browsers.
