# Asset Gate Pack — Town NPCs Thornwick Fen: Thornwick Complete (3/3) (2026-11-24)

Thornwick Fen Batch A completes **3/3 Thornwick Fen NPCs** (zero green placeholder capsules left in Thornwick Fen; **14/18** town NPCs shipped overall) with **Elder Sylva**, **Tinker Bram**, and **Fenwick the Fisher**, wired via `NPC_FIGURES` in `godot/Main.gd`.

## Figures in This Batch

| NPC ID | Name & Role (Thornwick Tile) | Shipped GLB | Raw Tris → Shipped Tris | GLB Size | `FIGURE_HEIGHT` | `check_watertight.py` |
|---|---|---|---|---|---|---|
| `sylva` | Elder Sylva, Mire-Druid & Lorekeeper `(16, 2)` (`v2`) | `godot/assets/models/figures/fig_npc_sylva.glb` | 135,794 → 41,999 (30.9%, Cycles 2048px `--rebake`, `--cut-z 0.069`) | 2.0 MB | `1.30` | FAIL (`boundary=6011 nonmanifold=291 degenerate=2`) |
| `bram` | Tinker Bram, Relic Scavenger `(9, 2)` (`v2`) | `godot/assets/models/figures/fig_npc_bram.glb` | 156,303 → 42,000 (26.9%, Cycles 2048px `--rebake`, `--cut-z 0.068`) | 2.4 MB | `1.28` | FAIL (`boundary=11280 nonmanifold=414 degenerate=2`) |
| `fenwick` | Fenwick the Fisher `(18, 9)` (roaming, `v2`) | `godot/assets/models/figures/fig_npc_fenwick.glb` | 74,189 → 41,999 (56.6%, Cycles 2048px `--rebake`, `--cut-z 0.096`) | 2.3 MB | `1.24` | FAIL (`boundary=4287 nonmanifold=913 degenerate=2`) |

## Pipeline & Sources

- **Concepts:** DreamShaper XL Turbo v2.1 (`DreamShaperXL_Turbo_v2_1.safetensors`, `--steps 6 --cfg 2.0`, delighting off):
  - `docs/concepts/figures/fig_npc_sylva_v2_ds_s22.png` (matched to `godot/assets/portraits/portrait_sylva_1794634618311.jpg`)
  - `docs/concepts/figures/fig_npc_bram_v2_ds_s11.png` (matched to `godot/assets/portraits/portrait_bram_1794634617902.jpg`)
  - `docs/concepts/figures/fig_npc_fenwick_v2_ds_s22.png` (matched to `fenwick_def` in `rust/elfstory-core/src/npcs.rs`, `#4ADE80`)
- **Cutouts:** BiRefNet (`rembg i -m birefnet-general`) in `docs/concepts/figures/cutouts/fig_npc_{sylva_v2,bram_v2,fenwick_v2}.png`
- **Sculpts (TRELLIS.2 via Elf Works `/foundry` & `genq.py`):**
  - `/Users/gerth/Projects/GLocalLLM/workspace/3d/fig_npc_sylva_v2-20261125-001434.glb` (421s)
  - `/Users/gerth/Projects/GLocalLLM/workspace/3d/fig_npc_bram_v2-20261124-235739.glb` (411s)
  - `/Users/gerth/Projects/GLocalLLM/workspace/3d/fig_npc_fenwick_v2-20261125-002139.glb` (442s)
- **Conversion:** `tools/blender_decimate_source.py --target-tris 42000 --cut-base --rebake --tex-size 2048`.

## Evidence Files

- **Sylva:** `sylva_source.png`, `sylva_candidate.png`, `sylva_ingame_overhead.png`, `sylva_ingame_chase.png`
- **Bram:** `bram_source.png`, `bram_candidate.png`, `bram_ingame_overhead.png`, `bram_ingame_chase.png`
- **Fenwick:** `fenwick_source.png`, `fenwick_candidate.png`, `fenwick_ingame_overhead.png`, `fenwick_ingame_chase.png`

## Requested Exceptions & Fix Summary

1. **Open-shell / non-watertight mesh** (`check_watertight.py` FAIL on all 3): standard for TRELLIS.2 decimated miniature figures.
2. **GLB size > 600 KB** (`2.0–2.4 MB` at 42k tris + 2048px baked textures): preserves facial features, antlers, brass lantern, pauldron, staff, and wader/hat detail.
3. **Round-1 & Round-2 Adversarial Review → Round-3 Fixes Applied:**
   - **`bram` (`v2`):** Re-sculpted from `fig_npc_bram_v2_ds_s11.png` with `--cut-z 0.068` + Cycles 2048px `--rebake`; **passed Round-2 review (`SHIP-WITH-EXCEPTION`)**.
   - **`sylva` (`v2`):** Re-sculpted from `fig_npc_sylva_v2_ds_s22.png` to eliminate v1's severe moss-mantle fragmentation (`boundary` dropped from `57,138` → `6,011`) and fused under-hem plinth rock; clean `--cut-base` (`0.069`) + Cycles 2048px `--rebake`.
   - **`fenwick` (`v2`):** Re-sculpted from `fig_npc_fenwick_v2_ds_s22.png` (no low-hanging basket clipping into the base), converted with `--cut-base` (`0.096`) + Cycles 2048px `--rebake` (`boundary` dropped from `16,485` → `4,287`), and captured unobstructed from `(19, 9)`.

## Verification

- `cd rust && cargo test`: **111/111 passed**
- `/Users/gerth/Projects/gamedev-pipeline/tools/godot_verify.sh godot`: **ALL GREEN** (`import`, `parse (7 scripts)`, `playtest_check.gd`, `run1_check.gd`)
