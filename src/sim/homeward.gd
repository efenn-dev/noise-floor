class_name Homeward
extends RefCounted
## The East Yard demonstration unit has its own standby battery. It counts movement,
## not vital signs. World state runs on the host. Tuning and the dial stay local.

const GATE := Vector3(29, 0, 7)
const PAD := 2.4
const SENSOR := 19.0
const LINK := 64.0
const FIX := 8.0
const RELAY := 12.0
const BANDS := ["scrap_heap", "timber", "well", "fuel_tank", "coal_seam", "oil_seep"]
const NAMES := ["SCRAP", "TIMBER", "WATER", "FUEL", "COAL", "OIL"]

var total := 0
var installed := true
var pa_left := 0.0
var _fixes := {} # player slot -> seconds remaining
var _seen := {} # current live id -> OUTSIDE, INSIDE or COUNTED
enum { OUTSIDE, INSIDE, COUNTED }


## Resolve the site before the navigation bake. A pre-existing base or parked
## truck takes priority. The decision is saved so a joining player gets the same gate.
func site(grid: BuildGrid, save: Dictionary) -> void:
	var area := Rect2i(BuildGrid.world_to_cell(GATE) - Vector2i.ONE, Vector2i(3, 3))
	if save.has("homeward"):
		installed = save.homeward.get("installed", true)
	elif not save.is_empty():
		for p: Dictionary in save.get("pieces", []):
			var cell := Vector2i(int(p.cell[0]), int(p.cell[1]))
			if BuildGrid.level_of(cell) <= 1 and area.has_point(BuildGrid.ground_cell(cell)):
				installed = false
		var people: Array = save.get("players", [])
		for person: Dictionary in (people if not people.is_empty() else [save]):
			if person.has("player_pos") and _near_pad(person.player_pos, 3.5):
				installed = false
		for car: Dictionary in save.get("vehicles", {}).values():
			if _near_pad(car.pos, 5.5):
				installed = false
	grid.reserved_pad = area if installed else Rect2i()


func _near_pad(v: Array, radius: float) -> bool:
	return Vector3(v[0], v[1], v[2]).distance_to(GATE) < radius


func linked(pos: Vector3) -> bool:
	return installed and pos.distance_squared_to(GATE) <= LINK * LINK


func remaining(slot: int) -> float:
	return _fixes.get(slot, 0.0)


func blocked(w: SimWorld, relay: bool) -> String:
	if w.player.dead or w.player.asleep or w.players[w.active].away or w.vehicles.driving != "" or not w.player_pos.is_finite():
		return "Use the locator on foot"
	if relay and not linked(w.player_pos):
		return "East Yard PA out of range"
	if (pa_left if relay else remaining(w.active)) > 0.0:
		return "PA recharging" if relay else "Already ranging"
	return ""


func pulse(w: SimWorld, relay: bool) -> String:
	var reason := blocked(w, relay)
	if reason == "":
		if relay:
			pa_left = RELAY
			w.noise.emit(GATE, 56.0, "homeward_pa")
		else:
			_fixes[w.active] = FIX
			w.noise.emit(w.player_pos, 49.0, "wayline_ping")
	return reason


func tick(w: SimWorld, dt: float) -> void:
	pa_left = move_toward(pa_left, 0.0, dt)
	for i: int in _fixes.keys():
		if _fixes[i] <= dt:
			_fixes.erase(i)
		else:
			_fixes[i] -= dt
	if not installed:
		return
	# Keep a small history only for those near the pad or already counted and still alive.
	# One person cannot be rescued twice by walking in circles. Corpses never trip it.
	for id: int in _seen.keys():
		if not w.horde.zombies.has(id):
			_seen.erase(id)
	for id: int in w.horde.zombies:
		if _seen.get(id) == COUNTED:
			continue
		var z: ZombieBrain = w.horde.zombies[id]
		var d := z.pos - GATE
		if z.is_dead() or d.length_squared() > SENSOR * SENSOR:
			_seen.erase(id)
		elif absf(d.y) > 1.4 or absf(d.x) > PAD or absf(d.z) > PAD:
			_seen[id] = OUTSIDE
		elif _seen.get(id) == OUTSIDE and w.noise.walls_between(GATE, z.pos, true) == 0:
			_seen[id] = COUNTED
			total += 1
		else:
			_seen[id] = INSIDE


## The same range and unobstructed sight test as an ordinary motion sensor.
func contacts(w: SimWorld) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if linked(w.player_pos):
		for z: ZombieBrain in w.horde.zombies.values():
			if not z.is_dead() and GATE.distance_squared_to(z.pos) <= SENSOR * SENSOR \
					and w.noise.walls_between(GATE, z.pos, true) == 0:
				result.append(z.pos)
	return result


## Tune to permanent deposits actually present in this save. A loose pile
## isn't a place to site an extractor. The bearing leads to the yellow mark.
func reading(w: SimWorld, band: String) -> Dictionary:
	var best := INF
	var node := {}
	for n: Dictionary in w.resource_nodes:
		if n.kind != band or n.extractor == "":
			continue
		var d := w.player_pos.distance_squared_to(n.pos)
		if d < best:
			best = d
			node = n
	if node.is_empty():
		return {}
	var offset: Vector3 = node.pos - w.player_pos
	var flat := Vector2(offset.x, offset.z)
	var fix := {"id": node.id, "direction": flat.normalized(),
			"strength": clampf(1.0 / (1.0 + flat.length() * 0.027), 0.04, 1.0),
			"near": minf(flat.length(), w.player_pos.distance_to(node.prop_pos)) <= SimWorld.GATHER_REACH}
	if remaining(w.active) > 0.0:
		fix["metres"] = flat.length()
	return fix


func panel() -> Dictionary:
	return {"total": total, "pa": pa_left, "fixes": _fixes.duplicate()}


func set_panel(d: Dictionary) -> void:
	total = maxi(0, int(d.get("total", 0)))
	pa_left = clampf(float(d.get("pa", 0)), 0, RELAY)
	_fixes.clear()
	for slot: Variant in d.get("fixes", {}):
		_fixes[int(slot)] = clampf(float(d.fixes[slot]), 0, FIX)


func to_dict() -> Dictionary:
	var d := panel()
	d["installed"] = installed
	d["seen"] = _seen.duplicate()
	return d


func load_dict(d: Dictionary) -> void:
	set_panel(d)
	installed = d.get("installed", installed)
	_seen.clear()
	for id: Variant in d.get("seen", {}):
		_seen[int(id)] = int(d.seen[id])
