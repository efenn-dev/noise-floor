class_name FarPlan
extends RefCounted
## The far land (Emmitt: "make the world big like Satisfactory with rails we can build to transport goods", then "the
## bigger map with coal and oil"): everything beyond WorldMap.HEART, seeded like the rest, the same land every game.
##
## Two kinds of thing, because the ground is nine times what it was:
##   region(seed, r)  what GROWS on one REGION-metre square (trees, rocks, bushes, guardrails), worked out only when
##                    somebody comes near it (FarView). Pure: the same square gives the same trees whenever it's asked,
##                    and a felled one is saved by where it stood, like the town's.
##   places(seed)     what was BUILT out there, laid at the start like the farms: the coal hills' mine, the oil field,
##                    a farm, wrecks on the highway, the old railway, and who shambles about in them.
##
## places(seed) -> RuralPlan's shape ("pieces", "containers", "beds", "props", "houses", "zombies", "barns", "fixtures",
## "outdoor", "yard_zombies", every entry with its "building") plus:
##   "wrecks": [{type, pos, yaw, id, table}]           CountryPlan's shape
##   "big": [{model, pos, yaw, scale}]                 landmarks and heaps, solid, seen from far off (SIZES)
##   "patches": [{rect, kind}]                         bare ground: "coal", "oil", "gravel"
##   "rails": [{cell, side}]                           the old railway's track that's still there
## The old railway: two lines, one from the coal hills and one from the oil field, both ending side by side in the old
## rail yard by East Street. Stretches are missing (GAP_*): mend them, put a station at each end, and the cart runs.

const REGION := 128.0  # metres; two navmesh tiles
const STEP := 9.0  # one tree at most in each STEP-metre square
const EDGE_BELT := 34.0  # the forest at the map's edge
const ROAD_CLEAR := 3.5
const RAIL_CLEAR := 3.2  # metres either side of the old railway's middle
const PLACE_CLEAR := 6.0
const ROCKS := 3  # tries a region
const BUSHES := 8
const FOREST_SCALE := 0.006  # how quickly the woods come and go (noise per metre)

## How much grows in each area: added to the noise that says woods or open ground (over 1: solid forest).
const GROWTH := {"pine_forest": 0.55, "coal_hills": -0.6, "oil_field": -2.0, "south_farm_far": -2.0, "highway_north": -2.0,
		"highway_south": -2.0}
const JAMS := [[-1090.0, 3], [-820.0, 4], [420.0, 3], [700.0, 4], [930.0, 3]]  # z, wrecks
const FARM := {"name": "far", "drive_x": -300.0, "house_z": 600.0, "barn_cell": Vector2i(-147, 291), "field": Rect2(-392, 652, 116, 48)}

## The old railway's lines, in cells, corner to corner. Both end in the old rail yard.
const LINES := {
	"coal": [Vector2i(-262, -421), Vector2i(50, -421), Vector2i(50, -66)],
	"oil": [Vector2i(379, -111), Vector2i(57, -111), Vector2i(57, -66)],
}
const GAP_EVERY := Vector2i(26, 44)  # squares of good track between gaps
const GAP_LONG := Vector2i(2, 6)  # squares missing
const GAP_FREE := 12  # squares at each end with nothing missing

const SIZES := {  # the landmarks' boxes (tools/art/far_land.py)
	"headframe": Vector3(7.0, 16.0, 9.0), "spoil_heap": Vector3(15.0, 5.5, 12.0), "derrick": Vector3(5.0, 18.0, 5.0),
	"oil_tank": Vector3(8.0, 6.0, 8.0), "old_pumpjack": Vector3(3.0, 5.0, 8.0),
}
const HUT_SIZE := Vector2i(3, 4)

static var _roads := {}  # region -> [[a, b, half width]] near it (built once)


# --- What grows ---------------------------------------------------------------------------------------------------

## The region `at` (x, z) is in.
static func region_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / REGION), floori(at.y / REGION))


static func region_rect(r: Vector2i) -> Rect2:
	return Rect2(Vector2(r) * REGION, Vector2(REGION, REGION))


## Whether anything of region `r` is far land (on the map, not all inside HEART).
static func is_far(r: Vector2i) -> bool:
	var rect := region_rect(r)
	return rect.intersects(WorldMap.EXTENT) and not WorldMap.HEART.encloses(rect)


## What grows on region `r`: {"trees": [{pos, scale, yaw, kind}], "props": [{kind, pos, yaw, scale}]} (CountryPlan's shape).
static func region(seed_value: int, r: Vector2i, keep_out: Array = []) -> Dictionary:
	var trees: Array = []
	var props: Array = []
	var out := {"trees": trees, "props": props}
	if not is_far(r):
		return out
	var rect := region_rect(r)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "far", r.x, r.y])
	var noise := FastNoiseLite.new()
	noise.seed = posmod(hash([seed_value, "forest"]), 1 << 30)
	noise.frequency = FOREST_SCALE
	var near: Array = keep_out.filter(func(k: Vector2) -> bool: return rect.grow(CountryPlan.NODE_CLEAR).has_point(k))
	var spots := _clear_spots(rect)
	var inner := WorldMap.EXTENT.grow(-EDGE_BELT)
	var land := WorldMap.EXTENT.grow(-3.0)
	var steps := floori(REGION / STEP)
	for i in steps * steps:
		# Four draws a square whatever comes of it, so clearing one spot never moves the tree next to it.
		var p := rect.position + Vector2(i % steps + rng.randf(), floori(float(i) / steps) + rng.randf()) * (REGION / steps)
		var roll := rng.randf()
		var look := rng.randf()
		if not land.has_point(p) or WorldMap.HEART.has_point(p):
			continue
		var grown := noise.get_noise_2d(p.x, p.y) + _growth(p)
		var chance := 1.0 if not inner.has_point(p) else clampf((grown - 0.02) * 2.6, 0.012, 0.85)
		if grown < -1.0:
			chance = 0.0
		if roll >= chance or not _free(p, r, near, spots):
			continue
		var pines := 0.92 if not inner.has_point(p) or grown > 0.45 else 0.35
		var kind := "tree"
		if fmod(look * 7.0, 1.0) < pines:
			kind = "pine_tree_small" if fmod(look * 13.0, 1.0) < 0.3 else "pine_tree"
		trees.append({"pos": Vector3(p.x, 0, p.y), "kind": kind, "yaw": look * TAU,
				"scale": float(CountryPlan.SCALES[floori(look * 97.0) % CountryPlan.SCALES.size()])})
	for want: Array in [["rock", ROCKS], ["bush", BUSHES]]:
		for i in int(want[1]):
			var p := rect.position + Vector2(rng.randf(), rng.randf()) * REGION
			var size := rng.randf_range(0.7, 1.4)
			var yaw := rng.randf_range(0.0, TAU)
			var hills := WorldMap.area_at(Vector3(p.x, 0, p.y)) == "coal_hills"
			if want[0] == "rock" and hills:
				size *= 1.9
			if land.has_point(p) and not WorldMap.HEART.has_point(p) and _free(p, r, near, spots) \
					and not trees.any(func(t: Dictionary) -> bool: return Vector2(t["pos"].x, t["pos"].z).distance_to(p) < 2.5):
				props.append({"kind": want[0], "pos": Vector3(p.x, 0, p.y), "yaw": yaw, "scale": size})
	_guardrails(rect, props)
	return out


static func _growth(p: Vector2) -> float:
	return float(GROWTH.get(WorldMap.area_at(Vector3(p.x, 0, p.y)), 0.0))


## Rects of the far places nothing grows on that reach into `rect`.
static func _clear_spots(rect: Rect2) -> Array:
	var out: Array = []
	for hut: Dictionary in huts():
		out.append(Rect2(Vector2(hut["cell"]) * BuildGrid.GRID, Vector2(HUT_SIZE) * BuildGrid.GRID).grow(PLACE_CLEAR))
	for b: Dictionary in landmarks():
		var size: Vector3 = SIZES[b["model"]] * float(b["scale"])
		var half := maxf(size.x, size.z) / 2.0 + 1.5
		out.append(Rect2(Vector2(b["pos"].x, b["pos"].z) - Vector2(half, half), Vector2(half, half) * 2.0))
	return out.filter(func(s: Rect2) -> bool: return s.intersects(rect))


static func _free(p: Vector2, r: Vector2i, nodes: Array, spots: Array) -> bool:
	for s: Rect2 in spots:
		if s.has_point(p):
			return false
	for k: Vector2 in nodes:
		if k.distance_to(p) < CountryPlan.NODE_CLEAR:
			return false
	for seg: Array in _roads_near(r):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < float(seg[2]) + ROAD_CLEAR:
			return false
	return not near_old_rail(p)


## The stretches of road that come into region `r` (or within reach of it).
static func _roads_near(r: Vector2i) -> Array:
	if _roads.has(r):
		return _roads[r]
	var rect := region_rect(r).grow(16.0)
	var out: Array = []
	for road: Dictionary in WorldMap.ROADS:
		var pts: Array = road["points"]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			if rect.has_point(a) or rect.has_point(b) or Geometry2D.segment_intersects_segment(a, b, rect.position, rect.end) != null \
					or Geometry2D.segment_intersects_segment(a, b, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y)) != null:
				out.append([a, b, float(road["width"]) / 2.0])
	_roads[r] = out
	return out


## Guardrails down both sides of the far highway, open at its junctions and where the old railway crosses.
static func _guardrails(rect: Rect2, props: Array) -> void:
	for road: Dictionary in WorldMap.ROADS:
		if road["kind"] != "highway" or not road.get("far", false):
			continue
		var pts: Array = road["points"]
		var x: float = pts[0].x
		var half := float(road["width"]) / 2.0 + 0.6
		var z0 := minf(pts[0].y, pts[-1].y)
		var z1 := maxf(pts[0].y, pts[-1].y)
		for side: float in [-1.0, 1.0]:
			if x + side * half < rect.position.x or x + side * half >= rect.end.x:
				continue
			var z := ceilf(rect.position.y / CountryPlan.GUARDRAIL) * CountryPlan.GUARDRAIL
			while z < rect.end.y:
				var open := z < z0 + 2.0 or z > z1 - 12.0
				for p: Vector2 in pts.slice(1, -1):
					open = open or absf(z - p.y) < CountryPlan.JUNCTION_GAP
				if not open and not near_old_rail(Vector2(x + side * half, z)):
					props.append({"kind": "guardrail", "pos": Vector3(x + side * half, 0, z), "yaw": PI / 2.0, "scale": 1.0})
				z += CountryPlan.GUARDRAIL


# --- What was built -----------------------------------------------------------------------------------------------

static func places(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "far_places"])
	var out := {"pieces": [], "containers": [], "beds": [], "props": [], "houses": [], "zombies": [], "barns": [], "fixtures": [],
			"outdoor": [], "yard_zombies": [], "wrecks": [], "big": landmarks(), "patches": [], "rails": []}
	RuralPlan._add_farm(out, FARM, rng)
	for hut: Dictionary in huts():
		_add_hut(out, hut)
	out["zombies"] = TownPlan._house_zombies(seed_value, out, 2, "far_zombies")
	for zd: Dictionary in out["zombies"]:
		zd["building"] = out["houses"][zd["house"]]["name"]
	_add_wrecks(out, rng)
	_add_signs(out, rng)
	_add_crowd(out, rng)
	out["patches"] = [
		{"rect": WorldMap.AREAS["coal_hills"], "kind": "coal"}, {"rect": WorldMap.AREAS["oil_field"], "kind": "oil"},
		{"rect": WorldMap.AREAS["rail_yard"], "kind": "gravel"},
	]
	out["rails"] = old_track(seed_value)
	return out


## The coal hills' and the oil field's big things. Solid, and tall enough to steer by.
static func landmarks() -> Array:
	var out: Array = []
	for b: Array in [["headframe", -586, -866, 0.0, 1.0], ["spoil_heap", -650, -930, 0.4, 1.0], ["spoil_heap", -560, -930, 2.3, 1.25],
			["spoil_heap", -676, -850, 1.2, 1.1], ["spoil_heap", -470, -905, 0.2, 0.9], ["spoil_heap", -476, -806, 2.8, 0.7],
			["derrick", 830, -300, 0.0, 1.0], ["oil_tank", 712, -330, 0.0, 1.0], ["oil_tank", 724, -345, 0.8, 1.0],
			["oil_tank", 706, -347, 0.3, 0.8], ["old_pumpjack", 790, -186, 0.5, 1.0], ["old_pumpjack", 900, -260, 2.2, 1.0],
			["old_pumpjack", 846, -366, 3.6, 1.0]]:
		out.append({"model": b[0], "pos": Vector3(b[1], 0, b[2]), "yaw": float(b[3]), "scale": float(b[4])})
	return out


## The one-room huts: the miners' and the oil workers', each with a cupboard, a locker and a bed.
static func huts() -> Array:
	return [
		{"name": "miners_hut", "cell": Vector2i(-271, -407), "tables": ["industrial", "hardware"]},
		{"name": "oil_hut", "cell": Vector2i(377, -127), "tables": ["industrial", "garage"]},
	]


## A hut like the hunting cabin (RuralPlan): x 3 by z 4 cells, the door in its east wall, two windows.
static func _add_hut(out: Dictionary, hut: Dictionary) -> void:
	var bname := str(hut["name"])
	var c0: Vector2i = hut["cell"]
	var x1 := c0.x + HUT_SIZE.x - 1
	var z1 := c0.y + HUT_SIZE.y - 1
	var door := Vector2i(x1, c0.y + 1)
	var cells: Array = []
	var edge := func(cell: Vector2i, side: int, id: String) -> void:
		var e := BuildGrid.canonical_edge(cell, side)
		out["pieces"].append({"id": id, "cell": e[0], "side": e[1], "style": "cabin", "building": bname})
	for x in range(c0.x, x1 + 1):
		for z in range(c0.y, z1 + 1):
			cells.append(Vector2i(x, z))
			out["pieces"].append({"id": "town_floor", "cell": Vector2i(x, z), "side": BuildGrid.Side.NORTH, "style": "floor", "building": bname})
	for z in range(c0.y, z1 + 1):
		edge.call(Vector2i(x1, z), BuildGrid.Side.EAST, "door" if Vector2i(x1, z) == door else "town_wall")
		edge.call(Vector2i(c0.x, z), BuildGrid.Side.WEST, "window" if z == c0.y + 1 else "town_wall")
	for x in range(c0.x, x1 + 1):
		edge.call(Vector2i(x, c0.y), BuildGrid.Side.NORTH, "window" if x == c0.x + 1 else "town_wall")
		edge.call(Vector2i(x, z1), BuildGrid.Side.SOUTH, "town_wall")
	out["beds"].append({"cell": c0, "side": BuildGrid.Side.WEST, "building": bname})
	for i in 2:
		out["containers"].append({"id": "%s_%d" % [bname, i], "table": hut["tables"][i], "cell": Vector2i(c0.x, c0.y + 2 + i),
				"side": BuildGrid.Side.WEST, "building": bname})
	out["houses"].append({"name": bname, "cells": cells, "plan": "cabin", "mirror": false, "style": "cabin", "east": false,
			"door_cell": door, "door_side": BuildGrid.Side.EAST, "building": bname, "road_x": (x1 + 6) * BuildGrid.GRID})


## Pile-ups along the far highway, each trunk searchable and good for scrap.
static func _add_wrecks(out: Dictionary, rng: RandomNumberGenerator) -> void:
	for jam: Array in JAMS:
		for i in int(jam[1]):
			out["wrecks"].append({"type": CountryPlan.WRECK_TYPES[rng.randi_range(0, CountryPlan.WRECK_TYPES.size() - 1)],
					"pos": Vector3(262.0 + rng.randf_range(-6.0, 6.0), 0, float(jam[0]) + (i - int(jam[1]) / 2.0) * 7.0 + rng.randf_range(-1.5, 1.5)),
					"yaw": rng.randf_range(-0.7, 0.7) + (PI if rng.randf() < 0.5 else 0.0),
					"id": "far_wreck_%d" % out["wrecks"].size(), "table": "highway_wreck", "building": ""})


## A sign at each far junction and barriers across each road where it leaves the map.
static func _add_signs(out: Dictionary, rng: RandomNumberGenerator) -> void:
	var g := WorldMap.graph()
	for n in (g["nodes"] as Array).size():
		var at: Vector2 = g["nodes"][n]
		if (g["adj"][n] as Array).size() >= 3 and not WorldMap.HEART.grow(2.0).has_point(at):
			var spot := at + Vector2(8.5, 8.5)
			if not WorldMap.on_road(spot, 1.5):
				out["outdoor"].append({"kind": "road_sign", "pos": Vector3(spot.x, 0, spot.y), "yaw": rng.randf_range(0, TAU), "scale": 1.0})
	for exit: String in WorldMap.EXITS:
		var at: Vector2 = WorldMap.EXITS[exit]
		var near := WorldMap.nearest(at.move_toward(Vector2.ZERO, 1.0))
		var inward := ((g["nodes"][near["a"]] as Vector2) + (g["nodes"][near["b"]] as Vector2) - at * 2.0).normalized()
		var across := Vector2(-inward.y, inward.x)
		var width := WorldMap._width_at(at)
		var c := at + inward * CountryPlan.BARRIER_INSET
		var count := ceili(width / 2.0) + 1
		for k in range(-count / 2, count / 2 + 1):
			var p := c + across * (k * 2.05)
			out["outdoor"].append({"kind": "concrete_barrier", "pos": Vector3(p.x, 0, p.y), "yaw": atan2(-across.y, across.x), "scale": 1.0})


## Who's about: the mine and the oil field have a crowd each, spread out so you can take them a few at a time.
static func _add_crowd(out: Dictionary, rng: RandomNumberGenerator) -> void:
	for group: Array in [[Vector2(-580, -850), 70.0, 7, 2], [Vector2(790, -270), 80.0, 7, 2]]:
		var placed := 0
		var tries := 0
		while placed < int(group[2]) and tries < 200:
			tries += 1
			var p: Vector2 = group[0] + Vector2.from_angle(rng.randf_range(0.0, TAU)) * sqrt(rng.randf()) * float(group[1])
			if _clear_spots(Rect2(p - Vector2(2, 2), Vector2(4, 4))).size() > 0:
				continue
			out["yard_zombies"].append({"type": "runner" if placed < int(group[3]) else "shambler", "pos": Vector3(p.x, 0.0, p.y),
					"facing": Vector3(0, 0, 1).rotated(Vector3.UP, rng.randf_range(0.0, TAU)), "building": ""})
			placed += 1


# --- The old railway ----------------------------------------------------------------------------------------------

## Every square of line `id`, from its far end to the rail yard: [{cell, side}], each facing on along the line (a corner
## faces the way it goes on, so it bends by itself: Railway).
static func line(id: String) -> Array:
	var out: Array = []
	var pts: Array = LINES[id]
	for i in pts.size() - 1:
		var step := (Vector2i(pts[i + 1]) - Vector2i(pts[i])).sign()
		var side := Factory.DIRS.find(step)
		var c: Vector2i = pts[i]
		while c != pts[i + 1]:
			out.append({"cell": c, "side": side})
			c += step
		if i == pts.size() - 2:
			out.append({"cell": c, "side": side})
	return out


## The track that's still there: every line less its gaps. The same for a seed.
static func old_track(seed_value: int) -> Array:
	var out: Array = []
	for id: String in LINES:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, "old_rail", id])
		var all := line(id)
		var corners: Array = LINES[id]
		var next := GAP_FREE + rng.randi_range(4, GAP_EVERY.x)
		var gone := 0
		for i in all.size():
			if gone == 0 and i >= next and i < all.size() - GAP_FREE:
				gone = rng.randi_range(GAP_LONG.x, GAP_LONG.y)
				next = i + gone + rng.randi_range(GAP_EVERY.x, GAP_EVERY.y)
			if gone > 0:
				gone -= 1
				if not corners.any(func(c: Vector2i) -> bool: return absi(c.x - all[i]["cell"].x) + absi(c.y - all[i]["cell"].y) < 3):
					continue  # the corners stand: they show which way it went
			out.append(all[i])
	return out


## Whether `p` (x, z) is on the old railway's way (its gaps too): nothing grows or stands there.
static func near_old_rail(p: Vector2, margin: float = RAIL_CLEAR) -> bool:
	for id: String in LINES:
		var pts: Array = LINES[id]
		for i in pts.size() - 1:
			var a := (Vector2(pts[i]) + Vector2(0.5, 0.5)) * BuildGrid.GRID
			var b := (Vector2(pts[i + 1]) + Vector2(0.5, 0.5)) * BuildGrid.GRID
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < margin:
				return true
	return false
