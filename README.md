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

Step 2 of 4: a playable prototype with placeholder shapes. You play the bottom half against a computer opponent on the top half.

- **Towers:** Gun (fast, single target) and Cannon (slow, splash). Pick one at the bottom left, then tap anywhere on your side that isn't the path. Each tower you own makes the next one cost 15% more. Tap a tower to see its range.
- **Troops:** Runner (cheap, fast, +1 gold per drop) and Brute (tough, slow, +3 gold per drop). They walk the computer's path; each one that gets through costs the computer 1 or 3 lives.
- **Gold:** drops every 4 seconds. Tower kills pay a small bounty.
- **Escalation:** troops summoned later in the game have more health, so defense alone can't hold forever. Matches last about 5 to 8 minutes.
- **Computer:** Easy, Normal or Hard (how quickly it reacts). It weighs its defense against your income and splits its gold between towers and troops.

Roadmap:
1. Project setup, web build, auto-deploy.
2. Prototype the core loop with placeholder shapes. ← here
3. Depth and art.
4. Ship to Android (maybe Google Play).

## Play

Every push to `main` builds the web version and publishes it to GitHub Pages:
`https://namt3llum.github.io/tower-defense/`

## Develop

1. Install Godot 4.7.1 (standard version, not .NET).
2. Open Godot, choose **Import**, and pick this folder's `project.godot`.
3. Press **F5** to run.

Code layout: `scripts/balance.gd` holds every gameplay number, `scripts/sim.gd` the rules (no drawing, so it runs headless), `scripts/ai.gd` the computer opponent, and `scripts/main.gd` drawing, input and the HUD.

Tests: `godot --headless --path . -s res://tests/test_sim.gd` checks the rules and plays AI-vs-AI games to make sure matches end. `xvfb-run godot --path . -s res://tests/screenshot.gd` saves screenshots of a match to `/tmp`.

Exports: `Web` and `Android` presets are in `export_presets.cfg`. Android export needs the Android SDK and a keystore set up in the Godot editor; keystore files and `export_credentials.cfg` are git-ignored and must never be committed.

The project uses the Compatibility renderer so the same build works on phones and in browsers.
