# Asset Gate: basalt and ice stone (Dec 8, 2026)

Own stone for four themes, replacing the tinted dungeon_1 set on those floors:

| Set | Floors (theme) | Wall | Floor |
|---|---|---|---|
| basalt | dungeon_3 Ember Vaults (ember), frost_3 Ashen Caldera (caldera) | seed 32212 (B2) | seed 32226 (B6) |
| ice | frost_1/frost_2 Frostpeak Cavern (frostpeak), dungeon_2 Frost-Bound Ossuary (ossuary) | seed 32233 (I3) | seed 32241 (I4) |

**Garth approved B2, B6, I3, I4 on Dec 8** from `pick_sheet.jpg` (in-game spawn captures of every option,
current look first in each row). For these four themes this supersedes the dungeon_2/3 and frost_1 picks in
`docs/asset-gate/dungeon-floor-textures-2026-12-06/`.

## Pipeline
Track A, same as dungeon_1 (`docs/asset-gate/dungeon1-stone-2026-12-03/`): `tools/comfy_runner.py --mode pbr-texture`
via genq, `--checkpoint DreamShaperXL_Turbo_v2_1.safetensors --steps 6 --cfg 2.0`, 1024x1024, then
`tools/seam_cut.py` from the raw ComfyUI output (min-error cuts, no blended seam band), normal and roughness
derived from the albedo, WebP (albedo/roughness q92, normal q96).

Prompts followed the v2 dungeon_1 structure ("seamless tileable ... hand-painted stylized low-poly game texture,
crisp clean shapes, low noise, flat even lighting, top-down orthographic, no shadows"; negatives against grass,
moss, vivid colour, cobbles):
- basalt wall: rectangular cut ashlar blocks of near-black volcanic basalt in staggered horizontal courses, thin dark mortar, a few hairline cracks, desaturated charcoal grey. Extra negatives: lava, glow, orange, red.
- basalt floor (reroll): tightly fitted interlocking hexagonal basalt column tops filling the frame edge to edge, no gaps, no background. The first three floor seeds (32221-32223) came out as loose hexes on grey ground and were dropped.
- ice wall: rectangular cut blocks of pale blue-grey frozen stone in staggered courses, rime along the joints. Extra negatives: snow drifts, icicles, crystals, white blowout.
- ice floor: large square and rectangular flagstone slabs of pale blue-grey frost-covered stone in a grid, rime in the joints.

Raw outputs: `~/ComfyUI/output/elfstory_<set>_<kind>_v1_<seed>*.png` on Garth's Mac; seam-cut PNGs and all 12+3
candidates in `build/stone-candidates/` there (git-ignored).

## Use
`DungeonLook.STONE_SETS` maps theme to set; `stone_set()` falls back to dungeon_1 if a set's files are missing.
Same shader settings as dungeon_1 (wall repeat 0.3, floor 0.2, gain 2.0, normal depth 0.55, theme roughness
multiplier). The shader keeps 35% of the texture's hue, so the palette still sets the colour; the new sets change
block shape and light/dark. No new draw calls; two extra 1024px sets load on first entry to those floors.

## Known flaws (builder)
- Normals are derived from the albedo (weak), same as dungeon_1.
- Not yet checked: Mac verify/smoke and before/after captures with the branch itself (the pick sheet swapped the
  files into a clone of main). Adversarial review not run.

State: UNPLAYED.
