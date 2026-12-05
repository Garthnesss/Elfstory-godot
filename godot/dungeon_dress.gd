extends RefCounted
## Dungeon set dressing per floor theme (plan "Next passes" step 3, after
## DungeonShape): banners, hanging chains, scattered bones and standing
## braziers, each floor in its own colours and amounts.
## Presentation only, and only on floors where DungeonLook.applies().
##
## No new assets, lights or draw calls. Every piece is a few more boxes in the
## two terrain MultiMeshes, like DungeonShape's coping and rubble. The custom
## data tells tile.gdshader how to draw them:
##   b = 1: painted (cloth, bone, iron): flat colour, no stone texture
##   a > 0: glow (brazier coals), as emission in the theme's flame colour
##
## Like DungeonShape, each piece's origin lies inside its own tile so it hides
## with that tile under the fog of war, and every choice comes from a hash of
## the tile position, so a floor looks the same each time you enter it.
## Nothing goes on doorways, stairs or anything you can interact with:
## banners and chains hang on plain wall faces over plain floor, bones and
## braziers stand on plain floor only.

## Per theme:
##   banner/trim: cloth and trim colour (null: no banners on this floor)
##   banners/chains: chance per wall slot (every 4th tile along a wall)
##   bones: chance per floor tile; skulls: chance a bone pile has a skull
##   braziers: chance per room corner
##   tatter: 0 = whole cloth, 1 = rags (shorter, uneven)
##   iron/bone: metal and bone colours
const DRESS := {
	# Moss-Sunken Reliquary: faded moss-green hangings, a few braziers.
	"reliquary": {"banner": Color(0.20, 0.30, 0.20), "trim": Color(0.62, 0.52, 0.30), "banners": 0.45, "chains": 0.12,
		"bones": 0.03, "skulls": 0.3, "braziers": 0.35, "tatter": 0.35, "iron": Color(0.16, 0.15, 0.14), "bone": Color(0.62, 0.60, 0.52)},
	# Frost-Bound Ossuary: bone everywhere, chains, pale grey-blue shrouds.
	"ossuary": {"banner": Color(0.46, 0.50, 0.56), "trim": Color(0.70, 0.72, 0.76), "banners": 0.25, "chains": 0.3,
		"bones": 0.2, "skulls": 0.6, "braziers": 0.25, "tatter": 0.6, "iron": Color(0.18, 0.19, 0.21), "bone": Color(0.74, 0.74, 0.70)},
	# The Ember Vaults: blood-red banners, chains, many burning braziers.
	"ember": {"banner": Color(0.46, 0.10, 0.08), "trim": Color(0.12, 0.08, 0.07), "banners": 0.4, "chains": 0.25,
		"bones": 0.05, "skulls": 0.4, "braziers": 0.55, "tatter": 0.25, "iron": Color(0.12, 0.10, 0.09), "bone": Color(0.34, 0.30, 0.27)},
	# Inquisitor Crucible: violet and brass standards, chains, forge braziers.
	"crucible": {"banner": Color(0.30, 0.16, 0.38), "trim": Color(0.72, 0.56, 0.26), "banners": 0.6, "chains": 0.35,
		"bones": 0.02, "skulls": 0.3, "braziers": 0.5, "tatter": 0.0, "iron": Color(0.30, 0.24, 0.14), "bone": Color(0.62, 0.58, 0.50)},
	# The Obsidian Sanctum: black-violet hangings with gold, violet coals.
	"obsidian": {"banner": Color(0.12, 0.08, 0.18), "trim": Color(0.70, 0.56, 0.28), "banners": 0.6, "chains": 0.12,
		"bones": 0.03, "skulls": 0.5, "braziers": 0.45, "tatter": 0.0, "iron": Color(0.10, 0.09, 0.12), "bone": Color(0.58, 0.56, 0.54)},
	# The Endless Abyss: rotted teal rags, many chains, old bones, few fires.
	"abyss": {"banner": Color(0.12, 0.22, 0.24), "trim": Color(0.30, 0.42, 0.44), "banners": 0.2, "chains": 0.4,
		"bones": 0.09, "skulls": 0.5, "braziers": 0.15, "tatter": 1.0, "iron": Color(0.12, 0.13, 0.15), "bone": Color(0.50, 0.54, 0.56)},
	# Whispering Barrow: no hangings, bones and grave-fire braziers.
	"barrow": {"banner": null, "trim": Color(0.5, 0.5, 0.5), "banners": 0.0, "chains": 0.06,
		"bones": 0.16, "skulls": 0.55, "braziers": 0.25, "tatter": 1.0, "iron": Color(0.16, 0.15, 0.13), "bone": Color(0.66, 0.62, 0.54)},
	# Fungal Hollow: a few rotten green rags, scattered remains.
	"hollow": {"banner": Color(0.20, 0.28, 0.16), "trim": Color(0.36, 0.40, 0.22), "banners": 0.15, "chains": 0.06,
		"bones": 0.06, "skulls": 0.4, "braziers": 0.12, "tatter": 1.0, "iron": Color(0.14, 0.16, 0.14), "bone": Color(0.54, 0.58, 0.48)},
	# Frostpeak Cavern: pale blue pennants, some chains, warm braziers.
	"frostpeak": {"banner": Color(0.30, 0.40, 0.56), "trim": Color(0.82, 0.86, 0.90), "banners": 0.25, "chains": 0.12,
		"bones": 0.04, "skulls": 0.4, "braziers": 0.3, "tatter": 0.5, "iron": Color(0.20, 0.22, 0.26), "bone": Color(0.76, 0.78, 0.80)},
	# Ashen Caldera: ash-grey rags over ember braziers.
	"caldera": {"banner": Color(0.30, 0.27, 0.25), "trim": Color(0.48, 0.16, 0.10), "banners": 0.2, "chains": 0.2,
		"bones": 0.05, "skulls": 0.4, "braziers": 0.45, "tatter": 0.8, "iron": Color(0.12, 0.10, 0.09), "bone": Color(0.40, 0.37, 0.34)},
}

const PAINT := Color(0.0, 0.0, 1.0, 0.0)
const COAL_GLOW := 0.55 # Forward+ glow and tonemapping wash anything brighter to cream
const BANNER_TOP := 1.62 # under the lowest unbroken wall top (1.94)
const FACE := 0.49 # how far out from the tile centre wall pieces sit (origin stays in the wall tile)


static func _hash(x: int, y: int, salt: int) -> float:
	var h := (x * 668265263 + y * 374761393 + salt * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0x7fffffff
	h = h ^ (h >> 13)
	return float(h & 0xffff) / 65535.0


static func _kind(tiles: Array, x: int, y: int) -> String:
	if y < 0 or y >= tiles.size():
		return "wall"
	var row: Array = tiles[y]
	return "wall" if x < 0 or x >= row.size() else str(row[x])


## One box: centre, size along (across the wall, up, out from the wall) given
## the wall's outward normal n (a unit step on the grid).
static func _wall_box(c: Vector3, size: Vector3, n: Vector2i) -> Transform3D:
	var t := Vector3(float(absi(n.y)), 0.0, float(absi(n.x))) # along the wall
	var o := Vector3(float(absi(n.x)), 0.0, float(absi(n.y))) # out of the wall
	return Transform3D(Basis(t * size.x, Vector3.UP * size.y, o * size.z), c)


static func _box(c: Vector3, size: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), c)


## Extra instances: {"tall": [[Transform3D, Color, Color custom], ...], "flat": [...]}.
## gd, doors, by_door, rubble: DungeonShape's grid, doorways, walls beside
## doorways and the set of floor tiles it put rubble on.
## coal: the theme's flame colour, for brazier coals.
static func pieces(tiles: Array, theme_key: String, coal: Color, doors: Dictionary, by_door: Dictionary, rubble: Dictionary, broken: Dictionary) -> Dictionary:
	var tall_out: Array = []
	var flat_out: Array = []
	if not DRESS.has(theme_key):
		return {"tall": tall_out, "flat": flat_out}
	var d: Dictionary = DRESS[theme_key]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			var kind := str(row[x])
			var at := Vector2i(x, y)
			if kind == "wall":
				if by_door.has(at) or broken.has(at):
					continue
				for i: int in dirs.size():
					var n := dirs[i]
					var front := at + n
					if _kind(tiles, front.x, front.y) != "floor" or doors.has(front):
						continue
					# Slots every 4th tile along the wall, so hangings never crowd.
					var along := x if n.x == 0 else y
					var slot := posmod(along, 4)
					if slot == 1 and d["banner"] is Color and _hash(x, y, 200 + i) < (d["banners"] as float):
						_banner(tall_out, x, y, n, i, d)
					elif slot == 3 and _hash(x, y, 220 + i) < (d["chains"] as float):
						_chain(tall_out, x, y, n, i, d)
			elif kind == "floor" and not doors.has(at) and not rubble.has(at):
				var walls: Array[Vector2i] = []
				for n: Vector2i in dirs:
					if _kind(tiles, x + n.x, y + n.y) == "wall":
						walls.append(n)
				# A room corner: walls on one x side and one y side.
				var corner := Vector2i.ZERO
				for n: Vector2i in walls:
					corner += n
				# Only in rooms (the tile across the corner is open floor too),
				# never in a corridor bend where it would read as a blocker.
				var in_room := _kind(tiles, x - corner.x, y - corner.y) == "floor"
				if corner.x != 0 and corner.y != 0 and walls.size() == 2 and in_room and _hash(x, y, 300) < (d["braziers"] as float):
					_brazier(flat_out, x, y, corner, d, coal)
				elif _hash(x, y, 320) < (d["bones"] as float):
					_bones(flat_out, x, y, d)
	return {"tall": tall_out, "flat": flat_out}


## A hanging on an iron rod: cloth with a trim band and a swallowtail foot.
static func _banner(out: Array, x: int, y: int, n: Vector2i, i: int, d: Dictionary) -> void:
	var o := Vector3(float(x), 0.0, float(y)) + Vector3(float(n.x), 0.0, float(n.y)) * FACE
	var t := Vector3(float(absi(n.y)), 0.0, float(absi(n.x)))
	var cloth := (d["banner"] as Color)
	var trim := d["trim"] as Color
	var iron := d["iron"] as Color
	var tatter := d["tatter"] as float
	var h := _hash(x, y, 240 + i)
	var length := 0.82 + 0.18 * h - tatter * (0.18 + 0.22 * _hash(x, y, 250 + i))
	var w := 0.42
	cloth = cloth * (0.92 + 0.16 * _hash(x, y, 260 + i))
	cloth.a = 1.0
	# Rod with knobs at the ends.
	out.append([_wall_box(o + Vector3(0, BANNER_TOP + 0.03, 0), Vector3(w + 0.14, 0.035, 0.07), n), iron, PAINT])
	for s: float in [-1.0, 1.0]:
		out.append([_wall_box(o + t * s * (w * 0.5 + 0.08) + Vector3(0, BANNER_TOP + 0.03, 0), Vector3(0.06, 0.06, 0.07), n), iron, PAINT])
	# Cloth, hung a hair off the wall face.
	var top := BANNER_TOP
	out.append([_wall_box(o + Vector3(0, top - length * 0.5, 0), Vector3(w, length, 0.04), n), cloth, PAINT])
	# Trim band near the top and a small emblem in the middle.
	out.append([_wall_box(o + Vector3(0, top - 0.09, 0), Vector3(w + 0.01, 0.05, 0.05), n), trim, PAINT])
	if tatter < 0.5:
		out.append([_wall_box(o + Vector3(0, top - length * 0.45, 0), Vector3(0.12, 0.12, 0.05), n), trim, PAINT])
	# Swallowtail foot: two tails, uneven when tattered.
	for s: float in [-1.0, 1.0]:
		var tail := 0.1 + 0.06 * (1.0 - tatter) + tatter * 0.12 * _hash(x, y, 270 + i + int(s))
		out.append([_wall_box(o + t * s * w * 0.27 + Vector3(0, top - length - tail * 0.5 + 0.005, 0),
			Vector3(w * 0.42, tail, 0.04), n), cloth.darkened(0.08), PAINT])


## A chain hanging from a wall ring, ending in a shackle.
static func _chain(out: Array, x: int, y: int, n: Vector2i, i: int, d: Dictionary) -> void:
	var o := Vector3(float(x), 0.0, float(y)) + Vector3(float(n.x), 0.0, float(n.y)) * (FACE + 0.005)
	var iron := d["iron"] as Color
	var top := 1.72 - 0.12 * _hash(x, y, 280 + i)
	var length := 0.5 + 0.55 * _hash(x, y, 290 + i)
	out.append([_wall_box(o + Vector3(0, top + 0.03, 0), Vector3(0.1, 0.1, 0.05), n), iron, PAINT])
	var links := int(length / 0.085)
	for k: int in links:
		var cy := top - 0.05 - float(k) * 0.085
		# Links alternate flat and edge-on.
		var size := Vector3(0.05, 0.1, 0.018) if k % 2 == 0 else Vector3(0.018, 0.1, 0.05)
		out.append([_wall_box(o + Vector3(0, cy, 0), size, n), iron.lightened(0.04 * float(k % 2)), PAINT])
	var end_y := top - 0.05 - float(links) * 0.085
	out.append([_wall_box(o + Vector3(0, end_y - 0.02, 0), Vector3(0.14, 0.05, 0.05), n), iron, PAINT])


## An iron brazier tucked into a room corner, coals glowing in the theme's
## flame colour. No light: the coals are emissive only.
static func _brazier(out: Array, x: int, y: int, corner: Vector2i, d: Dictionary, coal: Color) -> void:
	var c := Vector3(float(x), 0.0, float(y)) + Vector3(float(corner.x), 0.0, float(corner.y)) * 0.2
	var iron := d["iron"] as Color
	var yaw := _hash(x, y, 310) * 0.5
	out.append([_box(c + Vector3(0, 0.03, 0), Vector3(0.3, 0.06, 0.3), yaw), iron, PAINT])
	out.append([_box(c + Vector3(0, 0.28, 0), Vector3(0.07, 0.44, 0.07), yaw), iron, PAINT])
	# Two square bowls a quarter-turn apart read as an octagon; a rim of four
	# low walls stands proud of the coals so they sit down inside it.
	for r: float in [0.0, PI * 0.25]:
		out.append([_box(c + Vector3(0, 0.54, 0), Vector3(0.36, 0.12, 0.36), yaw + r), iron, PAINT])
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	for s: float in [-1.0, 1.0]:
		out.append([_box(c + fwd * s * 0.165 + Vector3(0, 0.62, 0), Vector3(0.34, 0.05, 0.03), yaw), iron.lightened(0.06), PAINT])
		out.append([_box(c + side * s * 0.165 + Vector3(0, 0.62, 0), Vector3(0.03, 0.05, 0.34), yaw), iron.lightened(0.06), PAINT])
	# Coals, a deep ember colour: the glow is what makes them read, not a pale top.
	out.append([_box(c + Vector3(0, 0.6, 0), Vector3(0.28, 0.03, 0.28), yaw), _ember(coal), Color(0.0, 0.0, 1.0, COAL_GLOW)])


## The coal colour: the theme flame pushed deeper and more saturated, so it
## stays a hue under glow instead of going pale.
static func _ember(flame: Color) -> Color:
	var c := Color.from_hsv(flame.h, minf(1.0, flame.s * 1.25 + 0.2), flame.v * 0.55)
	return c


## A few bones on the floor, sometimes with a skull.
static func _bones(out: Array, x: int, y: int, d: Dictionary) -> void:
	var bone := d["bone"] as Color
	var base := Vector3(float(x), 0.0, float(y)) + Vector3(_hash(x, y, 330) - 0.5, 0.0, _hash(x, y, 331) - 0.5) * 0.4
	var count := 2 + int(_hash(x, y, 332) * 3.0)
	for k: int in count:
		var p := base + Vector3(_hash(x, y, 340 + k) - 0.5, 0.0, _hash(x, y, 350 + k) - 0.5) * 0.3
		var bl := 0.2 + 0.14 * _hash(x, y, 360 + k)
		p.y = 0.018 + 0.03 * float(k % 2) # crossed bones lie on each other
		out.append([_box(p, Vector3(bl, 0.035, 0.035), _hash(x, y, 370 + k) * TAU), bone * (0.9 + 0.15 * _hash(x, y, 380 + k)), PAINT])
		# Knobbed ends.
		var yaw := _hash(x, y, 370 + k) * TAU
		var axis := Vector3(cos(yaw), 0.0, -sin(yaw))
		for s: float in [-1.0, 1.0]:
			out.append([_box(p + axis * s * bl * 0.5, Vector3(0.05, 0.045, 0.05), yaw), bone, PAINT])
	if _hash(x, y, 390) < (d["skulls"] as float):
		var sp := base + Vector3(0.12, 0.0, -0.06)
		var yaw := _hash(x, y, 391) * TAU
		out.append([_box(sp + Vector3(0, 0.065, 0), Vector3(0.13, 0.11, 0.15), yaw), bone, PAINT])
		# Jaw, a little forward of the cranium.
		out.append([_box(sp + Vector3(0, 0.02, 0) + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.06, Vector3(0.1, 0.04, 0.06), yaw), bone.darkened(0.1), PAINT])
