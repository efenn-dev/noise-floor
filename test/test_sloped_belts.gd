extends "res://test/base_test.gd"
## Sloped belts (Emmitt: "a conveyer belt that transports materials up and down like in Satisfactory") and the belts'
## new look ("the belt looked kind of simple"): what a slope takes and gives and which way it runs, where one fits, belts
## that bend, items that stay on the band all the way, and saves and the joiner's copy.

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


func _put(sim: SimWorld, id: String, cell: Vector2i, side: int = N) -> void:
	eq(sim.build.place(id, cell, side, _rich()), "", "%s at %s" % [id, cell])


## A floor upstairs at (0..3, 0), held by walls under its north edge. A slope at (-2, 0) facing east comes up to it.
func _world() -> SimWorld:
	var sim := SimWorld.new(12.0)
	sim.power.free = true
	for x in range(0, 4):
		_put(sim, "foundation", Vector2i(x, 0))
		_put(sim, "wall", Vector2i(x, 0))
		_put(sim, "foundation", Vector2i(x, 0) + UP)
	return sim


func _run(sim: SimWorld, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		sim.step()


func test_where_it_fits() -> void:
	var grid := BuildGrid.new(data)
	eq(grid.can_place("belt_slope", Vector2i(5, 5), E, _rich()), "", "on bare ground")
	grid.place("bed", Vector2i(6, 5), N, _rich())
	grid.place("foundation", Vector2i(6, 5), N, _rich())
	eq(grid.place("bed", Vector2i(6, 5), N, _rich()), "", "a bed where its high half would go")
	eq(grid.can_place("belt_slope", Vector2i(5, 5), E, _rich()), "Something's in the way", "both squares have to be free")
	grid.place("foundation", Vector2i(5, 6), N, _rich())
	eq(grid.place("belt_slope", Vector2i(5, 5), S, _rich()), "", "turned away it goes")
	eq(grid.can_place("belt", Vector2i(5, 6), E, _rich()), "The sloped belt is in the way", "its high half takes its square")
	eq(grid.can_place("wall", Vector2i(5, 6), N, _rich()), "The sloped belt is in the way", "and no wall goes across its middle")
	for z in range(4, 8):
		grid.place("foundation", Vector2i(4, z), N, _rich())
		grid.place("wall", Vector2i(4, z), W, _rich())
		eq(grid.place("foundation", Vector2i(4, z) + UP, N, _rich()), "", "a floor beside it")
	eq(grid.place("foundation", Vector2i(5, 5) + UP, N, _rich()), "", "a floor can go over its low half")
	eq(grid.can_place("foundation", Vector2i(5, 6) + UP, N, _rich()), "The sloped belt comes up through here", "not over its high one")
	eq(grid.place("foundation", Vector2i(5, 7) + UP, N, _rich()), "", "and one meets its top")
	near(grid.center_for("belt_slope", Vector2i(5, 5), S).y, 1.6, "it stands on the ground")
	grid.place("foundation", Vector2i(5, 5), N, _rich())
	near(grid.center_for("belt_slope", Vector2i(5, 5), S).y, 1.6 + grid.foundation_top(), "or on a foundation")
	eq(grid.can_place("belt_slope", Vector2i(4, 4) + UP, N, _rich()), "Needs a foundation under both halves", "upstairs too")


func test_it_carries_up() -> void:
	var sim := _world()
	_put(sim, "belt", Vector2i(-3, 0), E)
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	_put(sim, "belt", UP, E)
	_put(sim, "storage", Vector2i(1, 0) + UP)
	var slope: Factory.Belt = sim.factory.belts[Vector2i(-2, 0)]
	eq(slope.top, Vector2i(-1, 0) + UP, "its top is upstairs over its high half")
	check(not slope.down, "fed from below it runs up")
	eq(sim.belt_target(Vector2i(-3, 0))["kind"], "belt", "the belt feeds it")
	eq(sim.belt_target(Vector2i(-2, 0)), {"kind": "belt", "cell": UP, "ok": false, "bad": false}, "it feeds the belt upstairs")
	for item in ["nails", "plank", "nails", "plank"]:
		sim.factory.belts[Vector2i(-3, 0)].accept(item)
		_run(sim, 0.3)
	_run(sim, 1.0 + Factory.SLOPE_SPAN + 1.5)
	var crate: Inventory = sim.storages[sim.build.object_at(Vector2i(1, 0) + UP)]
	eq([crate.count("nails"), crate.count("plank")], [2, 2], "everything arrives upstairs")


func test_it_carries_down() -> void:
	var sim := _world()
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	_put(sim, "belt", UP, W)
	var slope: Factory.Belt = sim.factory.belts[Vector2i(-2, 0)]
	check(slope.down, "a belt feeding its top turns it round before anything rides it")
	eq(slope.out_cell(), Vector2i(-3, 0), "it comes out at its foot")
	_put(sim, "foundation", Vector2i(-3, 0))
	_put(sim, "storage", Vector2i(-3, 0))
	eq(sim.belt_target(Vector2i(-2, 0))["kind"], "crate", "into the crate there")
	sim.factory.belts[UP].accept("nails")
	_run(sim, 2.0)
	eq(slope.items.size(), 1, "on its way")
	check(not slope.can_accept_at(false), "it takes nothing at the bottom meanwhile")
	sim.build.remove(sim.build.object_at(UP), Inventory.new())
	check(slope.down, "nor turns round under it when what fed it goes")
	_run(sim, Factory.SLOPE_SPAN)
	eq(sim.storages[sim.build.object_at(Vector2i(-3, 0))].count("nails"), 1, "nails in the crate downstairs")


func test_only_its_ends_take_things() -> void:
	var sim := _world()
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	_put(sim, "belt", Vector2i(-2, 1), N)
	eq(sim.belt_target(Vector2i(-2, 1))["kind"], "belt_side", "a belt pointing at its foot's side")
	check(sim.belt_target(Vector2i(-2, 1))["bad"], "is wrong")
	check(sim.belt_link_words(sim.belt_target(Vector2i(-2, 1))).contains("two ends"), "and the build line says why")
	sim.factory.belts[Vector2i(-2, 1)].accept("nails")
	_run(sim, 2.0)
	eq(sim.factory.belts[Vector2i(-2, 1)].items.size(), 1, "so its nails stay on it")


func test_a_full_slope_keeps_its_spacing_and_its_pace() -> void:
	var sim := _world()
	_put(sim, "belt", Vector2i(-3, 0), E)
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	var slope: Factory.Belt = sim.factory.belts[Vector2i(-2, 0)]
	for i in roundi(12.0 / TICK):
		if sim.factory.belts[Vector2i(-3, 0)].can_accept():
			sim.factory.belts[Vector2i(-3, 0)].accept("nails")
		sim.step()
	eq(slope.items.size(), 11, "blocked at the top it holds one every half metre, both ends included")
	for i in range(1, slope.items.size()):
		check(slope.items[i - 1]["pos"] - slope.items[i]["pos"] >= Factory.SPACING / Factory.SLOPE_SPAN - 1e-6, "none closer (%d)" % i)
	var back := Inventory.new()
	sim.inventory.items().map(func(it: String) -> void: sim.inventory.remove(it, sim.inventory.count(it)))
	sim.build.remove(sim.build.object_at(Vector2i(-2, 0)), back)
	eq(sim.inventory.count("nails"), 11, "taken down, what rode it comes back")
	check(sim.factory.lift_tops.is_empty(), "and the factory forgets its top")


func test_machines_and_slopes() -> void:
	var sim := _world()
	_put(sim, "foundation", Vector2i(-3, 0))
	_put(sim, "smelter", Vector2i(-3, 0), E)
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	_put(sim, "press", UP, E)
	check(sim.machine_port_words(Vector2i(-3, 0)).contains("onto a belt"), "a smelter puts its plates on the slope")
	check(sim.machine_port_words(UP).contains("fed by a belt"), "the slope feeds the press upstairs")
	eq(sim.belt_target(Vector2i(-2, 0))["ok"], true, "with a tick")
	sim.factory.machines[Vector2i(-3, 0)].input["scrap_metal"] = 10
	_run(sim, 14.0)
	check(sim.factory.machines[UP].crafted > 0, "and the press works")


func test_it_snaps() -> void:
	var sim := _world()
	_put(sim, "belt", Vector2i(-3, 0), E)
	eq(sim.factory.snap_belt_facing(Vector2i(-2, 0), "belt_slope"), E, "on from the belt behind it")
	sim.build.remove(sim.build.object_at(Vector2i(-3, 0)), Inventory.new())
	_put(sim, "belt", UP, W)
	eq(sim.factory.snap_belt_facing(Vector2i(-2, 0), "belt_slope"), E, "or up to a belt that ends upstairs, to bring it down")
	eq(sim.factory.snap_belt_facing(Vector2i(-1, 0), "belt_lift"), W, "a lift the same, under that belt's end")
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	eq(sim.factory.snap_belt_facing(Vector2i(-3, 0)), W, "and a belt at its foot carries on from it")


func test_belts_bend() -> void:
	var sim := SimWorld.new(12.0)
	_put(sim, "belt", Vector2i(0, 0), N)
	eq(sim.factory.bend(Vector2i(0, 0)), -1, "alone it's straight")
	_put(sim, "belt", Vector2i(-1, 0), E)
	eq(sim.factory.bend(Vector2i(0, 0)), W, "fed from the west only, it curves from there")
	_put(sim, "belt", Vector2i(1, 0), W)
	eq(sim.factory.bend(Vector2i(0, 0)), -1, "fed from both sides, straight")
	sim.build.remove(sim.build.object_at(Vector2i(-1, 0)), Inventory.new())
	eq(sim.factory.bend(Vector2i(0, 0)), E, "from the east only")
	_put(sim, "belt", Vector2i(0, 1), N)
	eq(sim.factory.bend(Vector2i(0, 0)), -1, "and from behind too: straight")
	sim.factory.belts[Vector2i(1, 0)].accept("nails")
	sim.factory.belts[Vector2i(0, 1)].accept("plank")
	_run(sim, 1.5)
	for entry: Dictionary in sim.factory.belts[Vector2i(0, 0)].items:
		eq(entry.get("from", -1), E if entry["item"] == "nails" else -1, "%s remembers the side it came in on" % entry["item"])
	eq(sim.factory.belts[Vector2i(0, 0)].items.size(), 2, "both got on")


## Every way through every kind of belt starts and ends exactly where the next one begins, on the band.
func test_nothing_jumps() -> void:
	var sim := _world()
	for p: Array in [["belt", Vector2i(-4, 1), N], ["belt", Vector2i(-4, 0), E], ["belt", Vector2i(-3, 0), E], ["belt_slope", Vector2i(-2, 0), E],
			["belt", UP, E], ["belt", Vector2i(1, 0) + UP, E]]:
		_put(sim, p[0], p[1], p[2])
	_put(sim, "belt_lift", Vector2i(-4, 2), N)  # hands to (-4, 1) at the bottom when it runs down
	var f := sim.factory
	f.belts[Vector2i(-4, 2)].down = true
	var line := [Vector2i(-4, 2), Vector2i(-4, 1), Vector2i(-4, 0), Vector2i(-3, 0), Vector2i(-2, 0), UP, Vector2i(1, 0) + UP]
	for i in line.size() - 1:
		var a: Factory.Belt = f.belts[line[i]]
		var b: Factory.Belt = f.belts[line[i + 1]]
		var from := Factory.DIRS.find(a.end_cell() - a.out_cell())
		var turned := -1 if from == (b.facing + 2) % 4 or b.climbs() else from
		var leaves := BeltLook.place(sim.build, a, BeltLook.length_of(a))
		for bent in [false, true]:
			var enters := BeltLook.place(sim.build, b, 0.0, turned, bent)
			check(leaves.origin.distance_to(enters.origin) < 0.11, "%s to %s: %s, %s" % [line[i], line[i + 1], leaves.origin, enters.origin])
			check(leaves.basis.z.dot(enters.basis.z) > 0.99, "still facing the same way")
	for cell: Vector2i in line:
		var belt: Factory.Belt = f.belts[cell]
		for down: bool in ([false, true] if belt.climbs() else [false]):
			belt.down = down
			for from: int in ([-1] if belt.climbs() else [-1, (belt.facing + 1) % 4, (belt.facing + 3) % 4]):
				for bent: bool in ([false] if from < 0 else [false, true]):
					var last := BeltLook.place(sim.build, belt, 0.0, from, bent).origin
					var far := 0.0
					for step in range(1, 101):
						var at := BeltLook.place(sim.build, belt, BeltLook.length_of(belt) * step / 100.0, from, bent).origin
						far = maxf(far, at.distance_to(last))
						last = at
					check(far <= BeltLook.length_of(belt) * 0.013, "a steady pace on %s (from %d, longest step %.3f)" % [cell, from, far])
	var slope: Factory.Belt = f.belts[Vector2i(-2, 0)]
	slope.down = false
	var mid := BeltLook.place(sim.build, slope, BeltLook.length_of(slope) / 2.0)
	near(mid.origin.y, BuildGrid.STOREY / 2.0 + sim.build.center_for("belt", Vector2i(-2, 0), E).y + PortView.DECK_TOP, "halfway up at half a storey", 0.02)
	check(-mid.basis.z.y > 0.5, "tilted up the slope")
	slope.down = true
	check(-BeltLook.place(sim.build, slope, 2.5).basis.z.y < -0.5, "and down it")
	slope.down = false


func test_the_look() -> void:
	var sim := _world()
	for p: Array in [["belt", Vector2i(-4, 1), N], ["belt", Vector2i(-4, 0), E], ["belt", Vector2i(-3, 0), E], ["belt_slope", Vector2i(-2, 0), E],
			["belt", Vector2i(-3, 1), N], ["belt", UP, E], ["storage", Vector2i(1, 0) + UP, N]]:
		_put(sim, p[0], p[1], p[2])
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var view := BuildView.new()
	scene.add_child(view)
	view.setup(sim.build)
	var ports := PortView.new()
	scene.add_child(ports)
	ports.setup(sim)
	ports.rebuild()
	var fview := FactoryView.new()
	scene.add_child(fview)
	fview.setup(sim, view)
	fview.ports = ports
	fview.shape_belts()
	eq(view.body_for("o:-4:0").get_meta("bend", -1), 1, "the corner is a curve from its right")
	eq(view.body_for("o:-3:0").get_meta("bend", -1), -1, "one fed from behind and the side stays straight")
	var names := ports.get_children().map(func(c: Node) -> String: return String(c.name))
	eq(names.filter(func(n: String) -> bool: return n.begins_with("Chute_JOIN")).size(), 1, "with a chute where the side belt runs in")
	eq(names.filter(func(n: String) -> bool: return n.begins_with("Chute_END")).size(), 1, "and one into the crate upstairs")
	eq(view.body_for("o:-2:0").collision_layer, Layers.BUILT, "you can stand on a slope")
	var hull: PackedVector3Array = (view.body_for("o:-2:0").get_child(-1) as CollisionShape3D).shape.points
	eq(hull.size(), 8, "a slab, so you can walk under it")
	sim.factory.belts[UP].accept("nails")
	sim.factory.belts[Vector2i(-2, 0)].accept("plank")
	fview._draw_items()
	eq(fview.items_shown, 2, "two things ride")
	near(fview.spots["nails"][0].origin.y - fview.spots["plank"][0].origin.y, BuildGrid.STOREY + BuildGrid.new(data).foundation_top(), "one a floor up", 0.01)
	fview._roll(0.1)
	eq(fview._runs.get(Vector2i(-2, 0), Vector3.ZERO).y, 0.0, "a belt whose only item waits stands still")
	sim.step()
	fview._roll(0.1)
	eq(fview._runs[Vector2i(-2, 0)].y, 1.0, "and rolls when it moves")
	for item: String in ["plank", "nails", "metal_plate", "gas_can", "wall_panel", "cotton"]:
		var box := BeltLook.item_mesh(item).get_aabb()
		check(maxf(box.size.x, box.size.z) <= BeltLook.ITEM_LONG + 0.01 and box.size.y <= BeltLook.ITEM_TALL + 0.01, "%s fits a belt (%s)" % [item, box.size])
		near(box.position.y, 0.0, "%s lies on it" % item, 0.01)
	scene.queue_free()
	await tree.process_frame


## Emmitt, playing: "the ramps have the right direction arrows but the belts appear to be going the wrong direction".
## Every band's arrows, and the way it rolls, against the way the things on it really go.
func test_bands_roll_the_way_things_go() -> void:
	var picture := (load("res://assets/textures/belt_deck.png") as Texture2D).get_image()
	if picture.is_compressed():
		picture.decompress()
	var heights := [_paint_height(picture, 0.5), _paint_height(picture, 0.32)]
	check(heights[0] < heights[1] - 0.05, "the arrows' points are toward the top of the picture (%s)" % [heights])
	check(BeltLook.SHADER.contains("UV.y * way + run.x + run.y * clock"), "and the picture rolls toward its top")
	var sim := _world()
	for p: Array in [["belt", Vector2i(-4, 1), N], ["belt", Vector2i(-4, 0), E], ["belt", Vector2i(-3, 0), E], ["belt", Vector2i(-3, 1), N],  # straight, right curve, a side join
			["belt_slope", Vector2i(-2, 0), E], ["belt", UP, E], ["storage", Vector2i(1, 0) + UP, N],  # up a slope, into a crate
			["belt", Vector2i(-8, 0), S], ["belt", Vector2i(-8, 1), E],  # left curve
			["belt", Vector2i(-6, 6), E], ["belt_lift", Vector2i(-5, 6), E], ["splitter", Vector2i(5, 6), E]]:
		_put(sim, p[0], p[1], p[2])
	_put(sim, "belt_slope", Vector2i(5, 1), N)
	_put(sim, "belt_lift", Vector2i(8, 1), N)
	sim.factory.belts[Vector2i(5, 1)].down = true
	sim.factory.belts[Vector2i(8, 1)].down = true
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var view := BuildView.new()
	scene.add_child(view)
	view.setup(sim.build)
	var ports := PortView.new()
	scene.add_child(ports)
	ports.setup(sim)
	ports.rebuild()
	var fview := FactoryView.new()
	scene.add_child(fview)
	fview.setup(sim, view)
	fview.ports = ports
	fview.shape_belts()
	fview._roll(0.1)
	var seen := {}
	for cell: Vector2i in sim.factory.belts:
		var belt: Factory.Belt = sim.factory.belts[cell]
		var from := sim.factory.bend(cell)
		var body := view.body_for("o:%d:%d" % [cell.x, cell.y])
		var kind := "%s %d %s" % ["slope" if belt.slope else ("lift" if belt.lift else "belt"), body.get_meta("bend", -1), "down" if belt.down else ""]
		seen[kind] = true
		for band: MeshInstance3D in body.get_node("Model").find_children("*", "MeshInstance3D", true, false):
			_check_band(sim, belt, from, band, fview._runs[cell].z, kind)
		for band: MeshInstance3D in ports.bands.get(cell, []):
			_check_band(sim, belt, from, band, 1.0, "the join at %s" % kind, belt.facing if String(band.get_parent().name).contains("END") else -1)
			seen["join"] = true
	eq(seen.size(), 8, "every kind looked at (%s)" % [seen.keys()])
	scene.queue_free()
	await tree.process_frame


## How far down the picture (0-1) its yellow paint is, on average, in the column at `across`.
func _paint_height(picture: Image, across: float) -> float:
	var sum := 0.0
	var n := 0
	for y in picture.get_height():
		var c := picture.get_pixel(int(across * picture.get_width()), y)
		if c.r > c.b + 0.25:
			sum += float(y) / picture.get_height()
			n += 1
	return sum / maxi(n, 1)


## Each triangle of the band: the way the picture's top lies along it, against the way an item nearest to it moves.
func _check_band(sim: SimWorld, belt: Factory.Belt, from: int, band: MeshInstance3D, run_way: float, what: String, only: int = -1) -> void:
	var with := 0
	var against := 0
	for s in band.mesh.get_surface_count():
		if band.get_active_material(s) != BeltLook.band():
			continue
		var a := band.mesh.surface_get_arrays(s)
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
		for t in range(0, index.size(), 3):
			var p := [at[index[t]], at[index[t + 1]], at[index[t + 2]]]
			var v := [uv[index[t]], uv[index[t + 1]], uv[index[t + 2]]]
			var up: Vector3 = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[index[t]]
			var way := run_way if run_way > -1.5 else (1.0 if absf(up.y) > 0.5 else -1.0)
			var e1: Vector3 = p[1] - p[0]
			var e2: Vector3 = p[2] - p[0]
			var d1: Vector2 = v[1] - v[0]
			var d2: Vector2 = v[2] - v[0]
			var det := d1.x * d2.y - d1.y * d2.x
			if absf(det) < 0.000001:
				continue
			var falls := band.global_basis * (-(e2 * d1.x - e1 * d2.x) / det * way)  # the way UV.y falls: the arrows' way
			var goes := _way_there(sim, belt, from, band.global_transform * ((p[0] + p[1] + p[2]) / 3.0), only)
			var agree := falls.normalized().dot(goes)
			with += 1 if agree > 0.7 else 0
			against += 1 if agree < -0.3 else 0
	check(with > 0 and against == 0, "%s: its band goes with its items (%d with, %d against)" % [what, with, against])


func _way_there(sim: SimWorld, belt: Factory.Belt, from: int, at: Vector3, only: int) -> Vector3:
	if only >= 0:
		return Vector3(Factory.DIRS[only].x, 0, Factory.DIRS[only].y)
	var best := INF
	var way := Vector3.ZERO
	var sides := [from]
	for d in 4:  # and those that join from a side
		if not belt.climbs() and d != belt.facing and sim.factory.hands_to(belt.cell + Factory.DIRS[d], belt.cell):
			sides.append(d)
	for side: int in sides:
		var d := -0.6
		while d < BeltLook.length_of(belt):
			var here := BeltLook.place(sim.build, belt, d, side, side >= 0 and side == from).origin
			if here.distance_to(at) < best:
				best = here.distance_to(at)
				way = (BeltLook.place(sim.build, belt, d + 0.03, side, side >= 0 and side == from).origin - here).normalized()
			d += 0.05
	return way


func test_it_is_saved() -> void:
	var sim := _world()
	_put(sim, "belt_slope", Vector2i(-2, 0), E)
	_put(sim, "belt", UP, W)
	_put(sim, "belt", Vector2i(5, 5), N)
	_put(sim, "belt", Vector2i(4, 5), E)
	sim.factory.belts[Vector2i(4, 5)].accept("plank")
	sim.factory.belts[UP].accept("nails")
	_run(sim, 1.5)
	var copy := SimWorld.new(12.0)
	SaveGame.apply(copy, JSON.parse_string(JSON.stringify(SaveGame.to_dict(sim))))
	var slope: Factory.Belt = copy.factory.belts[Vector2i(-2, 0)]
	check(slope.slope and slope.down and slope.items.size() == 1, "the slope, on its way down with its nails")
	eq(slope.top, Vector2i(-1, 0) + UP, "its top where it was")
	eq(copy.factory.belts[Vector2i(5, 5)].items[0].get("from", -1), W, "and the plank still turning in from the west")


func test_a_new_world_learns_it() -> void:
	var sim := SimWorld.new(12.0)
	sim.learning.start_new_game()
	check(not sim.learning.knows("belt_slope"), "a new player doesn't know it")
	sim.learning.note_built("belt")
	check(sim.learning.knows("belt_slope"), "until they've built a belt")
