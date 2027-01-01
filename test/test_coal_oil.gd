extends "res://test/base_test.gd"
## Coal and oil (Emmitt: "the bigger map with coal and oil"): dug and scooped by hand, a drill and a pumpjack on their
## deposits, a coal generator fed by hand or straight off a belt, and a refinery that turns crude oil into gas cans.

const TICK := SimWorld.TICK
const N := BuildGrid.Side.NORTH
const E := BuildGrid.Side.EAST


func _sim() -> SimWorld:
	var sim := SimWorld.new(12.0)
	sim.inventory.give_all({"metal_plate": 400, "nails": 400, "scrap_metal": 300, "plank": 300})
	return sim


func _node(sim: SimWorld, kind: String, purity: String = "normal") -> Dictionary:
	return sim.resource_nodes.filter(func(n: Dictionary) -> bool: return n["kind"] == kind and n["purity"] == purity)[0]


func _run(sim: SimWorld, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		sim.step()


func test_by_hand() -> void:
	var sim := SimWorld.new(12.0)  # empty pockets: there's a limit to what you can carry
	for want: Array in [["coal_seam", "coal"], ["oil_seep", "crude_oil"]]:
		var n := _node(sim, want[0])
		sim.player_pos = n["pos"]
		sim.gather_start(n["id"])
		_run(sim, sim.gather_seconds(n) * 3.0 + 0.5)
		check(sim.inventory.count(want[1]) >= 3, "%s by hand (%d)" % [want[1], sim.inventory.count(want[1])])
		sim.gather_start(n["id"])
	var seam := _node(sim, "coal_seam")
	sim.player_pos = seam["pos"]
	var had := sim.inventory.count("coal")
	for i in 30:
		sim.player_hit_node(seam["id"], seam["prop_pos"])
	check(sim.inventory.count("coal") > had, "swinging at the seam knocks coal loose")


func test_machines_only_on_their_own_deposit() -> void:
	var sim := _sim()
	var seam := _node(sim, "coal_seam")
	var seep := _node(sim, "oil_seep")
	check(sim.build.can_place("coal_drill", seep["cell"], N, sim.inventory) != "", "no drill on an oil seep")
	check(sim.build.can_place("pumpjack", Vector2i(5, 5), N, sim.inventory).begins_with("Build it on a"), "no pumpjack in a field")
	eq(sim.build.place("coal_drill", seam["cell"], N, sim.inventory), "", "the drill on its seam")
	eq(sim.build.place("pumpjack", seep["cell"], N, sim.inventory), "", "the pumpjack on its seep")
	sim.power.free = true
	_run(sim, 13.0)
	eq(int(sim.factory.machines[seam["cell"]].output.get("coal", 0)), 3, "a normal seam: a lump every 4 s")
	eq(int(sim.factory.machines[seep["cell"]].output.get("crude_oil", 0)), 2, "a normal seep: a barrel every 6 s")


func test_a_coal_generator_by_hand() -> void:
	var sim := _sim()
	eq(sim.build.place("foundation", Vector2i(2, 2), N, sim.inventory), "", "floor")
	eq(sim.build.place("coal_generator", Vector2i(2, 2), N, sim.inventory), "", "a coal generator")
	var key := sim.build.key_for("coal_generator", Vector2i(2, 2))
	sim.player_pos = sim.build.piece_center(key)
	sim.inventory.give_all({"gas_can": 5})
	eq(sim.load_generator(key), 0, "it doesn't take gas")
	sim.inventory.give_all({"coal": 60})
	eq(sim.load_generator(key), 40, "it holds forty lumps")
	eq(sim.load_generator(key), 0, "and no more")
	near(sim.power.fuel_seconds(key), 600.0, "ten minutes flat out")
	near(sim.loudness_of("coal_generator", key), 90.0, "louder than the gas one")
	var back := sim.take_down(key) if sim.has_method("take_down") else {}
	check(not back.is_empty() and sim.inventory.count("coal") >= 60, "taken down, the coal comes back (%d)" % sim.inventory.count("coal"))


func test_a_belt_feeds_a_generator() -> void:
	var sim := _sim()
	var at := Vector2i(6, 6)
	sim.build.place("foundation", at, N, sim.inventory)
	eq(sim.build.place("coal_generator", at, N, sim.inventory), "", "a coal generator")
	for x in range(2, 6):
		eq(sim.build.place("belt", Vector2i(x, 6), E, sim.inventory), "", "a belt to its side")
	var link := sim.belt_target(Vector2i(5, 6))
	eq(link["kind"], "generator", "the belt's end knows it")
	check(link["ok"] and not link["bad"], "and shows a green tick")
	eq(sim.belt_link_words(link), "feeds the Coal generator: it burns coal", "and says so")
	for i in 3:
		check(sim.factory._give(Vector2i(2, 6), Vector2i(1, 6), "coal"), "coal on the belt")
		_run(sim, 1.0)
	_run(sim, 8.0)
	var g: Dictionary = sim.power.generators["o:6:6"]
	eq(int(g["cans"]), 3, "all of it in the generator")
	sim.factory._give(Vector2i(2, 6), Vector2i(1, 6), "plank")
	_run(sim, 6.0)
	eq(int(g["cans"]), 3, "a plank isn't fuel")
	check(sim.factory.belts[Vector2i(5, 6)].items.size() > 0, "it waits at the end of the belt")
	g["cans"] = 40
	check(not sim.power.feed("o:6:6", "coal"), "a full one takes no more")


func test_a_coal_plant_runs_itself() -> void:
	var sim := _sim()
	var seam := _node(sim, "coal_seam")
	var c: Vector2i = seam["cell"]
	eq(sim.build.place("coal_drill", c, E, sim.inventory), "", "a drill, its front to the east")
	for x in range(1, 4):
		eq(sim.build.place("belt", c + Vector2i(x, 0), E, sim.inventory), "", "a belt")
	sim.build.place("foundation", c + Vector2i(4, 0), N, sim.inventory)
	eq(sim.build.place("coal_generator", c + Vector2i(4, 0), N, sim.inventory), "", "into a generator")
	eq(sim.build.place("power_pole", c + Vector2i(2, 2), N, sim.inventory), "", "a pole between them")
	var key := "o:%d:%d" % [c.x + 4, c.y]
	sim.player_pos = sim.build.piece_center(key)
	sim.inventory.give_all({"coal": 2})
	eq(sim.load_generator(key), 2, "two lumps to start it")
	_run(sim, 240.0)
	check(sim.power.generators[key]["running"], "four minutes on it's still running")
	check(int(sim.power.generators[key]["cans"]) > 10, "and has more coal than it began with (%d)" % int(sim.power.generators[key]["cans"]))
	near(float(sim.power.network_of(key)["supply"]), 300.0, "300 W")


func test_crude_into_gas() -> void:
	var sim := _sim()
	sim.power.free = true
	sim.build.place("foundation", Vector2i(3, 3), N, sim.inventory)
	eq(sim.build.place("refinery", Vector2i(3, 3), N, sim.inventory), "", "a refinery")
	var m: Factory.Machine = sim.factory.machines[Vector2i(3, 3)]
	m.input["crude_oil"] = 4
	_run(sim, 26.0)
	eq(int(m.output.get("gas_can", 0)), 2, "four barrels, two cans of gas")


func test_learned_one_after_another() -> void:
	var sim := SimWorld.new(12.0)
	sim.learning.start_new_game()
	for id: String in ["coal_drill", "coal_generator", "pumpjack", "refinery"]:
		check(not sim.learning.knows(id), "a new game doesn't start with the %s" % id)
	for step: Array in [["salvager", "coal_drill"], ["coal_drill", "coal_generator"], ["fuel_pump", "pumpjack"], ["pumpjack", "refinery"]]:
		sim.learning.note_built(step[0])
		check(sim.learning.knows(step[1]), "building a %s teaches the %s" % step)


func test_the_signs_the_map_and_the_nod() -> void:
	for kind: String in ["coal_seam", "oil_seep"]:
		check(MapScreen.NODE_COLORS.has(kind), "%s has its colour on the map" % kind)
		check(NodeView.PROP_BOXES.has(kind) and NodeView.SIGN_AT.has(kind), "and a place for its sign")
	for item: String in ["coal", "crude_oil"]:
		check(ResourceLoader.exists("res://assets/icons/%s.png" % item), "%s has a picture" % item)
		check(ResourceLoader.exists("res://assets/models/item_%s.glb" % item), "and lies on the ground as itself")
	var sim := _sim()
	sim.power.free = true
	var view := BuildView.new()
	tree.root.add_child(view)
	view.setup(sim.build)
	var fac := FactoryView.new()
	tree.root.add_child(fac)
	fac.setup(sim, view)
	var seep := _node(sim, "oil_seep")
	sim.build.place("pumpjack", seep["cell"], N, sim.inventory)
	var beam := view.body_for("o:%d:%d" % [seep["cell"].x, seep["cell"].y]).find_child("Beam", true, false) as Node3D
	check(beam != null, "the pumpjack's beam is its own part")
	var seen := {"low": 0.0, "high": 0.0}
	for i in 90:
		sim.step()
		fac._process(0.05)
		seen["low"] = minf(seen["low"], beam.rotation.x)
		seen["high"] = maxf(seen["high"], beam.rotation.x)
	check(seen["high"] > 0.15 and seen["low"] < -0.15, "it nods both ways while it works (%s)" % seen)
	sim.power.free = false
	sim.step()
	var still := beam.rotation.x
	fac._process(0.5)
	eq(beam.rotation.x, still, "and stops without power")
	view.queue_free()
	fac.queue_free()
	await tree.process_frame
