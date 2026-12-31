extends "res://test/base_test.gd"
## Deposits (Emmitt, 2026-12-31: "There isn't a great way to keep feeding the factory raw materials. We might need to do
## a rust system where there are nodes to mine"): hit a scrap heap or a timber stand for its material, a glowing spot
## counts double, every deposit has a tall sign, and four more stand near the start (left out of a save whose player
## has built there).

const N := BuildGrid.Side.NORTH
const ADDED := ["yard_scrap_south", "yard_scrap_west", "yard_timber_east", "yard_timber_south"]


func _sim() -> SimWorld:
	var sim := SimWorld.new(12.0, null, 6, "normal")
	sim.director.first_night_warning_sent = true
	sim.director.first_night_wave_sent = true
	sim.director.first_morning_sent = true
	return sim


func _hold(sim: SimWorld, base: String) -> void:
	var piece := sim.gear.make(base, "civilian", "white")
	sim.gear.pieces.append(piece)
	eq(sim.gear.equip(piece["uid"]), "", "holding the %s" % base)


## Hits on `id` until it has given `want` more of `item`; the pockets are emptied as it goes.
func _hits_for(sim: SimWorld, id: String, item: String, want: int, sweet: bool) -> int:
	var at: Vector3 = sim.resource_node(id)["prop_pos"]
	var got := 0
	var hits := 0
	while got < want and hits < 2000:
		sim.player_hit_node(id, at, sweet)
		hits += 1
		got += sim.inventory.count(item)
		sim.inventory.remove(item, sim.inventory.count(item))
	return hits


func test_hitting_a_heap_gives_scrap() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	var heap := sim.resource_node("town_scrap")
	sim.player_pos = heap["pos"]
	var said := sim.player_hit_node("town_scrap", heap["prop_pos"])
	check(said.begins_with("Scrap heap: ") and said.ends_with("%"), "the first hit says how far along you are (%s)" % said)
	var hits := 1
	while sim.inventory.count("scrap_metal") == 0 and hits < 50:
		said = sim.player_hit_node("town_scrap", heap["prop_pos"])
		hits += 1
	eq(said, "+1 Scrap metal", "then a scrap comes loose")
	check(hits >= 3 and hits <= 10, "in a few swings of a pipe, even at a poor one (%d)" % hits)
	eq(sim.stats.gathered, 1, "it counts as gathered")
	check(float(sim.gear.equipped["weapon"]["condition"]) < 1.0, "and it wears the pipe a little")


func test_the_glowing_spot_the_purity_and_the_tool_matter() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	var plain := _hits_for(sim, "town_scrap", "scrap_metal", 10, false)
	var worn := float(sim.gear.equipped["weapon"]["condition"])
	var sweet := _hits_for(sim, "town_scrap", "scrap_metal", 10, true)
	near(float(plain) / sweet, 2.0, "the glowing spot counts double (%d hits against %d)" % [plain, sweet], 0.15)
	near(float(sim.gear.equipped["weapon"]["condition"]), worn, "and doesn't wear the weapon", 0.0001)
	check(1.0 - worn < 0.4, "10 scrap doesn't cost half a pipe (%.2f left)" % worn)
	var normal := _hits_for(sim, "yard_scrap_south", "scrap_metal", 10, false)
	var rich := _hits_for(sim, "junkyard_1", "scrap_metal", 10, false)
	check(rich < normal and normal < plain, "a richer one gives more a hit (%d, %d, %d hits)" % [plain, normal, rich])
	var pipe_wood := _hits_for(sim, "yard_timber_east", "plank", 10, false)
	_hold(sim, "axe")
	var axe_wood := _hits_for(sim, "yard_timber_east", "plank", 10, false)
	check(axe_wood * 2 < pipe_wood, "an axe is the tool for timber (%d hits against %d)" % [axe_wood, pipe_wood])


func test_what_a_swing_cannot_do() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	var said := sim.player_hit_node("roadside_well", Vector3.ZERO)
	eq(said, "Hitting it does nothing: press E to draw water", "a well sends you to E")
	eq(sim.inventory.count("dirty_water"), 0, "and gives nothing")
	eq(sim.player_hit_node("nowhere", Vector3.ZERO), "", "nor does a deposit that isn't there")
	sim.inventory.add("scrap_metal", 500)
	eq(sim.player_hit_node("town_scrap", Vector3.ZERO), "Your pockets are full: put some in a crate", "full pockets stop you")
	eq(sim.inventory.count("scrap_metal"), 500, "with nothing added")


func test_a_pile_can_be_hit_until_it_is_gone() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	sim.supplies.piles.append({"id": "pile_t", "kind": "scrap_pile", "pos": Vector3(40, 0, 90), "left": 6})
	var got := 0
	var hits := 0
	var said := ""
	while not sim.resource_node("pile_t").is_empty() and hits < 100:
		said = sim.player_hit_node("pile_t", Vector3(40, 0, 90), true)
		hits += 1
	got = sim.inventory.count("scrap_metal")
	eq(got, 6, "a pile of 6 gives 6")
	check(said.ends_with("the pile's picked clean"), "and says it's gone (%s)" % said)


## Hits at a deposit draw no more heat for the scrap you get than pulling it by hand would ten times over.
func test_the_noise_of_hitting_is_bearable() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	var heap := sim.resource_node("town_scrap")
	sim.player_pos = heap["pos"]
	for i in 86:  # a minute of swings
		sim.player_hit_node("town_scrap", heap["prop_pos"], i % 2 == 0)
		for t in 7:
			sim.step()
	check(sim.inventory.count("scrap_metal") >= 14, "a minute gives a good armful (%d)" % sim.inventory.count("scrap_metal"))
	check(sim.director.heat < 40.0, "and doesn't bring the town down on you (heat %.0f)" % sim.director.heat)


func test_four_more_stand_near_the_start_in_the_clear() -> void:
	var sim := _sim()
	var town := TownPlan.generate(sim.seed_value)
	sim.place_town(town)
	sim.place_factory(town)
	sim.place_props(town)
	var down := DowntownPlan.generate(sim.seed_value)
	sim.place_downtown(down, true)
	var sub := SuburbPlan.generate(sim.seed_value)
	sim.place_suburbs(sub, true)
	var things: Array = []  # what else stands about: trees, fences, cans, lamps
	for plan: Dictionary in [StreetPlan.generate(sim.seed_value, town), sub, down]:
		for list: Variant in plan.values():
			if list is Array:
				for it: Variant in list:
					if it is Dictionary and it.get("pos") is Vector3:
						things.append(it["pos"])
	check(things.size() > 50, "the street's things were read (%d)" % things.size())
	for id: String in ADDED:
		var n := sim.resource_node(id)
		check(n["added"] and str(n["purity"]) == "normal", "%s is a normal one, new to the map" % id)
		check(Vector2(n["pos"].x, n["pos"].z - 6.0).length() < 60.0, "%s is a walk from the start" % id)
		check(not WorldMap.on_road(Vector2(n["prop_pos"].x, n["prop_pos"].z), 2.0), "%s is off the road" % id)
		eq(sim.build.can_place(n["extractor"], n["cell"], N, Stock.new(sim.inventory, [])).begins_with("Not enough"), true,
				"only the cost keeps a machine off %s's spot" % id)
		for key: String in sim.build.pieces:
			var c := sim.build.piece_center(key)
			if sim._flat_dist(c, n["pos"]) < 3.5 or sim._flat_dist(c, n["prop_pos"]) < 4.5:
				check(false, "%s is clear of %s" % [id, key])
		for at: Vector3 in things:
			if sim._flat_dist(at, n["pos"]) < 2.0 or sim._flat_dist(at, n["prop_pos"]) < 3.0:
				check(false, "%s is clear of the thing at %s" % [id, at])
		for sp: Dictionary in sim.supplies.truck_cfg()["spots"]:
			check(Vector2(sp["pos"][0] - n["pos"].x, sp["pos"][1] - n["pos"].z).length() > 12.0, "%s is off a truck's spot" % id)


func test_a_base_in_the_way_keeps_a_new_deposit_out() -> void:
	var sim := _sim()
	var n := sim.resource_node("yard_scrap_south")
	sim.build.nodes.erase(n["cell"])  # the save is from before the deposit
	var stock := Inventory.new()
	stock.add("plank", 50)
	eq(sim.build.place("foundation", n["cell"], N, stock), "", "your floor is where it would go")
	var d := SaveGame.to_dict(sim)
	d.erase("nodes")
	d.erase("nodes_off")
	var old := SimWorld.new(8.0, null, int(d["seed"]))
	eq(SaveGame.apply(old, d), "", "the older save loads")
	check(old.resource_node("yard_scrap_south").is_empty(), "without the heap in your base")
	check(old.node_at(n["cell"]).is_empty() and not old.build.nodes.has(n["cell"]), "or its spot")
	check(not old.resource_node("yard_scrap_west").is_empty(), "the others are there")
	check(not old.resource_node("town_scrap").is_empty(), "and the ones the save always had")
	# Settled for good: taking the floor up doesn't bring it back, and a joiner loading this save gets the same.
	old.build.remove(old.build.pieces.keys()[0], Inventory.new())
	var again := SaveGame.to_dict(old)
	eq(again["nodes_off"], ["yard_scrap_south"], "the save says which it does without")
	var joined := SimWorld.new(8.0, null, int(d["seed"]))
	eq(SaveGame.apply(joined, again), "", "loads")
	eq(joined.resource_nodes.size(), old.resource_nodes.size(), "the same deposits on both")
	check(joined.resource_node("yard_scrap_south").is_empty(), "still without that one")


func test_building_by_a_deposit_later_does_not_remove_it() -> void:
	var sim := _sim()
	var n := sim.resource_node("yard_scrap_south")
	var stock := Inventory.new()
	stock.add("plank", 50)
	stock.add("scrap_metal", 50)
	eq(sim.build.place("salvager", n["cell"], N, stock), "", "a Salvager on it")
	var d := SaveGame.to_dict(sim)
	var again := SimWorld.new(8.0, null, int(d["seed"]))
	eq(SaveGame.apply(again, d), "", "loads")
	check(not again.resource_node("yard_scrap_south").is_empty(), "the deposit and your Salvager are both there")


func test_every_deposit_has_a_sign_you_can_see() -> void:
	var sim := _sim()
	var view := NodeView.new()
	tree.root.add_child(view)
	view.setup(sim)
	await tree.process_frame
	eq(view.signs.size(), sim.resource_nodes.size(), "a sign each")
	for n: Dictionary in sim.resource_nodes:
		var box: AABB = (view.signs[n["id"]] as MeshInstance3D).mesh.get_aabb()
		var tall: float = (NodeView.PROP_BOXES[n["model"]] as Vector3).y
		check(box.end.y > 7.0 and box.end.y > tall + 3.0, "%s's stands over it and the roofs (%.1f m)" % [n["id"], box.end.y])
		check(absf(box.position.y) < 0.05, "%s's stands on the ground" % n["id"])
		check(ResourceLoader.exists("res://assets/icons/%s.png" % sim.hand_gather(n)["item"]), "%s's has its picture" % n["id"])
		check(ResourceLoader.exists("res://assets/icons/piece_%s.png" % n["extractor"]), "%s's spot has its machine's picture" % n["id"])
	sim.settle_nodes([], ["yard_scrap_west"])
	view.drop_missing()
	check(not view.signs.has("yard_scrap_west"), "a deposit the save does without isn't drawn")
	eq([view.props.size(), view.spots.size()], [sim.resource_nodes.size(), sim.resource_nodes.size()], "nor its spot")
	tree.root.remove_child(view)
	view.free()


func test_the_glowing_spot_can_be_hit_and_moves_on() -> void:
	var sim := _sim()
	_hold(sim, "pipe")
	var view := NodeView.new()
	tree.root.add_child(view)
	view.setup(sim)
	await tree.process_frame
	sim.player_pos = Vector3(0, 0, 6)
	view._tick_sweet()
	eq(view.sweet_id, "", "none in sight at the start")
	for id: String in ["town_scrap", "town_timber"]:
		var n := sim.resource_node(id)
		var from: Vector3 = n["prop_pos"] + (n["pos"] - n["prop_pos"]).normalized() * 2.9
		sim.player_pos = from
		view._tick_sweet()
		eq(view.sweet_id, id, "stand by %s and its spot glows" % id)
		var seen := {}
		for i in 30:
			var at := view.sweet_at
			seen[at.snapped(Vector3.ONE * 0.1)] = true
			var eye := from + Vector3(0, 1.6, 0)
			if eye.distance_to(at) > 2.0:
				check(false, "a pipe reaches it from where you stand (%.2f m)" % eye.distance_to(at))
			check(not view.strike(id, at + Vector3(0, 0.45, 0)), "a swing beside it misses it") if i == 0 else null
			if not view.strike(id, at + Vector3(0, 0.15, 0)):
				check(false, "a swing close to its middle meets it")
			if view.sweet_at.distance_to(at) < 0.05:
				check(false, "then it moves")
		check(seen.size() > 10, "all over the side facing you (%d places)" % seen.size())
	sim.player_pos = sim.resource_node("roadside_well")["pos"]
	view._tick_sweet()
	eq(view.sweet_id, "", "a well has none: there's nothing to hit")
	tree.root.remove_child(view)
	view.free()
