# Handoff: make the dungeons look like dungeons (2026-12-03)

## Progress (read this first)
Branch `feat/dungeon-visuals-d1` (pushed, no PR yet).

- **Step 1, light and atmosphere: DONE, Garth approved the look (Dec 3).** Commit `bf29680`.
  - Code: `godot/dungeon_look.gd` (new) + hooks in `Main.gd` (`dungeon_look.setup/apply_env/build/update_sight/tick`, slim torch posts in `make_multimesh`, floor MultiMesh casts no shadow).
  - Gated by `DungeonLook.LIT_FLOORS = ["dungeon_1"]`. Rolling out = adding floors there, plus a per-theme palette (step 5).
  - Budget held: dungeon_1 143k tris / 52 draws at spawn (was 134k / 51), 330k / 67 in the torch room at warp `dungeon_1,8,11` (was 334k / 64). Avg frame ~8.5 ms unchanged. Trick: player torch shadow is dual-paraboloid, sun shadow off on lit floors.
  - Open: first-entry hitch looked slightly worse (worst early frame 60–117 ms vs 39–86 ms, noisy). Consider warming the dust/fog/shadow shaders.
  - Evidence: `docs/dungeon-visuals/step1_dungeon1_before_after.png`.
- **Step 2, stone textures: STARTED Dec 3.** Plan:
  1. Generate two Track A sets with `tools/comfy_runner.py --mode pbr-texture` (it queues itself via genq): wall blocks and floor flagstones. Raw outputs in `docs/concepts/textures/dungeon_1/` (git-ignored; copy to Drive `My Drive/ElfStory/docs/concepts/textures/dungeon_1/`). Check `python3 tools/genq.py status` for whether they finished.
     - Started Dec 3 17:18 (background, via genq): `d1_wall_stone.png` seed 31201 and `d1_floor_flag.png` seed 31202, each with `_normal`/`_roughness` siblings. Prompts: "seamless tileable dungeon wall/floor texture, large rough-hewn grey-green limestone blocks in staggered courses / worn square flagstones of grey-green stone, ... faint moss ..., hand-painted stylized low-poly game texture, crisp clean shapes, low noise, flat even lighting, top-down orthographic, no shadows". If the files are missing, rerun them the same way.
     - **First try rejected (Dec 3, Claude's review, Garth agreed to re-roll):** lime-green moss and cobbles instead of grey-green blocks and flagstones, soft seam bands at the tile edges, and it ran on `sd_xl_turbo` instead of DreamShaper. Sheet: `docs/concepts/textures/dungeon_1/d1_textures_sheet.png`.
     - **Re-roll v2 (Dec 3, queued via genq):** `docs/concepts/textures/dungeon_1/v2/`, `--checkpoint DreamShaperXL_Turbo_v2_1.safetensors --steps 6 --cfg 2.0`, negatives against grass, moss, vivid green and cobbles. Wall seeds 31211–31213 ("rectangular cut ashlar blocks in neat staggered horizontal courses, desaturated cool grey stone with a faint olive tint ..."), floor seeds 31221–31223 ("large square and rectangular stone flagstone slabs in a grid, desaturated warm grey stone ..."). First v2 run failed on a zsh quoting bug (nothing generated); rerun OK, all 6 exit 0. Sheet: `docs/concepts/textures/dungeon_1/d1_textures_v2_sheet.png`. Claude's pick: wall 31212, floor 31222; all six still show a soft blurred band at the tile edges (from the seamless step). Garth picked wall 31212 + floor 31222 (Dec 3).
     - **Shader done** (commit `e9cb757`): `stone_on` path in `tile.gdshader`, set by `DungeonLook.apply_stone` for LIT_FLOORS. Checks: verify ALL GREEN, smoke err=0, budget unchanged (143k/52, 330k/67).
     - **Textures are in `godot/assets/textures/dungeon_1/*.webp` but NOT committed** (gate rule: Garth approves first). If they are missing, rebuild them from the v2 raws with PIL (WebP q92, normal q96). The game runs fine without them (stone path just stays off).
     - **Dec 4: review fixes applied** (`b9ca084`), then **seams fixed** at Garth's request: `tools/seam_cut.py` rebuilds the maps from the raw ComfyUI outputs (`~/ComfyUI/output/elfstory_d1_{wall,floor}_v2_3121{2},3122{2}_00001_.png`) into `docs/concepts/textures/dungeon_1/v3/`, then WebP into `godot/assets/textures/dungeon_1/` **Garth approved to ship Dec 4; textures committed, 6 provenance rows added.** Step 2 is DONE on dungeon_1.
     - Still to do by hand: copy `docs/concepts/textures/dungeon_1/` (v2 raws, v3, sheets) to Drive `My Drive/ElfStory/docs/concepts/textures/dungeon_1/`.
- **Next (step 3+):** shape (wall caps and chamfers, uneven tops, arches at exits, rubble, something under the void edge), set dressing, then roll out per floor theme. For each new floor: add it to `LIT_FLOORS`, give it a palette and texture set (the same pipeline: comfy_runner pbr-texture via genq → `tools/seam_cut.py` from the raw `~/ComfyUI/output` file → Asset Gate), and get Garth's yes on the look.
     - **Gate pack:** `docs/asset-gate/dungeon1-stone-2026-12-03/README.md`. Adversarial review (independent subagent) was started Dec 3; paste its findings into the README. Then Garth approves, then commit the textures, add 6 rows to `docs/asset_provenance.csv` (tier 1, route A, generator "ComfyUI DreamShaper XL Turbo v2.1 pbr-texture", raw path in v2/, approved_by Garth), and copy the concepts folder to Drive.
  2. Asset Gate for each: evidence in `docs/asset-gate/`, row in `docs/asset_provenance.csv`, adversarial review by a different AI, Garth's approval. Nothing goes in `godot/assets/textures/` before that.
  3. Then triplanar sampling in `godot/tile.gdshader` (albedo/normal/roughness, gated by a `stone_on` uniform set only for LIT_FLOORS). Keep the existing rim, foot, cutaway and fog-of-war logic; the procedural `courses` can stay as a fallback when textures are off.
  4. Before/after captures from the same two spots, verify + smoke, Garth's yes.
- **Capture helper used:** spots are `--elfstory-warp=dungeon_1` and `--elfstory-warp=dungeon_1,8,11`, each top-down and `--elfstory-chase`. Torch tiles on dungeon_1: (5,8), (3,14), (9,20).
- **Perf probe used:** a `--script` SceneTree that instantiates `Main.tscn`, then reads `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` / `RENDER_TOTAL_PRIMITIVES_IN_FRAME` on frame 100 (`--max-fps 0 --disable-vsync`, plus the capture/warp args).
- `gdp next godot`: play queue is at the limit (5/3), so presentation tuning only, no new features.


**Goal (Garth):** the dungeons should look like dungeons, and look good. Today a floor reads as grey-blue boxes on a black void. Oakhaven, by contrast, already looks finished.

Look at `docs/audit-2026-12-03/before_dungeon.png` and `after_dungeon.png` (the HUD changed between them, the dungeon did not).

## How a dungeon is drawn now
- **Terrain:** `godot/Main.gd`, the terrain build around lines 540–660.
  - Every tile is a box in one of two MultiMeshes: flat (floor) and tall (walls, pillars, torches; heights are in `TALL_HEIGHTS`, near the top of the file). Both are made by `make_multimesh`.
  - Colour comes from `tile_color()` (around line 930).
  - Everything is shaded by `godot/tile.gdshader`. It draws procedural stone courses on wall sides (`courses`), the camera cutaway dither around the player (`cutaway`, `cut_radius`, `cap_tint`), and fog of war (`fog_tex`, `fog_exact`).
  - There are no texture maps: `godot/assets/textures/` is empty.
- **Mood:** `ZONE_MOODS` (around line 477) sets ambient light, fog colour and density, and wall tint for each zone. Underground, the background is a flat colour with no sky.
- **Light:** an orange `player_torch` OmniLight follows the player indoors (around line 274). `torch` tiles exist, but they are just boxes.
- **Props:** 10 sculpted dungeon props in `godot/assets/models/props/` (chest, pillar, altar, forge, lore tablet, shrine, barrels, barrow grave, frost crystals, herb node). They are wired in by commit `791f2c4`.
- **Floors:** the generator is `rust/elfstory-core/src/world.rs`, `generate_dungeon_floor_impl` (46×32 tiles). Each floor has a theme name, such as "Moss-Sunken Reliquary · Blight Spore Pools" or "Frost-Bound Ossuary · Cantor Crypt & Frost Vents". Those themes are the obvious hook for a look per floor.

## Rules that hold
- **Presentation only.** All of this is Godot. Don't change game rules in Rust. Reading the generator to learn the layout or theme is fine, and so is exposing a theme or tag in the snapshot if you need one.
- **Performance budget.** STATUS.md measured the dungeon at about 0.20M triangles, 65 draw calls and about 1.5 ms per turn. Keep it in that range: use MultiMesh or instancing, a few shadowed lights, no light per torch tile with shadows on.
- **Generated assets** follow `AGENTS.md` and `docs/asset-generation-pipeline.md`.
  - Stone and floor textures are Track A: `tools/comfy_runner.py --mode pbr-texture` (1024px seamless).
  - Run one generation job at a time, queued through `tools/genq.py`.
  - Every shipped asset needs Asset Gate evidence in `docs/asset-gate/`, a row in `docs/asset_provenance.csv`, and Garth's approval. Never approve your own work.
- **Concept art** goes to Google Drive (jargoe, `My Drive/ElfStory/docs/concepts/`). `docs/concepts/` is git-ignored for new files.
- **Verify** with `tools/pipeline/godot_verify.sh godot` (run `cd rust && cargo build` first) and `tools/build_app.sh --smoke`, because `Main.gd` changes.

## How to see your work
- **Capture any floor without playing:**
  ```bash
  /Applications/Godot.app/Contents/MacOS/Godot --path godot -- --elfstory-capture=/abs/shot.png --elfstory-warp=dungeon_1
  ```
  Add `,x,y` to the warp for a spot, `--elfstory-chase` for the chase camera, and `--elfstory-unlit` for flat light.
  Use `dungeon_1` and `dungeon_2` for the first two floors (the main descent's zones are `dungeon_N`).
- **Play by key presses:** `docs/audit-2026-12-03/playtest_bot.gd.txt`.
  - It plays the real `Main.tscn` with keypresses and saves screenshots.
  - Copy it to a `.gd` outside the repo and run it with `--script`.
  - Pass `-- --elfstory-save-dir=<scratch>`, so it never touches Garth's saves.
- **Before/after:** show Garth a pair for each step, from the same spot.

## Ideas, roughly cheapest and highest-payoff first
1. **Light and atmosphere.**
   - Darker ambient, so the torch pool does the work.
   - Warm wall torches with flicker, limited to a few lights with shadows.
   - Light volumetric fog and dust motes, and tuned SSAO and glow for each floor's mood.
2. **Stone that reads as stone.**
   - Triplanar PBR (albedo, normal, roughness) in `tile.gdshader` for walls and floors, generated as Track A textures.
   - Floor variation: cracked flagstones, moss and puddles on Reliquary floors, frost on Ossuary floors.
3. **Shape.**
   - Wall caps and chamfers, uneven wall heights and broken tops.
   - Arches or doorframes at room exits, pillars along long halls, rubble at wall bases.
   - Something under the void edge, so rooms don't float.
4. **Set dressing.**
   - Scatter the existing props by floor theme. Add banners, chains, bones, cobwebs and braziers where they fit.
   - The art target is crisp stylized low-poly (`docs/ART_BIBLE.md`, `PROJECT_TRUTH.md`).
5. **A look per floor.** Each floor theme gets its own palette, fog, texture set and prop set.

Start with 1 and 2 on `dungeon_1`. Get Garth's yes on that look before rolling it out to the other floors.

## Known context
- Pet companions are switched off (`run_rules::SPIRIT_COMPANIONS_ENABLED = false`).
- The HUD was tidied on Dec 3.
- Open audit findings are in `docs/audit-2026-12-03/AUDIT.md`. These matter to this work:
  - Frame hitches up to about 286 ms (#3). Don't add to them, and check whether new assets need warming up.
  - Name tags clutter town (#10). That's town only.
