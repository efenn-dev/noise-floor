extends "res://test/base_test.gd"
## The first railway (Emmitt: "track laid like belts, one cart, two stations that load and unload crates"): how squares of
## track join and bend, which stations pair up, the cart's round trip, what stops it, taking things down, saves, and
## the joiner's copy.

const N := BuildGrid.Side.NORTH
const E := BuildGrid.Side.EAST
const S := BuildGrid.Side.SOUTH
const W := BuildGrid.Side.WEST
const TICK := SimWorld.TICK
const UP := BuildGrid.UPSTAIRS

var data := GameData.load_default()


func _rich() -> Inventory:
	var inv := Inventory.new()
	inv.give_all({"plank": 9999, "scrap_metal": 9999, "nails": 9999, "metal_plate": 9999})
	return inv


func _put(sim: SimWorld, id: String, cell: Vector2i, side: int = N) -> String:
	eq(sim.build.place(id, cell, side, _rich()), "", "%s at %s" % [id, cell])
	return sim.build.key_for(id, cell, side)


func _run(sim: SimWorld, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		sim.rails.tick(TICK)


func _crate(sim: SimWorld, cell: Vector2i, items: Dictionary = {}) -> Inventory:
	_put(sim, "foundation", cell)
	var inv: Inventory = sim.storages[_put(sim, "storage", cell)]
	inv.give_all(items)
	return inv


## A line with one corner: a station at (0, 0), east to (5, 0), round to the south at (6, 0), a station at (6, 5); a
## crate by each. Returns {sim, a, b (station keys), from, to (their crates)}.
func _line(items: Dictionary = {"scrap_metal": 30}) -> Dictionary:
	var sim := SimWorld.new(12.0)
	sim.player_pos = Vector3(-50, 0, -50)
	var a := _put(sim, "rail_station", Vector2i(0, 0), E)
	for x in range(1, 6):
		_put(sim, "rail", Vector2i(x, 0), E)
	for z in range(0, 5):
		_put(sim, "rail", Vector2i(6, z), S)
	var b := _put(sim, "rail_station", Vector2i(6, 5), S)
	var from := _crate(sim, Vector2i(0, 1), items)
	return {"sim": sim, "a": a, "b": b, "from": from, "to": _crate(sim, Vector2i(7, 5))}


## Seconds until `done` says so (at most `most`).
func _until(sim: SimWorld, most: float, done: Callable) -> float:
	var t := 0.0
	while t < most and not done.call():
		sim.rails.tick(TICK)
		t += TICK
	return t


func test_squares_join_ahead_and_behind() -> void:
	var sim := SimWorld.new(12.0)
	_put(sim, "rail", Vector2i(0, 0), E)
	eq(sim.rails.joined(Vector2i(0, 0)), [false, false], "one square alone")
	eq(sim.rails.track_words(Vector2i(0, 0)), "both ends open", "and it says so")
	_put(sim, "rail", Vector2i(1, 0), E)
	eq(sim.rails.joined(Vector2i(0, 0)), [true, false], "the next one joins its front")
	_put(sim, "rail", Vector2i(2, 0), W)
	eq(sim.rails.joined(Vector2i(1, 0)), [true, true], "one laid the other way joins too")
	eq(sim.rails.track_words(Vector2i(1, 0)), "joined at both ends", "in words")
	for x in 3:
		_put(sim, "rail", Vector2i(x, 1), E)
	eq(sim.rails.ends(Vector2i(1, 1)), [E, W], "a second line beside the first stays its own")
	eq(sim.rails.joined(Vector2i(1, 1)), [true, true], "and joined along")


func test_corners_bend_by_themselves() -> void:
	var sim := SimWorld.new(12.0)
	for x in 3:
		_put(sim, "rail", Vector2i(x, 0), E)
	_put(sim, "rail", Vector2i(3, 0), S)
	_put(sim, "rail", Vector2i(3, 1), S)
	eq(sim.rails.ends(Vector2i(3, 0)), [S, W], "a run south from the square after the last: it bends to the line")
	eq(sim.rails.joined(Vector2i(3, 0)), [true, true], "and joins")
	sim = SimWorld.new(12.0)
	for x in 4:
		_put(sim, "rail", Vector2i(x, 0), E)
	for z in range(1, 4):
		_put(sim, "rail", Vector2i(3, z), S)
	eq(sim.rails.ends(Vector2i(3, 0)), [S, W], "a run from beside the last square: that one bends")
	sim = SimWorld.new(12.0)
	for x in 4:
		_put(sim, "rail", Vector2i(x, 0), E)
	for z in range(4, 0, -1):
		_put(sim, "rail", Vector2i(3, z), N)
	eq(sim.rails.ends(Vector2i(3, 0)), [S, W], "laid toward it: the same corner")
	eq(sim.rails.joined(Vector2i(3, 0)), [true, true], "joined at both")
	for p: Array in [[Vector2i(4, 1), E], [Vector2i(4, 2), N]]:
		_put(sim, "rail", p[0], p[1])
	eq(sim.rails.ends(Vector2i(3, 1)), [N, S], "track laid beside a joined line leaves it alone")


func test_stairs_and_a_loop_back() -> void:
	var sim := SimWorld.new(12.0)
	var stairs := [[Vector2i(0, 0), E], [Vector2i(1, 0), S], [Vector2i(1, 1), E], [Vector2i(2, 1), S], [Vector2i(2, 2), E]]
	for p: Array in stairs:
		_put(sim, "rail", p[0], p[1])
	for i in range(1, 4):
		eq(sim.rails.joined(stairs[i][0]), [true, true], "a corner at every step: %s" % stairs[i][0])
	sim = SimWorld.new(12.0)
	for p: Array in [[Vector2i(0, 0), E], [Vector2i(1, 0), E], [Vector2i(2, 0), S], [Vector2i(2, 1), W], [Vector2i(1, 1), W]]:
		_put(sim, "rail", p[0], p[1])
	eq(sim.rails.ends(Vector2i(2, 0)), [S, W], "a tight turn back: down")
	eq(sim.rails.ends(Vector2i(2, 1)), [W, N], "and along")
	eq(sim.rails.joined(Vector2i(2, 1)), [true, true], "all joined")
	# the same steps, each square laid facing the other way
	sim = SimWorld.new(12.0)
	for p: Array in stairs:
		_put(sim, "rail", p[0], (p[1] + 2) % 4)
	for i in range(1, 4):
		eq(sim.rails.joined(stairs[i][0]), [true, true], "backwards: %s" % stairs[i][0])


func test_a_wall_parts_the_line_and_a_door_does_not() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	_run(sim, 1.0)
	eq(sim.rails.line_of(w["b"]), w["a"], "joined")
	_put(sim, "foundation", Vector2i(3, 1))
	_put(sim, "foundation", Vector2i(3, -1))
	eq(sim.build.place("foundation", Vector2i(2, 0), N, _rich()), "", "a floor under the track")
	var wall := _put(sim, "wall", Vector2i(3, 0), W)
	_run(sim, 0.1)
	eq(sim.rails.state(w["a"]), "broken", "a wall across the track stops it")
	eq(sim.rails.track_words(Vector2i(2, 0)), "a wall is across it", "and the track says why")
	sim.build.remove(wall, _rich())
	_put(sim, "door", Vector2i(3, 0), W)
	_run(sim, 0.1)
	check(sim.rails.state(w["a"]) != "broken", "a door lets it through")


func test_two_stations_make_a_pair_with_a_cart() -> void:
	var sim := SimWorld.new(12.0)
	var a := _put(sim, "rail_station", Vector2i(0, 0), E)
	_run(sim, 0.1)
	eq(sim.rails.carts.size(), 0, "one station has no cart")
	eq(sim.rails.state(a), "alone", "it says it's alone")
	check(sim.rails.status(a).contains("LOADS") and sim.rails.status(a).contains("no track to another station"), "in words")
	var b := _put(sim, "rail_station", Vector2i(4, 0), W)
	for x in [1, 3]:
		_put(sim, "rail", Vector2i(x, 0), E)
	_run(sim, 0.1)
	eq(sim.rails.carts.size(), 0, "a gap in the track: still none")
	_put(sim, "rail", Vector2i(2, 0), E)
	_run(sim, 0.1)
	eq(sim.rails.carts.size(), 1, "the last square laid: the cart is there")
	eq([sim.rails.stations[a]["load"], sim.rails.stations[b]["load"]], [true, false], "the first built loads, the second unloads")
	near(sim.rails.length_of(a), 8.0, "from middle to middle")
	var c := _put(sim, "rail_station", Vector2i(8, 0), E)
	for x in [5, 6, 7]:
		_put(sim, "rail", Vector2i(x, 0), E)
	_run(sim, 0.1)
	eq(sim.rails.carts.keys(), [a], "a third station down the line doesn't take the pair apart")
	eq(sim.rails.state(c), "alone", "it waits for a partner")
	# joined with both set to load: the younger one turns round
	sim = SimWorld.new(12.0)
	a = _put(sim, "rail_station", Vector2i(0, 0), E)
	b = _put(sim, "rail_station", Vector2i(2, 0), E)
	sim.swap_rail(b)
	eq([sim.rails.stations[a]["load"], sim.rails.stations[b]["load"]], [true, true], "both set to load")
	_put(sim, "rail", Vector2i(1, 0), E)
	_run(sim, 0.1)
	eq([sim.rails.stations[a]["load"], sim.rails.stations[b]["load"]], [true, false], "one of them has to unload")


func test_the_round_trip() -> void:
	var w := _line({"scrap_metal": 130})
	var sim: SimWorld = w["sim"]
	var a: String = w["a"]
	_run(sim, TICK)
	var c: Dictionary = sim.rails.carts[a]
	near(sim.rails.length_of(a), 1.0 + 5 * 2.0 + PI / 2.0 + 4 * 2.0 + 1.0, "its length, the corner a quarter circle", 1e-3)
	eq(sim.rails.noise_sources().size(), 0, "silent while it stands")
	_until(sim, 20.0, func() -> bool: return not c["cargo"].is_empty())
	eq(int(c["cargo"]["scrap_metal"]), 100, "it loads up to its cap")
	eq((w["from"] as Inventory).count("scrap_metal"), 30, "out of the crate")
	_run(sim, 1.5)
	check(sim.rails.cart_at(a)["moving"], "it sets off")
	check(sim.rails.status(a).contains("on its way with 100 items"), "the station says so: " + sim.rails.status(a))
	var noisy := sim.rails.noise_sources()
	eq(noisy.size(), 1, "it can be heard")
	near(float(noisy[0]["loudness"]), float(data.buildables["rail_station"]["loudness"]), "as loud as the data says")
	var top := [0.0]
	var trip := _until(sim, 60.0, func() -> bool:
		top[0] = maxf(top[0], absf(c["v"]))
		return c["d"] >= sim.rails.length_of(a))
	# (on a line this short it's slowing for the far station before it's flat out)
	near(top[0], minf(float(data.buildables["rail_station"]["speed"]), sqrt(Railway.PULL * sim.rails.length_of(a))), "it gets up to speed", 0.2)
	check(trip > 3.0 and trip < 12.0, "and is there in %.1f s" % trip)
	_until(sim, 20.0, func() -> bool: return c["cargo"].is_empty())
	eq((w["to"] as Inventory).count("scrap_metal"), 100, "unloaded into the other crate")
	eq(sim.rails.delivered, 100, "counted")
	_until(sim, 60.0, func() -> bool: return int(c["cargo"].get("scrap_metal", 0)) == 30)
	near(c["d"], 0.0, "it came back for the rest", 1e-3)
	_until(sim, 60.0, func() -> bool: return (w["to"] as Inventory).count("scrap_metal") == 130)
	eq((w["to"] as Inventory).count("scrap_metal"), 130, "and brought that too")
	_until(sim, 60.0, func() -> bool: return sim.rails.state(a) == "stuck")
	check(sim.rails.status(a).contains("nothing in the crates here"), "then it waits for more: " + sim.rails.status(a))
	check(sim.rails.status(w["b"]).contains("waiting at the other station"), "the other station knows")


func test_the_cart_stays_on_the_track_and_faces_along_it() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	var a: String = w["a"]
	_run(sim, TICK)
	var length: float = sim.rails.length_of(a)
	near(sim.rails.place(a, 0.0)[0].distance_to(Vector3(1, 0, 1)), 0.0, "from the middle of one station")
	near(sim.rails.place(a, length)[0].distance_to(Vector3(13, 0, 11)), 0.0, "to the middle of the other", 1e-3)
	var before: Vector3 = sim.rails.place(a, 0.0)[0]
	var worst := 0.0
	var off := 0.0
	for i in range(1, int(length * 20.0)):
		var d := i / 20.0
		var p: Array = sim.rails.place(a, d)
		worst = maxf(worst, absf((p[0] as Vector3).distance_to(before) - 0.05))
		before = p[0]
		check(sim.rails.is_track(BuildGrid.world_to_cell(p[0])), "on the track at %.2f m" % d)
		var at := sim.rails.cart_at(a, d)
		var facing := Vector3(-sin(at["yaw"]), 0, -cos(at["yaw"]))
		off = maxf(off, facing.angle_to(p[1]))
	check(worst < 0.002, "no jumps along the way (%.4f m)" % worst)
	check(off < deg_to_rad(12.0), "it faces along the line all the way (%.1f degrees at most)" % rad_to_deg(off))
	near(rad_to_deg(sim.rails.cart_at(a, 3.0)["yaw"]), -90.0, "east at first", 0.1)
	near(absf(rad_to_deg(sim.rails.cart_at(a, length - 2.0)["yaw"])), 180.0, "south at the end", 0.1)


func test_it_waits_for_people_and_for_mending() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	var a: String = w["a"]
	_run(sim, TICK)
	var c: Dictionary = sim.rails.carts[a]
	sim.player_pos = Vector3(7, 0, 1)
	_until(sim, 20.0, func() -> bool: return c["why"] == "person" and c["v"] == 0.0)
	var gap: float = sim.rails.cart_at(a)["pos"].distance_to(sim.player_pos)
	check(gap > 1.2 and gap < 3.2, "it stops %.1f m short of you" % gap)
	check(sim.rails.status(a).contains("someone's on the track"), "and says why")
	eq(sim.rails.noise_sources().size(), 0, "quiet while it waits")
	sim.player_pos = Vector3(7, 0, 3)
	_run(sim, 1.0)
	check(c["v"] > 0.5, "you step off: on it goes")
	var gone := BuildGrid.world_to_cell(sim.rails.place(a, c["d"] + 5.0)[0])
	sim.build.destroy(sim.build.key_for("rail", gone))
	_run(sim, 1.0)
	var stood: float = c["d"]
	eq(sim.rails.state(a), "broken", "a square is gone: the line is broken")
	check(sim.rails.status(w["b"]).contains("the track is broken"), "both ends say so")
	_run(sim, 3.0)
	near(c["d"], stood, "the cart stands where it was")
	check(not c["cargo"].is_empty(), "with its load")
	_put(sim, "rail", gone, sim.rails.snap_facing(gone))
	_until(sim, 40.0, func() -> bool: return (w["to"] as Inventory).count("scrap_metal") == 30)
	eq((w["to"] as Inventory).count("scrap_metal"), 30, "mended: it finishes the trip")


func test_no_crate_or_a_full_one() -> void:
	var w := _line({"scrap_metal": 60})
	var sim: SimWorld = w["sim"]
	var a: String = w["a"]
	(w["to"] as Inventory).add("plank", Factory.STORAGE_FROM_BELT_CAP - 10)
	_until(sim, 60.0, func() -> bool: return sim.rails.carts.has(a) and sim.rails.state(a) == "stuck")
	eq((w["to"] as Inventory).count("scrap_metal"), 10, "it unloads what fits")
	eq(int(sim.rails.carts[a]["cargo"]["scrap_metal"]), 50, "and keeps the rest")
	check(sim.rails.status(w["b"]).contains("the crates here are full"), "the station says why: " + sim.rails.status(w["b"]))
	(w["to"] as Inventory).remove("plank", 100)
	_run(sim, 6.0)
	eq((w["to"] as Inventory).count("scrap_metal"), 60, "room again: it unloads the rest")
	sim = SimWorld.new(12.0)
	a = _put(sim, "rail_station", Vector2i(0, 0), E)
	_put(sim, "rail", Vector2i(1, 0), E)
	_put(sim, "rail_station", Vector2i(2, 0), E)
	_run(sim, 0.1)
	check(sim.rails.status(a).contains("no storage crate within 4 m"), "no crate: " + sim.rails.status(a))
	var both := _crate(sim, Vector2i(1, 1), {"nails": 5})
	_run(sim, 30.0)
	eq(both.count("nails") + Carts._count(sim.rails.carts[a]["cargo"]), 5, "a crate both could reach doesn't lose anything")
	eq(sim.rails.delivered, 0, "nor goes round and round")


func test_swapping_the_line_round() -> void:
	var w := _line({})
	var sim: SimWorld = w["sim"]
	(w["to"] as Inventory).add("cotton", 12)
	_run(sim, TICK)
	eq(sim.swap_rail(w["b"]), "This station now LOADS the cart", "E on the far station")
	eq([sim.rails.stations[w["a"]]["load"], sim.rails.stations[w["b"]]["load"]], [false, true], "both turn round")
	_until(sim, 60.0, func() -> bool: return (w["from"] as Inventory).count("cotton") == 12)
	eq((w["from"] as Inventory).count("cotton"), 12, "and it carries the other way")
	eq(sim.swap_rail(w["b"]), "This station now UNLOADS the cart", "and back")
	eq(sim.swap_rail("o:99:99"), "", "nothing there")


func test_taking_a_station_down() -> void:
	for wrecked: bool in [false, true]:
		var w := _line()
		var sim: SimWorld = w["sim"]
		_until(sim, 20.0, func() -> bool: return sim.rails.carts.has(w["a"]) and sim.rails.carts[w["a"]]["d"] > 4.0)
		var at: Vector3 = sim.rails.cart_at(w["a"])["pos"]
		var had := sim.inventory.count("scrap_metal")
		if wrecked:
			sim.build.destroy(w["b"])
			eq(sim.bags.size(), 1, "wrecked: the load lies on the ground")
			eq(sim.bags[0]["items"], {"scrap_metal": 30}, "all of it")
			near((sim.bags[0]["pos"] as Vector3).distance_to(at), 0.0, "where the cart was")
		else:
			sim.build.remove(w["b"], sim.inventory)
			eq(sim.inventory.count("scrap_metal") - had, 30, "taken down: the load is in your pockets")
		eq(sim.rails.carts.size(), 0, "and the cart is gone")
		eq(sim.rails.state(w["a"]), "alone", "the other station is on its own")
		_put(sim, "rail_station", Vector2i(6, 5), S)
		_run(sim, 0.1)
		eq(sim.rails.carts.size(), 1, "a new one makes a pair again")


func test_a_changed_line_keeps_its_cart() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	var a: String = w["a"]
	_until(sim, 20.0, func() -> bool: return sim.rails.carts.has(a) and sim.rails.carts[a]["d"] > 5.0)
	# the far end moves: the last squares come up and the line goes on west to a new station
	for z in [3, 4]:
		sim.build.remove(sim.build.key_for("rail", Vector2i(6, z)), _rich())
	_run(sim, 0.1)
	eq(sim.rails.state(a), "broken", "taken up behind it")
	_put(sim, "rail", Vector2i(6, 3), E)
	var c := _put(sim, "rail_station", Vector2i(7, 3), E)
	_crate(sim, Vector2i(8, 3))
	_run(sim, 0.1)
	eq(sim.rails.line_of(c), a, "the new station takes the old one's place")
	eq(int(sim.rails.carts[a]["cargo"].get("scrap_metal", 0)), 30, "the load wasn't lost")
	eq(sim.rails.state(w["b"]), "alone", "the old one is on its own")
	eq(sim.rails.carts.size(), 1, "one cart")


func test_snapping_and_the_ghost() -> void:
	var sim := SimWorld.new(12.0)
	eq(sim.rails.snap_facing(Vector2i(3, 0)), -1, "nothing to snap to")
	for x in 3:
		_put(sim, "rail", Vector2i(x, 0), E)
	eq(sim.rails.snap_facing(Vector2i(3, 0)), E, "on from the end")
	eq(sim.rails.snap_facing(Vector2i(-1, 0)), W, "and on from the other one")
	eq(sim.rails.snap_facing(Vector2i(2, 1)), S, "out of the side of the last square")
	eq(sim.rails.snap_facing(Vector2i(1, 1)), -1, "not beside the middle")
	eq(sim.rails.would_join("rail", Vector2i(3, 0), E), 1, "one end joins")
	eq(sim.rails.would_join("rail", Vector2i(3, 0), N), 1, "turned, it still bends to it")
	eq(sim.rails.would_join("rail_station", Vector2i(3, 0), N), 0, "a station doesn't bend")
	_put(sim, "rail", Vector2i(4, 0), E)
	eq(sim.rails.would_join("rail", Vector2i(3, 0), E), 2, "both ends join")
	# a gap anywhere in a line with a corner: the way the ghost snaps mends it
	var w := _line()
	sim = w["sim"]
	for cell: Vector2i in [Vector2i(3, 0), Vector2i(5, 0), Vector2i(6, 0), Vector2i(6, 1), Vector2i(6, 4)]:
		sim.build.remove(sim.build.key_for("rail", cell), _rich())
		_run(sim, TICK)
		eq(sim.rails.state(w["a"]), "alone" if sim.rails.carts.is_empty() else "broken", "a gap at %s" % cell)
		_put(sim, "rail", cell, sim.rails.snap_facing(cell))
		_run(sim, TICK)
		eq(sim.rails.way_from(w["a"], 0).size(), 12, "mended at %s" % cell)
	eq(BuildController.run_side("rail", Vector2i(0, 0), Vector2i(0, 4), E), S, "a dragged run faces the way you drag")


func test_upstairs_and_over_a_foundation() -> void:
	var sim := SimWorld.new(12.0)
	for x in range(0, 4):
		_put(sim, "foundation", Vector2i(x, 0))
		_put(sim, "wall", Vector2i(x, 0))
		_put(sim, "foundation", Vector2i(x, 0) + UP)
	var a := _put(sim, "rail_station", Vector2i(0, 0) + UP, E)
	_put(sim, "rail", Vector2i(1, 0) + UP, E)
	_put(sim, "rail", Vector2i(2, 0) + UP, E)
	_put(sim, "rail_station", Vector2i(3, 0) + UP, E)
	_run(sim, 0.1)
	eq(sim.rails.carts.size(), 1, "a line on an upper floor")
	near(sim.rails.cart_at(a, 3.0)["pos"].y, BuildGrid.STOREY + sim.build.foundation_top(), "on that floor", 1e-3)
	eq(sim.build.can_place("rail", Vector2i(9, 9) + UP, E, _rich()), "Needs a foundation", "not in the air")
	eq(sim.build.can_place("rail", Vector2i(9, 9), E, _rich()), "", "bare ground is fine")
	eq(sim.build.can_place("belt", Vector2i(1, 0) + UP, E, _rich()), "Already built", "one thing a square")
	sim = SimWorld.new(12.0)
	a = _put(sim, "rail_station", Vector2i(0, 0), E)
	_put(sim, "foundation", Vector2i(1, 0))
	_put(sim, "rail", Vector2i(1, 0), E)
	_put(sim, "rail_station", Vector2i(2, 0), E)
	_run(sim, 0.1)
	near(sim.rails.place(a, 2.0)[0].y, sim.build.foundation_top(), "up onto a foundation", 1e-3)
	near(sim.rails.place(a, 1.0)[0].y, sim.build.foundation_top() / 2.0, "by a slope, not a step", 1e-3)


func test_saves_keep_the_railway() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	_until(sim, 20.0, func() -> bool: return sim.rails.carts.has(w["a"]) and sim.rails.carts[w["a"]]["d"] > 6.0)
	sim.rails.delivered = 77
	var back := SimWorld.new(12.0)
	eq(SaveGame.apply(back, JSON.parse_string(JSON.stringify(SaveGame.to_dict(sim)))), "", "loads")
	eq(back.rails.stations, sim.rails.stations, "the stations")
	near(float(back.rails.carts[w["a"]]["d"]), float(sim.rails.carts[w["a"]]["d"]), "where the cart is", 1e-3)
	eq(back.rails.carts[w["a"]]["cargo"], {"scrap_metal": 30}, "with its load")
	eq(back.rails.delivered, 77, "and what it has carried")
	var old := SaveGame.to_dict(sim)
	old.erase("rails")
	var before := SimWorld.new(12.0)
	eq(SaveGame.apply(before, JSON.parse_string(JSON.stringify(old))), "", "a save from before it loads")
	before.player_pos = Vector3(-50, 0, -50)
	_run(before, 0.1)
	eq(before.rails.carts.size(), 1, "and its track makes a line")
	_run(back, 0.1)
	var c: Dictionary = back.rails.carts[w["a"]]
	check(c["d"] > 6.0, "the loaded cart goes on from there, not from the start")
	back.player_pos = Vector3(-50, 0, -50)
	_until(back, 40.0, func() -> bool: return back.rails.delivered == 107)
	eq(back.rails.delivered, 107, "and finishes its trip")


func test_the_session_log_counts_it() -> void:
	var w := _line()
	var sim: SimWorld = w["sim"]
	for i in roundi(40.0 / TICK):
		sim.step()
	eq(sim.stats.rail_items, 30, "counted")
	check(sim.stats.summary_lines().has("The railway carried 30 items."), "and said")


func test_the_pieces_are_in_the_data() -> void:
	for id: String in ["rail", "rail_station"]:
		check(data.buildables.has(id), id)
		check(BuildController.PIECES.has(id), id + " can be built")
		check(BuildMenu.BLURBS.has(id), id + " has its line in the menu")
	eq(data.learning["after"]["rail"], "belt", "belts come first")
	eq(data.learning["after"]["rail_station"], "rail", "then track, then stations")
