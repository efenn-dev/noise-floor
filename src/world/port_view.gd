class_name PortView
extends Node3D
## P4 (Emmitt: "the conveyor belts were hard to tell if they snapped into a machine like in Satisfactory"): shows how
## the factory connects. Every machine gets an arrow on the ground at its back, pointing in and marked IN (blue), and
## one at its front, pointing out and marked OUT (orange). Every belt end that meets something gets a green tick if
## it connects (a machine's IN, a crate, a turret, a splitter's taking side, the Hub) and a red X if it doesn't (a
## machine's side, a belt running back at it); a machine whose OUT runs into a belt pointing back gets a red X too.
## The rules are SimWorld.belt_target / Factory.belt_link; this only draws them, rebuilt when the build grid changes.
## P4 (Emmitt: "can we make the graphics a bit better where the belt actually connects to the machines so items don't
## look like they float"): a machine model is narrower than its 2 m cell (a Press is 1.35 m deep), so a belt used to
## stop short of it. A connected port now gets a chute from the belt's end to the machine's face and a dark opening
## on the face; a machine feeding straight into the next gets a bridge between them. Free ports keep their arrow.
## FactoryView carries belt items across the chute and into the opening (port_depths).

const TICK_COLOR := Color(0.35, 0.95, 0.4)
const CROSS_COLOR := Color(1.0, 0.25, 0.2)
const SHOW_WITHIN := 45.0  # markers fade out past this, so a big base isn't a forest of labels
const DECK_TOP := 0.12      # a belt model's band, above the belt's centre (tools/art/belts.py DECK)
const CHUTE_WIDTH := 0.91   # between the middles of its rails
const RUBBER := Color(0.06, 0.06, 0.07)
const MOUTH := Color(0.02, 0.02, 0.02)
static var _depths: Dictionary = {}  # machine id -> Vector2(front, back): its model's faces from its centre

var sim: SimWorld
var bands: Dictionary = {}  # belt cell -> the bands of its chutes (FactoryView rolls them with the belt)
var _dirty := true


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	sim.build.piece_added.connect(func(_k: String) -> void: _dirty = true)
	sim.build.piece_removed.connect(func(_k: String, _p: Dictionary) -> void: _dirty = true)
	sim.build.piece_changed.connect(func(_k: String) -> void: _dirty = true)


func _process(_delta: float) -> void:
	if _dirty and sim != null:
		_dirty = false
		rebuild()


## Every marker again (tests call it straight away).
func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	bands.clear()
	var g := BuildGrid.GRID
	var f := sim.factory
	for cell: Vector2i in f.machines:
		var m: Factory.Machine = f.machines[cell]
		var key := "o:%d:%d" % [cell.x, cell.y]
		if not sim.build.pieces.has(key):
			continue
		var floor_y := sim.build.piece_center(key).y - float(sim.data.buildables[m.id]["size"].y) / 2.0 + 0.04
		var center := BuildGrid.cell_mid(cell)
		center.y = floor_y
		var flow := _flow(m.facing)
		var depth := port_depths(m.id)
		var at_in := Factory.input_cell(m)
		var fed := f.hands_to(at_in, cell)
		if fed and f.belt_on(at_in) != null:
			_join(f.belt_on(at_in), center - flow * (g / 2.0), center - flow * depth.y, _deck_y(at_in), "IN")  # it plugs in
		elif fed and f.routers.has(at_in):
			add_child(chute(center - flow * (g - _reach(at_in, m.facing)), center - flow * depth.y, _deck_y(cell), "IN"))
		elif not fed:
			add_child(arrow(center - flow * (g / 2.0 + 0.15), flow, BuildView.INPUT_COLOR, "IN"))
		var out := Factory.output_cell(m)
		var belt := f.belt_on(out)
		if belt != null and belt.takes_from(out, cell):
			_join(belt, center + flow * depth.x, center + flow * (g / 2.0), _deck_y(out), "OUT")
		elif f.routers.has(out):
			add_child(chute(center + flow * depth.x, center + flow * (g - _reach(out, m.facing)), _deck_y(cell), "OUT"))
		elif f.machines.has(out) and Factory.input_cell(f.machines[out]) == cell:
			var next_depth := port_depths(f.machines[out].id)  # straight into the next machine: a bridge
			add_child(chute(center + flow * depth.x, center + flow * (g - next_depth.y), floor_y + 0.45, "BRIDGE"))
		else:
			add_child(arrow(center + flow * (g / 2.0 + 0.15), flow, BuildView.OUTPUT_COLOR, "OUT"))
		if belt != null and f.hands_to(out, cell):
			add_child(mark(center + flow * (g / 2.0) + Vector3(0, 0.9, 0), false))  # its output runs into a belt pointing back
	for cell: Vector2i in f.belts:
		var b: Factory.Belt = f.belts[cell]
		_join_belt(b)
		var link := sim.belt_target(cell)
		if link["kind"] == "belt" or link["kind"] == "open":
			continue
		add_child(mark(_mid(b.end_cell()) + _flow(b.out_dir()) * (g / 2.0) + Vector3(0, 0.7, 0), bool(link["ok"])))


## A belt fills its own square; what it hands to or takes from may not (a crate, a sorting box), and one that runs into
## the side of another stops half a metre short of it. Short chutes close those gaps, so nothing rides on air.
func _join_belt(b: Factory.Belt) -> void:
	var half := BuildGrid.GRID / 2.0
	var end := b.end_cell()
	var gap := gap_after(sim, b)
	if gap > 0.0 and not sim.factory.machines.has(b.out_cell()):  # machines' are drawn from the machine's side
		var out := _flow(b.out_dir())
		_join(b, _mid(end) + out * half, _mid(end) + out * (half + gap), _deck_y(end), "END")
	for at: Vector2i in ([b.cell, b.top] if b.climbs() else [b.cell]):
		for d in 4:
			var from: Vector2i = at + Factory.DIRS[d]
			if not sim.factory.hands_to(from, at) or not b.takes_from(at, from):
				continue
			var before := gap_before(sim, b, d) if sim.factory.routers.has(from) else 0.0
			var side: bool = not b.climbs() and d != (b.facing + 2) % 4 and sim.factory.bend(at) != d
			var inside := half - SIDE_JOIN if side else 0.0
			if before + inside > 0.0:
				_join(b, _mid(at) + _flow(d) * (half + before), _mid(at) + _flow(d) * (half - inside), _deck_y(at), "JOIN")


const SIDE_JOIN := 0.47  # where a belt's side rail is, from its middle


func _join(b: Factory.Belt, from: Vector3, to: Vector3, deck: float, label: String) -> void:
	var made := chute(from, to, deck, label)
	add_child(made)
	if not bands.has(b.cell):
		bands[b.cell] = []
	bands[b.cell].append(made.get_node("Band"))


static func _flow(side: int) -> Vector3:
	return Vector3(Factory.DIRS[side].x, 0, Factory.DIRS[side].y)


func _mid(cell: Vector2i) -> Vector3:
	return sim.build.center_for("belt", cell, 0)


## How far past its own square `b` hands its items over: to the face of the machine, crate, turret or box it feeds.
static func gap_after(p_sim: SimWorld, b: Factory.Belt) -> float:
	return _gap(p_sim, b.end_cell(), b.out_dir(), true)


## And how far back from its square it takes them, on the side `from`.
static func gap_before(p_sim: SimWorld, b: Factory.Belt, from: int) -> float:
	return _gap(p_sim, b.top if b.climbs() and b.down else b.cell, from, false)


static func _gap(p_sim: SimWorld, at: Vector2i, side: int, giving: bool) -> float:
	var there: Vector2i = at + Factory.DIRS[side]
	var half := BuildGrid.GRID / 2.0
	var m: Factory.Machine = p_sim.factory.machines.get(there)
	if m != null:
		if (Factory.input_cell(m) if giving else Factory.output_cell(m)) != at:
			return 0.0
		var depth := port_depths(m.id)
		return half - (depth.y if giving else depth.x)
	var key := "o:%d:%d" % [there.x, there.y]
	if p_sim.factory.belt_on(there) != null or not p_sim.build.pieces.has(key):
		return 0.0
	if not p_sim.factory.routers.has(there) and not (giving and p_sim.belt_target(at, side)["ok"]):
		return 0.0
	return maxf(0.0, half - _reach_of(p_sim, there, side))


## How far the thing on `cell` reaches from its middle toward (or away from) `side`.
static func _reach_of(p_sim: SimWorld, cell: Vector2i, side: int) -> float:
	var piece: Dictionary = p_sim.build.pieces["o:%d:%d" % [cell.x, cell.y]]
	var size: Vector3 = p_sim.data.buildables[piece["id"]]["size"]
	return (size.z if (side - int(piece["side"])) % 2 == 0 else size.x) / 2.0


func _reach(cell: Vector2i, side: int) -> float:
	return _reach_of(sim, cell, side)


## P4: how far a machine model's front (OUT) and back (IN) faces are from its centre: Vector2(front, back), measured
## once from the model's meshes (a placeholder box: 0.85 m).
static func port_depths(id: String) -> Vector2:
	if _depths.has(id):
		return _depths[id]
	var out := Vector2(0.85, 0.85)  # a placeholder box is about 1.7 m deep
	if BuildView.MODELS.has(id) and ResourceLoader.exists(BuildView.MODELS[id]):
		var root: Node3D = (load(BuildView.MODELS[id]) as PackedScene).instantiate()
		var box := AABB()
		var first := true
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = mesh.transform * mesh.get_aabb()
			var parent: Node = mesh.get_parent()
			while parent is Node3D and parent != root:
				a = (parent as Node3D).transform * a
				parent = parent.get_parent()
			box = a if first else box.merge(a)
			first = false
		root.free()
		if not first:
			out = Vector2(-box.position.z, box.end.z)
	_depths[id] = out
	return out


## The height of a belt's band on `cell`, whether there's one there or not.
func _deck_y(cell: Vector2i) -> float:
	return _mid(cell).y + DECK_TOP


## P4: a short run of belt from `from` to `to` (world points at any height; its band is at `deck`), with side rails, and
## at a machine a dark opening where it meets the machine's face: the belt plugged into the port.
static func chute(from: Vector3, to: Vector3, deck: float, label: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Chute_" + label
	var span := Vector3(to.x - from.x, 0, to.z - from.z)
	var length := maxf(span.length(), 0.05)
	root.position = Vector3((from.x + to.x) / 2.0, deck, (from.z + to.z) / 2.0)
	root.rotation.y = atan2(-span.x, -span.z) if span.length() > 0.001 else 0.0
	var band := MeshInstance3D.new()
	band.name = "Band"
	band.mesh = BeltLook.band_mesh(CHUTE_WIDTH - 0.09, length + 0.02)
	root.add_child(band)
	_part(root, Vector3(CHUTE_WIDTH - 0.1, 0.14, length), Vector3(0, -0.08, 0), RUBBER)  # the belt coming back under it
	for x: float in [-CHUTE_WIDTH / 2.0, CHUTE_WIDTH / 2.0]:
		_part(root, Vector3(0.078, 0.17, length), Vector3(x, -0.045, 0), MachineLook.STEEL).material_override = \
				MachineLook.paint("Painted Green-Grey Steel", MachineLook.STEEL)  # rails
		_part(root, Vector3(0.05, 0.012, length), Vector3(x, 0.044, 0), MachineLook.LIP).material_override = \
				MachineLook.paint("Scuffed Steel", MachineLook.LIP, 0.5)
	if label == "IN":  # a port frame on the machine's back face (the far end, -Z), the machine seen through it
		_frame(root, -length / 2.0)
	elif label == "OUT":  # on its front face (the near end, +Z)
		_frame(root, length / 2.0)
	return root


## P4: a port frame (two posts and a lintel) standing across the chute at `z`.
static func _frame(root: Node3D, z: float) -> void:
	for x: float in [-CHUTE_WIDTH / 2.0, CHUTE_WIDTH / 2.0]:
		_part(root, Vector3(0.08, 0.46, 0.08), Vector3(x, 0.23, z), MOUTH)
	_part(root, Vector3(CHUTE_WIDTH + 0.08, 0.08, 0.08), Vector3(0, 0.46, z), MOUTH)


static func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh


## A flat arrow on the ground at `at` pointing along `flow`, in `color`, with `text` floating above it.
static func arrow(at: Vector3, flow: Vector3, color: Color, text: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Port_" + text
	root.position = at
	root.rotation.y = atan2(-flow.x, -flow.z)
	var tri := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.7, 0.55, 0.04)
	tri.mesh = prism
	tri.rotation_degrees.x = -90.0  # lie flat, the point toward -Z (the way things flow)
	tri.material_override = _flat(color)
	tri.visibility_range_end = SHOW_WITHIN
	root.add_child(tri)
	var label := Label3D.new()
	label.text = text
	label.font_size = 56
	label.pixel_size = 0.005
	label.outline_size = 12
	label.modulate = color.lightened(0.25)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 0.45, 0)
	label.visibility_range_end = SHOW_WITHIN
	root.add_child(label)
	return root


## A green tick (connects) or a red X (doesn't) floating at `at`.
static func mark(at: Vector3, ok: bool) -> Label3D:
	var label := Label3D.new()
	label.name = "Tick" if ok else "Cross"
	label.text = "✓" if ok else "X"
	label.font_size = 96
	label.pixel_size = 0.005
	label.outline_size = 14
	label.modulate = TICK_COLOR if ok else CROSS_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at
	label.visibility_range_end = SHOW_WITHIN
	return label


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat
