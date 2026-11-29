# Last four roster figures — Nov 28, 2026

Rowan the Wayfarer, Forgemistress Halda, Captain Darek, and Sella the Quartermaster. Wired in `NPC_FIGURES`. Roster figures are 18/18.

DreamShaper XL Turbo v2.1 concepts (`--steps 6 --cfg 2.0`), BiRefNet cutouts, TRELLIS.2 through `genq.py foundry`, then `blender_decimate_source.py --target-tris 42000 --rebake --tex-size 2048 --cut-base`.

| NPC | Concept kept | Source sculpt | Shipped | Cut | Tris | Size | Watertight (boundary / nonmanifold / degenerate) |
|---|---|---|---|---|---|---|---|
| Rowan | `fig_npc_rowan_v2_ds_s22.png` | `fig_npc_rowan_v2-20261128-151934.glb` | `fig_npc_rowan.glb` | auto 0.077 | 41,999 | 2.2 MB | 6687 / 579 / 5 |
| Halda | `fig_npc_halda_v3_ds_s55.png` | `fig_npc_halda_v3-20261128-152630.glb` | `fig_npc_halda.glb` | auto 0.069 | 42,000 | 2.7 MB | 12063 / 421 / 1 |
| Darek | `fig_npc_darek_ds_s11.png` | `fig_npc_darek-20261128-153947.glb` | `fig_npc_darek.glb` | forced 0.095 | 42,000 | 3.1 MB | 30359 / 397 / 6 |
| Sella | `fig_npc_sella_v2_ds_s66.png` | `fig_npc_sella_v2-20261128-155147.glb` | `fig_npc_sella.glb` | auto 0.047 | 41,999 | 2.3 MB | 6684 / 648 / 2 |

`FIGURE_HEIGHT`: Rowan 1.32, Halda 1.20, Darek 1.34, Sella 1.26.

## What was rejected

- Rowan seed 11 came out as a young woman.
- Halda seed 11 was a big-eyed swordfighter. Seed 33 was a dwarf with a halberd.
- Darek seed 44 still had a drawn sword, plus a corner watermark.
- Sella seed 11 turned the rope into a flail. Seed 77 was a cartoon figure holding a fruit, and the seed 66 concept had a corner watermark that the cutout removed.

## Exceptions

Open shells and the 42k-triangle / 2048px size, same class as the other TRELLIS miniatures. Darek's cape is as wide as his display base, so auto-detect cut nothing on the first pass and the stone plinth shipped until a forced cut at 0.095 of height. His sword is still drawn and thin. His boundary count is much higher than the others. Sella has no portrait; the coiled rope and slate did not make it into the mesh. Halda's hammer has no glowing runes.
