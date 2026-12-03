#!/usr/bin/env python3
"""Overnight 42-model asset generation pipeline for ElfStory Reborn.

Runs strictly sequentially through tools/genq.py and respects the 32 GB Mac
memory rule:
  Stage 1: All DreamShaper XL Turbo concepts (ComfyUI stays warm, then frees)
  Stage 2: All BiRefNet cutouts in one rembg session (then exits to free RAM)
  Stage 3: For each asset in priority order:
           - TRELLIS.2 sculpt via `genq.py foundry` (observable on /foundry)
           - Blender decimation / rebake -> candidate .glb (never overwrites shipped)
           - Blender 3/4 preview renders (source + candidate)
           - Incremental REPORT.md + contact sheet update

Resumable: re-running skips any stage whose output already exists.
"""
import argparse
import glob
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path("/Users/gerth/Projects/elfstory-godot")
COMFY = ROOT / "tools" / "comfy_runner.py"
GENQ = ROOT / "tools" / "genq.py"
DECIMATE = ROOT / "tools" / "blender_decimate_source.py"
PREVIEW = ROOT / "tools" / "render_preview.py"
WATERTIGHT = ROOT / "tools" / "check_watertight.py"
REMBG_PY = Path.home() / "asset-tools" / "venv" / "bin" / "python"
BLENDER = Path("/Applications/Blender.app/Contents/MacOS/Blender")
RAW_3D_DIR = Path.home() / "GLocalLM" / "workspace" / "3d"

BATCH_ID = "overnight-2026-12-03"
CONCEPT_DIR = ROOT / "docs" / "concepts" / "overnight_20261203"
CUTOUT_DIR = CONCEPT_DIR / "cutouts"
GATE_DIR = ROOT / "docs" / "asset-gate" / BATCH_ID
CANDIDATE_DIR = GATE_DIR / "candidates"
RENDER_DIR = GATE_DIR / "renders"
STATE_FILE = GATE_DIR / "state.json"
REPORT_FILE = GATE_DIR / "REPORT.md"

CHECKPOINT = "DreamShaperXL_Turbo_v2_1.safetensors"

PROP_SUFFIX = (
    ", painted tabletop miniature dungeon terrain prop, chunky readable silhouette, "
    "single object centered, three-quarter view, isolated on plain neutral mid-gray "
    "background, soft diffuse studio lighting, no display base, no scenery, no text"
)
FIG_SUFFIX = (
    ", painted tabletop RPG miniature figurine standing on a small thin round base, "
    "heroic readable proportions, single character centered, full body three-quarter view, "
    "isolated on plain neutral mid-gray background, soft diffuse studio lighting, no scenery, no text"
)
BLDG_SUFFIX = (
    ", stylized fantasy RPG diorama building miniature, warm hand-painted textures, "
    "crisp readable silhouette, single building centered, three-quarter isometric view, "
    "isolated on plain neutral mid-gray background, soft diffuse studio lighting, no scenery, no text"
)
ENV_SUFFIX = (
    ", stylized fantasy RPG diorama nature miniature, rich hand-painted foliage and bark, "
    "single object centered, three-quarter view, isolated on plain neutral mid-gray "
    "background, soft diffuse studio lighting, no scenery, no text"
)

# 42-model prioritized manifest
ASSETS = [
    # --- Priority 1: Missing & Redo Dungeon Interactive Props (12) ---
    {"slug": "prop_waystone_v2", "kind": "prop", "seed": 31, "desc": "Waystone obelisk (chunky redo)",
     "prompt": "chunky carved medieval stone waystone obelisk monolith with glowing cyan runic inscriptions and mossy stone plinth" + PROP_SUFFIX},
    {"slug": "prop_contraband_cache_v2", "kind": "prop", "seed": 32, "desc": "Smuggler contraband cache (redo)",
     "prompt": "wooden smuggler crate bound with iron straps, stuffed burlap sack, rope coil, and heavy brass padlock stacked tightly together" + PROP_SUFFIX},
    {"slug": "prop_whispering_bell_v2", "kind": "prop", "seed": 33, "desc": "Whispering bronze bell (redo)",
     "prompt": "ornate weathered bronze ritual bell hanging inside a stout carved stone and dark timber archway frame" + PROP_SUFFIX},
    {"slug": "prop_brazier_v3", "kind": "prop", "seed": 34, "desc": "Iron dungeon brazier",
     "prompt": "heavy wrought-iron tripod dungeon fire brazier bowl heaped with glowing orange embers and stylized flames" + PROP_SUFFIX},
    {"slug": "prop_torch_sconce", "kind": "prop", "seed": 35, "desc": "Standing iron dungeon torch",
     "prompt": "stout forged iron standing dungeon cresset floor torch on stone base with bright warm flame" + PROP_SUFFIX},
    {"slug": "prop_forgotten_forge_v2", "kind": "prop", "seed": 36, "desc": "Forgotten dwarven forge (redo)",
     "prompt": "chunky ancient dwarven stone hearth forge with glowing orange coals, heavy iron anvil and smithing hammer beside it" + PROP_SUFFIX},
    {"slug": "prop_cursed_altar_v2", "kind": "prop", "seed": 37, "desc": "Cursed crimson ritual altar (redo)",
     "prompt": "broad dark obsidian fantasy ritual altar slab with glowing crimson runic carvings, skull relief, and red wax candles" + PROP_SUFFIX},
    {"slug": "prop_shrine_v2", "kind": "prop", "seed": 38, "desc": "Sanctuary healing shrine (redo)",
     "prompt": "carved mossy pale stone sanctuary shrine statue alcove with glowing sky-blue healing water basin" + PROP_SUFFIX},
    {"slug": "prop_herb_node_v2", "kind": "prop", "seed": 39, "desc": "Alchemical herb cluster (redo)",
     "prompt": "lush cluster of broad emerald fantasy healing herbs and glowing golden blossoms growing out of a mossy boulder" + PROP_SUFFIX},
    {"slug": "prop_spike_trap", "kind": "prop", "seed": 40, "desc": "Iron floor spike trap",
     "prompt": "square weathered iron-rimmed dungeon stone floor grate with chunky metallic steel spikes protruding upward" + PROP_SUFFIX},
    {"slug": "prop_dart_trap", "kind": "prop", "seed": 41, "desc": "Gargoyle stone dart turret",
     "prompt": "carved stone gargoyle dungeon trap pedestal with bronze arrow slit aperture and mossy cracks" + PROP_SUFFIX},
    {"slug": "prop_vault_door", "kind": "prop", "seed": 42, "desc": "Sealed gilded dungeon vault door",
     "prompt": "massive arched oak and gilded iron sealed dungeon treasure vault door set in a thick carved stone doorframe with lock wheel" + PROP_SUFFIX},

    # --- Priority 2: Biome Hazards & Dungeon Dressing (10) ---
    {"slug": "prop_spore_pool", "kind": "prop", "seed": 43, "desc": "Mire bubbling spore pool",
     "prompt": "shallow bubbling violet-green fungal spore pool rimmed with dark mud and glowing purple toadstools" + PROP_SUFFIX},
    {"slug": "prop_frost_vent", "kind": "prop", "seed": 44, "desc": "Glacial frost fissure vent",
     "prompt": "cracked dark stone floor vent encrusted with jagged glowing pale-blue glacial ice crystals" + PROP_SUFFIX},
    {"slug": "prop_ember_crust", "kind": "prop", "seed": 45, "desc": "Volcanic ember crust hazard",
     "prompt": "chunky cracked black volcanic basalt rock mound glowing with bright molten orange lava veins" + PROP_SUFFIX},
    {"slug": "prop_shock_rune", "kind": "prop", "seed": 46, "desc": "Lightning shock rune dais",
     "prompt": "octagonal slate and engraved bronze dungeon rune dais glowing with bright cyan lightning sigils" + PROP_SUFFIX},
    {"slug": "prop_mire_shrooms", "kind": "prop", "seed": 47, "desc": "Giant bioluminescent swamp mushrooms",
     "prompt": "cluster of thick giant fantasy swamp mushrooms with glowing teal and violet caps growing on a mossy stump" + PROP_SUFFIX},
    {"slug": "prop_bone_pile", "kind": "prop", "seed": 48, "desc": "Dungeon bone pile and shield",
     "prompt": "weathered mound of fantasy dungeon skulls, bones, and a battered rusted kite shield half-buried in dust" + PROP_SUFFIX},
    {"slug": "prop_barrow_grave_v2", "kind": "prop", "seed": 49, "desc": "Barrow cairn grave (redo)",
     "prompt": "ancient weathered Celtic stone barrow headstone and stacked mossy cairn stones with carved knotwork" + PROP_SUFFIX},
    {"slug": "prop_barrels_v2", "kind": "prop", "seed": 50, "desc": "Oak barrels and crate cluster (redo)",
     "prompt": "tight cluster of two chunky iron-hooped oak dungeon barrels and a small wooden supply crate" + PROP_SUFFIX},
    {"slug": "prop_stairs_down", "kind": "prop", "seed": 51, "desc": "Descending stone dungeon stairs",
     "prompt": "carved stone dungeon archway entrance with steep stone steps descending downward into shadow" + PROP_SUFFIX},
    {"slug": "prop_stairs_up", "kind": "prop", "seed": 52, "desc": "Ascending stone dungeon stairs",
     "prompt": "carved mossy stone dungeon staircase ascending upward with warm iron wall lantern on stone pillar" + PROP_SUFFIX},

    # --- Priority 3: Named Side-Dungeon Bosses & Special Figures (6) ---
    {"slug": "fig_boss_morvath", "kind": "figure", "seed": 53, "desc": "Arch-Wight Morvath (Barrow boss)",
     "prompt": "ancient crowned undead barrow wight king knight in tarnished bronze plate armor, tattered teal cloak, holding a thick runic broadsword downward" + FIG_SUFFIX},
    {"slug": "fig_boss_vexis", "kind": "figure", "seed": 54, "desc": "Spore-Matron Vexis (Mire boss)",
     "prompt": "towering fantasy fungal dryad matriarch queen draped in glowing purple mushroom caps, mossy bark armor, and gnarled wooden staff" + FIG_SUFFIX},
    {"slug": "fig_boss_kaelthar", "kind": "figure", "seed": 55, "desc": "Ignis-Warden Kaelthar (Frost boss)",
     "prompt": "colossal frost-forged runic iron guardian knight in heavy ice-rimmed steel armor with glowing orange furnace chest and stout halberd" + FIG_SUFFIX},
    {"slug": "fig_boss_harbinger", "kind": "figure", "seed": 56, "desc": "Abyssal Harbinger (Abyss boss)",
     "prompt": "menacing horned void archon boss in sculpted black obsidian armor with tattered violet mantle and glowing purple astral crown" + FIG_SUFFIX},
    {"slug": "fig_npc_harlan", "kind": "figure", "seed": 57, "desc": "Harlan the Brigand Captain (Vale)",
     "prompt": "rugged fantasy outlaw brigand captain in studded brown leather armor, crimson scarf, wide belt, resting hand on belt dagger" + FIG_SUFFIX},
    {"slug": "fig_town_cat", "kind": "figure", "seed": 58, "desc": "Oakhaven Town Cat",
     "prompt": "charming stylized ginger tabby village cat sitting upright with curled tail and alert ears, painted tabletop miniature" + FIG_SUFFIX},

    # --- Priority 4: Town Landmarks & Biome Architecture (14) ---
    {"slug": "bldg_village_cottage", "kind": "building", "seed": 59, "desc": "Oakhaven village cottage",
     "prompt": "cozy medieval half-timbered village cottage with warm stone base, cream plaster walls, terracotta shingle roof, brick chimney, and glowing amber windows" + BLDG_SUFFIX},
    {"slug": "bldg_market_stall", "kind": "building", "seed": 60, "desc": "Oakhaven market stall",
     "prompt": "wooden medieval village market stall with red and cream striped canvas awning, potion bottles, bread loaves, and wooden crates" + BLDG_SUFFIX},
    {"slug": "bldg_town_fountain", "kind": "building", "seed": 61, "desc": "Village stone plaza fountain",
     "prompt": "carved medieval stone village plaza fountain with wide octagonal basin, tiered central spout, and bright blue water" + BLDG_SUFFIX},
    {"slug": "bldg_west_gate", "kind": "building", "seed": 62, "desc": "Oakhaven West Gatehouse",
     "prompt": "sturdy medieval timber and mossy cobblestone outpost gatehouse archway with raised iron portcullis, wooden watch platform, and hanging lanterns" + BLDG_SUFFIX},
    {"slug": "bldg_cold_forge_ruin", "kind": "building", "seed": 63, "desc": "Cold Forge Ruin (unrebuilt)",
     "prompt": "crumbled mossy medieval stone blacksmith ruin with collapsed timber beams, cold unlit stone chimney, and weathered anvil" + BLDG_SUFFIX},
    {"slug": "bldg_highspire_archive", "kind": "building", "seed": 64, "desc": "Highspire Archive Tower",
     "prompt": "tall gothic pale-white limestone fantasy archive tower with steep royal-blue slate roof spire, gold finial, and arched stained glass windows" + BLDG_SUFFIX},
    {"slug": "bldg_highspire_guildhall", "kind": "building", "seed": 65, "desc": "Highspire Guildhall",
     "prompt": "grand medieval white-stone and gold-trimmed fantasy guildhall with vaulted blue slate roof, wide arched doorway, and crimson banners" + BLDG_SUFFIX},
    {"slug": "bldg_highspire_gate", "kind": "building", "seed": 66, "desc": "Highspire Citadel Gatehouse",
     "prompt": "ornate white-stone medieval citadel causeway gatehouse with twin crenellated watchtowers, blue banners, and grand stone arch" + BLDG_SUFFIX},
    {"slug": "bldg_thornwick_stilt_hut", "kind": "building", "seed": 67, "desc": "Thornwick Fen stilt hut",
     "prompt": "cozy mossy swamp village timber stilt-house on wooden pilings with crooked dark green shingle roof, porch deck, and warm glowing lanterns" + BLDG_SUFFIX},
    {"slug": "bldg_thornwick_dock", "kind": "building", "seed": 68, "desc": "Thornwick Fen fishing dock",
     "prompt": "weathered timber swamp fishing pier dock on wooden posts with coiled rope, wooden crates, lantern post, and small moored rowboat" + BLDG_SUFFIX},
    {"slug": "bldg_cinderwatch_bastion", "kind": "building", "seed": 69, "desc": "Cinderwatch Fortress Bastion",
     "prompt": "heavy dark volcanic basalt dwarven fortress bastion keep with iron-reinforced battlements, glowing orange furnace vents, and brass banners" + BLDG_SUFFIX},
    {"slug": "bldg_cinderwatch_foundry", "kind": "building", "seed": 70, "desc": "Cinderwatch Great Foundry",
     "prompt": "dwarven stone and iron volcanic foundry hall with twin smoking iron chimney stacks, glowing molten orange forge doorway, and gearwheel emblem" + BLDG_SUFFIX},
    {"slug": "env_pine_tree", "kind": "env", "seed": 71, "desc": "Silverwood evergreen pine tree",
     "prompt": "stylized fantasy evergreen conifer pine tree with lush layered deep-green needle boughs and sturdy textured brown trunk" + ENV_SUFFIX},
    {"slug": "env_swamp_willow", "kind": "env", "seed": 72, "desc": "Thornwick gnarled swamp willow",
     "prompt": "gnarled ancient fantasy swamp willow tree with twisted mossy roots, thick trunk, and draping green willow foliage" + ENV_SUFFIX},
]


def load_state():
    if STATE_FILE.exists():
        try:
            return json.loads(STATE_FILE.read_text())
        except Exception:
            pass
    return {"started_at": time.strftime("%Y-%m-%d %H:%M:%S"), "assets": {}}


def save_state(state):
    GATE_DIR.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, indent=2))


def find_raw_glb(slug):
    matches = sorted(RAW_3D_DIR.glob(f"{slug}-*.glb"), key=lambda p: p.stat().st_mtime, reverse=True)
    return matches[0] if matches else None


def run_cmd(cmd, label, timeout=None):
    print(f"\n[{time.strftime('%H:%M:%S')}] >>> {label}", flush=True)
    t0 = time.time()
    p = subprocess.run(cmd, timeout=timeout)
    dt = time.time() - t0
    print(f"[{time.strftime('%H:%M:%S')}] <<< {label} (rc={p.returncode}, {dt:.1f}s)", flush=True)
    return p.returncode, dt


def stage1_concepts(assets, state):
    CONCEPT_DIR.mkdir(parents=True, exist_ok=True)
    todo = [a for a in assets if not (CONCEPT_DIR / f"{a['slug']}.png").is_file()]
    print(f"\n=== STAGE 1: CONCEPTS ({len(todo)} to generate, {len(assets) - len(todo)} already on disk) ===", flush=True)
    if not todo:
        return
    for idx, a in enumerate(todo):
        slug = a["slug"]
        out = CONCEPT_DIR / f"{slug}.png"
        is_last = idx == len(todo) - 1
        cmd = [
            sys.executable, str(COMFY),
            "--mode", "concept",
            "--checkpoint", CHECKPOINT,
            "--prompt", a["prompt"],
            "--output", str(out),
            "--width", "1024", "--height", "1024",
            "--steps", "6", "--cfg", "2.0",
            "--seed", str(a["seed"]),
        ]
        if not is_last:
            cmd += ["--keep-running", "--keep-studio"]
        rc, dt = run_cmd(cmd, f"concept {idx+1}/{len(todo)} {slug}", timeout=300)
        entry = state["assets"].setdefault(slug, {})
        entry["concept_rc"] = rc
        entry["concept_s"] = round(dt, 1)
        if out.is_file():
            entry["concept"] = str(out.relative_to(ROOT))
        save_state(state)
    # Explicitly free ComfyUI memory before BiRefNet + TRELLIS.2
    run_cmd([sys.executable, str(COMFY), "--free-only"], "free ComfyUI VRAM/RAM", timeout=60)


def stage2_cutouts(assets, state):
    CUTOUT_DIR.mkdir(parents=True, exist_ok=True)
    pairs = []
    for a in assets:
        src = CONCEPT_DIR / f"{a['slug']}.png"
        dst = CUTOUT_DIR / f"{a['slug']}.png"
        if src.is_file() and not dst.is_file():
            pairs.append((a["slug"], str(src), str(dst)))
    print(f"\n=== STAGE 2: BIREFNET CUTOUTS ({len(pairs)} to cut) ===", flush=True)
    if not pairs:
        return
    # Single Python subprocess so birefnet-general loads ONCE and frees RAM on exit
    code = r"""
import json, sys, time
from pathlib import Path
from rembg import remove, new_session

pairs = json.loads(sys.argv[1])
print(f"Loading BiRefNet session for {len(pairs)} images...", flush=True)
session = new_session("birefnet-general")
for i, (slug, src, dst) in enumerate(pairs, 1):
    t0 = time.time()
    try:
        data = Path(src).read_bytes()
        out = remove(data, session=session)
        Path(dst).write_bytes(out)
        print(f"  [{i}/{len(pairs)}] cutout ok: {slug} ({time.time()-t0:.1f}s)", flush=True)
    except Exception as e:
        print(f"  [{i}/{len(pairs)}] cutout FAIL: {slug}: {e}", flush=True)
"""
    rc, _ = run_cmd([str(REMBG_PY), "-c", code, json.dumps(pairs)], "BiRefNet batch cutout", timeout=1800)
    for a in assets:
        dst = CUTOUT_DIR / f"{a['slug']}.png"
        if dst.is_file():
            state["assets"].setdefault(a["slug"], {})["cutout"] = str(dst.relative_to(ROOT))
    save_state(state)


def decimate_asset(slug, kind, raw_glb, cand_glb):
    if kind == "figure":
        cmd = [
            str(BLENDER), "--background", "--python", str(DECIMATE), "--",
            "--input", str(raw_glb), "--output", str(cand_glb),
            "--target-tris", "38000", "--rebake", "--tex-size", "2048",
            "--cut-base", "--name", slug,
        ]
        rc, dt = run_cmd(cmd, f"blender figure decimate+rebake {slug}", timeout=600)
        return rc, dt, "figure-rebake-38k"
    elif kind in ("building", "env"):
        cmd = [
            str(BLENDER), "--background", "--python", str(DECIMATE), "--",
            "--input", str(raw_glb), "--output", str(cand_glb),
            "--ratio", "0.25", "--name", slug,
        ]
        rc, dt = run_cmd(cmd, f"blender {kind} 25% UV-preserving {slug}", timeout=600)
        return rc, dt, "uv-preserve-25pct"
    else:
        # Prop: try 28k rebake first; if it fails or shreds (< 150 KB), fall back to 40k UV-preserving
        cmd = [
            str(BLENDER), "--background", "--python", str(DECIMATE), "--",
            "--input", str(raw_glb), "--output", str(cand_glb),
            "--target-tris", "28000", "--rebake", "--tex-size", "1024",
            "--name", slug,
        ]
        rc, dt = run_cmd(cmd, f"blender prop decimate+rebake {slug}", timeout=600)
        if rc == 0 and cand_glb.is_file() and cand_glb.stat().st_size > 150_000:
            return rc, dt, "prop-rebake-28k"
        # Fallback for double-shell props
        cmd2 = [
            str(BLENDER), "--background", "--python", str(DECIMATE), "--",
            "--input", str(raw_glb), "--output", str(cand_glb),
            "--target-tris", "40000", "--name", slug,
        ]
        rc2, dt2 = run_cmd(cmd2, f"blender prop fallback UV-preserve {slug}", timeout=600)
        return rc2, dt + dt2, "prop-uv-fallback-40k"


def render_pair(slug, raw_glb, cand_glb):
    RENDER_DIR.mkdir(parents=True, exist_ok=True)
    src_png = RENDER_DIR / f"{slug}_source.png"
    cand_png = RENDER_DIR / f"{slug}_candidate.png"
    if raw_glb and raw_glb.is_file() and not src_png.is_file():
        run_cmd([str(BLENDER), "--background", "--python", str(PREVIEW), "--", str(raw_glb), str(src_png)],
                f"render source {slug}", timeout=180)
    if cand_glb and cand_glb.is_file() and not cand_png.is_file():
        run_cmd([str(BLENDER), "--background", "--python", str(PREVIEW), "--", str(cand_glb), str(cand_png)],
                f"render candidate {slug}", timeout=180)
    return src_png, cand_png


def check_mesh_stats(cand_glb):
    """'2.19 MB · 42.0k tris · watertight' or '... · open: boundary=.. nonmanifold=.. degenerate=..'.
    The watertight line starts with the file path, so pick its counters out
    rather than truncating the line (every row read 'FAIL /Users/...', Dec 3)."""
    if not cand_glb.is_file():
        return ""
    size_mb = cand_glb.stat().st_size / (1024 * 1024)
    parts = [f"{size_mb:.2f} MB"]
    try:
        import struct
        raw = cand_glb.read_bytes()
        jlen = struct.unpack_from("<I", raw, 12)[0]
        gl = json.loads(raw[20:20 + jlen])
        tris = sum(gl["accessors"][pr["indices"]]["count"] // 3
                   for m in gl["meshes"] for pr in m["primitives"] if "indices" in pr)
        parts.append(f"{tris / 1000:.1f}k tris")
    except Exception:
        pass
    if WATERTIGHT.is_file():
        try:
            p = subprocess.run(
                [str(BLENDER), "--background", "--python", str(WATERTIGHT), "--", str(cand_glb)],
                capture_output=True, text=True, timeout=120,
            )
            for line in p.stdout.splitlines():
                if " :: " in line and "boundary=" in line:
                    counts = line.split(" :: ", 1)[1].split(" ", 1)[1]
                    parts.append("watertight" if line.startswith("PASS") else f"open: {counts}")
                    break
        except Exception:
            pass
    return " · ".join(parts)


def build_contact_sheet(assets):
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        return
    rows = []
    for a in assets:
        slug = a["slug"]
        s = RENDER_DIR / f"{slug}_source.png"
        c = RENDER_DIR / f"{slug}_candidate.png"
        if s.is_file() and c.is_file():
            rows.append((slug, s, c))
    if not rows:
        return
    tile_w, tile_h = 320, 240
    cols = 2  # 2 pairs per row (4 tiles wide)
    grid_rows = (len(rows) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (tile_w * 2 + 12), grid_rows * (tile_h + 26)), (28, 28, 30))
    draw = ImageDraw.Draw(sheet)
    for idx, (slug, sp, cp) in enumerate(rows):
        r, col = divmod(idx, cols)
        x0 = col * (tile_w * 2 + 12) + 4
        y0 = r * (tile_h + 26) + 22
        draw.text((x0 + 4, y0 - 18), f"{slug}  (left: raw TRELLIS | right: candidate)", fill=(235, 225, 200))
        for j, p in enumerate((sp, cp)):
            try:
                im = Image.open(p).convert("RGB").resize((tile_w, tile_h))
                sheet.paste(im, (x0 + j * tile_w, y0))
            except Exception:
                pass
    sheet.save(GATE_DIR / "gate_sheet.jpg", quality=86)


def write_report(assets, state):
    done = sum(1 for a in assets if state["assets"].get(a["slug"], {}).get("status") == "done")
    failed = sum(1 for a in assets if state["assets"].get(a["slug"], {}).get("status") == "failed")
    lines = [
        f"# Overnight 3D Asset Batch — {BATCH_ID}",
        "",
        f"- **Started:** {state.get('started_at')}",
        f"- **Updated:** {time.strftime('%Y-%m-%d %H:%M:%S')}",
        f"- **Progress:** **{done}/{len(assets)}** complete ({failed} failed)",
        "- **Candidates:** `docs/asset-gate/overnight-2026-12-03/candidates/` (nothing moved into `godot/assets/models/` until Garth approves)",
        "- **Contact sheet:** `docs/asset-gate/overnight-2026-12-03/gate_sheet.jpg`",
        "",
        "| # | Slug | Kind | Description | Status | Route | Stats | Sculpt (s) |",
        "|---|---|---|---|---|---|---|---|",
    ]
    for i, a in enumerate(assets, 1):
        st = state["assets"].get(a["slug"], {})
        status = st.get("status", "pending")
        route = st.get("route", "-")
        stats = st.get("stats", "-")
        sc_s = st.get("sculpt_s", "-")
        lines.append(f"| {i} | `{a['slug']}` | {a['kind']} | {a['desc']} | {status} | {route} | {stats} | {sc_s} |")
    REPORT_FILE.write_text("\n".join(lines) + "\n")


def stage3_sculpt_and_process(assets, state):
    CANDIDATE_DIR.mkdir(parents=True, exist_ok=True)
    RENDER_DIR.mkdir(parents=True, exist_ok=True)
    print(f"\n=== STAGE 3: TRELLIS.2 SCULPTS + BLENDER + PREVIEWS ({len(assets)} models) ===", flush=True)
    for idx, a in enumerate(assets, 1):
        slug = a["slug"]
        entry = state["assets"].setdefault(slug, {})
        cutout = CUTOUT_DIR / f"{slug}.png"
        cand_glb = CANDIDATE_DIR / f"{slug}.glb"
        if not cutout.is_file():
            entry["status"] = "failed"
            entry["error"] = "missing cutout"
            save_state(state)
            write_report(assets, state)
            continue

        # 3a. TRELLIS.2 via genq.py foundry (skip if raw already exists)
        raw_glb = find_raw_glb(slug)
        if not raw_glb:
            rc, dt = run_cmd(
                [sys.executable, str(GENQ), "foundry",
                 "--image", str(cutout),
                 "--name", slug,
                 "--pipeline", "512",
                 "--tex", "1024",
                 "--label", f"overnight {idx}/{len(assets)} {slug}"],
                f"TRELLIS.2 {idx}/{len(assets)} {slug}",
                timeout=1800,
            )
            entry["sculpt_rc"] = rc
            entry["sculpt_s"] = round(dt, 1)
            raw_glb = find_raw_glb(slug)
            if rc != 0 or not raw_glb:
                entry["status"] = "failed"
                entry["error"] = f"foundry rc={rc}"
                save_state(state)
                write_report(assets, state)
                continue
        entry["raw_glb"] = str(raw_glb)

        # 3b. Blender decimation / rebake
        if not cand_glb.is_file():
            rc, dt, route = decimate_asset(slug, a["kind"], raw_glb, cand_glb)
            entry["route"] = route
            entry["decimate_s"] = round(dt, 1)
            if rc != 0 or not cand_glb.is_file():
                entry["status"] = "failed"
                entry["error"] = f"decimate rc={rc}"
                save_state(state)
                write_report(assets, state)
                continue

        # 3c. Preview renders + stats
        render_pair(slug, raw_glb, cand_glb)
        entry["candidate"] = str(cand_glb.relative_to(ROOT))
        entry["stats"] = check_mesh_stats(cand_glb)
        entry["status"] = "done"
        save_state(state)
        write_report(assets, state)
        build_contact_sheet(assets)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--limit", type=int, default=0, help="Only run first N models")
    p.add_argument("--stage", choices=["all", "concepts", "cutouts", "sculpt"], default="all")
    args = p.parse_args()

    assets = ASSETS[:args.limit] if args.limit > 0 else ASSETS
    if args.dry_run:
        print(f"DRY RUN: {len(assets)} models queued in {BATCH_ID}")
        for i, a in enumerate(assets, 1):
            print(f"  {i:2d}. [{a['kind']:8s}] {a['slug']:26s} — {a['desc']}")
        return

    GATE_DIR.mkdir(parents=True, exist_ok=True)
    state = load_state()
    write_report(assets, state)

    if args.stage in ("all", "concepts"):
        stage1_concepts(assets, state)
    if args.stage in ("all", "cutouts"):
        stage2_cutouts(assets, state)
    if args.stage in ("all", "sculpt"):
        stage3_sculpt_and_process(assets, state)

    write_report(assets, state)
    build_contact_sheet(assets)
    print(f"\n=== OVERNIGHT BATCH COMPLETE: {REPORT_FILE} ===", flush=True)


if __name__ == "__main__":
    main()
