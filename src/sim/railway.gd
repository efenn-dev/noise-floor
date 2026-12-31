class_name Railway
extends RefCounted
## The first railway (Emmitt: "rails we can build to transport goods"): track laid a square at a time like belts, two
## stations on it, and a cart that runs between them by itself.
##
## Track: a "rail" piece has two ends. They point ahead and behind until something beside it needs one: then that end
## bends round to it (settle()). So a corner makes itself, two lines side by side stay apart, and which way a square
## was laid doesn't matter to the cart. A station is a square of track that never bends, with a crane over it. No
## points or crossings: every end meets one other end or nothing. A wall across the line parts it (BLOCKS); a door
## doesn't.
##
## Stations: two that unbroken track joins become a pair. One LOADS the cart from the storage crates within `range`, the
## other UNLOADS it into the crates by it (each up to Factory.STORAGE_FROM_BELT_CAP); swap() turns the line round. The
## first you build loads, the next unloads, and so on.
##
## The cart comes with the pair. With anything aboard it goes to the station that unloads, empty to the one that loads,
## and stops `interval` seconds at each. It keeps the squares of its way (`cells`), so it can stand on a broken line
## until you mend it, and it waits for anyone standing on the track ahead. Running, it makes a noise zombies hear.
## Taking a station down takes the cart with it, and what it carried comes back (SimWorld._on_piece_removed).
## Numbers: the rail_station entry in data/buildables.json.

const TRACK := ["rail", "rail_station"]  # the kinds a cart can run on
const BLOCKS := ["wall", "window", "barricade", "fence"]
const BEND := PI / 2.0     # metres through a bent square: a quarter circle of 1 m
const WHEELS := 0.5        # the cart's axles are this far before and behind its middle
const PULL := 2.0          # m/s2: how it gathers speed and slows for a station
const BRAKES := 12.0       # and how hard it stops for somebody on the track
const CREEP := 0.4         # m/s: the least it moves at, so it always reaches the end
const CLEAR := 1.5         # it stops this far from somebody ahead (its nose is 0.95 m from its middle)
const BESIDE := 0.85       # nearer the line than this is in its way

var data: GameData
var build: BuildGrid
## Set by SimWorld: (at: Vector3, reach: float) -> the storage crates' Inventories within reach of `at`, nearest first.
var crates_near: Callable
## Set by SimWorld: () -> where everyone alive stands (Array of Vector3): the cart doesn't run people over.
var people: Callable
## Station key -> {n: which was built first, load: does it load the cart (else it unloads it)}.
var stations: Dictionary = {}
## The pair's older station -> {to: the other one, cells: the squares from the first to the other, d: metres along them,
## v: m/s (below 0: coming back), cargo: {item: count}, wait: seconds, why: "" | "broken" | "person"}.
var carts: Dictionary = {}
var delivered := 0  # items unloaded, ever
var _count := 0  # stations built, ever
var _ends: Dictionary = {}  # cell -> [the side its front end opens to, the side its back end does]
var _joined: Dictionary = {}  # cell -> [is the front end joined to another square's, is the back end]
var _settled := -1  # build.changes when the ends were worked out
var _paired := -1  # and when the stations were paired
var _ways: Dictionary = {}  # cart key -> {cells, at: metres to each square's start, length, y: the floor at each}


func _init(p_data: GameData, p_build: BuildGrid) -> void:
	data = p_data
	build = p_build
	build.piece_added.connect(_on_added)


func cfg() -> Dictionary:
	return data.buildables["rail_station"]


func _on_added(key: String) -> void:
	if build.kind_of(build.pieces[key]["id"]) != "rail_station" or stations.has(key):
		return
	var loads := 0
	for k: String in stations:
		loads += 1 if stations[k]["load"] else -1
	_count += 1
	stations[key] = {"n": _count, "load": loads <= 0}


## A station came down: its cart goes with it. Returns {cargo: {item: count}, at: Vector3} ({} if it had no cart).
func removed(key: String) -> Dictionary:
	stations.erase(key)
	for k: String in carts.keys():
		if k == key or carts[k]["to"] == key:
			var out := {"cargo": carts[k]["cargo"], "at": cart_at(k)["pos"]}
			_forget(k)
			return out
	return {}


func _forget(key: String) -> void:
	carts.erase(key)
	_ways.erase(key)


# --- The track ---------------------------------------------------------------------------------------------------

func is_track(cell: Vector2i) -> bool:
	return build.kind_of(str(build.pieces.get(_key(cell), {}).get("id", ""))) in TRACK


static func _key(cell: Vector2i) -> String:
	return "o:%d:%d" % [cell.x, cell.y]


## The two sides (N, E, S, W) the track on `cell` opens to, front end first. [] where there's none.
func ends(cell: Vector2i) -> Array:
	settle()
	return _ends.get(cell, [])


## Is each of them joined to the next square's?
func joined(cell: Vector2i) -> Array:
	settle()
	return _joined.get(cell, [])


## Works out how the track joins up, if a piece has come or gone since the last time.
func settle() -> void:
	if _settled == build.changes:
		return
	_settled = build.changes
	var worked := _join_up(Vector2i.ZERO, -1, "")
	_ends = worked[0]
	_joined = worked[1]


## Which ends meet, as if piece `id` also stood on `extra_cell` facing `extra_side` (id "": nothing extra). Returns
## [cell -> two sides, cell -> two bools].
## First every pair of squares whose straight ends point at each other. Then an end still open that points at a
## square lying across it bends one of that square's open ends round: the one with nothing beyond it, or else the back
## one when the line runs into it (the front one when it runs away from it), as a belt would.
func _join_up(extra_cell: Vector2i, extra_side: int, id: String) -> Array:
	var open := {}
	var fixed := {}  # stations: they never bend
	for kind: String in TRACK:
		for key: String in build._by_kind.get(kind, {}):
			var p: Dictionary = build.pieces[key]
			open[p["cell"]] = [int(p["side"]), (int(p["side"]) + 2) % 4]
			if kind == "rail_station":
				fixed[p["cell"]] = true
	if id != "":
		open[extra_cell] = [extra_side, (extra_side + 2) % 4]
		if build.kind_of(id) == "rail_station":
			fixed[extra_cell] = true
	var met := {}
	for cell: Vector2i in open:
		met[cell] = [false, false]
	var across := []  # [0 if its front points there, cell, end]
	for cell: Vector2i in open:
		for e in 2:
			var side: int = open[cell][e]
			var next: Vector2i = cell + Factory.DIRS[side]
			if not open.has(next) or walled(cell, side):
				continue
			if open[next].has((side + 2) % 4):
				met[cell][e] = true
			elif not fixed.has(next):
				across.append([e, cell, side])
	across.sort()
	for a: Array in across:
		var from: Vector2i = a[1]
		var at: Vector2i = from + Factory.DIRS[a[2]]
		if open[from][a[0]] != a[2] or met[from][a[0]]:
			continue  # that end has been bent another way since
		var best := -1
		var best_score := 99
		for e in 2:
			if met[at][e]:
				continue
			var beyond: Vector2i = at + Factory.DIRS[open[at][e]]
			var score := (2 if open.has(beyond) and not walled(at, open[at][e]) else 0) + (0 if e != a[0] else 1)
			if score < best_score:
				best_score = score
				best = e
		if best < 0:
			continue
		open[at][best] = (int(a[2]) + 2) % 4
		met[at][best] = true
		met[from][a[0]] = true
	return [open, met]


## Is there a wall across the way out of `cell` on `side`?
func walled(cell: Vector2i, side: int) -> bool:
	var edge := BuildGrid.canonical_edge(cell, side)
	var key := BuildGrid.key_for_wall_edge(edge[0], edge[1])
	return build.pieces.has(key) and build.kind_of(build.pieces[key]["id"]) in BLOCKS


## How many ends of a piece laid on `cell` facing `side` would join the track there: 0, 1 or 2.
func would_join(id: String, cell: Vector2i, side: int) -> int:
	var met: Array = _join_up(cell, side, id)[1][cell]
	return int(met[0]) + int(met[1])


## The way a new square goes on `cell` to carry the line on: away from an open end that points here, or else out of the
## side of a line's last square, which bends to it. -1: there's no open end beside it.
func snap_facing(cell: Vector2i) -> int:
	settle()
	for bends: bool in [false, true]:
		for d in 4:
			var beside: Vector2i = cell + Factory.DIRS[d]
			if not _ends.has(beside) or walled(cell, d):
				continue
			for e in 2:
				if not _joined[beside][e] and (_ends[beside][e] == (d + 2) % 4 or (bends
						and build.kind_of(build.pieces[_key(beside)]["id"]) == "rail")):
					return (d + 2) % 4
	return -1


## The squares from station `key` out of its end `e` to the next station, both ends included. [] if it isn't joined to one.
func way_from(key: String, e: int) -> Array[Vector2i]:
	settle()
	var none: Array[Vector2i] = []
	var at: Vector2i = build.pieces[key]["cell"]
	var out: Array[Vector2i] = [at]
	while _joined.has(at) and _joined[at][e]:
		var side: int = _ends[at][e]
		at += Factory.DIRS[side]
		if at == out[0]:
			return none  # round in a circle
		out.append(at)
		if stations.has(_key(at)):
			return out
		e = 1 if _ends[at][0] == (side + 2) % 4 else 0  # out by the other end
	return none


# --- The pairs and their carts --------------------------------------------------------------------------------------

## Pairs up stations that track joins: pairs that already share a cart first, then the oldest with the nearest.
func _pair() -> void:
	_ways.clear()
	var taken := {}
	for key: String in carts:
		var c: Dictionary = carts[key]
		c["why"] = "broken"
		for e in 2:
			var way := way_from(key, e)
			if not way.is_empty() and _key(way[-1]) == c["to"] and (c["why"] == "broken" or way.size() < c["cells"].size()):
				c["why"] = ""
				_take_way(key, c, way)
				taken[key] = true
				taken[c["to"]] = true
	var keys := stations.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return stations[a]["n"] < stations[b]["n"])
	for key: String in keys:
		if taken.has(key):
			continue
		var best: Array[Vector2i] = []
		for e in 2:
			var way := way_from(key, e)
			if not way.is_empty() and not taken.has(_key(way[-1])) and (best.is_empty() or way.size() < best.size()):
				best = way
		if best.is_empty():
			continue
		var other := _key(best[-1])
		taken[key] = true
		taken[other] = true
		var cargo := {}
		for k: String in carts.keys():  # a cart left on a broken line of theirs: what it carried goes on the new one
			if k in [key, other] or carts[k]["to"] in [key, other]:
				for item: String in carts[k]["cargo"]:
					cargo[item] = int(cargo.get(item, 0)) + int(carts[k]["cargo"][item])
				_forget(k)
		if stations[key]["load"] == stations[other]["load"]:
			stations[other]["load"] = not stations[key]["load"]
		carts[key] = {"to": other, "cells": best, "d": 0.0, "v": 0.0, "cargo": cargo, "wait": float(cfg()["interval"]), "why": ""}
		carts[key]["d"] = _stop_at(key, true)


## The line between a pair has changed: the cart stays on the square it was on, or starts again where it loads.
func _take_way(key: String, c: Dictionary, way: Array[Vector2i]) -> void:
	if c["cells"] == way:
		return
	var on: Vector2i = c["cells"][_square(key, c["d"])]
	c["cells"] = way
	_ways.erase(key)
	var i := way.find(on)
	c["v"] = 0.0
	c["d"] = _stop_at(key, true) if i < 0 else _middle(key, i)


## The pair a station belongs to, by its cart's key ("" for none).
func line_of(station: String) -> String:
	for key: String in carts:
		if key == station or carts[key]["to"] == station:
			return key
	return ""


## Where on its way (metres) the station that loads (or unloads) the cart is.
func _stop_at(key: String, loads: bool) -> float:
	return 0.0 if stations.get(key, {}).get("load", true) == loads else length_of(key)


## Everything one tick does: pair up what's been built, then run each cart.
func tick(dt: float) -> void:
	if _paired != build.changes:
		_paired = build.changes
		_pair()
	if carts.is_empty():
		return
	var about: Array = people.call() if people.is_valid() else []
	for key: String in carts:
		var c: Dictionary = carts[key]
		if c["why"] == "broken":
			c["v"] = 0.0
			continue
		c["why"] = ""
		var goal := _stop_at(key, (c["cargo"] as Dictionary).is_empty())
		if is_equal_approx(c["d"], goal):
			c["d"] = goal
			c["v"] = 0.0
			c["wait"] -= dt
			if c["wait"] <= 0.0:
				c["wait"] = float(cfg()["interval"])
				if (c["cargo"] as Dictionary).is_empty():
					_load(key, c)
				else:
					_unload(key, c)
			continue
		var way := signf(goal - c["d"])
		var left := absf(goal - c["d"])
		if _someone_ahead(key, c, way, left, about):
			c["why"] = "person"
			c["v"] = move_toward(c["v"], 0.0, BRAKES * dt)
		else:
			var want := maxf(CREEP, minf(float(cfg()["speed"]), sqrt(2.0 * PULL * left)))
			c["v"] = way * (want if absf(c["v"]) > want and c["v"] * way > 0.0 else move_toward(maxf(c["v"] * way, 0.0), want, PULL * dt))
		c["d"] = move_toward(c["d"], goal, absf(c["v"]) * dt)
		if is_equal_approx(c["d"], goal):
			c["d"] = goal
			c["v"] = 0.0
			c["wait"] = float(cfg()["interval"])


func _someone_ahead(key: String, c: Dictionary, way: float, left: float, about: Array) -> bool:
	var stop: float = CLEAR + c["v"] * c["v"] / (2.0 * BRAKES)
	stop = minf(stop, left + 0.3)  # somebody past the end of its run isn't in its way
	var here: Vector3 = place(key, c["d"])[0]
	for p: Vector3 in about:
		if absf(p.y - here.y) > 1.5 or p.distance_to(here) > stop + BESIDE:
			continue
		var ahead := 0.6  # from its nose to where it could stop
		while true:
			ahead = minf(ahead, stop)
			var off: Vector3 = p - place(key, c["d"] + way * ahead)[0]
			if Vector2(off.x, off.z).length() < BESIDE:
				return true
			if ahead >= stop:
				break
			ahead += 0.7
	return false


func _load(key: String, c: Dictionary) -> void:
	var room := int(cfg()["cap"])
	for inv: Inventory in _crates(key, true):
		for item: String in inv.items():
			var n := mini(inv.count(item), room)
			if n > 0 and inv.remove(item, n):
				c["cargo"][item] = int(c["cargo"].get(item, 0)) + n
				room -= n


func _unload(key: String, c: Dictionary) -> void:
	for inv: Inventory in _crates(key, false):
		var space := Factory.STORAGE_FROM_BELT_CAP - Carts._total(inv)
		for item: String in (c["cargo"] as Dictionary).keys():
			var n := mini(int(c["cargo"][item]), space)
			if n <= 0:
				break
			inv.add(item, n)
			delivered += n
			space -= n
			c["cargo"][item] = int(c["cargo"][item]) - n
			if int(c["cargo"][item]) <= 0:
				c["cargo"].erase(item)


## The crates (Inventories) a pair's station serves: the one that loads, or the one that unloads. A crate both could
## reach (a very short line) belongs to the one that loads, so nothing goes round and round.
func _crates(key: String, loads: bool) -> Array:
	var here := key if stations.get(key, {}).get("load", true) == loads else str(carts[key]["to"])
	if not build.pieces.has(here):
		return []  # a joiner's copy, between two refreshes
	var found: Array = crates_near.call(build.piece_center(here), float(cfg()["range"]))
	if loads:
		return found
	var theirs := _crates(key, true)
	return found.filter(func(inv: Inventory) -> bool: return not theirs.has(inv))


## E on a station: the line runs the other way round. Returns the message.
func swap(key: String) -> String:
	if not stations.has(key):
		return ""
	var line := line_of(key)
	stations[key]["load"] = not stations[key]["load"]
	if line != "":
		var other: String = line if key != line else carts[line]["to"]
		stations[other]["load"] = not stations[key]["load"]
	return "This station now %s the cart" % ("LOADS" if stations[key]["load"] else "UNLOADS")


# --- Where the cart is ----------------------------------------------------------------------------------------------

func _way(key: String) -> Dictionary:
	if not _ways.has(key):
		var cells: Array = carts[key]["cells"]
		var at := PackedFloat32Array()
		var y := PackedFloat32Array()
		var run := 0.0
		for i in cells.size():
			at.append(run)
			run += _span(cells, i)
			y.append(BuildGrid.cell_mid(cells[i]).y + (build.foundation_top() if build.has_floor(cells[i]) else 0.0))
		_ways[key] = {"cells": cells, "at": at, "length": run, "y": y}
	return _ways[key]


## Metres of the way inside its square i: half a square at each station, a quarter circle round a corner.
static func _span(cells: Array, i: int) -> float:
	if i == 0 or i == cells.size() - 1:
		return BuildGrid.GRID / 2.0
	return BuildGrid.GRID if cells[i] - cells[i - 1] == cells[i + 1] - cells[i] else BEND


func length_of(key: String) -> float:
	return _way(key)["length"]


## Which square of its way `d` metres along is.
func _square(key: String, d: float) -> int:
	return clampi((_way(key)["at"] as PackedFloat32Array).bsearch(d, false) - 1, 0, carts[key]["cells"].size() - 1)


## How far along the middle of square i is.
func _middle(key: String, i: int) -> float:
	var cells: Array = carts[key]["cells"]
	return 0.0 if i == 0 else length_of(key) if i == cells.size() - 1 else _way(key)["at"][i] + _span(cells, i) / 2.0


## [the spot `d` metres along (on the track's bed), which way the line runs there]. Off either end it carries straight on.
func place(key: String, d: float) -> Array:
	var way := _way(key)
	var cells: Array = way["cells"]
	var i := _square(key, d)
	var last := cells.size() - 1
	var mid := BuildGrid.cell_mid(cells[i])
	mid.y = way["y"][i]
	var came := _flat(cells[i] - cells[i - 1]) if i > 0 else _flat(cells[1] - cells[0])
	var goes := _flat(cells[i + 1] - cells[i]) if i < last else came
	var on := d - float(way["at"][i])  # metres into this square
	if i == 0 or i == last:
		return [mid + came * (on if i == 0 else on - BuildGrid.GRID / 2.0), came]
	var f := on / _span(cells, i)
	var y: float = lerpf((way["y"][i - 1] + way["y"][i]) / 2.0, mid.y, f * 2.0) if f < 0.5 \
			else lerpf(mid.y, (way["y"][i + 1] + way["y"][i]) / 2.0, f * 2.0 - 1.0)
	if came == goes:
		return [Vector3(mid.x, y, mid.z) + came * (on - BuildGrid.GRID / 2.0), came]
	var a := f * PI / 2.0
	var at := mid - came + goes - goes * cos(a) + came * sin(a)  # round the corner the two sides share
	return [Vector3(at.x, y, at.z), goes * sin(a) + came * cos(a)]


static func _flat(d: Vector2i) -> Vector3:
	return Vector3(d.x, 0, d.y)


## Where a pair's cart is: {pos (on the track's bed), yaw (radians; its front is always the end toward the pair's other
## station, so it backs up instead of turning round), moving}. `d`: somewhere else along its way (the view's in-between).
func cart_at(key: String, d: float = INF) -> Dictionary:
	var c: Dictionary = carts[key]
	if is_inf(d):
		d = c["d"]
	var back: Vector3 = place(key, d - WHEELS)[0]
	var front: Vector3 = place(key, d + WHEELS)[0]
	var dir := (front - back).normalized()
	return {"pos": (front + back) / 2.0, "yaw": atan2(-dir.x, -dir.z), "moving": absf(c["v"]) > 0.01}


## Moving carts, as noise sources: {pos, loudness, key (its older station), kind "rail_cart"}.
func noise_sources() -> Array:
	var out := []
	for key: String in carts:
		if absf(carts[key]["v"]) > 0.01:
			out.append({"pos": cart_at(key)["pos"] + Vector3(0, 0.5, 0), "loudness": float(cfg()["loudness"]),
					"key": key, "kind": "rail_cart"})
	return out


# --- In words -------------------------------------------------------------------------------------------------------

## How a station is doing, for its lamp: "alone" (no track to another), "broken", "stuck" (nothing to load, or nowhere to
## put it) or "ok".
func state(key: String) -> String:
	var line := line_of(key)
	if line == "":
		return "alone"
	var c: Dictionary = carts[line]
	if c["why"] == "broken":
		return "broken"
	var empty: bool = (c["cargo"] as Dictionary).is_empty()
	return "stuck" if is_equal_approx(c["d"], _stop_at(line, empty)) and _trouble(line, empty) != "" else "ok"


## Why a cart standing at a station can't load (or unload), or "".
func _trouble(line: String, loads: bool) -> String:
	var found := _crates(line, loads)
	if found.is_empty():
		return "no storage crate within %d m to %s" % [int(cfg()["range"]), "load from" if loads else "unload into"]
	for inv: Inventory in found:
		var n := Carts._total(inv)
		if (n > 0) if loads else (n < Factory.STORAGE_FROM_BELT_CAP):
			return ""
	return "nothing in the crates here to load yet" if loads else "the crates here are full"


## A station's state in a few words, for the look-at line.
func status(key: String) -> String:
	if not stations.has(key):
		return ""
	var what := "LOADS from the crates here" if stations[key]["load"] else "UNLOADS into the crates here"
	var line := line_of(key)
	if line == "":
		return what + " · no track to another station yet"
	var c: Dictionary = carts[line]
	if c["why"] == "broken":
		return what + " · the track is broken"
	var aboard := Carts._count(c["cargo"])
	var load_text := "%d item%s" % [aboard, "" if aboard == 1 else "s"]
	if c["why"] == "person":
		return what + " · cart waiting: someone's on the track"
	if is_equal_approx(c["d"], _stop_at(line, aboard == 0)):
		var here: bool = stations[key]["load"] == (aboard == 0)
		var trouble := _trouble(line, aboard == 0)
		if trouble != "":
			return what + " · " + (trouble if here else "cart waiting at the other station")
		return what + " · cart %s%s" % ["loading" if aboard == 0 else "unloading", "" if here else " at the other station"]
	return what + (" · cart on its way with " + load_text if aboard > 0 else " · cart coming back for more")


## A square of track in a few words, for the look-at line.
func track_words(cell: Vector2i) -> String:
	var met := joined(cell)
	if met.is_empty():
		return ""
	for e in 2:
		if walled(cell, _ends[cell][e]):
			return "a wall is across it"
	return "joined at both ends" if met[0] and met[1] else "one end open" if met[0] or met[1] else "both ends open"


# --- Saves and the joiner's copy --------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out := {"stations": stations.duplicate(true), "carts": {}, "delivered": delivered, "count": _count}
	for key: String in carts:
		var c: Dictionary = (carts[key] as Dictionary).duplicate(true)
		c["cells"] = _flat_list(c["cells"])
		out["carts"][key] = c
	return out


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	_count = maxi(_count, int(d.get("count", 0)))
	for key: String in d.get("stations", {}):
		if stations.has(key):
			var s: Dictionary = d["stations"][key]
			stations[key] = {"n": int(s.get("n", 0)), "load": bool(s.get("load", true))}
	carts = {}
	_ways = {}
	for key: String in d.get("carts", {}):
		var saved: Dictionary = d["carts"][key]
		var cells := _to_cells(saved.get("cells", []))
		if not stations.has(key) or not stations.has(str(saved.get("to", ""))) or cells.size() < 2:
			continue
		var cargo := {}
		for item: String in saved.get("cargo", {}):
			cargo[item] = int(saved["cargo"][item])
		carts[key] = {"to": str(saved["to"]), "cells": cells, "d": float(saved.get("d", 0.0)), "v": float(saved.get("v", 0.0)),
				"cargo": cargo, "wait": float(saved.get("wait", 0.0)), "why": str(saved.get("why", ""))}
	delivered = int(d.get("delivered", 0))
	_paired = -1


## What a joiner is told only when it changes: the stations, each line and its squares.
func lines() -> Dictionary:
	var out := {"stations": stations.duplicate(true), "carts": {}, "delivered": delivered}
	for key: String in carts:
		out["carts"][key] = [carts[key]["to"], _flat_list(carts[key]["cells"])]
	return out


func set_lines(v: Dictionary) -> void:
	stations = v["stations"]
	delivered = int(v["delivered"])
	var was := carts
	carts = {}
	_ways = {}
	for key: String in v["carts"]:
		var c: Dictionary = was.get(key, {"d": 0.0, "v": 0.0, "cargo": {}, "wait": 0.0, "why": ""})
		c["to"] = str(v["carts"][key][0])
		c["cells"] = _to_cells(v["carts"][key][1])
		carts[key] = c


## And what it's told every refresh: where each cart is, how fast, with what aboard.
func running() -> Dictionary:
	var out := {}
	for key: String in carts:
		var c: Dictionary = carts[key]
		out[key] = [c["d"], c["v"], (c["cargo"] as Dictionary).duplicate(), c["wait"], c["why"]]
	return out


func set_running(v: Dictionary) -> void:
	for key: String in v:
		if carts.has(key):
			var c: Dictionary = carts[key]
			c["d"] = float(v[key][0])
			c["v"] = float(v[key][1])
			c["cargo"] = v[key][2]
			c["wait"] = float(v[key][3])
			c["why"] = str(v[key][4])


static func _flat_list(cells: Array) -> Array:
	var out := []
	for c: Vector2i in cells:
		out.append(c.x)
		out.append(c.y)
	return out


static func _to_cells(flat: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2i(int(flat[i]), int(flat[i + 1])))
	return out
