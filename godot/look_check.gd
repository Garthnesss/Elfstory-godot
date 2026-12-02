extends SceneTree

## The hover card names what is on a seen tile and stays blank in fog.
##   godot --headless --path godot --script look_check.gd

const Look := preload("res://look.gd")


func _initialize() -> void:
	var zone := {
		"tiles": [["floor", "stairs_down"], ["wall", "chest"]],
		"sight": ["02", "21"],
		"usedTiles": [[1, 1]],
		"enemies": [{
			"name": "Crypt Sentinel",
			"x": 0, "y": 0,
			"hp": 12.0, "maxHp": 37.0,
			"isBoss": false,
			"visible": true,
			"intent": {"label": "Bite", "damage": 8},
			"statuses": [{"kind": "bleed", "turns": 2}],
		}],
		"npcs": [{"name": "Warden Vance", "title": "Captain", "x": 1, "y": 0, "visible": true}],
		"loot": [{"x": 0, "y": 1, "gold": 12, "visible": true, "itemName": "Recruit Broadsword"}],
	}
	var player := {"companion": {"name": "Silverwind Lynx", "x": 1, "y": 0, "hp": 24, "maxHp": 24, "respawnCooldown": 0}}

	# Sight at (0, 0) is 0, so the foe's name must not leak.
	if Look.blurb(zone, player, 0, 0) != "":
		_fail("fogged tile named a foe")
		return
	var stair := Look.blurb(zone, player, 1, 0)
	if stair != "Warden Vance\nCaptain":
		_fail("NPC card was '%s'" % stair)
		return
	var loot := Look.blurb(zone, player, 0, 1)
	if loot != "Recruit Broadsword":
		_fail("loot card was '%s'" % loot)
		return
	var used := Look.blurb(zone, player, 1, 1)
	if used != "Ironbound Chest (Used)":
		_fail("used chest was '%s'" % used)
		return

	zone["sight"] = ["22", "21"]
	var foe := Look.blurb(zone, player, 0, 0)
	if foe != "Crypt Sentinel\n12/37 HP\nIntent: Bite (8)\nbleed (2t)":
		_fail("foe card was '%s'" % foe)
		return
	zone["enemies"] = []
	if Look.blurb(zone, player, 0, 0) != "":
		_fail("bare floor grew a card")
		return
	zone["npcs"] = []
	var lynx := Look.blurb(zone, player, 1, 0)
	if lynx != "Silverwind Lynx\n24/24 HP":
		_fail("companion card was '%s'" % lynx)
		return

	print("LOOK_CHECK_OK")
	quit(0)


func _fail(msg: String) -> void:
	push_error("LOOK_CHECK_FAIL: " + msg)
	quit(1)
