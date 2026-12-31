extends "res://test/base_test.gd"
## Upper floors with real physics: aiming a ceiling from below, the sizes on R, walking up a ramp, standing upstairs, a
## slab taken down in one hold, and a zombie that follows you up.

const N := BuildGrid.Side.NORTH
const E := BuildGrid.Side.EAST
const S := BuildGrid.Side.SOUTH
const W := BuildGrid.Side.WEST
const UP := BuildGrid.UPSTAIRS

var _scene: Node3D
var sim: SimWorld
var view: BuildView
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
	player = Player.new()
	player.use_device_input = false
	player.position = at
	_scene.add_child(player)
	builder = BuildController.new()
	_scene.add_child(builder)
	builder.setup(sim, player.camera, [player.get_rid()])
	builder.set_active(true)


func _teardown() -> void:
	_scene.queue_free()
	await tree.process_frame


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _look(yaw: float, pitch: float) -> void:
	player.set_look(yaw, pitch)
	await _frames(2)
	builder.update_aim()


## A 4 x 4 room from cell (0, 0) with walls all round but for a gap in the south.
func _room() -> void:
	for x in 4:
		for z in 4:
			sim.build.place("foundation", Vector2i(x, z), N, _rich())
	for i in 4:
		sim.build.place("wall", Vector2i(i, 0), N, _rich())
		sim.build.place("wall", Vector2i(0, i), W, _rich())
		sim.build.place("wall", Vector2i(3, i), E, _rich())
		if i != 1:
			sim.build.place("wall", Vector2i(i, 3), S, _rich())


func _rich() -> Inventory:
	var inv := Inventory.new()
	inv.give_all({"plank": 9999, "scrap_metal": 9999, "nails": 9999, "metal_plate": 9999})
	return inv


func _pick(id: String) -> void:
	builder.select(BuildController.PIECES.find(id))


func test_looking_up_lays_the_ceiling() -> void:
	_setup(Vector3(3, 0.2, 5))
	_room()
	await _frames(5)
	_pick("foundation")
	await _look(0, 45)
	check(builder.aim_valid, "looking up at the walls' height aims")
	eq(BuildGrid.level_of(builder.aim_cell), 1, "at the floor over you")
	eq(builder.aim_reason, "", "and it can go there")
	eq(builder.try_place(), "", "one square of ceiling")
	eq(_floors_up(), 1, "up it goes")
	await _look(0, -40)
	eq(BuildGrid.level_of(builder.aim_cell), 0, "looking down it's the ground as always")
	await _teardown()


func test_one_click_roofs_the_whole_room() -> void:
	_setup(Vector3(3, 0.2, 5))
	_room()
	await _frames(5)
	_pick("foundation")
	builder.turn()
	eq(builder.slab, 2, "R: 4 m")
	builder.turn()
	eq(builder.slab, 4, "R again: 8 m")
	await _look(20, 45)
	eq(builder.aim_reason, "", "it can go there")
	check(builder.try_place().begins_with("Built 16"), "all sixteen at once: %s" % builder.last_message)
	for x in 4:
		for z in 4:
			check(sim.build.has_floor(Vector2i(x, z) + UP), "ceiling over %d, %d" % [x, z])
	await _frames(3)
	var body := view.body_for("f:1:%d" % (UP.y + 1))
	check(body != null, "with a body")
	builder.turn()
	eq(builder.slab, 1, "R once more: back to one")
	await _teardown()


func test_the_preview_is_red_past_what_you_can_pay() -> void:
	_setup(Vector3(3, 0.2, 5))
	_room()
	await _frames(5)
	sim.inventory.take_all({"plank": sim.inventory.count("plank")})
	sim.inventory.give_all({"plank": 41})
	_pick("foundation")
	builder.slab = 4
	await _look(20, 45)
	var green := 0
	for g: MeshInstance3D in builder._run_ghosts:
		if g.visible and (g.material_override as StandardMaterial3D).albedo_color.g > 0.5:
			green += 1
	eq(green, 10, "41 planks: ten squares green")
	check("64 Plank" in builder.status_text(), "the line says what all of it costs")
	check(builder.try_place().begins_with("Built 10 of 16"), "ten get built: %s" % builder.last_message)
	eq(_floors_up(), 10, "ten squares of ceiling")
	await _teardown()


func test_the_words_and_the_colours_agree() -> void:
	_setup(Vector3(3, 0.2, 7))
	for x in 4:
		for z in 4:
			sim.build.place("foundation", Vector2i(x, z), N, _rich())
		sim.build.place("wall", Vector2i(x, 0), N, _rich())
	var post := StaticBody3D.new()  # a lamp post up through the last square
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 8, 0.2)
	shape.shape = box
	post.add_child(shape)
	post.position = Vector3(7, 0, 1)
	_scene.add_child(post)
	await _frames(5)
	_pick("foundation")
	builder.slab = 4
	await _look(0, 20)
	check(BuildGrid.ground_cell(builder.aim_cell).y > 0, "pointing at a square with no wall of its own")
	eq(builder.aim_reason, "", "laid together they hold: no complaint")
	var green := 0
	for g: MeshInstance3D in builder._run_ghosts:
		if g.visible and (g.material_override as StandardMaterial3D).albedo_color.g > 0.5:
			green += 1
	eq(green, 14, "the one with the lamp post in it is red, and the corner that hung on it")
	check(builder.try_place().begins_with("Built 14 of 16"), "and that's what gets built: %s" % builder.last_message)
	await _teardown()


func test_a_slab_comes_down_the_way_it_went_up() -> void:
	_setup(Vector3(3, 0.2, 5))
	_room()
	for x in 4:
		for z in 4:
			sim.build.place("foundation", Vector2i(x, z) + UP, N, _rich())
	await _frames(5)
	_pick("foundation")
	await _look(0, 60)
	check(builder.aim_remove_key != "", "the ceiling's in view")
	eq(builder.remove_keys().size(), 1, "one square at the small size")
	builder.slab = 2
	builder.update_aim()
	eq(builder.remove_keys().size(), 4, "four at 4 m")
	eq(builder.try_remove(), "", "down they come")
	eq(_floors_up(), 12, "four fewer")
	await _teardown()


func _floors_up() -> int:
	var n := 0
	for key: String in sim.build.pieces:
		if key.begins_with("f:") and BuildGrid.level_of(sim.build.pieces[key]["cell"]) > 0:
			n += 1
	return n


func test_walking_up_a_ramp_and_building_on_from_there() -> void:
	_setup(Vector3(1, 0.1, 13))
	eq(sim.build.place("ramp", Vector2i(0, 5), N, _rich()), "", "a ramp ahead")
	for z in [3, 2]:
		eq(sim.build.place("foundation", Vector2i(0, z) + UP, N, _rich()), "", "and a floor at its top")
	await _frames(5)
	player.set_look(0, 0)
	player.wish_move = Vector2(0, 1)
	for i in 240:
		await tree.physics_frame
		if player.global_position.z < 5.5:
			break
	player.wish_move = Vector2.ZERO
	await _frames(20)
	near(player.global_position.y, BuildGrid.STOREY + sim.build.foundation_top(), "you walk up it, onto the floor", 0.1)
	_pick("foundation")
	await _look(0, -35)
	eq(BuildGrid.level_of(builder.aim_cell), 1, "up here you build this floor on")
	eq(builder.aim_reason, "", "past its edge")
	eq(builder.try_place(), "", "it goes")
	_pick("wall")
	await _look(0, -50)
	eq(BuildGrid.level_of(builder.aim_cell), 1, "walls stand on it")
	eq(builder.try_place(), "", "a wall upstairs")
	await _teardown()


func test_a_ramp_is_aimed_and_blocked_like_the_rest() -> void:
	_setup(Vector3(1, 0.1, 13))
	await _frames(5)
	_pick("ramp")
	await _look(0, -30)
	eq(builder.aim_reason, "", "on open ground")
	eq(builder.try_place(), "", "one click")
	var key := ""
	for k: String in sim.build.pieces:
		if sim.build.pieces[k]["id"] == "ramp":
			key = k
	check(key != "", "it stands")
	eq(int(sim.build.pieces[key]["side"]) if key != "" else -1, N, "rising away from you")
	await _teardown()


func test_a_sloped_belt_is_aimed_and_walked_up() -> void:
	_setup(Vector3(1, 0.1, 13))
	for z in [3, 2]:
		sim.build.place("foundation", Vector2i(0, z), N, _rich())
		sim.build.place("wall", Vector2i(0, z), E, _rich())
		eq(sim.build.place("foundation", Vector2i(0, z) + UP, N, _rich()), "", "a floor for its top to meet")
	await _frames(5)
	_pick("belt_slope")
	await _look(0, -42)
	eq(builder.aim_reason, "", "on open ground")
	eq(builder.aim_cell, Vector2i(0, 5), "its foot where you look")
	check(builder.port_text().contains("carries up or down"), "the build line says what it does")
	eq(builder.try_place(), "", "one click")
	check(sim.factory.belts.has(Vector2i(0, 5)) and sim.factory.belts[Vector2i(0, 5)].slope, "it stands")
	player.set_look(0, 0)
	player.wish_move = Vector2(0, 1)
	for i in 240:
		await tree.physics_frame
		if player.global_position.z < 5.5:
			break
	player.wish_move = Vector2.ZERO
	await _frames(20)
	near(player.global_position.y, BuildGrid.STOREY + sim.build.foundation_top(), "and you can walk up it", 0.1)
	await _teardown()


func test_a_zombie_follows_you_upstairs() -> void:
	_setup(Vector3(1, 3.0, 3))
	builder.set_active(false)
	sim.build.place("ramp", Vector2i(0, 5), N, _rich())
	for x in range(-1, 2):
		for z in range(0, 4):
			sim.build.place("foundation", Vector2i(x, 3 - z) + UP, N, _rich())
	var nav := NavBaker.new()
	_scene.add_child(nav)
	nav.setup(_scene, AABB(Vector3(-20, -1, -20), Vector3(40, 13, 40)))
	nav.bake_now()
	await nav.wait_synced()
	var map := _scene.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, Vector3(1, 0, 16), Vector3(1, 2.9, 3), true)
	check(path.size() > 0 and path[-1].y > 2.5, "there's a way up")
	var zview := ZombieView.new()
	_scene.add_child(zview)
	var z := sim.horde.spawn("shambler", Vector3(1, 0, 15))
	z.facing = Vector3.FORWARD
	zview.setup(sim, player)
	z.state = ZombieBrain.State.CHASE
	z.last_seen = player.global_position
	z.target_pos = player.global_position
	var highest := 0.0
	for i in 1200:
		await tree.physics_frame
		sim.player_pos = player.global_position
		if i % 3 == 2:
			z.last_seen = player.global_position
			sim.step()
		highest = maxf(highest, z.pos.y)
		if z.state == ZombieBrain.State.ATTACK:
			break
	near(player.global_position.y, 2.9, "you stand upstairs", 0.1)
	check(highest > 2.5, "it walks up the ramp (got to %.1f m)" % highest)
	eq(z.state, ZombieBrain.State.ATTACK, "and gets to you")
	await _teardown()
