# Asset Gate: dungeon_1 stone textures (Dec 3, 2026)

Track A textures (no TRELLIS). Generated with `tools/comfy_runner.py --mode pbr-texture`, queued via genq,
`--checkpoint DreamShaperXL_Turbo_v2_1.safetensors --steps 6 --cfg 2.0`. Normal and roughness maps are derived
from the albedo by comfy_runner. Garth picked the seeds from `source_v2_all_seeds.png`.

| Shipped file (godot/assets/textures/dungeon_1/) | Raw source (docs/concepts/textures/dungeon_1/v2/) | Size |
|---|---|---|
| d1_wall_albedo / _normal / _roughness.webp | d1_wall_v2_31212.png (+ _normal, _roughness) | 114 / 249 / 66 KB |
| d1_floor_albedo / _normal / _roughness.webp | d1_floor_v2_31222.png (+ _normal, _roughness) | 93 / 212 / 85 KB |

1024×1024, converted PNG → WebP (q92, normal q96). No other edits.

**Use:** `tile.gdshader` stone path (`stone_on`), set only for `DungeonLook.LIT_FLOORS` (dungeon_1).
Wall scale 0.3 repeats per unit, floor 0.34, gain 2.3, normal depth 0.8. Wall tops show the stone at 35%.

**Numbers (dungeon_1, same spots as step 1):** spawn 143k tris / 52 draws, torch room 330k / 67. Unchanged from step 1.

**Evidence:** `source_v2_all_seeds.png` (source + 2×2 seam check), `ingame_original_step1_step2.png`
(same spots: original, step 1, step 2), `ingame_step2_torch_chase_closeup.png`, `ingame_step2_spawn.png`.

**Known flaws (builder):**
- Every v2 seed has a soft blurred band at the tile edges from the seamless step; lightest on the picked two.
- From the top-down camera the floor slabs read dark and small.

**Adversarial review:** pending.
**Garth:** picked the seeds (Dec 3). Approval to ship: pending.
