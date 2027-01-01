extends "res://test/base_test.gd"
## Power lines (Emmitt, 2026-12-31: "I want them like in Satisfactory where you have to connect power poles across large
## distances to get power connected. I wouldn't mind connecting power to each device that needs it either"): nothing
## joins by itself, a line joins two things, how long and how many, what it costs, a base from before keeps its power,
## and the whole thing by hand with the mouse in the real game.

const MAIN := "res://scenes/main.tscn"
const N := BuildGrid.Side.NORTH
const E := BuildGrid.Side.EAST
const HERE := Vector3(0, 0, 500)


func _run(sim: SimWorld, seconds: float) -> void:
	for i in roundi(seconds / SimWorld.TICK):
		sim.step()


func _sim() -> SimWorld:
	var sim := SimWorld.new(10.0)
	sim.inventory.give_all({"plank": 400, "nails": 800, "metal_plate": 400, "scrap_metal": 400, "gas_can": 20, "coal": 40})
	sim.player_pos = HERE
	return sim


func _put(sim: SimWorld, id: String, cell: Vector2i, side := N) -> String:
	if not id in ["power_pole", "power_tower", "electric_fence", "motion_sensor", "dusk_timer", "floodlight"]:
		sim.build.place("foundation", cell, 0, sim.inventory)
	eq(sim.build.place(id, cell, side, sim.inventory), "", "place %s at %s" % [id, cell])
	return sim.build.key_for(id, cell, side)


func _smelter(sim: SimWorld, cell: Vector2i) -> String:
	var key := _put(sim, "smelter", cell)
	sim.factory.machines[cell].input["scrap_metal"] = 20
	return key


func test_nothing_joins_by_itself() -> void:
	var sim := _sim()
	var gen := _put(sim, "generator", Vector2i(0, 0))
	sim.power.load_fuel(gen, sim.inventory)
	var smelter := _smelter(sim, Vector2i(1, 0))
	var pole := _put(sim, "power_pole", Vector2i(0, 2))
	_run(sim, 3.0)
	eq(sim.factory.machines[Vector2i(1, 0)].crafted, 0, "side by side with a pole next to them: no power")
	check(not sim.power.fed(smelter), "the smelter isn't fed")
	eq(sim.connect_power(gen, smelter, HERE), "", "a line from one to the other")
	check(sim.power.fed(smelter) and not sim.power.fed(pole), "now it is, and the pole still isn't")
	_run(sim, 2.5)
	eq(sim.factory.machines[Vector2i(1, 0)].crafted, 1, "and it smelts")
	eq(int(sim.disconnect_power(smelter, gen, HERE)["cut"]), 1, "take the line off")
	_run(sim, 3.0)
	eq(sim.factory.machines[Vector2i(1, 0)].status(), "no power", "and it stops")


func test_a_machine_takes_one_line_and_a_pole_several() -> void:
	var sim := _sim()
	var gen := _put(sim, "generator", Vector2i(0, 0))
	var a := _smelter(sim, Vector2i(3, 0))
	var b := _smelter(sim, Vector2i(5, 0))
	eq(sim.connect_power(gen, a, HERE), "", "generator to smelter")
	eq(sim.connect_power(gen, a, HERE), "Already joined", "not twice")
	eq(sim.connect_power(gen, gen, HERE), "Pick something else for the other end", "not to itself")
	check(sim.connect_power(gen, b, HERE).contains("has its wire"), "the generator has its one line (%s)" % sim.connect_power(gen, b, HERE))
	check(sim.connect_power(b, a, HERE).contains("power pole"), "and says to use a pole")
	eq(sim.connect_power(a, sim.build.key_for("foundation", Vector2i(3, 0)), HERE), "That doesn't use power", "a floor takes none")
	sim.disconnect_power(gen, "", HERE)
	var pole := _put(sim, "power_pole", Vector2i(2, 2))
	for key: String in [gen, a, b]:
		eq(sim.connect_power(pole, key, HERE), "", "the pole takes it")
	sim.power.refresh()
	eq(sim.power.network_of(gen)["keys"].size(), 4, "all four on one network")
	for i in 3:
		eq(sim.connect_power(_put(sim, "motion_sensor", Vector2i(i, 4)), pole, HERE), "", "a sensor too")
	check(sim.connect_power(pole, _put(sim, "motion_sensor", Vector2i(4, 4)), HERE).contains("full (6 wires)"), "six and it's full")


func test_how_far_a_line_goes() -> void:
	var sim := _sim()
	var near_pole := _put(sim, "power_pole", Vector2i(0, 0))
	var far_pole := _put(sim, "power_pole", Vector2i(15, 0))
	var too_far := _put(sim, "power_pole", Vector2i(-16, 0))
	eq(sim.connect_power(near_pole, far_pole, HERE), "", "30 m between poles")
	eq(sim.connect_power(near_pole, too_far, HERE), "Too far: 32 m, and a line reaches 30 m", "32 is too far")
	var tower := _put(sim, "power_tower", Vector2i(0, 10))
	var next := _put(sim, "power_tower", Vector2i(60, 10))
	var past := _put(sim, "power_tower", Vector2i(-61, 10))
	eq(sim.connect_power(tower, next, HERE), "", "120 m between towers")
	check(sim.connect_power(tower, past, HERE).begins_with("Too far: 122 m"), "122 isn't")
	check(sim.connect_power(far_pole, next, HERE).begins_with("Too far"), "a pole's reach counts between a pole and a tower")
	eq(sim.connect_power(near_pole, tower, HERE), "", "20 m from a pole up to a tower")


## The coal hills are a kilometre off: eight towers carry a coal generator's power home.
func test_power_from_the_coal_hills() -> void:
	var sim := _sim()
	var seam: Vector2i = sim.resource_node("coal_hills_1")["cell"]
	var from := Vector2(seam + Vector2i(6, 4))
	var gen := _put(sim, "coal_generator", seam + Vector2i(5, 3))
	sim.load_generator(gen)
	var towers := []
	var steps := ceili(from.length() * 2.0 / 118.0)
	for i in steps + 1:
		towers.append(_put(sim, "power_tower", Vector2i(from.lerp(Vector2(2, 2), float(i) / steps).round())))
	eq(sim.connect_power(gen, towers[0], HERE), "", "the generator to the first tower")
	for i in steps:
		eq(sim.connect_power(towers[i], towers[i + 1], HERE), "", "tower %d to the next (%d m)" % [i + 1, sim.power.metres(towers[i], towers[i + 1])])
	var smelter := _smelter(sim, Vector2i(0, 0))
	eq(sim.connect_power(towers[-1], smelter, HERE), "", "the last one to the smelter")
	check(towers.size() <= 10, "%d towers do it" % towers.size())
	_run(sim, 2.5)
	eq(sim.factory.machines[Vector2i(0, 0)].crafted, 1, "coal burnt a kilometre off smelts at home")
	sim.build.destroy(towers[4])
	_run(sim, 3.0)
	eq(sim.factory.machines[Vector2i(0, 0)].status(), "no power", "zombies fell one tower: dark")
	eq(sim.power.wires.size(), steps, "and its two lines went with it")


func test_what_it_costs_and_gives_back() -> void:
	var sim := _sim()
	var a := _put(sim, "power_pole", Vector2i(0, 0))
	var b := _put(sim, "power_pole", Vector2i(12, 0))
	var had := sim.inventory.count("scrap_metal")
	sim.connect_power(a, b, HERE)
	eq(had - sim.inventory.count("scrap_metal"), 3, "24 m: 3 scrap metal, one every 10 m")
	eq(sim.disconnect_power(a, b, HERE)["back"], {"scrap_metal": 3}, "all of it back")
	eq(sim.inventory.count("scrap_metal"), had, "in your pockets")
	sim.connect_power(a, b, HERE)
	var down := sim.take_down(b)
	eq(down["back"], {"plank": 2, "nails": 2, "scrap_metal": 3}, "taking the pole down gives its line back too")
	eq(sim.inventory.count("scrap_metal"), had, "in your pockets as well")
	check(sim.power.wires.is_empty(), "and the line is gone")
	var c := _put(sim, "power_pole", Vector2i(12, 0))
	sim.inventory.remove("scrap_metal", sim.inventory.count("scrap_metal"))
	eq(sim.connect_power(a, c, HERE), "24 m of wire takes 3 scrap metal", "none left: it says what it takes")
	check(sim.power.wires.is_empty(), "and lays nothing")


func test_fences_that_touch_share_one_line() -> void:
	var sim := _sim()
	var gen := _put(sim, "generator", Vector2i(0, 5))
	var run := []
	for x in 5:
		run.append(_put(sim, "electric_fence", Vector2i(x, 0), N))
	var corner := _put(sim, "electric_fence", Vector2i(4, 0), E)
	var apart := _put(sim, "electric_fence", Vector2i(4, 2), E)
	var facing := _put(sim, "electric_fence", Vector2i(0, 1), N)  # 2 m behind the first, not touching it
	eq(sim.connect_power(gen, run[0], HERE), "", "one line to the first")
	for key: String in run + [corner]:
		check(sim.power.fed(key), "%s has power" % key)
	check(not sim.power.fed(apart) and not sim.power.fed(facing), "one further on and one behind don't")


## A base from before power lines: what a pole or a neighbour fed keeps its power, and nothing else changes.
func test_an_older_save_keeps_its_power() -> void:
	var sim := _sim()
	var gen := _put(sim, "generator", Vector2i(0, 0))
	sim.power.load_fuel(gen, sim.inventory)
	_put(sim, "power_pole", Vector2i(2, 2))
	for c: Vector2i in [Vector2i(4, 0), Vector2i(4, 4), Vector2i(0, 4), Vector2i(5, 2), Vector2i(1, 5), Vector2i(3, 5), Vector2i(2, 6)]:
		_smelter(sim, c)  # more than a pole's six
	_smelter(sim, Vector2i(-1, 0))  # by the generator, out of... nothing: it's near the pole too
	_smelter(sim, Vector2i(20, 20))  # far from everything
	var d: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.to_dict(sim)))
	check(d.has("wires"), "a save has its lines")
	d.erase("wires")
	var back := SimWorld.new(10.0, null, int(d["seed"]))
	eq(SaveGame.apply(back, d), "", "one without loads")
	back.power.refresh()
	eq(back.power.network_of(gen)["keys"].size(), 10, "everything the pole reached is on one network")
	check(not back.power.fed("o:20:20"), "what stood alone still does")
	eq(back.power.wires.size(), 9, "with as few lines as do it")
	check(back.power.wires.values().all(func(w: Array) -> bool: return int(w[2]) == 0), "that cost nothing and give nothing back")
	var again := SimWorld.new(10.0, null, int(d["seed"]))
	SaveGame.apply(again, JSON.parse_string(JSON.stringify(SaveGame.to_dict(back))))
	var ids := again.power.wires.keys()
	var were := back.power.wires.keys()
	ids.sort()
	were.sort()
	eq(ids, were, "saved and loaded, the lines are the same")
	sim.connect_power(gen, "o:20:20", HERE)
	back = SimWorld.new(10.0, null, int(d["seed"]))
	SaveGame.apply(back, JSON.parse_string(JSON.stringify(SaveGame.to_dict(sim))))
	eq(back.power.wires.size(), sim.power.wires.size(), "a save with none of its own is left as it is")


func test_what_the_menu_knows() -> void:
	var sim := _sim()
	sim.learning.start_new_game()
	check(not sim.learning.knows("power_line"), "a new game doesn't know the power line")
	sim.learning.note_built("generator")
	check(sim.learning.knows("power_line") and sim.learning.knows("power_pole"), "a generator teaches it and the pole")
	sim.learning.note_built("power_pole")
	check(sim.learning.knows("power_tower"), "a pole teaches the tower")
	eq(sim.build.can_place("power_line", Vector2i(3, 3), N, sim.inventory), "Click two things to join them", "a line isn't stood anywhere")


# --- By hand, in the real game ------------------------------------------------------------

var main: Node3D
var builder: BuildController


func _setup() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	main = load(MAIN).instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	builder = main.builder
	main.sim.learning.knows_all = true
	main.sim.inventory.give_all({"plank": 100, "nails": 200, "metal_plate": 100, "scrap_metal": 100})
	main.player.set_physics_process(false)


func _teardown() -> void:
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame


## Stands at `at` and looks at `to`.
func _look(at: Vector3, to: Vector3) -> void:
	main.player.global_position = at
	main.sim.player_pos = at
	var cam: Camera3D = main.player.camera
	var way := to - (at + Vector3(0, cam.global_position.y - main.player.global_position.y, 0))
	main.player.set_look(rad_to_deg(atan2(-way.x, -way.z)), rad_to_deg(atan2(way.y, Vector2(way.x, way.z).length())))
	for i in 2:
		await tree.physics_frame
	builder.update_aim()


func test_a_line_by_hand() -> void:
	await _setup()
	var sim: SimWorld = main.sim
	var open := Vector2i(0, 60)
	for z in range(20, 140):  # open ground: no town piece near, nothing standing in the way
		var clear := not sim.build.pieces.values().any(func(p: Dictionary) -> bool:
			return Rect2i(-4, z - 3, 30, 9).has_point(p["cell"]))
		for x in range(-2, 24):
			clear = clear and not builder.placement_blocked("storage", Vector2i(x, z), N) and not builder.placement_blocked("storage", Vector2i(x, z + 1), N) \
					and not builder.placement_blocked("storage", Vector2i(x, z + 2), N)
		if clear:
			open = Vector2i(0, z)
			break
	for c: Vector2i in [open, open + Vector2i(18, 0)]:
		sim.build.place("foundation", c, 0, sim.inventory)
	sim.build.place("generator", open, N, sim.inventory)
	sim.build.place("smelter", open + Vector2i(18, 0), N, sim.inventory)
	var gen := sim.build.key_for("generator", open)
	var smelter := sim.build.key_for("smelter", open + Vector2i(18, 0))
	var g := sim.build.piece_center(gen)
	builder.select_id("power_line")
	builder.set_active(true)
	await tree.process_frame
	check(main.wire_view.unfed.has(smelter), "a bolt stands over the smelter: no power")
	await _look(g + Vector3(4, 0.05 - g.y, 4), g)
	eq(builder.wire_to, gen, "looking at the generator")
	eq(builder.click_wire(), "", "a click takes a line from it")
	eq(builder.wire_from, gen, "it's in your hand")
	check(builder._line.visible, "and you see it")
	check(builder.status_text().contains("Click again to put the line down"), "a second click there would put it down")
	await _look(Vector3(g.x + 16, 0.05, g.z + 4), Vector3(g.x + 20, 0, g.z + 2))
	eq(builder.wire_to, "", "looking at bare ground")
	eq(builder.aim_reason, "", "a pole can stand there")
	check(builder.status_text().contains("From the generator"), "the words say so (%s)" % builder.status_text())
	eq(builder.click_wire(), "", "a click stands one")
	var pole := builder.wire_from
	eq(sim.build.pieces[pole]["id"], "power_pole", "and the line goes on from it")
	check(sim.power.wired(gen, pole), "joined to the generator")
	var s := sim.build.piece_center(smelter)
	await _look(Vector3(s.x - 4, 0.05, s.z + 4), s)
	eq(builder.wire_to, smelter, "looking at the smelter")
	eq(builder.click_wire(), "", "a click joins it")
	eq(builder.wire_from, "", "and your hand is empty")
	check(sim.power.fed(smelter), "the smelter is on the generator's line")
	await tree.process_frame
	await tree.process_frame
	check(not main.wire_view.unfed.has(smelter), "its bolt is gone")
	check(main.wire_view._mesh.mesh.get_surface_count() == 3, "two lines, their posts and insulators are drawn")
	# A click on two joined things takes the line off.
	builder.click_wire()
	check(builder.last_message.contains("has its wire"), "a full machine gives no line (%s)" % builder.last_message)
	builder.start_wire(pole)
	await _look(Vector3(s.x - 4, 0.05, s.z + 4), s)
	check(builder.wire_text().contains("take the line off"), "it says a click takes it off")
	builder.click_wire()
	check(not sim.power.wired(pole, smelter), "and it does")
	# Esc and right-click put a line down; held right-click takes them all off.
	builder.start_wire(pole)
	check(builder.drop_wire() and builder.wire_from == "" and builder.active, "putting it down keeps you building")
	check(not builder.drop_wire(), "a second time there's none to put down")
	await _look(g + Vector3(4, 0.05 - g.y, 4), g)
	eq(builder.aim_remove_key, gen, "right-click is for the lines on what you look at")
	eq(builder.try_remove(), "", "held")
	check(sim.power.wires.is_empty() and sim.build.pieces.has(gen), "the line is off and the generator still stands")
	# Too far: red, and no pole.
	builder.start_wire(gen)
	await _look(Vector3(g.x + 33, 0.05, g.z + 4), Vector3(g.x + 35, 0, g.z + 2))
	check(builder.click_wire().begins_with("Too far") or builder.aim_reason != "", "past 30 m no pole goes up (%s)" % builder.last_message)
	builder.turn()
	eq(builder.wire_post, "power_tower", "R: a tower instead")
	# E on a pole starts one.
	builder.set_active(false)
	eq(builder.wire_from, "", "putting the tools away drops the line")
	main.interactor.started_wire.emit(pole)
	eq([builder.active, builder.piece(), builder.wire_from], [true, "power_line", pole], "E on a pole starts a line from it")
	await _teardown()


func test_where_lines_hang() -> void:
	var sim := _sim()
	var a := _put(sim, "power_tower", Vector2i(0, 0))
	var b := _put(sim, "power_tower", Vector2i(0, 50))
	var c := _put(sim, "power_tower", Vector2i(0, 100), BuildGrid.Side.SOUTH)
	var pole := _put(sim, "power_pole", Vector2i(3, 5))
	for pair: Array in [[a, b], [b, c], [a, pole]]:
		sim.connect_power(pair[0], pair[1], HERE)
	var ab := WireView.runs(sim, PowerGrid.wire_id(a, b))
	var bc := WireView.runs(sim, PowerGrid.wire_id(b, c))
	eq([ab.size(), bc.size()], [2, 2], "a pair of wires between towers")
	var at_b := [ab[0][0], ab[0][1], ab[1][0], ab[1][1]].filter(func(p: Vector3) -> bool: return absf(p.z - 101.0) < 1.0)
	var on_b := [bc[0][0], bc[0][1], bc[1][0], bc[1][1]].filter(func(p: Vector3) -> bool: return absf(p.z - 101.0) < 1.0)
	eq(at_b.size(), 2, "both end at it")
	check(at_b.all(func(p: Vector3) -> bool: return on_b.any(func(q: Vector3) -> bool: return p.distance_to(q) < 0.01)), "and go on from the same insulators")
	for run: Array in bc:
		near((run[0] as Vector3).x, (run[1] as Vector3).x, "side by side though one tower is turned round", 0.01)
	eq(WireView.runs(sim, PowerGrid.wire_id(a, pole)).size(), 1, "one down to a pole")
	check(WireView.bolt_mesh().get_surface_count() == 1, "the no-power bolt")
