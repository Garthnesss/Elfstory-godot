extends RefCounted
## What the mouse is pointing at. Built from the snapshot the view already
## has, so fogged tiles and unsprung traps stay unnamed.
##
## A card is only returned when there is something to say: a foe, a person,
## loot, or a tile kind that carries a name. Bare floor, road and wall stay
## quiet. The cursor itself is drawn by Main.

const KIND_LABEL := {
	"water": "Fountain Water",
	"chasm": "Ember Fissure",
	"door": "Timber Gate",
	"stairs_down": "Descent Stair",
	"stairs_up": "Ascent Stair",
	"gate_city": "Citadel Road Gate",
	"torch": "Wall Torch",
	"shrine": "Glyph Shrine",
	"brazier": "Restorative Brazier",
	"chest": "Ironbound Chest",
	"trap": "Spike Snare",
	"dart_trap": "Venom Dart Snare",
	"lore_tablet": "Carved Stele",
	"tree": "Ashen Pine",
	"pillar": "Stone Pillar",
	"market_stall": "Market Stall",
	"fountain": "Citadel Fountain",
	"herb_node": "Pale Nightbloom",
	"contraband_cache": "Smuggler Cache",
	"whispering_bell": "The Whispering Bell",
	"vault_door": "Sealed Treasure Vault Door (Danger)",
	"waystone": "Elven Waystone",
	"forgotten_forge": "Forgotten Forge",
	"cursed_altar": "Occult Blood Altar",
	"spore_pool": "Blight Spore Pool (Poison Hazard)",
	"frost_vent": "Crypt Frost Vent (Chill Hazard)",
	"ember_crust": "Molten Ember Crust (Burn Hazard)",
	"shock_rune": "Arcane Shock Rune (Mana/HP Hazard)",
}


## 0 never seen, 1 remembered, 2 in sight. Off the map is never seen.
static func sight(zone: Dictionary, x: int, y: int) -> int:
	var rows: Array = zone.get("sight", []) as Array
	if y < 0 or y >= rows.size():
		return 0
	var row := str(rows[y])
	if x < 0 or x >= row.length():
		return 0
	var n := row.unicode_at(x) - 48
	return n if n == 1 or n == 2 else 0


static func blurb(zone: Dictionary, player: Dictionary, x: int, y: int) -> String:
	var vis := sight(zone, x, y)
	if vis == 0:
		return ""
	var enemy := _enemy_at(zone, x, y)
	if not enemy.is_empty():
		return _enemy_lines(enemy)
	var npc := _npc_at(zone, x, y)
	if not npc.is_empty():
		var title := str(npc.get("title", ""))
		var who := str(npc.get("name", "Someone"))
		if title == "":
			return who
		return "%s\n%s" % [who, title]
	if vis == 2:
		var comp := _companion_at(player, x, y)
		if not comp.is_empty():
			return "%s\n%d/%d HP" % [str(comp.get("name", "Companion")), _int(comp.get("hp", 0)), _int(comp.get("maxHp", 0))]
	var critter := _critter_at(zone, x, y)
	if not critter.is_empty():
		return str(critter.get("name", "Critter"))
	var loot := _loot_line(zone, x, y)
	if loot != "":
		return loot
	var label := _tile_label(zone, x, y)
	if label == "":
		var kind := _kind_at(zone, x, y)
		label = str(KIND_LABEL.get(kind, ""))
	if label == "":
		return ""
	if _used(zone, x, y):
		return "%s (Used)" % label
	return label


static func _tile_label(zone: Dictionary, x: int, y: int) -> String:
	var labels_v: Variant = zone.get("tileLabels")
	if labels_v is Dictionary:
		var labels: Dictionary = labels_v
		var key := "%d,%d" % [x, y]
		if labels.has(key):
			return str(labels[key])
	return ""


static func _critter_at(zone: Dictionary, x: int, y: int) -> Dictionary:
	for c_v: Variant in (zone.get("critters", []) as Array):
		if not (c_v is Dictionary):
			continue
		var c: Dictionary = c_v
		if _int(c.get("x", -1)) == x and _int(c.get("y", -1)) == y and _flag(c.get("visible", false)):
			return c
	return {}


static func _enemy_lines(enemy: Dictionary) -> String:
	var lines: PackedStringArray = []
	lines.append(str(enemy.get("name", "Foe")))
	var hp := "%d/%d HP" % [_int(enemy.get("hp", 0)), _int(enemy.get("maxHp", 0))]
	if _flag(enemy.get("isBoss", false)):
		hp += " · Boss"
	elif str(enemy.get("rankTitle", "")) != "" and str(enemy.get("rankTitle", "")) != "null":
		hp += " · " + str(enemy.get("rankTitle", ""))
	elif _flag(enemy.get("isElite", false)):
		hp += " · Elite"
	lines.append(hp)
	var atk := _int(enemy.get("atk", 0))
	var df := _int(enemy.get("def", 0))
	if atk > 0 or df > 0:
		lines.append("ATK %d · DEF %d" % [atk, df])
	var intent_v: Variant = enemy.get("intent")
	if intent_v is Dictionary:
		var intent: Dictionary = intent_v
		var lab := str(intent.get("label", ""))
		if lab != "":
			var dmg := _int(intent.get("damage", 0))
			if dmg > 0:
				lines.append("Intent: %s (%d)" % [lab, dmg])
			else:
				lines.append("Intent: " + lab)
	var bits: PackedStringArray = []
	for st_v: Variant in (enemy.get("statuses", []) as Array):
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v
		bits.append("%s (%dt)" % [str(st.get("kind", "")), _int(st.get("turns", 0))])
	if bits.size() > 0:
		lines.append(" · ".join(bits))
	return "\n".join(lines)


static func _enemy_at(zone: Dictionary, x: int, y: int) -> Dictionary:
	for e_v: Variant in (zone.get("enemies", []) as Array):
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v
		if _int(e.get("x", -1)) == x and _int(e.get("y", -1)) == y and _flag(e.get("visible", false)):
			return e
	return {}


static func _npc_at(zone: Dictionary, x: int, y: int) -> Dictionary:
	for n_v: Variant in (zone.get("npcs", []) as Array):
		if not (n_v is Dictionary):
			continue
		var n: Dictionary = n_v
		if _int(n.get("x", -1)) == x and _int(n.get("y", -1)) == y and _flag(n.get("visible", false)):
			return n
	return {}


static func _companion_at(player: Dictionary, x: int, y: int) -> Dictionary:
	var comp_v: Variant = player.get("companion")
	if not (comp_v is Dictionary):
		return {}
	var comp: Dictionary = comp_v
	if _int(comp.get("hp", 0)) <= 0 or _int(comp.get("respawnCooldown", 0)) != 0:
		return {}
	if _int(comp.get("x", -1)) != x or _int(comp.get("y", -1)) != y:
		return {}
	return comp


static func _loot_line(zone: Dictionary, x: int, y: int) -> String:
	for l_v: Variant in (zone.get("loot", []) as Array):
		if not (l_v is Dictionary):
			continue
		var l: Dictionary = l_v
		if _int(l.get("x", -1)) != x or _int(l.get("y", -1)) != y or not _flag(l.get("visible", false)):
			continue
		var item_v: Variant = l.get("itemName")
		if item_v is String and str(item_v) != "":
			return str(item_v)
		var gold := _int(l.get("gold", 0))
		if gold > 0:
			return "%d gold" % gold
	return ""


static func _kind_at(zone: Dictionary, x: int, y: int) -> String:
	var tiles: Array = zone.get("tiles", []) as Array
	if y < 0 or y >= tiles.size() or not (tiles[y] is Array):
		return ""
	var row: Array = tiles[y]
	if x < 0 or x >= row.size():
		return ""
	return str(row[x])


static func _used(zone: Dictionary, x: int, y: int) -> bool:
	for u_v: Variant in (zone.get("usedTiles", []) as Array):
		if not (u_v is Array):
			continue
		var u: Array = u_v
		if u.size() >= 2 and _int(u[0]) == x and _int(u[1]) == y:
			return true
	return false


static func _int(v: Variant) -> int:
	if v is int:
		return v
	if v is float:
		var vf: float = v
		return int(vf)
	return 0


static func _flag(v: Variant) -> bool:
	return v is bool and (v as bool)
