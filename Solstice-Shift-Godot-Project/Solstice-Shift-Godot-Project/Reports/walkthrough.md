# Solstice Shift — 100% Code-Generated 2D Endless Shapeshifter

**Project Path:** [`solstice_shift/project.godot`](../solstice_shift/project.godot)  
**Engine Compatibility:** Godot 4.6+ / 4.7.2 (`Forward+`, `1920×1080` 2D HDR + ACES Tonemapping)  
**External Assets Used:** **0** (`5,553` lines of pure `.gd` and `.gdshader` code)

````carousel
![Close-Up Creature Showcase — Spirit Fox (idle & leap), Luminous Luna Moth (updraft spread & side-glide), Coiled Armored Pangolin, and 3-card HUD](screenshots/09_creatures_closeup.png)
<!-- slide -->
![Title Overlook — Spirit Fox with billowing twin-tailed crimson scarf, golden crescent moon, and luminescent moonlight aura](screenshots/01_title_overlook.png)
<!-- slide -->
![Luminous Luna Moth — Symmetrical spread-wing updraft soar with mauve costal bars, eyespots, feathery antennae, and twin draped crimson scarf ribbons](screenshots/03_zephyr_updraft.png)
<!-- slide -->
![Coiled Armored Pangolin — Imbricated lavender & sunlit-ivory scales, tucked slanted eye, golden crescent moon, and warm amber luminescence](screenshots/04a_pangolin_roll.png)
<!-- slide -->
![Pangolin Shatter — Crashing through a Fractured Monolith into 26 glowing Voronoi rock shards](screenshots/04_bastion_shatter.png)
<!-- slide -->
![Biome III: Emberglass Citadel — High-speed Pangolin Slope Slam toward monoliths and a sapphire crystal sky-bridge](screenshots/06_biome3_citadel.png)
<!-- slide -->
![Biome IV: Astral Meridian & Run Summary — Passing 1,110m across all four biomes](screenshots/08_summary_screen.png)
````

---

## Reference-Matched Creature Rig & Contour Luminescence

1. **Three Authentic Shapeshifting Creature Forms ([`player_renderer.gd`](../solstice_shift/scripts/player_renderer.gd))**
   - **Form 1 — White Spirit Fox (`[1 / J]`)**: Creamy pearl-white coat with warm lavender-taupe underbelly shading, 3-segment canine hindlegs and dainty dark-tipped paws, pointed muzzle with nose bead, slanted dark eye, tall triangular ears with jet-black tips, 14-station bushy fox tail with snowy-white zigzag tip, shoulder **Golden Crescent Moon**, and a twin-tailed crimson scarf billowing above its back.
   - **Form 2 — Luminous Luna Moth (`[2 / K]`)**: Smoothly interpolates (`updraft_blend`) between a **3/4 forward side-glide** across chasms and a **full symmetrical spread-wing soar** inside emerald thermal updrafts—complete with translucent seafoam-aqua falcate forewings, plum-rose costal leading edges, concentric *Actias luna* eyespots, slender cream-edged swallowtail paddles, golden feathery pectinate antennae, snowy fluffy thorax with **Golden Crescent Moon**, and symmetrical draped crimson swallowtail ribbons.
   - **Form 3 — Coiled Armored Pangolin (`[3 / L]`)**: Spherical armored coil of brick-laid overlapping artichoke scales shaded from warm sunlit cream-ivory along the dorsal crown to dusty periwinkle-violet along the belly, rolling perimeter scales driven by `roll_angle`, tucked front-right snout and fierce slanted dark eye under overhanging ivory brow scales, and an embossed cheek **Golden Crescent Moon**.

2. **48-Tap Premultiplied HDR Character Luminescence ([`character_glow.gdshader`](../solstice_shift/shaders/character_glow.gdshader))**
   - Wraps the creature `CanvasGroup` in 4 staggered concentric 12-tap rings (`blend_premul_alpha`, LOD 0) so a silky additive HDR aura hugs every ear tip, wing scallop, swallowtail, and scale crest (moonlight cyan on Fox, seafoam-emerald on Luna Moth, sunlit amber-gold on Pangolin, plus radiant white-gold silhouette flash on morph) while keeping internal painted linework and colors crisp and non-desaturated, paired with ground-contact light pools and drifting bioluminescent firefly motes.

3. **Twin-Tailed Crimson Silk Scarf & 3-Card Portrait HUD**
   - [`verlet_ribbon.gd`](../solstice_shift/scripts/verlet_ribbon.gd) simulates a twin-tailed scarlet silk scarf with upward arch lift so it flows cleanly above the Fox's spine, while [`hud_controller.gd`](../solstice_shift/scripts/hud_controller.gd) renders three portrait selector cards at top-center featuring matching silhouettes of the Fox bust, 4-wing Luna Moth, and curled Pangolin.

---

## Controls Quick Reference
| Action | Primary Keys | Alternate Keys | Mouse |
| :--- | :--- | :--- | :--- |
| **Shift → Spirit Fox** | `1` or `J` | `Z` | Click HUD Card `1` |
| **Shift → Luna Moth** | `2` or `K` | `X` | Click HUD Card `2` |
| **Shift → Pangolin** | `3` or `L` | `C` | Click HUD Card `3` |
| **Cycle Form** | `Tab` / `E` | `Q` (Reverse) | — |
| **Leap / Wingbeat Flap / Spark-Hop** | `Space` | `W` or `Up` | Click `PLAY` on Title |
| **Slide / Dive-Tuck / Fast-Fall** | `S` | `Down` or `Ctrl` | — |
| **Instant Quick-Restart / Pause** | `R` / `Esc` | `P` | Pause Modal Buttons |
