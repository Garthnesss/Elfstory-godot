extends RefCounted
## Dungeon shape: what turns a grid of boxes into built stone (handoff step 3).
## Presentation only, and only on floors where DungeonLook.applies().
##
## - Uneven wall tops: walls that face a room vary in height, a few are
##   broken lower, and the rest wear a coping slab that overhangs a little.
## - A low plinth course along every wall face that meets the floor.
## - A lintel with corbels and a keystone over each corridor mouth.
## - Rubble at wall bases: a few small tumbled blocks, never on stairs,
##   doorways or anything you can interact with.
## - Sunk edges: walls and floor run down into the dark (with sink_fade in
##   tile.gdshader), so the edge of what you've seen falls away into the
##   void instead of showing the bottom of a floating slab.
##
## Everything is extra instances in the two terrain MultiMeshes (Main.gd
## make_multimesh), so it adds no draw calls, takes the stone material and
## hides with the fog of war like the tile it sits on. Each piece's origin
## lies inside its own tile; the fog shader looks the tile up from it.
##
## Deterministic: every choice comes from a hash of the tile position, so a
## floor looks the same each time you enter it.

const WALL_TOP := 2.0 # TALL_HEIGHTS wall 3.0 from y = -1
const SINK := -3.0 # lit-floor boxes start here instead of -1
const LINTEL_BOTTOM := 1.45
const LINTEL_H := 0.4
const LINTEL_D := 0.42
const RUBBLE_CHANCE := 0.3

const DungeonDress := preload("res://dungeon_dress.gd")

const WALL_KINDS := ["wall", "vault_door"]
# Floor kinds that may take rubble: plain floor only.
const RUBBLE_ON := ["floor"]


static func _hash(x: int, y: int, salt: int) -> float:
	var h := (x * 374761393 + y * 668265263 + salt * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


# Tile classes on a flat grid, built once per floor: every neighbour test
# below is an index lookup (the string-keyed version cost ~180 ms a floor
# on a slow machine). Outside the map counts as wall.
const OPEN := 0
const WALL := 1
const BLOCK := 2 # other tall kinds: torch posts, pillars


static func _grid(tiles: Array, tall: Dictionary) -> Dictionary:
	var h := tiles.size()
	var w := 0 if h == 0 else (tiles[0] as Array).size()
	var g := PackedByteArray()
	g.resize(w * h)
	for y: int in h:
		var row: Array = tiles[y]
		for x: int in mini(w, row.size()):
			var k := str(row[x])
			g[y * w + x] = WALL if k in WALL_KINDS else (BLOCK if tall.has(k) else OPEN)
	return {"g": g, "w": w, "h": h}


static func _at(gd: Dictionary, x: int, y: int) -> int:
	var w: int = gd["w"]
	if x < 0 or y < 0 or x >= w or y >= (gd["h"] as int):
		return WALL
	return (gd["g"] as PackedByteArray)[y * w + x]


static func _is_wall(gd: Dictionary, x: int, y: int) -> bool:
	return _at(gd, x, y) == WALL


static func _open(gd: Dictionary, x: int, y: int) -> bool:
	return _at(gd, x, y) == OPEN


## A wall that touches open floor on any of its four sides.
static func faces_room(gd: Dictionary, x: int, y: int) -> bool:
	return _open(gd, x + 1, y) or _open(gd, x - 1, y) or _open(gd, x, y + 1) or _open(gd, x, y - 1)


## Corridor mouths: open tile pinched between two walls on one axis, that
## opens into a wider space on the other. Returns {Vector2i tile: [axis, side]}
## where axis is the direction you walk through (Vector2i(1,0) or (0,1)) and
## side is +1/-1 for the room side, or 0 when both ends open (a door in a
## one-tile wall).
static func doorways(gd: Dictionary) -> Dictionary:
	var out := {}
	for y: int in gd["h"] as int:
		for x: int in gd["w"] as int:
			if not _open(gd, x, y):
				continue
			for walk: Vector2i in [Vector2i(0, 1), Vector2i(1, 0)]:
				var across := Vector2i(walk.y, walk.x)
				if not (_is_wall(gd, x + across.x, y + across.y) and _is_wall(gd, x - across.x, y - across.y)):
					continue
				var wide := []
				for s: int in [1, -1]:
					var n := Vector2i(x, y) + walk * s
					# Wider space: open, and not pinched by walls the same way.
					var pinched := _is_wall(gd, n.x + across.x, n.y + across.y) and _is_wall(gd, n.x - across.x, n.y - across.y)
					wide.append(_open(gd, n.x, n.y) and not pinched)
				if wide[0] or wide[1]:
					var side := 0 if (wide[0] and wide[1]) else (1 if wide[0] else -1)
					out[Vector2i(x, y)] = [walk, side]
					break
	return out


## Top of a wall tile, in world y. Room-facing walls vary; walls beside a
## doorway are held up so the lintel always ties into them.
static func wall_top(gd: Dictionary, x: int, y: int, beside_door: Dictionary) -> float:
	if not faces_room(gd, x, y):
		return WALL_TOP
	if beside_door.has(Vector2i(x, y)):
		return WALL_TOP + 0.04
	var r := _hash(x, y, 1)
	if r < 0.08:
		return WALL_TOP - 0.32 - 0.15 * _hash(x, y, 2) # broken course
	return WALL_TOP - 0.06 + 0.16 * _hash(x, y, 3)


static func is_broken(top: float) -> bool:
	return top < WALL_TOP - 0.25


## Wall tiles flanking each doorway.
static func beside_doors(doors: Dictionary) -> Dictionary:
	var out := {}
	for p: Vector2i in doors:
		var walk: Vector2i = (doors[p] as Array)[0]
		var across := Vector2i(walk.y, walk.x)
		out[p + across] = true
		out[p - across] = true
	return out


static func _box(center: Vector3, size: Vector3, yaw := 0.0, tilt := Vector3.ZERO) -> Transform3D:
	var b := Basis.from_euler(Vector3(tilt.x, yaw, tilt.z)) * Basis.from_scale(size)
	return Transform3D(b, center)


## Extra instances for the terrain MultiMeshes:
## {"tall": [[Transform3D, Color, (Color custom)], ...], "flat": [...], "grid", "by_door"}
## (the last two for wall_top in make_multimesh).
## wall_c: the theme's wall colour. theme_key/coal: the floor theme and its
## flame colour, for DungeonDress set dressing ("" for none).
static func pieces(tiles: Array, tall: Dictionary, wall_c: Color, theme_key := "", coal := Color(1.0, 0.62, 0.32)) -> Dictionary:
	var tall_out: Array = []
	var flat_out: Array = []
	var gd := _grid(tiles, tall)
	var doors := doorways(gd)
	var by_door := beside_doors(doors)
	var trim_c := wall_c.darkened(0.12)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var rubble := {} # floor tiles with rubble, and broken walls: DungeonDress keeps off them
	var broken := {}
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			var kind := str(row[x])
			var fx := float(x)
			var fy := float(y)
			if kind == "wall" and faces_room(gd, x, y):
				var top := wall_top(gd, x, y, by_door)
				if is_broken(top):
					broken[Vector2i(x, y)] = true
					# A fallen block or two on the broken top.
					var n := 1 + int(_hash(x, y, 4) * 2.0)
					for i: int in n:
						var s := 0.22 + 0.16 * _hash(x, y, 10 + i)
						var off := Vector3(_hash(x, y, 20 + i) - 0.5, 0.0, _hash(x, y, 30 + i) - 0.5) * 0.5
						tall_out.append([_box(Vector3(fx, top + s * 0.4, fy) + off, Vector3(s, s * 0.8, s * 0.9),
							_hash(x, y, 40 + i) * TAU, Vector3(0.2 * (_hash(x, y, 50 + i) - 0.5), 0.0, 0.0)),
							wall_c.darkened(0.05 * float(i))])
				else:
					# Coping slab with a slight overhang.
					tall_out.append([_box(Vector3(fx, top + 0.06, fy), Vector3(1.06, 0.12, 1.06)), trim_c])
				# Plinth course on each face that meets the floor.
				for d: Vector2i in dirs:
					if not _open(gd, x + d.x, y + d.y):
						continue
					var c := Vector3(fx + float(d.x) * 0.53, 0.14, fy + float(d.y) * 0.53)
					var sz := Vector3(0.14, 0.28, 1.0) if d.x != 0 else Vector3(1.0, 0.28, 0.14)
					# Pull the strip back inside the wall tile so its origin
					# stays there (the fog looks the tile up from it).
					c -= Vector3(float(d.x), 0.0, float(d.y)) * 0.04
					tall_out.append([_box(c, sz), trim_c])
			elif doors.has(Vector2i(x, y)):
				var d_info: Array = doors[Vector2i(x, y)]
				var walk: Vector2i = d_info[0]
				var side: int = d_info[1]
				var across := Vector2i(walk.y, walk.x)
				# Sit the frame on the room side of the tile (centre when both open).
				var z_off := 0.5 - LINTEL_D * 0.5 - 0.02
				var o := Vector3(fx, 0.0, fy) + Vector3(float(walk.x), 0.0, float(walk.y)) * z_off * float(side)
				var ax := Vector3(float(across.x), 0.0, float(across.y))
				var wd := Vector3(float(walk.x), 0.0, float(walk.y))
				var span := ax * 1.24 + wd * LINTEL_D + Vector3(0, LINTEL_H, 0)
				var lintel_y := LINTEL_BOTTOM + LINTEL_H * 0.5
				tall_out.append([Transform3D(Basis.from_scale(span), o + Vector3(0, lintel_y, 0)), trim_c])
				# Keystone, standing proud of the lintel.
				var ks := ax * 0.22 + wd * (LINTEL_D + 0.06) + Vector3(0, LINTEL_H + 0.14, 0)
				tall_out.append([Transform3D(Basis.from_scale(ks), o + Vector3(0, lintel_y + 0.04, 0)), wall_c.lightened(0.08)])
				# Corbels under each end.
				for s: float in [1.0, -1.0]:
					var cs := ax * 0.16 + wd * (LINTEL_D - 0.04) + Vector3(0, 0.22, 0)
					tall_out.append([Transform3D(Basis.from_scale(cs), o + ax * 0.42 * s + Vector3(0, LINTEL_BOTTOM - 0.11, 0)), trim_c])
			elif kind in RUBBLE_ON and _hash(x, y, 5) < RUBBLE_CHANCE:
				var walls: Array[Vector2i] = []
				for d: Vector2i in dirs:
					if _is_wall(gd, x + d.x, y + d.y):
						walls.append(d)
				if walls.is_empty():
					continue
				rubble[Vector2i(x, y)] = true
				var w := walls[int(_hash(x, y, 6) * float(walls.size())) % walls.size()]
				var n := 1 + int(_hash(x, y, 7) * 3.0)
				for i: int in n:
					var s := 0.08 + 0.14 * _hash(x, y, 60 + i)
					var along := (_hash(x, y, 70 + i) - 0.5) * 0.8
					var out_d := 0.44 - s * 0.5 - 0.06 * _hash(x, y, 80 + i)
					var p := Vector3(fx, 0.0, fy) + Vector3(float(w.x), 0.0, float(w.y)) * out_d + Vector3(float(w.y), 0.0, float(w.x)) * along
					var size := Vector3(s, s * (0.55 + 0.35 * _hash(x, y, 90 + i)), s * (0.7 + 0.5 * _hash(x, y, 100 + i)))
					p.y = size.y * 0.45
					var tint := 0.9 + 0.15 * _hash(x, y, 110 + i)
					flat_out.append([_box(p, size, _hash(x, y, 120 + i) * TAU, Vector3(0.3 * (_hash(x, y, 130 + i) - 0.5), 0.0, 0.3 * (_hash(x, y, 140 + i) - 0.5))),
						Color(wall_c.r * tint, wall_c.g * tint, wall_c.b * tint)])
	var dress := DungeonDress.pieces(tiles, theme_key, coal, doors, by_door, rubble, broken)
	tall_out.append_array(dress["tall"] as Array)
	flat_out.append_array(dress["flat"] as Array)
	return {"tall": tall_out, "flat": flat_out, "grid": gd, "by_door": by_door}
