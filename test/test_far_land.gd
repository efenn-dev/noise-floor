extends "res://test/base_test.gd"
## The far land (Emmitt: "make the world big like Satisfactory with rails", "the bigger map with coal and oil"): nine
## times the ground, the same every time a seed is asked, clear of its own roads and railway; the old countryside where
## it always was; the old railway laid with gaps that mend into one line; saves from before it get it once.

const SEEDS := [1, 7, 4242]
const N := BuildGrid.Side.NORTH

static var _worlds: Dictionary = {}  # seed -> [sim, plan]: laid once


func _place(seed_value: int) -> Array:
	if not _worlds.has(seed_value):
		var w := SimWorld.new(12.0, null, seed_value)
		w.place_town(TownPlan.generate(seed_value))
		w.place_park(ParkPlan.generate(seed_value))
		w.place_downtown(DowntownPlan.generate(seed_value))
		w.place_suburbs(SuburbPlan.generate(seed_value), true)
		w.place_rural(RuralPlan.generate(seed_value), true)
		_worlds[seed_value] = [w, FarPlan.places(seed_value)]
		_worlds[seed_value].append(w.place_far(_worlds[seed_value][1], true))
	return _worlds[seed_value]


func test_nine_times_the_ground_round_the_old_map() -> void:
	near(WorldMap.EXTENT.get_area() / WorldMap.HEART.get_area(), 9.0, "nine times the ground", 0.01)
	check(WorldMap.EXTENT.encloses(WorldMap.HEART.grow(600.0)), "and it goes on on every side")
	eq(WorldMap.HEART, Rect2(-360, -460, 720, 760), "the old map's rectangle, which its trees were seeded in: never change it")
	for id: String in ["coal_hills", "oil_field"]:
		check(not WorldMap.HEART.intersects(WorldMap.AREAS[id]), "%s is out past the old edge" % id)
		var c := (WorldMap.AREAS[id] as Rect2).get_center()
		var route := WorldMap.route(Vector3(c.x, 0, c.y), Vector3.ZERO)
		check(route.size() > 3, "%s: there's a way home by road" % id)
	for road: Dictionary in WorldMap.ROADS:  # what the old countryside was laid by
		if not road.get("far", false):
			for p: Vector2 in road["points"]:
				check(WorldMap.HEART.grow(0.01).has_point(p), "%s is one of the old roads" % road["id"])


func test_the_old_countryside_stands_where_it_did() -> void:
	# Felled trees are saved by where they stood: these came from the game before the far land. Never change them.
	for want: Array in [[1, 3095, 496971948], [7, 3084, 129833075], [4242, 3069, 2921258566]]:
		var plan := CountryPlan.generate(want[0], [Vector2(30, -200), Vector2(-150, 100)], [])
		eq((plan["trees"] as Array).size(), want[1], "seed %d: as many trees" % want[0])
		eq(hash(plan["trees"]), want[2], "seed %d: each in its old place" % want[0])


func test_the_old_edge_opens_up() -> void:
	var plan := CountryPlan.generate(1)
	var open := CountryPlan.open_up(plan, func(p: Vector2) -> bool: return FarPlan.near_old_rail(p))
	var was := {}
	for t: Dictionary in plan["trees"]:
		was[Salvage.tree_id(t["pos"])] = true
	var belt := 0
	for t: Dictionary in open["trees"]:
		var p := Vector2(t["pos"].x, t["pos"].z)
		check(was.has(Salvage.tree_id(t["pos"])), "no tree that wasn't there before")
		check(not WorldMap.on_road(p, 1.0) and not FarPlan.near_old_rail(p), "none on a road out or on the old railway (%s)" % p)
		belt += 0 if WorldMap.HEART.grow(-24.0).has_point(p) else 1
	check(belt > 40 and belt < 900, "the old edge is a scatter of trees now, not a wall of them (%d)" % belt)
	check(not (open["props"] as Array).any(func(p: Dictionary) -> bool: return p["kind"] == "concrete_barrier"), "and the roads out are open")


func test_a_far_square_always_grows_the_same() -> void:
	var r := Vector2i(-5, -4)
	eq(hash(FarPlan.region(3, r)), hash(FarPlan.region(3, r)), "asked twice, the same trees")
	check(hash(FarPlan.region(3, r)) != hash(FarPlan.region(4, r)), "another game, other trees")
	eq(FarPlan.region(3, Vector2i(0, 0)), {"trees": [], "props": []}, "nothing on the old map: that's CountryPlan's")
	var forest := 0
	var oil := 0
	var ids := {}
	for z in range(-10, 9):
		for x in range(-9, 9):
			var here := FarPlan.region(1, Vector2i(x, z))
			var mid := FarPlan.region_rect(Vector2i(x, z)).get_center()
			for t: Dictionary in here["trees"]:
				var p := Vector2(t["pos"].x, t["pos"].z)
				var id := Salvage.tree_id(t["pos"])
				if ids.has(id) or not WorldMap.EXTENT.has_point(p) or WorldMap.HEART.has_point(p) or WorldMap.on_road(p, 2.0) or FarPlan.near_old_rail(p, 2.0):
					check(false, "a tree where none should be: %s" % p)
				ids[id] = true
			if (WorldMap.AREAS["pine_forest"] as Rect2).has_point(mid):
				forest = maxi(forest, (here["trees"] as Array).size())
			if (WorldMap.AREAS["oil_field"] as Rect2).has_point(mid):
				oil = maxi(oil, (here["trees"] as Array).size())
	check(ids.size() > 3000 and ids.size() < 16000, "woods and open country (%d trees)" % ids.size())
	check(forest > oil * 3, "the pine forest is thick (%d on a square), the oil field bare (%d)" % [forest, oil])


func test_nothing_in_the_far_places_stands_on_anything_else() -> void:
	var sim: SimWorld = _place(1)[0]
	var plan: Dictionary = _place(1)[1]
	var solid: Array = []  # [name, middle, how near is too near]
	for b: Dictionary in plan["big"]:
		var size: Vector3 = FarPlan.SIZES[b["model"]] * float(b["scale"])
		solid.append([b["model"], Vector2(b["pos"].x, b["pos"].z), Vector2(size.x, size.z).length() / 2.0])
		check(not FarPlan.near_old_rail(Vector2(b["pos"].x, b["pos"].z), Vector2(size.x, size.z).length() / 2.0 + 1.0), "%s is clear of the old railway" % b["model"])
		check(not WorldMap.on_road(Vector2(b["pos"].x, b["pos"].z), minf(size.x, size.z) / 2.0), "%s is off the road" % b["model"])
	for hut: Dictionary in FarPlan.huts():
		solid.append([hut["name"], (Vector2(hut["cell"]) + Vector2(FarPlan.HUT_SIZE) / 2.0) * 2.0, 5.0])
	for n: Dictionary in sim.resource_nodes:
		if int(n.get("added", 0)) != 0 and not WorldMap.HEART.has_point(Vector2(n["pos"].x, n["pos"].z)):
			solid.append([n["id"], Vector2(n["prop_pos"].x, n["prop_pos"].z), 3.0])
			check(not FarPlan.near_old_rail(Vector2(n["prop_pos"].x, n["prop_pos"].z), 4.0), "%s is clear of the old railway" % n["id"])
	check(solid.size() > 25, "the mine, the field and their deposits (%d)" % solid.size())
	for i in solid.size():
		for j in range(i + 1, solid.size()):
			check((solid[i][1] as Vector2).distance_to(solid[j][1]) > solid[i][2] + solid[j][2], "%s and %s have room" % [solid[i][0], solid[j][0]])
	for w: Dictionary in plan["wrecks"]:
		check(not FarPlan.near_old_rail(Vector2(w["pos"].x, w["pos"].z), 3.0), "no wreck on the track")
	for z: Dictionary in plan["yard_zombies"]:
		check(Vector2(z["pos"].x, z["pos"].z).length() > 500.0, "its dead are far from the start")


func test_the_old_railway_mends_into_two_lines() -> void:
	for seed_value: int in SEEDS:
		var sim: SimWorld = _place(seed_value)[0]
		var plan: Dictionary = _place(seed_value)[2]
		var all := 0
		for id: String in FarPlan.LINES:
			all += FarPlan.line(id).size()
		var laid := sim.build.pieces.values().filter(func(p: Dictionary) -> bool: return p["id"] == "rail").size()
		eq(laid, (plan["rails"] as Array).size(), "seed %d: every old square is down, none lost under a house or a fence" % seed_value)
		check(laid > all * 0.8 and laid < all * 0.95, "seed %d: with some missing (%d of %d)" % [seed_value, laid, all])
		eq(sim.far_skipped, [], "seed %d: every far building has its place" % seed_value)
	var sim: SimWorld = _place(1)[0]
	var bag := Inventory.new()
	bag.give_all({"plank": 2000, "scrap_metal": 2000, "nails": 2000, "metal_plate": 500})
	for id: String in FarPlan.LINES:
		var line := FarPlan.line(id)
		var mended := 0
		for sq: Dictionary in line:
			var key := "o:%d:%d" % [sq["cell"].x, sq["cell"].y]
			if not sim.build.pieces.has(key):
				eq(sim.build.place("rail", sq["cell"], sq["side"], bag), "", "%s: the gap at %s can be mended" % [id, sq["cell"]])
				mended += 1
		check(mended > 20 and mended < 90, "%s: an evening's work, not a week's (%d squares)" % [id, mended])
	for id: String in FarPlan.LINES:  # a station takes the end square's place beyond each end
		var line := FarPlan.line(id)
		var first: Dictionary = line[0]
		var last: Dictionary = line[-1]
		var before: Vector2i = first["cell"] - Factory.DIRS[first["side"]]
		var after: Vector2i = last["cell"] + Factory.DIRS[last["side"]]
		eq(sim.build.place("rail_station", before, first["side"], bag), "", "%s: a station at the far end" % id)
		eq(sim.build.place("rail_station", after, last["side"], bag), "", "%s: and one in the yard" % id)
	sim.step()
	eq(sim.rails.carts.size(), 2, "two mended lines, two carts")


func test_the_way_home_is_quicker_than_walking() -> void:
	var data := GameData.load_default()
	var speed := float(data.buildables["rail_station"]["speed"])
	var longest := 0
	for id: String in FarPlan.LINES:
		longest = maxi(longest, FarPlan.line(id).size())
	var secs := longest * BuildGrid.GRID / speed
	check(secs < 180.0, "the coal line's cart is home in %d s" % roundi(secs))


func test_who_lives_out_there_doesnt_hold_back_a_wave() -> void:
	var w := SimWorld.new(23.0)
	for i in 60:
		w.horde.spawn("shambler", Vector3(-580 + i, 0, -850))
	eq(w.horde.alive_count(), 60, "a crowd at the mine")
	eq(w.horde.alive_near(Vector3.ZERO, Director.CROWD_REACH), 0, "none of it near the base")
	w.horde.spawn("shambler", Vector3(20, 0, 20))
	eq(w.horde.alive_near(Vector3.ZERO, Director.CROWD_REACH), 1, "one that is")


func test_a_save_from_before_gets_it_once() -> void:
	var d := SaveGame.read("res://test/fixtures/save_v27.json")
	check(not SaveGame.holds_far(d), "the fixture is from before the far land")
	var seed_value := int(d["seed"])
	var plan := FarPlan.places(seed_value)
	d["pieces"].append({"key": "o:0:-111", "id": "storage", "cell": [0, -111], "side": 0, "hp": 100, "open": false, "wear": 0.0, "town": false, "swing": 1, "shards": false})
	d["pieces"].append({"key": "f:%d:%d" % [FarPlan.huts()[0]["cell"].x, FarPlan.huts()[0]["cell"].y], "id": "foundation",
			"cell": [FarPlan.huts()[0]["cell"].x, FarPlan.huts()[0]["cell"].y], "side": 0, "hp": 100, "open": false, "wear": 0.0, "town": false, "swing": 1, "shards": false})
	var taken := {}
	for p: Dictionary in d["pieces"]:
		taken[str(p["key"])] = true
	var w := SimWorld.new(8.0, null, seed_value)
	w.place_far(plan, true, taken)
	eq(w.far_skipped, ["miners_hut"], "the hut you built over stays away")
	eq(SaveGame.apply(w, d), "", "it loads")
	eq(w.build.pieces["o:0:-111"]["id"], "storage", "your crate stands where a square of track would have been")
	eq(w.far_skipped, ["miners_hut"], "loading doesn't forget that")
	var again: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.to_dict(w)))
	check(SaveGame.holds_far(again), "the new save holds the far land")
	eq(int(again["version"]), 27, "under the same version, so the last build still opens it")
	var b := SimWorld.new(8.0, null, seed_value)
	b.far_skipped = Array(again["far_skipped"])
	b.place_far(plan, false)
	eq(SaveGame.apply(b, again), "", "and loads")
	eq(b.build.pieces.size(), w.build.pieces.size(), "with every piece once")
	check(b.loot.containers.has("far_wreck_0"), "and its wrecks to search")
