class_name FactoryView
extends Node3D
## Draws what the factory is doing: belts bending and rolling and the items riding them (smoothed between sim ticks), a lamp on each
## machine (green working, amber output full, red wants power but has none) and on each generator
## (green running), and the power wires between connected pieces.

const NOD := 0.2  # how far a pumpjack's beam rocks either way (radians)
const NOD_SPEED := 2.6  # radians of its crank a second at a normal seep

var sim: SimWorld
var build_view: BuildView
var ports: PortView  # its chutes stop and roll with the belts they belong to (optional)
var items_shown := 0  # belt items drawn last frame
var spots: Dictionary = {}  # item -> where each one was drawn (Transform3D)
var _riders: Dictionary = {}  # item -> MultiMeshInstance3D
var _clock := 0.0  # metres a running belt has rolled
var _bends: Dictionary = {}  # belt cell -> how it was drawn (Factory.bend)
var _runs: Dictionary = {}  # belt cell -> its band: Vector3(where, rolling, way), see BeltLook.SHADER
var _changed := true  # pieces came or went


func setup(p_sim: SimWorld, p_build_view: BuildView) -> void:
	sim = p_sim
	build_view = p_build_view
	sim.build.piece_added.connect(func(_k: String) -> void: _changed = true)
	sim.build.piece_removed.connect(func(_k: String, _p: Dictionary) -> void: _changed = true)


var _wires := ImmediateMesh.new()
var _wire_node: MeshInstance3D
var _wired_links: Array = []


var _tracers := ImmediateMesh.new()
var _tracer_node: MeshInstance3D


func _process(delta: float) -> void:
	if _changed:
		_changed = false
		shape_belts()
	_roll(delta)
	_draw_items()
	_draw_lamps()
	_draw_wires()
	_draw_turrets()
	_nod_beams(delta)


## A working pumpjack's beam rocks up and down on its pivot; it stops where it is when the machine does.
func _nod_beams(delta: float) -> void:
	for cell: Vector2i in sim.factory.machines:
		var m: Factory.Machine = sim.factory.machines[cell]
		if m.id != "pumpjack" or not m.crafting or not m.powered:
			continue
		var body := build_view.body_for("o:%d:%d" % [cell.x, cell.y])
		var beam := body.find_child("Beam", true, false) as Node3D if body != null else null
		if beam != null:
			var turn := float(beam.get_meta("turn", 0.0)) + delta * NOD_SPEED * m.node_rate
			beam.set_meta("turn", turn)
			beam.rotation.x = sin(turn) * NOD


## Turret heads swing toward their target; each shot leaves a brief tracer.
func _draw_turrets() -> void:
	for cell: Vector2i in sim.factory.turrets:
		var t: Factory.Turret = sim.factory.turrets[cell]
		var body := build_view.body_for("o:%d:%d" % [cell.x, cell.y])
		var head := body.get_node_or_null("Head") as Node3D if body != null else null
		if head == null or not sim.horde.zombies.has(t.target):
			continue
		var to: Vector3 = sim.horde.zombies[t.target].pos - head.global_position
		head.global_rotation.y = atan2(-to.x, -to.z)
	if _tracer_node == null:
		_tracer_node = MeshInstance3D.new()
		_tracer_node.mesh = _tracers
		_tracer_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.9, 0.5)
		_tracer_node.material_override = mat
		add_child(_tracer_node)
	_tracers.clear_surfaces()
	if sim.defense.recent_shots.is_empty():
		return
	_tracers.surface_begin(Mesh.PRIMITIVE_LINES)
	for s: Dictionary in sim.defense.recent_shots:
		_tracers.surface_add_vertex(s["from"])
		_tracers.surface_add_vertex(s["to"])
	_tracers.surface_end()


## Wires sag a little between the tops of connected pieces; redrawn only when the network changes.
func _draw_wires() -> void:
	sim.power.refresh()
	if sim.power.links == _wired_links:
		return
	_wired_links = sim.power.links.duplicate()
	if _wire_node == null:
		_wire_node = MeshInstance3D.new()
		_wire_node.mesh = _wires
		_wire_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.08, 0.08, 0.08)
		_wire_node.material_override = mat
		add_child(_wire_node)
	_wires.clear_surfaces()
	if _wired_links.is_empty():
		return
	_wires.surface_begin(Mesh.PRIMITIVE_LINES)
	for link: Array in _wired_links:
		var a := _wire_end(link[0])
		var b := _wire_end(link[1])
		var mid := (a + b) / 2.0 - Vector3(0, 0.03 * a.distance_to(b), 0)
		for seg in [[a, mid], [mid, b]]:
			_wires.surface_add_vertex(seg[0])
			_wires.surface_add_vertex(seg[1])
	_wires.surface_end()


func _wire_end(key: String) -> Vector3:
	var piece: Dictionary = sim.build.pieces[key]
	var size: Vector3 = sim.data.buildables[piece["id"]]["size"]
	return sim.build.piece_center(key) + Vector3(0, size.y / 2.0 - (0.2 if sim.build.kind_of(piece["id"]) == "pole" else 0.0), 0)


## Belts that turn a corner become curves, and every band starts afresh.
func shape_belts() -> void:
	_bends.clear()
	_runs.clear()
	for cell: Vector2i in sim.factory.belts:
		var from := sim.factory.bend(cell)
		_bends[cell] = from
		if not sim.factory.belts[cell].climbs():
			build_view.bend_belt("o:%d:%d" % [cell.x, cell.y], -1 if from < 0 else posmod(from - sim.factory.belts[cell].facing, 4))


## Rolls the bands. A belt whose items are all waiting stands still; one that carries things down runs backwards.
func _roll(delta: float) -> void:
	_clock = fposmod(_clock + delta * sim.factory.belt_speed() * BuildGrid.GRID, 1024.0)  # whole metres: no jump
	BeltLook.band().set_shader_parameter("clock", _clock)
	for cell: Vector2i in sim.factory.belts:
		var belt: Factory.Belt = sim.factory.belts[cell]
		var was: Vector3 = _runs.get(cell, Vector3(0.0, 1.0, 0.0))
		var rolls := 1.0 if belt.items.is_empty() or belt.items.any(func(e: Dictionary) -> bool: return e["pos"] != e["prev"]) else 0.0
		var way := 1.0 if not belt.down else (-1.0 if belt.slope else BeltLook.LIFT_DOWN)
		if was.y == rolls and was.z == way:
			continue
		var now := fposmod(was.x + was.y * _clock, 1.0)
		var run := Vector3(now - rolls * _clock, rolls, way)
		_runs[cell] = run
		var body := build_view.body_for("o:%d:%d" % [cell.x, cell.y])
		var bands: Array = body.find_children("*", "MeshInstance3D", true, false) if body != null else []
		for band: MeshInstance3D in bands + (ports.bands.get(cell, []) if ports != null else []):
			band.set_instance_shader_parameter("run", run if band.get_parent().name == "Model" else Vector3(run.x, run.y, 1.0))


func _draw_items() -> void:
	var alpha := sim.alpha()
	spots.clear()
	items_shown = 0
	for cell: Vector2i in sim.factory.belts:
		var belt: Factory.Belt = sim.factory.belts[cell]
		if belt.items.is_empty():
			continue
		var length := BeltLook.length_of(belt)
		var after := PortView.gap_after(sim, belt)  # on across the chute into what it feeds, and out of what feeds it
		var before := PortView.gap_before(sim, belt, (belt.facing + 2) % 4 if not (belt.slope and belt.down) else belt.facing)
		for entry: Dictionary in belt.items:
			var from: int = entry.get("from", -1)
			var lead := before if from < 0 else PortView.gap_before(sim, belt, from)
			var dist := lerpf(entry["prev"], entry["pos"], alpha) * (length + lead + after) - lead
			var at := BeltLook.place(sim.build, belt, dist, from, from >= 0 and _bends.get(cell, -1) == from)
			if not spots.has(entry["item"]):
				spots[entry["item"]] = []
			spots[entry["item"]].append(at)
			items_shown += 1
	for item: String in spots:
		var riders := _riders_of(item).multimesh
		var n: int = spots[item].size()
		if riders.instance_count < n:
			riders.instance_count = n + 16
		riders.visible_instance_count = n
		for i in n:
			riders.set_instance_transform(i, spots[item][i])
	for item: String in _riders:
		_riders[item].visible = spots.has(item)


## One node draws every one of an item riding belts.
func _riders_of(item: String) -> MultiMeshInstance3D:
	if not _riders.has(item):
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.mesh = BeltLook.item_mesh(item)
		node.custom_aabb = NavBaker.EVERYWHERE  # they move every frame: never measured
		add_child(node)
		_riders[item] = node
	return _riders[item]


func _draw_lamps() -> void:
	for key: String in sim.power.generators:
		var gbody := build_view.body_for(key)
		var glamp := gbody.get_node_or_null("Lamp") as MeshInstance3D if gbody != null else null
		if glamp != null:
			var running: bool = sim.power.generators[key]["running"]
			var gm := glamp.material_override as StandardMaterial3D
			gm.albedo_color = Color(0.2, 1.0, 0.3) if running else Color(0.25, 0.25, 0.25)
			gm.emission_enabled = running
			gm.emission = gm.albedo_color
	for cell: Vector2i in sim.factory.machines:
		var body := build_view.body_for("o:%d:%d" % [cell.x, cell.y])
		if body == null:
			continue
		var lamp := body.get_node_or_null("Lamp") as MeshInstance3D
		if lamp == null:
			continue
		var m: Factory.Machine = sim.factory.machines[cell]
		var mat := lamp.material_override as StandardMaterial3D
		var status := m.status()
		var color := Color(0.2, 1.0, 0.3) if m.crafting and m.powered else (Color(1.0, 0.6, 0.1) if status == "output full"
				else (Color(0.9, 0.15, 0.15) if status == "no power" and m.wants_power() else Color(0.25, 0.25, 0.25)))
		mat.albedo_color = color
		mat.emission_enabled = color != Color(0.25, 0.25, 0.25)
		mat.emission = color
