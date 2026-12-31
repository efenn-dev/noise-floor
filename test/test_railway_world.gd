extends "res://test/base_test.gd"
## The railway as you build and see it: dragging a line and its corner, snapping on, what the build line and the look-at
## line say, the bent squares, the signs and lamps, the cart drawn where the sim has it and rolling the way it goes, and
## walking over track and between a station's docks.

const N := BuildGrid.Side.NORTH
const E := BuildGrid.Side.EAST
const S := BuildGrid.Side.SOUTH
const W := BuildGrid.Side.WEST

var _scene: Node3D
var sim: SimWorld
var view: BuildView
var rails: RailView
var builder: BuildController
var player: Player


func _setup(at: Vector3) -> void:
	_scene = Node3D.new()
	tree.root.add_child(_scene)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 2, 100)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -1.0
	_scene.add_child(ground)
	sim = SimWorld.new(10.0)
	sim.inventory.give_all({"plank": 900, "nails": 900, "metal_plate": 200, "scrap_metal": 200})
	view = BuildView.new()
	_scene.add_child(view)
	view.setup(sim.build)
	rails = RailView.new(sim, view)
	_scene.add_child(rails)
	player = Player.new()
	player.use_device_input = false
	player.position = at
	_scene.add_child(player)
	builder = BuildController.new()
	_scene.add_child(builder)
	builder.setup(sim, player.camera, [player.get_rid()])


func _teardown() -> void:
	_scene.queue_free()
	await tree.process_frame


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _aim_at(spot: Vector3) -> void:
	var from := player.camera.global_position
	var to := spot - from
	player.set_look(rad_to_deg(atan2(-to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))
	await _frames(2)
	builder.update_aim()


func _pick(id: String) -> void:
	builder.set_active(true)
	builder.select_id(id)


func _drag(id: String, from: Vector2i, to: Vector2i) -> void:
	_pick(id)
	await _aim_at(BuildGrid.cell_mid(from))
	builder.start_drag()
	await _aim_at(BuildGrid.cell_mid(to))
	builder.finish_drag()
	await _frames(1)


func test_laying_a_line_with_a_corner() -> void:
	_setup(Vector3(4, 0, 6))
	await _frames(4)
	await _drag("rail", Vector2i(0, 0), Vector2i(3, 0))
	for x in 4:
		check(sim.build.pieces.has("o:%d:0" % x), "a row of four: %d" % x)
		eq(sim.build.pieces.get("o:%d:0" % x, {}).get("side", -1), E, "facing along it")
	await _drag("rail", Vector2i(3, 0), Vector2i(3, 2))
	check(sim.build.pieces.has("o:3:2"), "then south from the last one")
	await _frames(2)
	eq(sim.rails.ends(Vector2i(3, 0)), [S, W], "the corner made itself")
	check(view.body_for("o:3:0").get_meta("curved", false), "and is drawn as a curve")
	check(not view.body_for("o:2:0").get_meta("curved", false), "the one before it is straight")
	_pick("rail_station")
	await _aim_at(BuildGrid.cell_mid(Vector2i(3, 3)))
	eq(builder.aim_cell, Vector2i(3, 3), "aiming past the end")
	eq(builder.aim_side, S, "a station snaps on to the line")
	check(builder.port_text().contains("On the track"), "and says so: " + builder.port_text())
	eq(builder.aim_reason, "", "it can go there")
	_pick("rail")
	await _aim_at(BuildGrid.cell_mid(Vector2i(5, 2)))
	check(builder.port_text().contains("Drag to lay a row"), "out on its own: " + builder.port_text())
	await _teardown()


## Every bent square is drawn between the two sides it opens to, whichever way it was laid.
func test_curves_are_drawn_where_the_track_goes() -> void:
	_setup(Vector3(30, 0, 30))
	var i := 0
	for a: int in 4:
		for b: int in 4:
			for facing: int in 4:
				if (a + 2) % 4 == b or a == b:
					continue
				var c := Vector2i((i % 8) * 4 - 16, (i / 8) * 4 - 16)
				i += 1
				sim.build.place("rail", c, facing, _rich())
				sim.build.place("rail", c + Factory.DIRS[a], a, _rich())
				sim.build.place("rail", c + Factory.DIRS[b], (b + 2) % 4, _rich())
	await _frames(2)
	await tree.process_frame
	var seen := 0
	for key: String in view._bodies:
		var body: StaticBody3D = view._bodies[key]
		if not body.get_meta("curved", false):
			continue
		seen += 1
		var mid := sim.build.piece_center(key)
		var ends := sim.rails.ends(sim.build.pieces[key]["cell"])
		var model := body.get_node("Model") as Node3D
		for local: Vector3 in [Vector3(-1, 0, 0), Vector3(0, 0, -1)]:  # the sides the unturned model joins
			var out := model.global_transform * local - mid
			var side := Factory.DIRS.find(Vector2i(roundi(out.x), roundi(out.z)))
			check(ends.has(side), "%s: the drawn end on side %d is one of %s" % [key, side, ends])
	check(seen >= 24, "%d curves looked at" % seen)
	await _teardown()


func _rich() -> Inventory:
	var inv := Inventory.new()
	inv.give_all({"plank": 9999, "scrap_metal": 9999, "nails": 9999, "metal_plate": 9999})
	return inv


func _line() -> void:
	sim.build.place("rail_station", Vector2i(0, 0), E, _rich())
	for x in range(1, 4):
		sim.build.place("rail", Vector2i(x, 0), E, _rich())
	sim.build.place("rail", Vector2i(4, 0), S, _rich())
	for z in range(1, 4):
		sim.build.place("rail", Vector2i(4, z), S, _rich())


func test_signs_lamps_and_the_cart() -> void:
	_setup(Vector3(-20, 0, -20))
	_line()
	sim.player_pos = Vector3(-20, 0, -20)
	await _frames(3)
	rails.show_stations()
	var a := view.body_for("o:0:0")
	check((a.get_node("Model/Sign_Load") as Node3D).visible and not (a.get_node("Model/Sign_Unload") as Node3D).visible, "the first shows LOAD")
	var lamp := (a.get_node("Lamp") as MeshInstance3D).material_override as StandardMaterial3D
	eq(lamp.albedo_color, RailView.LAMPS["alone"], "a red lamp: no other station yet")
	sim.build.place("rail_station", Vector2i(4, 4), S, _rich())
	for c: Vector2i in [Vector2i(0, 1), Vector2i(5, 4)]:
		sim.build.place("foundation", c, N, _rich())
		sim.build.place("storage", c, N, _rich())
	sim.storages["o:0:1"].add("nails", 60)
	sim.step()
	await _frames(2)
	rails.show_stations()
	eq(lamp.albedo_color, RailView.LAMPS["ok"], "joined: green")
	check((view.body_for("o:4:4").get_node("Model/Sign_Unload") as Node3D).visible, "the second shows UNLOAD")
	eq(rails.carts.size(), 1, "the cart is drawn")
	rails.set_process(false)
	var it: Dictionary = rails.carts["o:0:0"]
	check(not (it["load"] as Node3D).visible, "empty")
	var c: Dictionary = sim.rails.carts["o:0:0"]
	var far := 0.0
	var forward := 0
	var spun := 0
	for i in 780:  # 13 s, the picture 60 times a second to the sim's 20
		if i % 3 == 0:
			sim.step()
		var was := (it["node"] as Node3D).position
		var wheel: Node3D = it["wheels"][0]
		var top := wheel.transform.basis * Vector3.UP
		rails.run_carts(1.0 / 60.0)
		far = maxf(far, (it["node"] as Node3D).position.distance_to(sim.rails.cart_at("o:0:0")["pos"] + Vector3(0, RailView.CART_LIFT, 0)))
		var moved := (it["node"] as Node3D).position - was
		if c["v"] > 2.0:
			forward += 1 if moved.dot(-(it["node"] as Node3D).basis.z) > 0.0 else -1000
			spun += 1 if (wheel.transform.basis * Vector3.UP).z < top.z or top.y < 0.9 else -1000  # its top rolls forward (-Z)
			check((it["load"] as Node3D).visible, "loaded on the way out") if i % 50 == 0 else null
	check(far < 0.5, "drawn where the sim has it (%.2f m off at most)" % far)
	check(forward > 60, "front first on the way out")
	check(spun > 0, "its wheels roll the way it goes")
	for i in 200:
		sim.step()
	check(sim.storages["o:5:4"].count("nails") == 60, "and it unloads")
	sim.swap_rail("o:0:0")
	rails.show_stations()
	check((a.get_node("Model/Sign_Unload") as Node3D).visible, "swapped: the signs change over")
	sim.build.destroy("o:4:0")
	sim.step()
	rails.show_stations()
	eq(lamp.albedo_color, RailView.LAMPS["broken"], "a gap: red")
	await _teardown()


func test_looking_at_it_and_e() -> void:
	_setup(Vector3(1, 0, 4))
	_line()
	var look := Interactor.new()
	_scene.add_child(look)
	look.setup(sim, player.camera, builder, [player.get_rid()])
	await _frames(4)
	await _aim_at(Vector3(1, 1.2, 1))
	look.update_target()
	eq(look.target_key, "o:0:0", "looking at the station")
	check(look.status_text().contains("Rail station") and look.status_text().contains("no track to another station yet"), look.status_text())
	eq(look.interact(), "This station now UNLOADS the cart", "E swaps it")
	await _aim_at(Vector3(3, 0.1, 1))
	look.update_target()
	check(look.status_text().contains("joined at both ends"), "the track says it's joined: " + look.status_text())
	await _teardown()


func test_walking_over_track_and_between_the_docks() -> void:
	_setup(Vector3(1, 0, 6))
	sim.build.place("rail", Vector2i(0, 1), E, _rich())
	sim.build.place("rail_station", Vector2i(0, 0), N, _rich())
	await _frames(4)
	player.set_look(0, 0)
	player.wish_move = Vector2(0, 1)
	await _frames(150)
	check(player.position.z < -1.0, "over the track and out the far side of the station (z %.1f)" % player.position.z)
	near(player.position.y, 0.0, "on the ground all the way", 0.05)
	player.position = Vector3(6, 0, 1)
	player.set_look(90, 0)
	await _frames(120)
	check(player.position.x > 1.9, "its docks stop you from the side (x %.1f)" % player.position.x)
	await _teardown()
