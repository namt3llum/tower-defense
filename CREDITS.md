# Credits

Every asset in this game is free to use and redistribute. Keep this file up
to date when adding anything: only CC0 (public domain) or CC-BY assets go in,
and CC-BY ones must be credited here and on an in-game credits screen.

| Asset | Where it's used | Author | License | Source |
|---|---|---|---|---|
| Painted battlefield art | `assets/sprites/` troops (`troop_*`), wave monsters (`monster_*`), towers (`tower_base`, `gun_1`..`sniper_3`), keeps (`hq_*`), trees, bushes, rocks and the lawn, path and river textures (`ground_*.jpg`) | Made for this game: generated with FLUX.1 [schnell] (Apache 2.0 model license) on the owner's PC, processed by `tools/process_painted.py` | CC0 1.0 (made for this game; released under CC0 like the rest) | this repository |
| Biome art (overhaul) | `assets/sprites/biomes/` (each map's lawn, road and river textures, trees, bushes, rocks and small props for the meadow, autumn, winter, desert and volcanic maps) and `assets/sprites/tower_base_l1..l3.png` (the tower platforms per level) | Made for this game: generated with FLUX.1 [schnell] (Apache 2.0 model license) on the owner's PC (set 7, td_painted7), processed by `tools/process_biomes.py` | CC0 1.0 | this repository |
| Effect textures | `assets/fx/` (smoke, flame, glow, sparks, ground marks, leaves, petals, wings, birds) | Made for this game: drawn procedurally by `tools/make_fx.py` | CC0 1.0 | this repository |
| Tower Defense (top-down) pack | `assets/sprites/` effects only: `blast.png`, `fire.png`, `spark.png`, `debris.png` (128px "Retina" versions) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/tower-defense-top-down |
| UI Pack | `assets/ui/` (buttons) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/ui-pack |
| Lilita One | `assets/fonts/LilitaOne-Regular.ttf` (titles, big numbers); license in `assets/fonts/OFL-LilitaOne.txt` | Juan Montoreano | SIL OFL 1.1 | https://fonts.google.com/specimen/Lilita+One |
| Nunito | `assets/fonts/Nunito-Variable.ttf` (all other text); license in `assets/fonts/OFL-Nunito.txt` | The Nunito Project Authors (Vernon Adams, Jacques Le Bailly) | SIL OFL 1.1 | https://fonts.google.com/specimen/Nunito |
| Interface Sounds | `assets/sfx/` click, error, summon, upgrade, sell, win, lose, coin | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/interface-sounds |
| Impact Sounds | `assets/sfx/` shots, build, base hit | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/impact-sounds |
| "8-bit Battle Loop" | `assets/music/battle_loop.ogg` | Wolfgang_ | CC0 1.0 | https://opengameart.org/content/8-bit-battle-loop |

CC0 doesn't require credit, but these creators made this game look and sound
the way it does, so thank you. Kenney accepts donations at https://kenney.nl/support.

The effect sprites were copied from Kenney's pack and renamed; they are
otherwise unchanged.

The painted art was generated as 1024px images on white (four to six seeds
per subject, in four sets: the second has the turrets with real barrels,
the tower base and the path texture, the third the twin-barrelled Gun, the
fourth the lawn, the sixth the wave monsters; the raw sets are not in the repo).
`tools/process_painted.py RAW_DIR --raw2 RAW2_DIR --raw3 RAW3_DIR
--raw4 RAW4_DIR --raw5 RAW5_DIR --raw6 RAW6_DIR` rebuilds every
painted asset from them: background removal (rembg,
"isnet-general-use"), baked shadows cut, trimmed and downscaled to 2 texels
per world pixel, a dark outline on the turrets, a red `_foe` copy of each
troop and keep (only the blue accents are hue-shifted), and the ground
textures made seamless and calmed. The picks per subject are listed at the
top of that script.

The lawn, river and path are the painted textures, shaded and blended in
code (`assets/shaders/ground.gdshader` and `scripts/main.gd`); the worn
patches, lily pads, reeds, cloud shadows and the hedge's dark bed are
drawn in code. The HUD icons
(coin, heart, gear) are vector shapes in `scripts/gfx.gd`.

The fonts are under the SIL Open Font License 1.1, which allows bundling them
with a game, including a commercial one, as long as the license text ships
with them and the fonts are not sold on their own.
