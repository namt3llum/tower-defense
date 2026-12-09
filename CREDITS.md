# Credits

Every asset in this game is free to use and redistribute. Keep this file up
to date when adding anything: only CC0 (public domain) or CC-BY assets go in,
and CC-BY ones must be credited here and on an in-game credits screen.

| Asset | Where it's used | Author | License | Source |
|---|---|---|---|---|
| Tower Defense (top-down) pack | `assets/sprites/` (turrets, troops, bases, effects, trees, rocks; 128px "Retina" versions) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/tower-defense-top-down |
| UI Pack | `assets/ui/` (buttons) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/ui-pack |
| Lilita One | `assets/fonts/LilitaOne-Regular.ttf` (titles, big numbers); license in `assets/fonts/OFL-LilitaOne.txt` | Juan Montoreano | SIL OFL 1.1 | https://fonts.google.com/specimen/Lilita+One |
| Nunito | `assets/fonts/Nunito-Variable.ttf` (all other text); license in `assets/fonts/OFL-Nunito.txt` | The Nunito Project Authors (Vernon Adams, Jacques Le Bailly) | SIL OFL 1.1 | https://fonts.google.com/specimen/Nunito |
| Interface Sounds | `assets/sfx/` click, error, summon, upgrade, sell, win, lose, coin | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/interface-sounds |
| Impact Sounds | `assets/sfx/` shots, build, base hit | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/impact-sounds |
| "8-bit Battle Loop" | `assets/music/battle_loop.ogg` | Wolfgang_ | CC0 1.0 | https://opengameart.org/content/8-bit-battle-loop |

CC0 doesn't require credit, but these creators made this game look and sound
the way it does, so thank you. Kenney accepts donations at https://kenney.nl/support.

Sprites were copied from the packs and renamed; they are otherwise
unchanged, except the four turrets. Those were recolored with
`tools/bake_turrets.py` (a gradient map over Kenney's grey shading) so each
tower type has its own color: `gun.png` is tile 203 in white, `cannon.png`
tile 226 in charcoal, `frost.png` tile 229 in ice blue and `sniper.png` tile
249 in gold with a gunmetal barrel (on a taller canvas so it turns around
its body). Towers stand on tile 182 (`tower_base.png`, the square stone
plinth). The troops (`troop_<type>_you.png` / `troop_<type>_foe.png`) were
baked with `tools/bake_troops.py`: the colored parts of tiles 292 (Runner),
270 (Swarm), 245 (Knight), 246 (Medic, grey parts turned white) and 268 +
291 (Brute: hull and turret) are gradient-mapped to the team colors, and a
dark outline is added. The grass, river and dirt path are drawn in code
(`assets/shaders/ground.gdshader` and `scripts/main.gd`), and the HUD icons
(coin, heart, gear) are vector shapes in `scripts/gfx.gd`.

The fonts are under the SIL Open Font License 1.1, which allows bundling them
with a game, including a commercial one, as long as the license text ships
with them and the fonts are not sold on their own.
