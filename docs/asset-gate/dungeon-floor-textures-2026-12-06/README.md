# Asset Gate: stone textures for the other dungeon floors (Dec 6, 2026)

Track A textures, the same pipeline as dungeon_1 (`docs/asset-gate/dungeon1-stone-2026-12-03/`):
`tools/comfy_runner.py --mode pbr-texture` on DreamShaper XL Turbo v2.1 (steps 6, cfg 2.0), queued via genq,
then `tools/seam_cut.py` from the raw `~/ComfyUI/output` file (no blended seam bands), then WebP
(albedo/roughness q92, normal q96). Normal and roughness are derived from the albedo.

**Nothing here is in `godot/assets/` and nothing is wired into the game.** The stone path in
`tile.gdshader` takes value from the texture and hue from the floor palette, and `DungeonLook` only has
dungeon_1's palette. Rolling a floor out needs its palette and Garth's yes on the look (handoff step 5).

## Picks (Claude's; Garth decides)

**Dec 8:** dungeon_2, dungeon_3 and frost_1 (plus frost_3) got their own stone through `docs/asset-gate/basalt-ice-stone-2026-12-08/` (Garth's picks), so their rows below are superseded.

| Zone | Theme | Wall | Floor |
|---|---|---|---|
| dungeon_2 | Frost-Bound Ossuary | s41201 | s41211 |
| dungeon_3 | Ember Vaults | s41302 | s41312 |
| dungeon_4 | Inquisitor Crucible | s41401 | **s42413** (re-roll Dec 6; s41411 had a washed blotch; the brass inlay asked for did not appear) |
| dungeon_5 | Obsidian Sanctum | s41501 | s41512 |
| barrow_1 | Whispering Barrow | s41601 | s41611 |
| mire_1 | Fungal Hollow | **s42702** (re-roll Dec 6; s41701 read as mud) | s41711 |
| frost_1 | Frostpeak Cavern | s41801 | **s42812** (re-roll Dec 6; s41811 read as snowballs) |

- Overnight sources (Dec 4): `docs/concepts/textures/overnight_20261204/<theme>/` and `textures_sheet.jpg`.
- Re-rolls (Dec 6): `docs/concepts/textures/reroll_20261206/`, sheet `reroll_sheet.jpg` here.
- Seam-cut picks: `docs/concepts/textures/overnight_20261204/seamcut/` (PNG) and `seamcut/webp/<zone>/{wall,floor}_{albedo,normal,roughness}.webp`.
- Evidence here: `tile_check_sheet.jpg` (every pick tiled 2x2 after the seam cut: no visible seam bands).
- `docs/concepts/` is git-ignored; copy the folders above to Drive `My Drive/ElfStory/docs/concepts/textures/`.

## Known flaws (builder)
- barrow_1 floor: grey and tan stones read as two patterns at 2x2; visible repetition.
- dungeon_2 floor: rigid square grid, like dungeon_1's floor (that one shipped at repeat 0.2).
- dungeon_5 wall: purple crystal clusters, not wall blocks. Reads as a crystal wall, which may be fine for the
  Sanctum, but from the side the cubes will look like noise.
- frost_1 wall (s41801): icicle rows have a strong horizontal direction; on a box side it only works one way up.
- All maps: normals are derived from the albedo (weak, same as dungeon_1).

## Still to do
1. Garth picks (or rejects) per floor.
2. Per-floor palette in `DungeonLook` (hue comes from the palette), then add the floor to `LIT_FLOORS`.
3. Same capture spots as dungeon_1, verify + smoke, adversarial review by a different AI.
4. Then copy the WebPs to `godot/assets/textures/<zone>/` and add 6 provenance rows per floor
   (tier 1, route A, generator "ComfyUI DreamShaper XL Turbo v2.1 pbr-texture (comfy_runner); seam_cut.py",
   raw path `~/ComfyUI/output/elfstory_<theme>_<kind>_s<seed>_00001_.png`, approved_by left for Garth).
