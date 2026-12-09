# Credits

Every asset in this game is free to use and redistribute. Keep this file up
to date when adding anything: only CC0 (public domain) or CC-BY assets go in,
and CC-BY ones must be credited here and on an in-game credits screen.

| Asset | Where it's used | Author | License | Source |
|---|---|---|---|---|
| Tower Defense (top-down) pack | `assets/sprites/` (turrets, tower bases, troops, effects, trees, rocks; 128px "Retina" versions) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/tower-defense-top-down |
| UI Pack | `assets/ui/` (buttons) | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/ui-pack |
| Lilita One | `assets/fonts/LilitaOne-Regular.ttf` (titles, big numbers); license in `assets/fonts/OFL-LilitaOne.txt` | Juan Montoreano | SIL OFL 1.1 | https://fonts.google.com/specimen/Lilita+One |
| Nunito | `assets/fonts/Nunito-Variable.ttf` (all other text); license in `assets/fonts/OFL-Nunito.txt` | The Nunito Project Authors (Vernon Adams, Jacques Le Bailly) | SIL OFL 1.1 | https://fonts.google.com/specimen/Nunito |
| Interface Sounds | `assets/sfx/` click, error, summon, upgrade, sell, win, lose, coin | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/interface-sounds |
| Impact Sounds | `assets/sfx/` shots, build, base hit | Kenney (kenney.nl) | CC0 1.0 | https://kenney.nl/assets/impact-sounds |
| "8-bit Battle Loop" | `assets/music/battle_loop.ogg` | Wolfgang_ | CC0 1.0 | https://opengameart.org/content/8-bit-battle-loop |

CC0 doesn't require credit, but these creators made this game look and sound
the way it does, so thank you. Kenney accepts donations at https://kenney.nl/support.

Sprites were copied from the packs and renamed; they are otherwise
unchanged, except the towers and troops below.

- Towers (`tools/bake_turrets.py`): each turret is gradient-mapped over
  Kenney's grey shading and given a dark outline. `gun.png` is tile 250
  (twin barrels) in steel, `cannon.png` tile 226 in charcoal, `frost.png`
  tile 229 in ice blue and `sniper.png` tile 249 in gold with a gunmetal
  barrel. Gun and Sniper sit on a taller canvas, so they turn around their
  body. The base is tile 181 (the octagonal stone pad), set in a team-colored
  rim: `tower_base_you.png` / `tower_base_foe.png`. Upgrade tiers
  (`<type>_2.png`, `<type>_3.png`): Gun and Sniper gain a Kenney rocket on
  each flank (tile 251 at Lv2, the bigger tile 252 at Lv3, kept in their own
  grey and red); Cannon is tile 203 (twin) then 204 (twin with rockets, red
  tips kept); Frost is tile 228 (wide cap) then 205 (wide with two shards).
- Troops (`tools/bake_troops.py`): ground troops are drawn in their type's
  own colors and the game puts a disc under them (team-colored ring, pale
  fill per type). Runner is
  tile 247 (kept tan), Knight tile 245 turned to steel, Medic tile 246 turned
  white, and Brute tiles 268 + 291 (hull and turret) in light steel:
  `troop_<type>.png`. Swarm is tile 270 (the fighter plane) in the team
  color with a light rim, drawn over a small team disc:
  `troop_swarm_you.png` / `troop_swarm_foe.png`. Every troop gets a dark
  outline.

The grass (with its tufts, clover, flowers and worn patches), river (with
lily pads and reeds), dirt path, cloud shadows and the
hedge's dark bed are drawn in code
(`assets/shaders/ground.gdshader` and `scripts/main.gd`). The HUD icons
(coin, heart, gear) are vector shapes in `scripts/gfx.gd`.

The fonts are under the SIL Open Font License 1.1, which allows bundling them
with a game, including a commercial one, as long as the license text ships
with them and the fonts are not sold on their own.
