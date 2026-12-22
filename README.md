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

Step 3 of 4: real-time 3D graphics, sound, more units, upgrades and maps. You play the bottom half against a computer opponent on the top half.

- **Towers:** Gun (fast shots, weak against armor), Cannon (splash), Frost (slows troops in an area) and Sniper (long range, big hits). Pick one at the bottom left, then tap anywhere on your side that isn't the path, a tree or a rock. Tap a tower to upgrade it (up to level 3) or sell it for 60% back. 
- **Troops:** Runner (cheap, fast, +1 gold per drop), Swarm (3 small drones, +2), Knight (armored, +2), Medic (heals nearby troops, +2; Snipers target it first) and Brute (tough, slow, +3). Each one that gets through costs the computer lives.
- **Gold:** drops every 4 seconds. Tower kills pay a small bounty.
- **Escalation:** troops summoned later in the game have more health, so defense alone can't hold forever. Matches last about 4 to 5 minutes. Tower kills pay a bounty, and each tower or upgrade makes the next cost 10% more.
- **Maps:** Switchback, Zigzag, Hairpin, Stairs and Fortress. Both sides always get the same path, rotated.
- **Computer:** Easy, Normal or Hard changes how fast it reacts and how well it plays. Each game it picks a style (Balanced, Turtle, Rusher or Builder, shown at the top right). It counters the troops and towers it sees, attacks in waves, and splits its gold between towers, upgrades and troops.
- **Touch and keys:** on a touch screen, tap once to preview a tower and again to build it. On desktop: 1-4 pick a tower, Q W E R T summon, U upgrade, S sell, F fast, M mute, Space or Esc for the menu. Pinch or use the mouse wheel to zoom, and drag to move the view while zoomed in. The game pauses itself when the tab or app goes to the background.
- **Help and settings:** the first game shows step-by-step hints (the menu can show them again). Music, sound volume and graphics quality live in Settings and are saved. High graphics drops to Fast by itself once if the first match runs slowly.

The 3D models, textures and effects were made for this game and are CC0, like the sound and music; see [CREDITS.md](CREDITS.md).

Roadmap:
1. Project setup, web build, auto-deploy.
2. Prototype the core loop with placeholder shapes.
3. Depth and art. ← here
4. Ship to Android (maybe Google Play).

## Play

Every push to `main` builds the web version and publishes it to GitHub Pages:
`https://namt3llum.github.io/tower-defense/`

## Develop

1. Install Godot 4.7.1 (standard version, not .NET).
2. Open Godot, choose **Import**, and pick this folder's `project.godot`.
3. Press **F5** to run.

Code layout: `scripts/balance.gd` holds every gameplay number, `scripts/maps.gd` the maps, `scripts/sim.gd` the rules (no drawing, so it runs headless) and `scripts/ai.gd` the computer opponent. `scripts/main.gd` runs the match, input and sound. `scripts/view3d.gd` draws the battlefield in 3D, with `fx3d.gd` for effects, `batch.gd` for instanced drawing and `biomes.gd` for each map's light, land and plants. `scripts/hud.gd` is the interface and `ui.gd` its drawing kit.

The art is built by scripts, in this order (needs Python with `bpy`, `numpy` and `Pillow`):

```
python3 tools/look/textures.py                 # assets/tex
python3 tools/models/build.py /tmp/mdl         # models, in Blender
python3 tools/look/maps.py /tmp/land           # each map's terrain
SRC=/tmp/mdl MAPS=/tmp/land godot --headless --path . -s res://tests/bake_models.gd
xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tests/bake_icons.gd   # card and map pictures
```

Tests: `godot --headless --path . -s res://tests/test_sim.gd` checks the rules and plays AI-vs-AI games to make sure matches end. `tests/test_ui.gd` (run the same way) checks taps, pinches, keys, every screen's layout and a full game on each map. `tests/balance_report.gd` pits a computer limited to one troop or tower type against the normal computer on every map and prints win rates, to spot anything overpowered. `tests/shots.gd` saves pictures of every screen (see its header).

Exports: `Web` and `Android` presets are in `export_presets.cfg`. Android export needs the Android SDK and a keystore set up in the Godot editor; keystore files and `export_credentials.cfg` are git-ignored and must never be committed.

The project uses the Compatibility renderer so the same build works on phones and in browsers.
