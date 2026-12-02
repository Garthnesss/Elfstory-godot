# Dungeon props — Dec 1, 2026 (candidates, pending Garth)

Route B: DreamShaper XL Turbo concepts (`docs/concepts/props/`, `--steps 6 --cfg 2.0`) → BiRefNet cutouts (`docs/concepts/props/cutouts/`) → TRELLIS.2 through `genq.py foundry` (512 / tex 1024). Raws in `~/GLocalLM/workspace/3d/prop_*-20261201-*.glb`.

Targets: the dungeon tile kinds that still draw as plain boxes in `Main.gd` `STORY_PROPS` / `WorldProps.make` (chest, brazier, waystone, lore_tablet, contraband_cache, whispering_bell, forgotten_forge, cursed_altar), plus decor (pillar, torch, shrine, herb_node, barrels, barrow_grave, frost_crystals, mire_shrooms).

## Raw sculpts (source renders `*_source.png`, sheets `raw_sheet_1.jpg`, `raw_sheet_2.jpg`)

| Prop | Concept | Raw | Note |
|---|---|---|---|
| chest | `prop_chest_ds_s22.png` | `prop_chest-20261201-125601.glb` | clean |
| barrels | `prop_barrels_ds_s11.png` | `prop_barrels-20261201-130617.glb` | clean |
| contraband_cache | `prop_contraband_cache_ds_s11.png` | `prop_contraband_cache-20261201-131946.glb` | **reject**: torn holes / black patches in the crates; retry with `_s22` |
| barrow_grave | `prop_barrow_grave_ds_s11.png` | `prop_barrow_grave-20261201-133604.glb` | clean |
| cursed_altar | `prop_cursed_altar_ds_s11.png` | `prop_cursed_altar-20261201-134300.glb` | clean, thin candles |
| frost_crystals | `prop_frost_crystals_ds_s11.png` | `prop_frost_crystals-20261201-135149.glb` | clean |
| forgotten_forge | `prop_forgotten_forge_ds_s11.png` | `prop_forgotten_forge-20261201-140218.glb` | clean |
| pillar | `prop_pillar_ds_s11.png` | `prop_pillar-20261201-141334.glb` | clean |
| lore_tablet | `prop_lore_tablet_ds_s22.png` | `prop_lore_tablet-20261201-142241.glb` | clean |
| shrine | `prop_shrine_ds_s22.png` | `prop_shrine-20261201-142838.glb` | a few small black holes on the walls |
| waystone | `prop_waystone_ds_s22.png` | `prop_waystone-20261201-143717.glb` | clean |
| torch | `prop_torch_ds_s22.png` | `prop_torch-20261201-144333.glb` | **flame came out as a dark grey blob**; post usable if the game draws its own flame |
| herb_node | `prop_herb_node_ds_s22.png` | `prop_herb_node-20261201-144808.glb` | clean, thin stems |

Still to do per prop: `blender_decimate_source.py --rebake`, watertight check, candidate render beside the source, in-game capture, adversarial review, Garth's approval, provenance row.

## Not sculpted yet
- whispering_bell: v1 concepts float with no frame; v2 s33 untested.
- brazier: v1 legs too thin; v2 s33/s44/s55 (stone bowl) untested.
- mire_shrooms: use `cutouts/prop_mire_shrooms_b.png` (seed 22, keeps the moss base).
- Skipped: spike trap (flat plate), bone pile (came out as single skulls).

## Game-ready candidates (`godot/assets/models/props/`)

Wired in `Main.gd` `PROP_MODELS`: chest, lore_tablet, forgotten_forge, cursed_altar, shrine, herb_node, pillar replace their box stand-ins in every zone except Oakhaven (which keeps its diorama). A missing `.glb` falls back to the old box. Spent props get a dark overlay and lose their glow light. barrels, barrow_grave, frost_crystals are decor only (no tile kind places them yet).

| Prop | Route | Tris | Size | Boundary / non-manifold / degenerate | Reviewer |
|---|---|---|---|---|---|
| chest | decimate + 1024 rebake + albedo lift | ~19k | 1.3 MB | 19825 / 64 / 5 | FAIL in game (too dark; lifted after review, see `ingame_d1_chest_pillars_overhead_lift.png`) |
| cursed_altar | decimate + 1024 rebake | ~19k | 1.3 MB | 12941 / 94 / 1 | FAIL in game (too small, lost under enemies) |
| forgotten_forge | decimate + 1024 rebake | ~19k | 1.4 MB | 20094 / 57 / 5 | FAIL (crank shredded, flame smeared, small in game) |
| frost_crystals | decimate + 1024 rebake | ~19k | 1.3 MB | 7488 / 51 / 6 | PASS (decor) |
| pillar | decimate + 1024 rebake | ~19k | 1.4 MB | 25706 / 68 / 1 | PASS with notes (ivy thinner) |
| lore_tablet | decimate + 1024 rebake | ~15k | 0.9 MB | 7625 / 60 / 0 | PASS with notes (carving softened, darker than source) |
| shrine | UV-preserving decimate | 30.4k | 3.2 MB | 64399 / 297 / 1 | FAIL (black slivers along cracks and edges) |
| herb_node | UV-preserving decimate | 32.5k | 3.3 MB | 59878 / 451 / 4 | FAIL (stamens lost, jagged petals, hard to see in game) |
| barrow_grave | UV-preserving decimate | 30.0k | 3.1 MB | 62768 / 92 / 1 | FAIL (faceted skull, moss bleed into teeth; decor) |
| barrels | UV-preserving decimate | 37.8k | 3.3 MB | 57059 / 181 / 3 | FAIL (torn hoops, flecks; decor) |

The 20k-rebake route shredded barrels, barrow_grave, waystone, shrine and herb_node outright (double shells); those were redone with the UV-preserving route. The waystone is still shredded at 53,880 tris (over the 50k budget) and is not included; it keeps its box.

Reviewer also noted that placeholder boxes for unsculpted kinds (contraband cache, whispering bell, waystone) still show in the captures, and that no file has a normal map (albedo + metal/roughness only).

All are open TRELLIS shells and need Garth's exception, same class as the figures. `gdp assets` fails only on "not approved" for these files.
