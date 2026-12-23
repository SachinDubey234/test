All three shapeshifting forms and the character luminescence have been rebuilt 100% in code to match the reference videos—see the close-up comparison and full-resolution renders in [walkthrough.md](walkthrough.md) (including [09_creatures_closeup.png](screenshots/09_creatures_closeup.png)).

### Key Files Updated
- [`PlayerRenderer`](../solstice_shift/scripts/player_renderer.gd): Hand-crafted procedural rigs for the **White Spirit Fox**, **Luminous Luna Moth** (smoothly blending between forward side-glide and full spread-wing updraft soar), and **Coiled Armored Pangolin**, complete with shared **Golden Crescent Moon** emblems, ground-contact glow pools, and drifting bioluminescent motes.
- [character_glow.gdshader](../solstice_shift/shaders/character_glow.gdshader): 48-tap `blend_premul_alpha` `CanvasGroup` composite shader casting a silky contour-hugging HDR aura (moonlight cyan, seafoam emerald, and warm amber-gold + white-gold morph flash) without washing out internal painted linework.
- [`VerletRibbon`](../solstice_shift/scripts/verlet_ribbon.gd), [`SaveManager`](../solstice_shift/scripts/save_manager.gd), & [`HUDController`](../solstice_shift/scripts/hud_controller.gd): Default twin-tailed **Crimson Scarf** billowing above the Fox's back, symmetrical draped swallowtail ribbons in Moth updrafts, and matching 3-card creature portrait HUD icons.

Launch directly via [project.godot](../solstice_shift/project.godot) or run:
```bash
/Applications/Godot_4.7.2.app/Contents/MacOS/Godot --path "/path/to/solstice_shift"
```
