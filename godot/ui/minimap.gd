class_name MinimapView
extends TextureRect
## Lightweight fog-aware pixel minimap rendered into an ImageTexture.

var _img: Image
var _tex: ImageTexture
var _w := 0
var _h := 0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	custom_minimum_size = Vector2(184, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_map(zone: Dictionary, player: Dictionary) -> void:
	var tiles: Array = zone.get("tiles", []) as Array
	var sight: Array = zone.get("sight", []) as Array
	var h := tiles.size()
	if h == 0 or not (tiles[0] is Array):
		return
	var w := (tiles[0] as Array).size()
	if w == 0:
		return
	if _img == null or w != _w or h != _h:
		_w = w
		_h = h
		_img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		_tex = ImageTexture.create_from_image(_img)
		texture = _tex

	var bg := Color(0.06, 0.045, 0.035, 0.85)
	for y: int in h:
		var row: Array = tiles[y] as Array
		var srow := str(sight[y]) if y < sight.size() else ""
		for x: int in w:
			var vis := 0
			if x < srow.length():
				vis = srow.unicode_at(x) - 48
			if vis <= 0:
				_img.set_pixel(x, y, bg)
				continue
			var kind := str(row[x])
			var col := _tile_color(kind)
			if vis == 1:
				col = col.darkened(0.45)
			_img.set_pixel(x, y, col)

	# Loot, NPCs, visible enemies, companion, player.
	for l_v: Variant in (zone.get("loot", []) as Array):
		if l_v is Dictionary:
			var l: Dictionary = l_v
			if UiKit.as_flag(l.get("visible", false)):
				_dot(UiKit.as_int(l.get("x", -1)), UiKit.as_int(l.get("y", -1)), Color(0.95, 0.82, 0.25))
	for n_v: Variant in (zone.get("npcs", []) as Array):
		if n_v is Dictionary:
			var n: Dictionary = n_v
			if UiKit.as_flag(n.get("visible", false)):
				_dot(UiKit.as_int(n.get("x", -1)), UiKit.as_int(n.get("y", -1)), Color(0.35, 0.92, 0.45))
	for e_v: Variant in (zone.get("enemies", []) as Array):
		if e_v is Dictionary:
			var e: Dictionary = e_v
			if UiKit.as_flag(e.get("visible", false)):
				var col := Color(1.0, 0.72, 0.15) if UiKit.as_flag(e.get("isBoss", false)) else Color(0.95, 0.24, 0.22)
				_dot(UiKit.as_int(e.get("x", -1)), UiKit.as_int(e.get("y", -1)), col)
	var comp_v: Variant = player.get("companion")
	if comp_v is Dictionary:
		var comp: Dictionary = comp_v
		if UiKit.as_int(comp.get("hp", 0)) > 0:
			_dot(UiKit.as_int(comp.get("x", -1)), UiKit.as_int(comp.get("y", -1)), Color(0.28, 0.85, 0.85))
	_dot(UiKit.as_int(player.get("x", -1)), UiKit.as_int(player.get("y", -1)), Color(0.32, 0.70, 1.0))
	_tex.update(_img)


func _dot(x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < _w and y < _h:
		_img.set_pixel(x, y, col)


func _tile_color(kind: String) -> Color:
	match kind:
		"wall", "pillar", "tree":
			return Color(0.20, 0.17, 0.14)
		"water":
			return Color(0.18, 0.42, 0.62)
		"chasm":
			return Color(0.10, 0.10, 0.14)
		"road":
			return Color(0.56, 0.48, 0.36)
		"stairs_down", "stairs_up", "gate_city":
			return Color(0.95, 0.80, 0.32)
		"chest", "vault_door", "contraband_cache":
			return Color(0.92, 0.68, 0.24)
		"shrine", "waystone", "brazier", "lore_tablet", "forgotten_forge", "cursed_altar":
			return Color(0.45, 0.78, 0.98)
		"trap", "dart_trap", "spore_pool", "frost_vent", "ember_crust", "shock_rune":
			return Color(0.75, 0.30, 0.45)
		_:
			return Color(0.38, 0.34, 0.28)
