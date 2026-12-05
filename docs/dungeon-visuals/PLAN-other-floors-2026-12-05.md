# Plan: the dungeon_1 look on every other floor (Dec 5, 2026)

Follows `docs/HANDOFF-dungeon-visuals-2026-12-03.md` and PR #4 (dungeon_1 torch light + seam-cut stone, approved Dec 3/4).
Presentation only. No Rust rule changes.

## The floors and their themes

| Zone ids | Floor name (world.rs) | Theme key | Look in one line |
|---|---|---|---|
| dungeon_1 | Moss-Sunken Reliquary · Blight Spore Pools | reliquary | **Shipped.** Warm grey-green stone, warm torches, pale mist. |
| dungeon_2 | Frost-Bound Ossuary · Cantor Crypt & Frost Vents | ossuary | Cold bone-grey stone, rime-white mist, rime motes falling. |
| dungeon_3 | The Ember Vaults · Basalt Halls & Molten Crusts | ember | Near-black basalt, red haze, sparks rising. |
| dungeon_4 | Inquisitor Crucible · Brass Forges & Shock Runes | crucible | Sandy brass-tinted ashlar, smoky amber, violet fill from the runes. |
| dungeon_5 | The Obsidian Sanctum · Sovereign Throne | obsidian | Glossy black-violet stone, violet flames. |
| dungeon_6+ | The Endless Abyss | abyss | Blue-black, barely lit, spectral teal flames. |
| barrow_1, barrow_2 | Whispering Barrow | barrow | Earthen brown-grey, thick pale mist, ghost-green flames. |
| mire_1, mire_2 | Fungal Hollow | hollow | Dark teal-green stone, green glow mist, glowing spores. |
| frost_1, frost_2 | Frostpeak Cavern | frostpeak | Pale blue ice-stone, brighter cold fill, snow falling. |
| frost_3 | Ashen Caldera · Magma Heart | caldera | Ember basalt with grey ash falling. |

## First pass (this branch, Dec 5)

- `godot/dungeon_look.gd`: `THEMES` table (one palette per theme), `theme_for(zone_id)`, `LIT_THEMES` replaces `LIT_FLOORS`.
  Each theme sets tile colours, cap tint, sun/ambient fill, void and depth-fog colour, mist colour and density,
  torch-post flame colour, mote colour and drift direction, and a stone roughness multiplier.
  The Reliquary entry holds the exact dungeon_1 values, so dungeon_1 must look unchanged.
- `godot/tile.gdshader`: `stone_rough_mul` uniform (obsidian and ice read glossier).
- `godot/Main.gd`: uses the per-zone palette instead of the old dungeon_1 constants.
- **Textures:** every theme reuses the approved dungeon_1 stone set. The shader takes value from the texture and
  hue from the palette (35% of the texture's own hue), so this gives each floor its own colour with no new asset.
  Reusing an approved asset on new floors still needs Garth's ok (Asset Gate).
- The player's torch stays warm on every floor: it is the hero's light and the anchor of the look.
- Budget: no new lights, meshes or draw calls. Same one shadowed omni, same mist volume, same 70 motes.

## Checks to run on the Mac (not run yet)

1. `cd rust && cargo build`, then `tools/pipeline/godot_verify.sh godot` and `tools/build_app.sh --smoke`.
2. Captures, top-down and `--elfstory-chase`, for each of: `dungeon_1` (must match PR #4), `dungeon_2` … `dungeon_6`,
   `barrow_1`, `mire_1`, `frost_1`, `frost_3`. Pair each with an `--elfstory-unlit` shot or a main-branch shot for before/after.
3. Perf probe on frame 100 at spawn for dungeon_3 and frost_1 (the densest motes and mist): stay near 143k tris / 52 draws.
4. Garth picks which themes pass. Any he rejects get dropped from `LIT_THEMES` and re-tuned.

## Next passes (after Garth's yes on the palettes)

1. **Own stone per theme** (Track A, `comfy_runner.py --mode pbr-texture` via genq, DreamShaper XL Turbo, then `tools/seam_cut.py`,
   Asset Gate pack per set). Priority order, most different from the Reliquary stone first:
   basalt (ember + caldera), ice-stone (frostpeak + ossuary), obsidian, fungal (hollow), brass-ashlar (crucible), barrow earth.
   Prompts follow the v2 dungeon_1 ones, with negatives against grass, moss, vivid colour and cobbles.
2. **Floor hazards that match the theme:** spore pools glow, frost vents puff mist, ember crusts glow from below,
   shock runes pulse violet. All shader or cheap emissive work on the existing tiles.
3. **Shape and set dressing** (handoff steps 3 and 4) once, shared by every theme, then a prop set per theme.
4. Warm the dust, mist and shadow shaders on first entry (open hitch note from step 1).

## Set dressing pass (Dec 5, UNPLAYED)

`godot/dungeon_dress.gd`, called from `DungeonShape.pieces`. Banners on iron rods, hanging chains, bone piles with
skulls and iron braziers in room corners, with per-theme colours and amounts in `DungeonDress.DRESS` (Ossuary and
Barrow lean on bones, Crucible and Obsidian on standards, Ember on braziers, Abyss on chains and rags).
All of it is extra boxes in the two terrain MultiMeshes: no new assets, lights, meshes or draw calls. `tile.gdshader`
reads custom data b (painted: no stone texture) and a (glow: coals emit in the theme's flame colour, only in sight).
Nothing goes on doorways, stairs, interactables, rubble or broken walls. A floor gains about 100-1,150 box
instances and ~2.5 ms of build time (cloud). Lighting truth still needs the Mac captures.
