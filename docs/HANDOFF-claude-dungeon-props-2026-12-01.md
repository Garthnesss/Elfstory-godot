# Handoff from Claude Code: dungeon props (Dec 1–2, 2026)

For Antigravity. This covers what Claude did on ElfStory in one session, what state it is in, and what is left. **Nothing is committed or pushed yet.** It waits on Garth's approval (asset gate).

## TL;DR

- Made 13 new dungeon prop sculpts (TRELLIS.2 via `/foundry`, queued through `tools/genq.py`).
- Turned 10 into game-ready `.glb`s and wired 7 into the game, replacing the plain boxes that drew these tile kinds.
- All work is on branch **`feat/dungeon-props`** in a separate worktree: **`/Users/gerth/Projects/elfstory-godot-props`**. The main checkout (`feat/tile-look`, with another session's uncommitted edits to `Main.gd`, `oakhaven_diorama.gd`, `run1_check.gd`, `STATUS.md`, `tools/genq.py`) was not touched.
- Gate pack: `docs/asset-gate/props-2026-12-01/` in the worktree (README, source vs candidate renders, in-game captures, `gate_sheet.jpg`).
- Verify gate: parse, run1, playtest, UI checks and `cargo test` pass. Release smoke build (`tools/build_app.sh --smoke`) passes. `gdp assets` fails only because the 10 new props are unapproved (expected).
- An independent reviewer (subagent) failed 7 of the 10. See the verdict table below. Garth has not chosen yet.

## Why these props

The unplayed limit is reached (`gdp next godot`: 5 waiting, limit 3), so no new features. Art for existing tile kinds is fine. These dungeon tile kinds were drawn as plain boxes: `chest`, `brazier`, `waystone` (`WorldProps.make`), and `lore_tablet`, `contraband_cache`, `whispering_bell`, `forgotten_forge`, `cursed_altar` (`Main.gd` `STORY_PROPS`), plus `pillar`, `shrine`, `herb_node`. All enemy archetypes and NPCs already had figures, so props were the gap.

## Pipeline used (Route B)

1. **Concepts:** `tools/comfy_runner.py --mode concept --checkpoint DreamShaperXL_Turbo_v2_1.safetensors --steps 6 --cfg 2.0 --seed 11|22`. The prompt was the subject plus "painted tabletop miniature dungeon terrain prop, single object centered, three-quarter view, isolated on plain neutral mid-gray background, no display base, no scenery". Output went to `docs/concepts/props/`.
2. **Cutouts:** `~/asset-tools/venv/bin/rembg i -m birefnet-general` into `docs/concepts/props/cutouts/<slug>.png`.
3. **Sculpts:** `python3 tools/genq.py foundry --image <abs cutout> --name prop_<slug>` (512 pipeline, tex 1024). Raws are in `~/GLocalLM/workspace/3d/prop_<slug>-20261201-*.glb`. Keep them; they are the fidelity source.
4. **Game-ready:** `tools/blender_decimate_source.py`. There were two routes:
   - `--target-tris 20000 --rebake --tex-size 1024` worked for single-shell props: chest, cursed_altar, forgotten_forge, frost_crystals, pillar, lore_tablet.
   - The same settings **shredded** barrels, barrow_grave, shrine, herb_node and waystone (double-shell TRELLIS output). Those four (not the waystone) were redone UV-preserving with `--target-tris 45000` and no `--rebake`. They came out at 30–38k tris and 3.1–3.3 MB.
   - The chest got `tools/glb_albedo_lift.py` (default 0.85 / 1.28) after the review because it read near-black in game.
5. **Renders:** `tools/render_preview.py` for source and candidate. In-game captures used `Godot --path godot -- --elfstory-capture=<png> --elfstory-warp=<zone>,x,y [--elfstory-chase]`.

## Code change (worktree only, uncommitted)

`godot/Main.gd`, near `STORY_PROPS`:
- New `PROP_DIR` and `PROP_MODELS` (kind → [stem, height in tiles, glow colour or null]) for chest, waystone, lore_tablet, forgotten_forge, cursed_altar, shrine, herb_node, pillar.
- `uses_prop_model(kind, zone_id)`: true outside Oakhaven when the `.glb` exists. Oakhaven keeps its handmade diorama.
- `prop_scene()` and `make_prop_model()`. The model is fitted to its height and to at most 0.9 tile wide, and stands at Y = 0. A spent prop gets a 45% black overlay and loses its glow. An unspent one gets an OmniLight in its glow colour.
- `_build_story_props()` places the model first. In the terrain build loop, those tiles now draw floor under the model instead of a box.
- **If a model file is missing, that tile falls back to the old box.** That is how the waystone currently works (its `.glb` was removed). Deleting a prop's `.glb` is enough to pull it.

Prop tile spots used for captures: dungeon_1 chests (22,5), (26,5); pillars (21,4), (21,6), (27,4), (27,6); lore tablets (24,6), (8,10); herb (9,10); forge (13,22). dungeon_2 altar (7,16). Overworld herb (44,22), waystone (15,2).

## Verdicts (independent reviewer, briefed to reject)

| Prop | Placed in game | Verdict | Main defect |
|---|---|---|---|
| frost_crystals | no (decor) | PASS | slight softening |
| pillar | yes | PASS with notes | ivy thinner and faceted |
| lore_tablet | yes | PASS with notes | carving softened, reads darker than source |
| chest | yes | FAIL in game | too dark (albedo lifted afterwards, better: `ingame_d1_chest_pillars_overhead_lift.png`) |
| cursed_altar | yes | FAIL in game | too small, lost under enemies |
| forgotten_forge | yes | FAIL | crank shredded, flame smeared, small |
| shrine | yes | FAIL | black slivers along cracks and edges |
| herb_node | yes | FAIL | stamens lost, jagged petals, hard to see |
| barrow_grave | no (decor) | FAIL | faceted skull, moss bleeding into teeth |
| barrels | no (decor) | FAIL | torn hoops, flecks |

All are open TRELLIS shells (boundary edges 7k–64k), the same exception class as the figures. Claude's suggestion to Garth was to ship the pillar, lore tablet, chest and frost crystals, and pull the rest so their tiles stay boxes until they are redone.

## Not done / left out

- **Waystone:** shredded by both routes, and decimation stalls at 53,880 tris (over the 50k budget). No `.glb`; it keeps its box.
- **Contraband cache:** the raw sculpt was torn. Retry with `prop_contraband_cache_ds_s22.png`.
- **Torch:** the flame sculpted as a dark grey blob. The post is fine if the game draws its own flame.
- **Ready but not sculpted:**
  - whispering bell: `prop_whispering_bell_v2_ds_s33.png`, which has a frame. The v1 bells float.
  - brazier: `prop_brazier_v2_ds_s33/44/55.png`, stone bowls. The v1 legs were too thin.
  - mire mushrooms: cutout `cutouts/prop_mire_shrooms_b.png`, which keeps the moss base.
- Skipped: spike trap (flat plate) and bone pile (came out as single skulls).
- `docs/asset_provenance.csv` (worktree) has 10 new rows with `approved_by = pending Garth`.

## Next steps (after Garth picks)

1. In the worktree, delete the `.glb`s Garth rejects, along with their `.import` and `_Image_*`/`_Albedo*` webp files from `godot/assets/models/props/`, and their provenance rows. Fill `approved_by` only with Garth's own word.
2. Re-run `tools/pipeline/godot_verify.sh godot` (after `cd rust && cargo build`) and `tools/build_app.sh --smoke`.
3. Commit on `feat/dungeon-props`, then open a PR. Never push to `main`.
4. Possible fixes for the failures:
   - Make the altar and forge read bigger by raising their `PROP_MODELS` height, or by dropping the 0.9-tile width cap for them.
   - Try the herb, shrine and forge at a higher tri count.

## Gotchas found this session

- **`tools/comfy_runner.py` auto-picks the wrong checkpoint.** It prefers any checkpoint without "turbo" in its name, which is `stable_audio_3_small_sfx.safetensors`, so concept jobs fail with "clip input is invalid". Always pass `--checkpoint DreamShaperXL_Turbo_v2_1.safetensors`, or fix the selection to skip non-image checkpoints.
- **A ComfyUI job hung for about 1h45m** (11:09 to about 12:55, the process in an uninterruptible wait with about 6 GB swapped) and blocked the whole queue. It cleared on its own. If `genq.py status` shows nothing running but ComfyUI reports one running prompt for a long time, check its CPU time before waiting longer.
- TRELLIS jobs took 6–16 minutes each. Concepts took about 35 s each once ComfyUI was warm.
- Stale texture files: re-exporting a `.glb` by another route leaves the old route's extracted webps beside it. Clean them up.
- The new `.glb`s are double-sided (`gdp assets` warns about fill rate); the existing figures are the same.
