# Adversarial playtest audit, 2026-12-03 (Claude)

**How it was played.** A bot ran the real `Main.tscn` window and pressed keys like a player: title → slot 2 → Vanguard → opened every screen → walked to Vance with click-to-walk → took his quest → stairs → Floor 1 → Floor 2. It used bump attacks, Sundering Cleave, quick heal and auto-explore, with no warps or debug calls. That made about 1,100 turns over three runs. The bot is saved here as `playtest_bot.gd.txt`. Background clicks don't reach a Godot window, so nothing was clicked by hand. Garth's own playtest is still the one that counts.

**Gate:** `godot_verify.sh` ALL GREEN before and after the changes. `build_app.sh --smoke` passes.

## Changed on this branch (`feat/no-companion-hud-tidy`)
1. **Spirit companions are switched off** (Garth, Dec 3). The flag is `run_rules::SPIRIT_COMPANIONS_ENABLED = false`. With it off:
   - New games start without a companion.
   - Older saves drop their companion when loaded.
   - Vance and Kaelen no longer offer the swap, and an old choice id is refused.
   - The companion code and its test stay, so flipping the flag brings it back.
   - New test: `parked_companions_stay_out_of_new_games_dialogue_and_old_saves`.
2. **The HUD is tidier.** Compare `before_*.png` with `after_*.png`.
   - The top-left is now one card: the zone name on one line (the subtitle is dropped), HP, MP, XP, then `Lv · gold`. ATK and DEF are in the pack. The unbanked warning and points to spend are shorter, and the minimap sits at the foot of the card.
   - The 9-button action bar is now one slim row: `I Pack · K Skills · J Journal · T Town · X Explore · Esc Menu`. Heal (H), Rest (R) and Map (M) stay on their keys.
   - The hotbar fits its slots. Empty slots are small, dim numbers.
   - The log shows the last 5 lines instead of 8, in a smaller panel.
   - The [F] prompt moved up so it no longer covers the log, and the aim line wraps.
   - Skill-check choices no longer print their requirement twice ("[Resolve 3] … [Resolve 3 ✗]").

## Findings, most important first

| # | Severity | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| 1 | High | **Click-to-walk and auto-explore stop working whenever any enemy is visible.** That includes an enemy behind a wall with no path to it, and it also happens below 35% HP. Clicking a far tile only shows "Enemy sighted!" or "Low health!". | `explore.rs` `auto_stop_reason` is applied to `travel_step`. In the first bot run the player stood still for 900 turns, with a goblin visible across a wall. | Let a click walk while foes are visible. Stop only when a *new* enemy comes into view, or one is within ~3 tiles and has a path to you. Low HP should warn, not block. |
| 2 | High | **Auto-explore walks past the quest cache.** Floor 1 reports "Floor explored." while the Contraband Ledger is still inside the `contraband_cache` tile. The tracker only says "Find the Sealed Contraband Ledger on Floor 1". | All three runs cleared Floor 1 (and killed Skrag), but none finished the quest. | Make auto-explore stop next to an unopened quest or interactable tile once. Name the cache in the tracker hint ("a sealed cache in the east chambers, F"). |
| 3 | Medium | **Frame hitches.** Each run had a worst frame of about 286 ms, plus about 20 frames over 50 ms in 200 turns. This is windowed on an M1 Max. | Bot frame timer (`run2.log`, `run3.log`). | Find where they happen (zone entry, the first chest or prop, the first time each figure appears). The Nov 28 warmup may not cover props or the Floor 2 set. |
| 4 | Medium | **Balance after removing companions.** The lynx gave +3 crit and the owl +2 spell power. Both also dealt damage and the lynx healed every 3rd turn. The Runecaster also loses +1 sight. Early floors are now harder, especially for casters. | `skills.rs` 578, `combat_turn.rs`. | Watch the first boss (Skrag) in Garth's playtest. If it's too hard, give back about +2 to the starting stats rather than the pet. |
| 5 | Medium | **Descending with unbanked town pieces is easy to do by accident.** All 4 forge pieces were on Floor 1, and the bot carried them to Floor 2 on the first trip, where a death drops them. The HUD warns about it, but taking the stairs doesn't. | Run 2 at turn 221. | Ask once on the down stair when town pieces are carried ("Bank them first? Up is behind you"), or let a waystone bank them. |
| 6 | Low | **The town leads disappear after Vance.** Accepting his quest removes the Mira and Descent leads from the tracker, so a new player loses the pointer to rest and draughts. | `questTracker` before and after (bot log). | Keep any lead that hasn't been visited, under the active quest. |
| 7 | Low | **The pack shows capstones from other disciplines first.** A Vanguard sees "Cauterize — Your arcane fire…". | `04_screen_pack` capture. | List your own discipline's capstones first, or only those. |
| 8 | Low | **Item glyphs `¡` and `!` read as typos** in the pack list. | Pack capture. | Use the icons from the hotbar style, or drop the glyph. |
| 9 | Low | **Every refresh sends the whole log** (up to 200 lines) through `state_json` and rebuilds it. The HUD shows 5 of them. | `session.rs` `say()` keeps 200 lines; `update_log`. | Send the last ~10 lines in the snapshot, and the full log only to the journal. |
| 10 | Low | **Town names everyone at once.** There are floating name tags over every NPC and lot, on top of the tracker and minimap. | Town captures. | Show a name tag only on hover or when the NPC is nearby; the look card already names them. |
| 11 | Unconfirmed | **Floor 2 said "Floor explored." in its arrival room** in one run (time-based seed). | Run 2, `14_zone_dungeon_2`. I checked 2,000 generated floors (4-way and 8-way) and all were connected, so this is probably the bot leaving the stair. Keep an eye out. | — |

## Still open from STATUS.md (Garth's calls)
These need decisions: shops never restock, the public repo has no license, and only the Vanguard has a figure (the other three classes are capsules).
