# Asset Gate: dungeon_1 stone textures (Dec 3, 2026)

Track A textures (no TRELLIS). Generated with `tools/comfy_runner.py --mode pbr-texture`, queued via genq,
`--checkpoint DreamShaperXL_Turbo_v2_1.safetensors --steps 6 --cfg 2.0`. Normal and roughness maps are derived
from the albedo by comfy_runner. Garth picked the seeds from `source_v2_all_seeds.png`.

| Shipped file (godot/assets/textures/dungeon_1/) | Raw source (docs/concepts/textures/dungeon_1/v2/) | Size |
|---|---|---|
| d1_wall_albedo / _normal / _roughness.webp | ~/ComfyUI/output/elfstory_d1_wall_v2_31212_00001_.png → docs/concepts/textures/dungeon_1/v3/d1_wall_v3_31212.png (+ _normal, _roughness) | 117 / 237 / 64 KB |
| d1_floor_albedo / _normal / _roughness.webp | ~/ComfyUI/output/elfstory_d1_floor_v2_31222_00001_.png → docs/concepts/textures/dungeon_1/v3/d1_floor_v3_31222.png (+ _normal, _roughness) | 98 / 213 / 86 KB |

1024×1024. **Seam fix (Dec 4, Garth asked for it):** comfy_runner's seamless step blends the edges with a half-shifted copy, which left ghost blocks. The v3 maps are rebuilt from the raw ComfyUI output with `tools/seam_cut.py`. It uses the same delighting, then wraps the image with min-error cuts instead of a blend, so no pixel is blended. Normal and roughness are re-derived the same way comfy_runner derives them. Then PNG → WebP (q92, normal q96). Evidence: `source_seam_fix_old_vs_new.png` (2×2 tilings and seam close-ups). Numbers: the wrap step at the tile edge is 3.8 (x) and 4.8 (y) on the wall, against the image's own median step of 2.7–2.9 and 99th percentile of 8.7–12. Floor: 1.0 (x) and 16.8 (y). The y figure is a real mortar edge already in the raw image (14.0 between its middle rows), not a seam.

**Use:** `tile.gdshader` stone path (`stone_on`), set only for `DungeonLook.LIT_FLOORS` (dungeon_1).
Wall scale 0.3 repeats per unit, floor 0.2, gain 2.0, normal depth 0.55. Colour: texture value with 35% of its hue, tinted by the approved palette. Wall tops show the stone at 30% over a lifted flat tone.

**Numbers (dungeon_1, same spots as step 1):** spawn 143k tris / 52 draws, torch room 330k / 67. Unchanged from step 1.

**Evidence:** `source_v2_all_seeds.png` (source + 2×2 seam check), `ingame_original_step1_step2.png`
(same spots: original, step 1, step 2), `ingame_step2_torch_chase_closeup.png`, `ingame_step2_spawn.png`.

**Known flaws (builder):**
- Wall: a few thin sliver stones along the seam cuts (v3).
- From the top-down camera the floor slabs read dark and small.

**Adversarial review (independent Sonnet subagent, Dec 3): PASS WITH FIXES.**
1. HIGH: floor too dense and busy at 0.34. **Fixed:** repeat 0.2.
2. HIGH: soft blurred seam bands in both textures. **Fixed Dec 4** with `tools/seam_cut.py` (see above). New, builder-noted: a few thin sliver stones on the wall where a cut runs through a block.
3. MED: visible repetition (large wall slabs, rigid floor grid). **Open, minor.**
4. MED: colour went orange/leather compared with step 1. **Fixed:** the texture now gives value and the palette gives hue; gain 2.0.
5. MED: outer walls and wall tops too dark to read the silhouette. **Partly fixed:** tops are lifted. Outer walls stay as dark as the approved step 1.
6. MED: low figure contrast on a busy warm floor. **Improved** by fixes 1 and 4.
7. MED: high-frequency wall noise and strong normals. **Improved:** normal depth 0.55.
8. LOW: WebP smooths the normals (max diff 86/74). Open; the PNG normals could ship instead (about 2 MB each).
9. LOW: normal maps are valid +Y and weak (derived from the albedo). No action.
10. LOW: the README had pending fields. This update.
After the fixes: `ingame_step1_reviewed_fixed.png` (step 1 / as reviewed / fixed, same spots). Checks rerun: verify ALL GREEN, smoke err=0. After the seam fix (Dec 4): `ingame_original_step1_step2_seamfix.png` and the updated close-up and spawn shots. Verify ALL GREEN, smoke err=0 again.
**Garth:** picked the seeds (Dec 3). **Approved to ship Dec 4** (seam-fixed v3; he chose not to have a second review).
