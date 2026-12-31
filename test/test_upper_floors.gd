extends "res://test/base_test.gd"
## Upper floors (Emmitt: "build a ramp to get to build multistory factories", "satisfactory style of foundation sizes and
## they work for ceilings"): a foundation on walls is a ceiling and a floor, ramps and belt lifts go between them, and
## sound, turrets, zombies, saves and the joiner's copy all know which floor something is on.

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


func _grid() -> BuildGrid:
	return BuildGrid.new(data)


## An `n` x `n` ground floor from cell (0, 0) with a wall on its north side only.
func _one_wall(grid: BuildGrid, n: int) -> void:
	for x in n:
		for z in n:
			eq(grid.place("foundation", Vector2i(x, z), N, _rich()), "", "ground floor")
	for x in n:
		eq(grid.place("wall", Vector2i(x, 0), N, _rich()), "", "north wall")


func test_a_cell_knows_its_floor() -> void:
	for cell: Vector2i in [Vector2i(3, 5), Vector2i(-3, -170), Vector2i(0, 0), Vector2i(-1, -1)]:
		eq(BuildGrid.level_of(cell), 0, "%s is on the ground" % cell)
		for level in range(0, BuildGrid.MAX_LEVEL + 1):
			var up := BuildGrid.on_level(cell, level)
			eq(BuildGrid.level_of(up), level, "%s on floor %d" % [cell, level])
			eq(BuildGrid.ground_cell(up), cell, "and back down")
			eq(BuildGrid.on_level(up, 0), cell, "either way")
	near(BuildGrid.cell_mid(Vector2i(2, 3) + UP, 0.1).y, 2.9, "a floor up is 2.8 m up")
	eq(BuildGrid.cell_at(Vector3(5, 0.1, 7)), Vector2i(2, 3), "feet on the ground")
	eq(BuildGrid.cell_at(Vector3(5, 1.4, 7)), Vector2i(2, 3), "halfway up a ramp is still down here")
	eq(BuildGrid.cell_at(Vector3(5, 2.9, 7)), Vector2i(2, 3) + UP, "feet upstairs")


func test_a_foundation_on_walls_is_the_ceiling_and_the_next_floor() -> void:
	var grid := _grid()
	eq(grid.can_place("foundation", UP, N, _rich()), "Needs a wall under it, or one within 3 squares", "not in thin air")
	_one_wall(grid, 1)
	eq(grid.place("foundation", UP, N, _rich()), "", "on a wall it goes")
	eq(grid.place("foundation", UP, N, _rich()), "Already built", "once")
	var size := grid.size_of("foundation", UP)
	var mid := grid.center_for("foundation", UP, N)
	near(mid.y + size.y / 2.0, BuildGrid.STOREY + grid.foundation_top(), "its top is a storey over the floor below")
	var wall := grid.center_for("wall", Vector2i(0, 0), N)
	near(mid.y - size.y / 2.0, wall.y + (data.buildables["wall"]["size"] as Vector3).y / 2.0, "its underside meets the wall's top")
	eq(grid.place("wall", UP, N, _rich()), "", "a wall stands on it")
	near(grid.center_for("wall", UP, N).y, wall.y + BuildGrid.STOREY, "right over the one below")
	eq(grid.place("bed", UP, N, _rich()), "", "and a bed")
	eq(grid.can_place("bed", UP + Vector2i(1, 0), N, _rich()), "Needs a foundation", "a bed needs the floor")
	eq(grid.can_place("belt", UP + Vector2i(1, 0), N, _rich()), "Needs a foundation", "upstairs so does a belt")
	eq(grid.place("foundation", UP * 2, N, _rich()), "", "and a third storey")


func test_as_high_as_it_goes() -> void:
	var grid := _grid()
	_one_wall(grid, 1)
	for level in range(1, BuildGrid.MAX_LEVEL + 1):
		eq(grid.place("foundation", UP * level, N, _rich()), "", "floor %d" % level)
		eq(grid.place("wall", UP * level, N, _rich()), "", "with a wall")
	eq(grid.can_place("foundation", UP * (BuildGrid.MAX_LEVEL + 1), N, _rich()), "That's as high as it goes", "no higher")


func test_an_upper_floor_hangs_out_three_squares_and_no_further() -> void:
	var grid := _grid()
	_one_wall(grid, 1)
	eq(grid.place("foundation", UP, N, _rich()), "", "over the wall")
	for i in range(1, 4):
		eq(grid.place("foundation", UP + Vector2i(0, i), N, _rich()), "", "%d out" % i)
	check(grid.can_place("foundation", UP + Vector2i(0, 4), N, _rich()) != "", "four out is too far")


func test_a_wall_that_holds_a_floor_stays_until_the_floor_is_gone() -> void:
	var grid := _grid()
	_one_wall(grid, 1)
	var wall := grid.key_for("wall", Vector2i(0, 0), N)
	grid.place("foundation", UP, N, _rich())
	grid.place("foundation", UP + Vector2i(0, 1), N, _rich())
	eq(grid.can_remove(wall), "It holds up the floor above: take that down first", "the wall stays")
	eq(grid.can_remove("f:0:%d" % UP.y), "The floor past it hangs on this: take that down first", "so does the floor in between")
	eq(grid.can_remove("f:0:%d" % (UP.y + 1)), "", "the far one can go")
	grid.remove("f:0:%d" % (UP.y + 1), _rich())
	eq(grid.can_remove("f:0:%d" % UP.y), "", "then the near one")
	grid.remove("f:0:%d" % UP.y, _rich())
	eq(grid.can_remove(wall), "", "then the wall")


func test_two_walls_and_either_can_go() -> void:
	var grid := _grid()
	_one_wall(grid, 1)
	grid.place("wall", Vector2i(0, 0), S, _rich())
	grid.place("foundation", UP, N, _rich())
	eq(grid.can_remove(grid.key_for("wall", Vector2i(0, 0), N)), "", "the other still holds it")


func test_when_the_wall_is_wrecked_the_floor_comes_down_with_what_is_on_it() -> void:
	var grid := _grid()
	_one_wall(grid, 1)
	for i in 4:
		grid.place("foundation", UP + Vector2i(0, i), N, _rich())
	grid.place("storage", UP + Vector2i(0, 2), N, _rich())
	grid.place("wall", UP + Vector2i(0, 1), W, _rich())
	grid.place("foundation", UP * 2 + Vector2i(0, 1), N, _rich())
	grid.destroy(grid.key_for("wall", Vector2i(0, 0), N))
	eq(grid.pieces.keys(), ["f:0:0"], "only the ground floor is left")


func test_ramps() -> void:
	var grid := _grid()
	eq(grid.place("ramp", Vector2i(5, 5), N, _rich()), "", "a ramp on bare ground")
	near(grid.center_for("ramp", Vector2i(5, 5), N).z, 10.0, "over both its squares")
	eq(BuildGrid.ramp_exit(Vector2i(5, 5), N), Vector2i(5, 3) + UP, "it comes out two squares on, a floor up")
	eq(grid.can_place("bed", Vector2i(5, 4), N, _rich()), "The ramp is in the way", "its high half is taken")
	eq(grid.can_place("belt", Vector2i(5, 4), N, _rich()), "The ramp is in the way", "for belts too")
	eq(grid.place("foundation", BuildGrid.ramp_exit(Vector2i(5, 5), N), N, _rich()), "", "the floor it leads to rests on it")
	for z in [4, 5]:
		eq(grid.can_place("foundation", Vector2i(5, z) + UP, N, _rich()), "The ramp comes up through here", "the way up stays open")
	eq(grid.can_remove("o:5:5"), "It holds up the floor above: take that down first", "so the ramp stays")
	grid.destroy("o:5:5")
	check(not grid.has_floor(Vector2i(5, 3) + UP), "wrecked, it takes the floor with it")


func test_a_ramp_needs_its_room() -> void:
	var grid := _grid()
	for z in 4:
		for x in 2:
			grid.place("foundation", Vector2i(x, z), N, _rich())
	grid.place("bed", Vector2i(0, 1), N, _rich())
	eq(grid.can_place("ramp", Vector2i(0, 2), N, _rich()), "Something's in the way", "not through a bed")
	grid.remove("o:0:1", _rich())
	grid.place("wall", Vector2i(0, 2), N, _rich())
	eq(grid.can_place("ramp", Vector2i(0, 2), N, _rich()), "A wall is in the way", "nor a wall")
	grid.remove(grid.key_for("wall", Vector2i(0, 2), N), _rich())
	eq(grid.place("ramp", Vector2i(0, 2), N, _rich()), "", "with the room it goes")
	eq(grid.can_place("wall", Vector2i(0, 2), N, _rich()), "The ramp is in the way", "and no wall across it")
	eq(grid.can_place("ramp", Vector2i(1, 1), W, _rich()), "The ramp is in the way", "nor another ramp into it")
	grid.place("wall", Vector2i(1, 2), E, _rich())
	grid.place("foundation", Vector2i(1, 2) + UP, N, _rich())
	eq(grid.can_place("ramp", Vector2i(1, 3), N, _rich()), "Leave the two squares over it open", "and none under a floor")


func test_a_ramp_from_the_first_floor_to_the_second() -> void:
	var grid := _grid()
	_one_wall(grid, 4)
	for z in 4:
		grid.place("foundation", Vector2i(0, z) + UP, N, _rich())
	eq(grid.place("ramp", Vector2i(0, 3) + UP, N, _rich()), "", "a ramp on the first floor")
	eq(grid.place("foundation", BuildGrid.ramp_exit(Vector2i(0, 3) + UP, N), N, _rich()), "", "holds the second")
	near(grid.center_for("ramp", Vector2i(0, 3) + UP, N).y - 1.45, BuildGrid.STOREY, "and starts at the first floor's line")
	eq(grid.can_remove("f:0:%d" % (UP.y + 2)), "Remove what's on it first", "the floor under its high half stays")


func test_tall_things_do_not_go_under_floors() -> void:
	var grid := _grid()
	_one_wall(grid, 2)
	grid.place("power_pole", Vector2i(0, 1), N, _rich())
	check("too tall" in grid.can_place("foundation", Vector2i(0, 1) + UP, N, _rich()), "no ceiling through a power pole")
	grid.place("foundation", Vector2i(1, 0) + UP, N, _rich())
	eq(grid.can_place("power_pole", Vector2i(1, 0), N, _rich()), "Too tall to fit under this floor", "nor a pole through a ceiling")
	eq(grid.place("power_pole", Vector2i(1, 0) + UP, N, _rich()), "", "upstairs in the open is fine")


func test_a_whole_slab_goes_down_in_one_go() -> void:
	var sim := SimWorld.new(12.0)
	sim.inventory.give_all({"plank": 900, "nails": 900})
	sim.build.place("foundation", Vector2i(0, 0), N, sim.inventory)
	sim.build.place("wall", Vector2i(0, 0), N, sim.inventory)
	var cells := []
	for x in 4:
		for z in 4:
			cells.append(Vector2i(x, z) + UP)
	eq(sim.build.holding(cells).size(), 10, "the squares within three steps of the wall would hold")
	var before := sim.inventory.count("plank")
	var done := sim.place_pieces("foundation", cells, 0, Vector3.ZERO)
	eq(done["built"].size(), 10, "and get built, in any order")
	check("Needs a wall" in done["why"], "and it says why not the rest")
	eq(before - sim.inventory.count("plank"), 40, "4 planks each, for what was built")
	var keys: Array = done["built"].map(func(c: Vector2i) -> String: return "f:%d:%d" % [c.x, c.y])
	var down := sim.take_down_all(keys)
	eq(down["taken"], 10, "all down again, whatever hangs on what")
	check(not sim.build.has_floor(UP), "none left")


func test_the_sizes() -> void:
	var grid := _grid()
	var plain := BuildController.slab_at(Vector2i(10, 10), 2, N, grid)
	eq(plain.size(), 4, "2 x 2")
	eq(plain[0], Vector2i(10, 10), "from where you point")
	check(plain.all(func(c: Vector2i) -> bool: return c.y <= 10), "away from you")
	eq(BuildController.slab_at(Vector2i(10, 10), 4, E, grid).size(), 16, "4 x 4")
	_one_wall(grid, 4)
	for aim: Vector2i in [Vector2i(0, 0), Vector2i(3, 3), Vector2i(1, 2)]:
		var over := BuildController.slab_at(aim + UP, 4, N, grid)
		check(over.all(func(c: Vector2i) -> bool: return grid.has_floor(c - UP)), "over a room it covers the room (from %s)" % aim)
	eq(grid.holding(BuildController.slab_at(UP, 4, N, grid)).size(), 16, "and one wall holds all of it")


func _run(f: Factory, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		f.tick(TICK)


func _lift_world() -> SimWorld:
	var sim := SimWorld.new(12.0)
	for x in range(-2, 4):
		sim.build.place("foundation", Vector2i(x, 0), N, _rich())
		sim.build.place("wall", Vector2i(x, 0), N, _rich())
	return sim


func test_a_belt_lift_carries_up() -> void:
	var sim := _lift_world()
	eq(sim.build.place("belt", Vector2i(-1, 0), E, _rich()), "", "a belt")
	eq(sim.build.place("belt_lift", Vector2i(0, 0), E, _rich()), "", "into a lift")
	sim.build.place("foundation", Vector2i(1, 0) + UP, N, _rich())
	sim.build.place("foundation", Vector2i(2, 0) + UP, N, _rich())
	sim.build.place("belt", Vector2i(1, 0) + UP, E, _rich())
	sim.build.place("storage", Vector2i(2, 0) + UP, N, _rich())
	eq(sim.factory.belt_link(Vector2i(-1, 0))["kind"], "belt", "the belt feeds the lift")
	eq(sim.factory.belt_link(Vector2i(0, 0))["cell"], Vector2i(1, 0) + UP, "the lift feeds the belt upstairs")
	sim.factory.belts[Vector2i(-1, 0)].accept("nails")
	for i in roundi(12.0 / TICK):
		sim.step()
	eq(sim.storages[sim.build.object_at(Vector2i(2, 0) + UP)].count("nails"), 1, "nails arrive in the crate upstairs")


func test_a_belt_lift_carries_down() -> void:
	var sim := _lift_world()
	sim.build.place("belt_lift", Vector2i(0, 0), E, _rich())
	sim.build.place("belt", Vector2i(1, 0), E, _rich())
	sim.build.place("foundation", Vector2i(-1, 0) + UP, N, _rich())
	sim.build.place("belt", Vector2i(-1, 0) + UP, E, _rich())
	sim.factory.belts[Vector2i(-1, 0) + UP].accept("nails")
	_run(sim.factory, 2.0)
	var lift: Factory.Belt = sim.factory.belts[Vector2i(0, 0)]
	eq(lift.items.size(), 1, "the lift takes it at the top")
	check(lift.down, "and is going down")
	check(not lift.can_accept_at(false), "and takes nothing at the bottom meanwhile")
	eq(lift.out_cell(), Vector2i(1, 0), "it comes out at the bottom")
	_run(sim.factory, Factory.LIFT_SPAN)  # a floor's worth of belt
	eq(sim.factory.belts[Vector2i(1, 0)].items.size(), 1, "onto the belt there")
	check(lift.can_accept_at(false), "then it can go up")


func test_a_lifts_top_is_taken() -> void:
	var sim := _lift_world()
	sim.build.place("belt_lift", Vector2i(0, 0), E, _rich())
	eq(sim.build.place("foundation", UP, N, _rich()), "", "a floor can go round it")
	eq(sim.build.can_place("bed", UP, N, _rich()), "The belt lift is in the way", "but nothing stands on it")
	sim.build.remove(sim.build.object_at(Vector2i(0, 0)), _rich())
	eq(sim.build.can_place("bed", UP, N, _rich()), "", "until it's gone")
	check(sim.factory.lift_tops.is_empty(), "and the factory forgets it")
	sim.build.place("bed", UP, N, _rich())
	eq(sim.build.can_place("belt_lift", Vector2i(0, 0), E, _rich()), "Something upstairs is in the way", "or the other way round")


func test_machines_upstairs_make_noise_upstairs_and_a_floor_muffles_it() -> void:
	var sim := _lift_world()
	sim.power.free = true
	sim.build.place("foundation", UP, N, _rich())
	eq(sim.build.place("smelter", UP, E, _rich()), "", "a smelter upstairs")
	var m: Factory.Machine = sim.factory.machines[UP]
	m.input["scrap_metal"] = 10
	for i in 40:
		sim.step()
	var heard: Array = sim.noise.continuous.filter(func(s: Dictionary) -> bool: return s["kind"] == "smelter")
	eq(heard.size(), 1, "it's heard")
	if heard.size() == 1:
		near((heard[0]["pos"] as Vector3).y, BuildGrid.STOREY + 1.0, "from up there")
	eq(sim.noise.walls_between(Vector3(1, 3.8, 1), Vector3(1, 1, 1)), 1, "the floor between counts as a wall")
	eq(sim.noise.walls_between(Vector3(5, 3.8, 1), Vector3(5, 1, 1)), 0, "where there's no floor, nothing")


func test_walls_block_sound_and_sight_on_their_own_floor_only() -> void:
	var sim := _lift_world()  # a wall along z = 0 on the ground floor
	eq(sim.noise.walls_between(Vector3(1, 1, 1), Vector3(1, 1, -3)), 1, "down here it's in the way")
	eq(sim.noise.walls_between(Vector3(1, 3.8, 1), Vector3(1, 3.8, -3)), 0, "over it nothing is")
	sim.build.place("foundation", UP, N, _rich())
	sim.build.place("wall", UP, N, _rich())
	eq(sim.noise.walls_between(Vector3(1, 3.8, 1), Vector3(1, 3.8, -3)), 1, "until there's a wall up there")
	eq(sim.noise.sound_crossings(Vector3(1, 3.8, 1), Vector3(1, 3.8, -3)).size(), 1, "and the rings agree")
	near(sim.noise.sound_crossings(Vector3(1, 3.8, 1), Vector3(1, 3.8, -3))[0].x, 1.0, "a metre away")


func test_traps_only_catch_their_own_floor() -> void:
	var sim := _lift_world()
	sim.build.place("foundation", UP, N, _rich())
	sim.build.place("bear_trap", Vector2i(0, 0), N, _rich())
	var z := sim.horde.spawn("shambler", Vector3(1, 2.9, 1))
	for i in 10:
		z.pos = Vector3(1, 2.9, 1)
		sim.step()
	near(z.pinned, 0.0, "a zombie upstairs doesn't step in it")
	for i in 3:
		z.pos = Vector3(1, 0.1, 1)
		sim.step()
	check(z.pinned > 0.0, "one down here does")


func test_a_zombie_bites_nobody_through_a_floor() -> void:
	var sim := _lift_world()
	sim.build.place("foundation", UP, N, _rich())
	sim.player_pos = Vector3(1, 2.9, 1)
	var z := sim.horde.spawn("shambler", Vector3(1, 0.1, 1.4))
	z.state = ZombieBrain.State.CHASE
	z.last_seen = sim.player_pos
	var hp := sim.player.health
	for i in 60:
		z.pos = Vector3(1, 0.1, 1.4)
		z.los_clear = true
		sim.step()
	check(z.state != ZombieBrain.State.ATTACK, "right under you it can't reach")
	near(sim.player.health, hp, "and you're not hurt", 0.5)


func test_standing_on_a_machine_is_no_way_out() -> void:
	var sim := SimWorld.new(12.0)
	sim.player_pos = Vector3(1, 2.2, 1)
	var z := sim.horde.spawn("shambler", Vector3(1, 0.1, 1.8))
	z.state = ZombieBrain.State.CHASE
	var hp := sim.player.health
	for i in 60:
		z.pos = Vector3(1, 0.1, 1.8)
		z.los_clear = true
		sim.step()
	check(sim.player.health < hp, "up on a 2 m machine it still gets you")


func test_a_zombie_wrecks_a_noisy_machine_on_its_own_floor_only() -> void:
	var sim := _lift_world()
	sim.build.place("foundation", UP, N, _rich())
	sim.build.place("smelter", UP, E, _rich())
	sim.player_pos = Vector3(300, 0, 300)
	for up: bool in [false, true]:
		var z := sim.horde.spawn("shambler", Vector3(1, 2.9 if up else 0.1, 1.5))
		z.hear(Vector3(1, 3.8, 1), sim.build.object_at(UP))
		eq(z.state, ZombieBrain.State.INVESTIGATE, "it hears the smelter upstairs")
		var broke := false
		for i in 40:
			z.think(TICK, sim.player_pos, false, false, sim.build.pieces)
			broke = broke or z.state == ZombieBrain.State.BREAK
		eq(broke, up, "wrecks it from beside it, not from under it" if up else "from below it can't reach")


func test_a_zombie_that_cannot_get_up_goes_for_what_holds_the_floor() -> void:
	var sim := _lift_world()
	for x in range(-1, 2):
		sim.build.place("foundation", Vector2i(x, 0) + UP, N, _rich())
	sim.player_pos = Vector3(1, 2.9, 1)
	var z := sim.horde.spawn("shambler", Vector3(1, 0.1, 1.4))
	z.state = ZombieBrain.State.CHASE
	z.last_seen = sim.player_pos
	z.target_pos = sim.player_pos
	var began := false
	for i in 1200:
		z.los_clear = true
		z.cut_off = true
		sim.step()
		z.pos = Vector3(z.target_pos.x, 0.1, z.target_pos.z) if z.prop_key != "" and z.state == ZombieBrain.State.CHASE else z.pos
		z.pos.z = maxf(z.pos.z, 0.6)
		began = began or z.state == ZombieBrain.State.BREAK
		if not sim.build.has_floor(UP):
			break
	check(began, "it starts on a wall under you")


func test_what_lay_upstairs_falls_when_the_floor_does() -> void:
	var sim := _lift_world()
	for x in range(-2, 4):
		if x != 0:
			sim.build.destroy(sim.build.key_for("wall", Vector2i(x, 0), N))
	sim.build.place("foundation", UP, N, _rich())
	sim.drop_bag(Vector3(1, 2.9, 1), {"nails": 3})
	near(sim.floor_under(Vector3(1, 0, 1), 3.5), 2.9, "the floor up there")
	near(sim.floor_under(Vector3(1, 0, 1), 1.0), 0.0, "and the ground under it")
	sim.build.destroy(sim.build.key_for("wall", Vector2i(0, 0), N))
	check(not sim.build.has_floor(UP), "the floor goes")
	near((sim.bags[0]["pos"] as Vector3).y, 0.0, "the bag is on the ground", 0.15)


func test_saves_keep_the_floors() -> void:
	var sim := _lift_world()
	for x in range(-1, 3):
		sim.build.place("foundation", Vector2i(x, 0) + UP, N, _rich())
	sim.build.place("wall", Vector2i(1, 0) + UP, N, _rich())
	sim.build.place("storage", Vector2i(2, 0) + UP, N, _rich())
	sim.build.place("belt_lift", Vector2i(-2, 0), E, _rich())
	sim.build.place("belt", Vector2i(-1, 0) + UP, E, _rich())
	sim.build.place("ramp", Vector2i(3, 6), S, _rich())
	sim.storages[sim.build.object_at(Vector2i(2, 0) + UP)].add("nails", 7)
	var lift: Factory.Belt = sim.factory.belts[Vector2i(-2, 0)]
	lift.down = true
	lift.accept("nails")
	var copy := SimWorld.new(12.0)
	eq(SaveGame.apply(copy, JSON.parse_string(JSON.stringify(SaveGame.to_dict(sim)))), "", "loads")
	eq(copy.build.pieces.size(), sim.build.pieces.size(), "every piece")
	check(copy.build.has_floor(Vector2i(1, 0) + UP), "the floor")
	eq(copy.storages[copy.build.object_at(Vector2i(2, 0) + UP)].count("nails"), 7, "the crate up there and what's in it")
	var there: Factory.Belt = copy.factory.belts[Vector2i(-2, 0)]
	check(there.lift and there.down and there.items.size() == 1, "the lift, on its way down with its nails")
	eq(copy.factory.lift_tops.get(Vector2i(-2, 0) + UP), Vector2i(-2, 0), "taking up its square upstairs")
	eq(copy.build.can_place("bed", Vector2i(3, 7), N, _rich()), "The ramp is in the way", "and the ramp both of its own")
