class_name PowerGrid
extends RefCounted
## Electricity. Generators (burn fuel, loud), solar panels (silent, daylight only) and power poles form
## networks with the machines that need power, joined by the power lines you run yourself (Emmitt: "like in Satisfactory
## where you have to connect power poles across large distances"):
##   * `wires`: one line joins two powered pieces, no longer than the shorter `reach` of the two (a pole or a machine
##     30 m, a power tower 120 m between towers); a pole or a tower takes several, everything else one (`room_on`)
##   * electric fences that touch share their power, so a run of fence needs one line
## Until 2026-12-31 everything near a pole was joined by itself. `wire_nearby` lays real lines by that old rule: once for
## a save from before, and for demo bases and tests.
## Each network adds up supply and demand every tick. If demand is more than supply, it browns out:
## every machine on it stops. Solar is used first (it's free); generators cover the rest and burn fuel
## in proportion to that load. An idle generator burns nothing and makes no noise.
## Machines that draw no watts (rain collector, planter) don't need power at all.

const DEVICE_REACH := 3.0  # the old rule: what stood this close was joined...
const POLE_NEAR := 12.0    # ...and a pole joined everything this near. Still how near the water tower's pump needs one.
const DEVICE_WIRES := 1    # lines a machine, generator or anything else that isn't a pole takes
const MAX_CANS := 10

var data: GameData
## Set by SimWorld (M12): Dampened Gears makes generators quieter.
var skills: Skills
var build: BuildGrid
var factory: Factory
## Debug/tests: every machine is powered.
var free := false
## Generators: piece key -> {cans: int, fuel: float (seconds of full load left in the open can),
##   running: bool, load: float 0..1, muffled: bool, boxed: bool (F5: a sound box over the muffler)}
var generators: Dictionary = {}
## Networks after the last tick: [{keys: Array, supply: float, demand: float, brownout: bool, sources: int}]
var networks: Array = []
## The power lines: wire_id(a, b) -> [key a, key b, how many lots of the power line's cost it took (0: laid free)].
var wires: Dictionary = {}
var wire_changes := 0  # goes up with every line laid or taken off (the world draws them again)
var _wired: Dictionary = {}  # piece key -> the ids of the lines on it
var _network_of: Dictionary = {}  # piece key -> index into networks
## M15: pieces a sensor's quiet mode has switched off (machines and generators): key -> true. Set by Automation.
var switched_off: Dictionary = {}
## M15: whether a powered piece that isn't a machine (turret, floodlight, noisemaker, fence, repair station)
## wants power this tick: key -> bool (missing = true). Set by Defense and Automation.
var wants: Dictionary = {}
var _on: Dictionary = {}  # key -> it has power this tick (see is_powered)
## M17a: loads that aren't build pieces (the water tower's pump): id -> {pos: Vector3, watts: float, on: bool}.
## One joins the network of the nearest powered piece that reaches it (a pole within its reach, anything else
## within DEVICE_REACH + EXTERNAL_SIZE). It runs only if that network has its watts spare after everything
## else; then it counts in the demand, so generators run and burn for it. Set `on` to say it wants power.
const EXTERNAL_SIZE := 3.0  # half the tower's footprint: a pole by any leg counts
var external: Dictionary = {}
var external_on: Dictionary = {}     # id -> powered this tick
var external_spare: Dictionary = {}  # id -> spare watts on its network before it (-1 = on no network)
var _dirty := true
var _refunds: Dictionary = {}  # key -> full cans left in a generator that was just removed


func _init(p_data: GameData, p_build: BuildGrid, p_factory: Factory) -> void:
	data = p_data
	build = p_build
	factory = p_factory
	build.piece_added.connect(_on_added)
	build.piece_removed.connect(_on_removed)


## Is this piece part of the electric world (makes, carries or needs power)?
func is_node(key: String) -> bool:
	if not build.pieces.has(key):
		return false
	var b: Dictionary = data.buildables[build.pieces[key]["id"]]
	return b["kind"] in ["generator", "solar", "pole", "sensor"] or b["watts"] > 0.0  # M15: sensors join a network to know it


## M15: does this powered piece (not a machine) have power this tick? For one that wants power: its network
## isn't browned out. For one that doesn't want any right now: its network has room for it.
func is_powered(key: String) -> bool:
	return free or _on.get(key, false)


func network_of(key: String) -> Dictionary:
	return networks[_network_of[key]] if _network_of.has(key) else {}


## How many cans (or lumps of coal) generator `key` holds: its "fuel_max".
func room_for(key: String) -> int:
	return int(data.buildables[build.pieces[key]["id"]]["fuel_max"])


## One `item` off a belt into generator `key`: whether it took it.
func feed(key: String, item: String) -> bool:
	if not generators.has(key) or str(data.buildables[build.pieces[key]["id"]]["fuel"]) != item \
			or int(generators[key]["cans"]) >= room_for(key):
		return false
	generators[key]["cans"] += 1
	return true


## Loads fuel into a generator from `inv`, as much as it holds. Returns how many went in.
func load_fuel(key: String, inv: Inventory) -> int:
	if not generators.has(key):
		return 0
	var g: Dictionary = generators[key]
	var fuel: String = data.buildables[build.pieces[key]["id"]]["fuel"]
	var n := mini(inv.count(fuel), room_for(key) - g["cans"])
	if n > 0 and inv.remove(fuel, n):
		g["cans"] += n
		return n
	return 0


## Fuel left in a generator, in seconds at full load.
func fuel_seconds(key: String) -> float:
	var g: Dictionary = generators[key]
	return g["fuel"] + g["cans"] * data.buildables[build.pieces[key]["id"]]["burn_time"]


## Rebuilds the networks now if building changed since the last tick.
func refresh() -> void:
	if _dirty:
		_rebuild()


# --- Power lines ------------------------------------------------------------------

static func wire_id(a: String, b: String) -> String:
	return a + "~" + b if a < b else b + "~" + a


func wired(a: String, b: String) -> bool:
	return wires.has(wire_id(a, b))


## The lines on piece `key`: their ids.
func wires_on(key: String) -> Array:
	return _wired.get(key, [])


## The other end of line `id` from `key`.
func far_end(id: String, key: String) -> String:
	return wires[id][1] if wires[id][0] == key else wires[id][0]


## How many lines piece `key` takes.
func holds(key: String) -> int:
	return maxi(DEVICE_WIRES, int(_data_of(key).get("wires", 0)))


func room_on(key: String) -> bool:
	return wires_on(key).size() < holds(key)


## How long a line from `a` to `b` is, in metres along the ground.
func metres(a: String, b: String) -> float:
	var pa := build.piece_center(a)
	var pb := build.piece_center(b)
	return Vector2(pa.x - pb.x, pa.z - pb.z).length()


## How long a line between an `a` and a `b` (buildable ids) may be.
func wire_reach(a: String, b: String) -> float:
	var out := float(data.buildables["power_line"]["reach"])
	var poles: Array = [a, b].filter(func(id: String) -> bool: return data.buildables[id]["kind"] == "pole")
	return minf(data.buildables[a]["reach"], data.buildables[b]["reach"]) if poles.size() == 2 else out


## Why no line can go from `a` to `b` ("" = it can).
func wire_why(a: String, b: String) -> String:
	for key: String in [a, b]:
		if not is_node(key):
			return "That doesn't use power"
	if a == b:
		return "Pick something else for the other end"
	if wired(a, b):
		return "Already joined"
	for key: String in [a, b]:
		var full := full_why(key)
		if full != "":
			return full
	return too_far(metres(a, b), wire_reach(build.pieces[a]["id"], build.pieces[b]["id"]))


func full_why(key: String) -> String:
	if room_on(key):
		return ""
	var what := String(_data_of(key)["name"])
	return "This %s is full (%d wires)" % [what.to_lower(), holds(key)] if holds(key) > 1 \
			else "The %s has its wire. Join more at a power pole" % what.to_lower()


static func too_far(length: float, most: float) -> String:
	return "Too far: %d m, and a line reaches %d m" % [ceili(length), int(most)] if length > most + 1e-3 else ""


## How many lots of the power line's cost a line `length` metres long takes.
func wire_lots(length: float) -> int:
	return maxi(1, ceili(length / float(data.buildables["power_line"]["per"]) - 1e-3))


func wire_cost(lots: int) -> Dictionary:
	var out := {}
	if lots > 0:
		for item: String in data.buildables["power_line"]["cost"]:
			out[item] = int(data.buildables["power_line"]["cost"][item]) * lots
	return out


## Lays a line (SimWorld.connect_power checks it and takes the cost).
func lay_wire(a: String, b: String, lots: int = 0) -> void:
	var id := wire_id(a, b)
	if wires.has(id):
		return
	wires[id] = [a, b, lots]
	for key: String in [a, b]:
		if not _wired.has(key):
			_wired[key] = []
		_wired[key].append(id)
	_wires_changed()


## Takes line `id` off; returns how many lots of the cost it took.
func cut_wire(id: String) -> int:
	if not wires.has(id):
		return 0
	var wire: Array = wires[id]
	wires.erase(id)
	for key: String in [wire[0], wire[1]]:
		if _wired.has(key):
			_wired[key].erase(id)
			if _wired[key].is_empty():
				_wired.erase(key)
	_wires_changed()
	return int(wire[2])


## Does a generator or a solar panel reach piece `key` (whether or not it's making enough)?
func fed(key: String) -> bool:
	refresh()
	return free or int(network_of(key).get("sources", 0)) > 0


## The lines as a save or the network keeps them.
func wire_list() -> Array:
	return wires.values().map(func(w: Array) -> Array: return w.duplicate())


func set_wires(list: Array) -> void:
	wires = {}
	_wired = {}
	for w: Array in list:
		lay_wire(str(w[0]), str(w[1]), int(w[2]))
	_wires_changed()


## Lays lines, free, between what the old rule joined: as few as do it, off poles first, and no more on a piece than it
## takes unless there's no other way. Leaves what is joined already alone.
func wire_nearby() -> void:
	refresh()
	var keys := _network_of.keys()
	var parent := {}
	for k: String in keys:
		parent[k] = k
	for net: Dictionary in networks:
		for k: String in net["keys"]:
			parent[_find(parent, k)] = _find(parent, net["keys"][0])
	var pairs := []
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var poles := int(_data_of(keys[i])["kind"] == "pole") + int(_data_of(keys[j])["kind"] == "pole")
			var far := metres(keys[i], keys[j])
			if far <= (POLE_NEAR if poles > 0 else DEVICE_REACH) + 1e-3:
				pairs.append([poles == 0, far, wire_id(keys[i], keys[j]), keys[i], keys[j]])
	pairs.sort()
	for anyhow: bool in [false, true]:
		for p: Array in pairs:
			if _find(parent, p[3]) != _find(parent, p[4]) and (anyhow or (room_on(p[3]) and room_on(p[4]))):
				parent[_find(parent, p[3])] = _find(parent, p[4])
				lay_wire(p[3], p[4])


func _wires_changed() -> void:
	wire_changes += 1
	_dirty = true


func _data_of(key: String) -> Dictionary:
	return data.buildables[build.pieces[key]["id"]]


func tick(dt: float, daylight: float) -> void:
	refresh()
	for cell: Vector2i in factory.machines:
		var m: Factory.Machine = factory.machines[cell]
		m.powered = free or m.watts <= 0.0  # networked machines get set below
	for g: Dictionary in generators.values():
		g["running"] = false
		g["load"] = 0.0
	_on = {}
	external_on = {}
	external_spare = {}
	var ext_net := {}  # network index -> [external ids]
	for id: String in external:
		var ni := _network_reaching(external[id]["pos"])
		external_spare[id] = -1.0
		if ni >= 0:
			if not ext_net.has(ni):
				ext_net[ni] = []
			ext_net[ni].append(id)
	for ni in networks.size():
		var net: Dictionary = networks[ni]
		var solar := 0.0
		var gen_capacity := 0.0
		var gens := []
		var machines := []
		var others := []  # M15: turrets, floodlights, noisemakers, fences, repair stations
		var demand := 0.0
		for key: String in net["keys"]:
			var b: Dictionary = data.buildables[build.pieces[key]["id"]]
			match b["kind"]:
				"solar":
					solar += b["watts_out"] * daylight
				"generator":
					if fuel_seconds(key) > 0.0 and not switched_off.has(key):
						gen_capacity += b["watts_out"]
						gens.append(key)
				"machine":
					var m: Factory.Machine = factory.machines.get(build.pieces[key]["cell"])
					if m != null and m.watts > 0.0 and not switched_off.has(key):
						machines.append(m)
						if m.wants_power():
							demand += m.watts
					elif m != null and m.watts > 0.0:
						m.powered = false  # quiet mode
				_:
					if b["watts"] > 0.0:
						others.append(key)
						if wants.get(key, true):
							demand += b["watts"]
		for id: String in ext_net.get(ni, []):
			var spare := solar + gen_capacity - demand
			external_spare[id] = spare
			if external[id]["on"] and spare + 1e-6 >= float(external[id]["watts"]):
				demand += float(external[id]["watts"])
				external_on[id] = true
		net["supply"] = solar + gen_capacity
		net["demand"] = demand
		net["brownout"] = demand > net["supply"] + 1e-6
		for m: Factory.Machine in machines:
			m.powered = free or not net["brownout"]
		for key: String in others:
			var w: float = data.buildables[build.pieces[key]["id"]]["watts"]
			_on[key] = not net["brownout"] if wants.get(key, true) else net["supply"] + 1e-6 >= demand + w
		if net["brownout"] or gen_capacity <= 0.0:
			continue
		var load := maxf(0.0, demand - solar) / gen_capacity  # solar first, generators cover the rest
		if load <= 0.0:
			continue
		for key: String in gens:
			var g: Dictionary = generators[key]
			g["running"] = true
			g["load"] = load
			g["fuel"] -= dt * load
			while g["fuel"] <= 0.0 and g["cans"] > 0:
				g["cans"] -= 1
				g["fuel"] += data.buildables[build.pieces[key]["id"]]["burn_time"]
			g["fuel"] = maxf(0.0, g["fuel"])


## Running generators, as noise sources: {pos, loudness, key, kind}.
func noise_sources() -> Array:
	var out := []
	var quiet := skills.bonus("machine_quiet") if skills != null else 0.0  # Dampened Gears (once, not per generator)
	for key: String in generators:
		var g: Dictionary = generators[key]
		if g["running"]:
			var id: String = build.pieces[key]["id"]
			var cut := (float(data.noise["muffler"]["cut"]) if g["muffled"] else 0.0) \
					+ (float(data.noise["sound_box"]["cut"]) if g.get("boxed", false) else 0.0)  # F5: the sound box
			out.append({"pos": build.piece_center(key), "loudness": maxf(0.0, data.buildables[id]["loudness"] - cut - quiet),
					"key": key, "kind": id})
	return out


## The fuel (full cans, coal) that was in generator `key` when it was removed (once).
func take_refund(key: String) -> int:
	var n: int = _refunds.get(key, 0)
	_refunds.erase(key)
	return n


func _on_added(key: String) -> void:
	if build.kind_of(build.pieces[key]["id"]) == "generator":
		generators[key] = {"cans": 0, "fuel": 0.0, "running": false, "load": 0.0, "muffled": false, "boxed": false}
	_dirty = true


func _on_removed(key: String, _piece: Dictionary) -> void:
	if generators.has(key):
		_refunds[key] = generators[key]["cans"]
	generators.erase(key)
	for id: String in wires_on(key).duplicate():
		cut_wire(id)
	_dirty = true


## Groups the powered pieces into networks: what the lines join, and fences that touch.
func _rebuild() -> void:
	_dirty = false
	var keys := []
	for key: String in build.pieces:
		if is_node(key):
			keys.append(key)
	keys.sort()
	var parent := {}
	for k: String in keys:
		parent[k] = k
	for w: Array in wires.values():
		if parent.has(w[0]) and parent.has(w[1]):  # a joiner can hear of a line before the piece it ends at
			parent[_find(parent, w[0])] = _find(parent, w[1])
	var posts := {}  # where a fence ends -> a fence that ends there
	for k: String in keys:
		if _data_of(k)["kind"] != "fence":
			continue
		for post: Vector3i in _posts(k):
			if posts.has(post):
				parent[_find(parent, k)] = _find(parent, posts[post])
			posts[post] = k
	var index := {}
	networks = []
	_network_of = {}
	for k: String in keys:
		var root := _find(parent, k)
		if not index.has(root):
			index[root] = networks.size()
			networks.append({"keys": [], "supply": 0.0, "demand": 0.0, "brownout": false, "sources": 0})
		networks[index[root]]["keys"].append(k)
		if _data_of(k)["kind"] in ["generator", "solar"]:
			networks[index[root]]["sources"] += 1
		_network_of[k] = index[root]


## M17a: the network (index) of the nearest powered piece that reaches `pos`, or -1.
func _network_reaching(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for key: String in _network_of:
		var c := build.piece_center(key)
		var d := Vector2(c.x - pos.x, c.z - pos.z).length()
		var b: Dictionary = data.buildables[build.pieces[key]["id"]]
		var reach := POLE_NEAR if b["kind"] == "pole" else DEVICE_REACH + EXTERNAL_SIZE
		if d <= reach + 1e-3 and d < best_d:
			best_d = d
			best = _network_of[key]
	return best


## The two ends of the fence at `key`, in half-metres, so neighbours' ends compare equal.
func _posts(key: String) -> Array[Vector3i]:
	var at := build.piece_center(key)
	var along := Vector3(BuildGrid.GRID / 2.0, 0, 0) if int(build.pieces[key]["side"]) % 2 == 0 else Vector3(0, 0, BuildGrid.GRID / 2.0)
	return [Vector3i(((at - along) * 2.0).round()), Vector3i(((at + along) * 2.0).round())]


static func _find(parent: Dictionary, k: String) -> String:
	while parent[k] != k:
		parent[k] = parent[parent[k]]
		k = parent[k]
	return k
