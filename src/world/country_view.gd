class_name CountryView
extends Node3D
## W3a: draws the countryside (CountryPlan): every tree from one MultiMesh (a thousand trees in one draw per
## leaf colour) with its trunk as a collider (so you, zombies and the navmesh go round them), the highway's
## wrecked cars as solid props, and an invisible wall round the map's edge behind the tree belt. Leaves take the
## season's colours like the town's trees (apply_season). No rules live here.
## P11: every tree's trunk body carries "trees" (per collision shape: [id, kind, foot]; `tree_at` reads it), so a melee
## hit knows which tree it struck; a tree the sim fells (Salvage) tips over away from you and is gone.
## The far land is drawn by one of these a region (FarView), with `lean` on: every region shares one mesh a kind, and
## nothing is solid until make_solid says somebody's near.

const TRUNK := Vector2(0.28, 2.6)  # radius and height of a scale-1 trunk collider (StreetPlan.COLLIDERS "tree")
const WRECK_MODELS := {"sedan": "res://assets/models/sedan.glb", "pickup": "res://assets/models/pickup.glb"}
const WRECK_BOXES := {"sedan": Vector3(1.9, 1.5, 4.4), "pickup": Vector3(2.0, 1.85, 5.2)}  # data/vehicles.json sizes
const WALL_HEIGHT := 6.0
const TREES := ["tree", "pine_tree", "pine_tree_small"]
const FALL_TIME := 1.4  # P11: seconds a felled tree takes to hit the ground
const SAPLING_SCALE := 0.35  # R1a: a felled tree three days on
static var hold_fall := -1.0  # P11: --tree=T freezes a falling tree at fraction T of its fall (screenshots)
## How each kind is solid: "trunk" (a thin cylinder), "box" (its model's box), or not at all (bushes).
const COLLIDE := {"tree": "trunk", "pine_tree": "trunk", "pine_tree_small": "trunk", "rock": "box",
		"guardrail": "box", "concrete_barrier": "box", "road_sign": "box", "farm_fence": "box",
		"hay_bale_round": "box", "hay_bale_square": "box", "water_trough": "box"}  # W3d: the farmyards (corn you walk through)
## The props' materials (Codex's tools/art/world_props.py), textured by name like the guns; others keep their colour.
const PROP_LOOKS := {
	"Prop Metal": {"texture": "gun_metal", "tile_m": 0.3, "metallic": 0.5, "roughness": 0.55},
	"Prop Painted Metal": {"texture": "car_paint", "tile_m": 0.5, "metallic": 0.3, "roughness": 0.5},
	"Prop Rust": {"texture": "car_paint", "tile_m": 0.4, "metallic": 0.1, "roughness": 0.85},
	"Prop Wood": {"texture": "gun_wood", "tile_m": 0.5},
	"Prop Bark": {"texture": "gun_wood", "tile_m": 0.4, "metallic": 0.0, "roughness": 0.95},
	"Prop Concrete": {"texture": "concrete_floor", "tile_m": 1.0, "metallic": 0.0, "roughness": 0.9},
	"Prop Rock": {"texture": "concrete_floor", "tile_m": 0.8, "metallic": 0.0, "roughness": 0.95},
	"Prop Fabric": {"texture": "cloth_cotton", "tile_m": 0.3, "metallic": 0.0, "roughness": 0.95},
}

var plan: Dictionary
var trees: MultiMeshInstance3D
var _tree_mesh: Mesh  # our own copy, so the season can recolour its leaves
var _leaf_materials: Dictionary = {}  # surface index -> original material
var salvage: Salvage  # P11: set by main.gd; felled trees are hidden
var _tree_at: Dictionary = {}  # P11: tree id -> [MultiMesh, instance index, CollisionShape3D, standing Transform3D, foot]
var _gone: Dictionary = {}  # tree id -> true once hidden
var _falling: Array = []  # [id, seconds so far, tip axis]
var _seen_changes := -1
var lean := false  # a far region: shared meshes, solid only when asked (set before setup)
var solid := true  # whether the colliders are there (always, unless lean)
var _lists: Dictionary = {}  # lean: kind -> its list, for make_solid
static var _shared: Dictionary = {}  # kind -> [mesh, its box, its place in the model, {surface: leaf material}]


## W3d: `edge_wall` false for a second CountryView that only scatters (the farms' corn, fences and hay).
func setup(p_plan: Dictionary, edge_wall: bool = true) -> void:
	plan = p_plan
	solid = not lean
	var by_kind := {}
	for t: Dictionary in plan.get("trees", []):
		var kind := str(t.get("kind", "tree"))
		if not by_kind.has(kind):
			by_kind[kind] = []
		(by_kind[kind] as Array).append(t)
	for p: Dictionary in plan.get("props", []):
		if not by_kind.has(p["kind"]):
			by_kind[p["kind"]] = []
		(by_kind[p["kind"]] as Array).append(p)
	for kind: String in by_kind:
		_scatter(kind, by_kind[kind])
	if lean:
		_lists = by_kind
	_add_wrecks(plan.get("wrecks", []))
	if edge_wall:
		_add_edge_wall()


## The box round every mesh under `root`, in root's space.
static func bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var node: Node = mi
		while node != null and node != root:
			if node is Node3D:
				xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var b := xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## `kind`'s mesh with its textures on: [mesh, box, its place in the model, {surface: leaf material}]; [] without a model.
static func _dressed(kind: String) -> Array:
	var path := "res://assets/models/%s.glb" % kind
	if not ResourceLoader.exists(path):
		return []
	var model := (load(path) as PackedScene).instantiate() as Node3D
	var box := bounds(model)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	var source := meshes[0] as MeshInstance3D
	var local := source.transform
	var mesh: Mesh = source.mesh.duplicate()
	var leaves := {}
	model.free()
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		if mat == null:
			continue
		if mat.resource_name in ["Leaves", "Leaves Dark"] and kind == "tree":
			leaves[s] = mat
		elif PROP_LOOKS.has(mat.resource_name):
			var m: Dictionary = PROP_LOOKS[mat.resource_name]
			mesh.surface_set_material(s, Shooter._gun_material(mat, String(m["texture"]), float(m["tile_m"]), mat.albedo_color, m))
	return [mesh, box, local, leaves]


## Every `kind` in `list` from one MultiMesh, standing on the ground, each with its collider (COLLIDE).
func _scatter(kind: String, list: Array) -> void:
	if list.is_empty():
		return
	if lean and not _shared.has(kind):
		_shared[kind] = _dressed(kind)
	var look: Array = _shared[kind] if lean else _dressed(kind)
	if look.is_empty():
		return
	var mesh: Mesh = look[0]
	var box: AABB = look[1]
	var local: Transform3D = look[2]
	if kind == "tree" and not lean:
		_tree_mesh = mesh
		_leaf_materials = look[3]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		var it: Dictionary = list[i]
		var sc := float(it.get("scale", 1.0))
		var basis := Basis(Vector3.UP, float(it["yaw"])).scaled(Vector3.ONE * sc)
		var at: Vector3 = (it["pos"] as Vector3) + Vector3(0, -box.position.y * sc, 0)  # kit models are centred on their box
		mm.set_instance_transform(i, Transform3D(basis, at) * local)
		if kind in TREES:  # P11: which tree this is, for the axe; its trunk goes in at [2] when it's solid
			_tree_at[Salvage.tree_id(it["pos"])] = [mm, i, null, Transform3D(basis, at) * local, it["pos"]]
	var multi := MultiMeshInstance3D.new()
	multi.name = "Country_" + kind
	multi.multimesh = mm
	add_child(multi)
	if kind == "tree":
		trees = multi
	if solid:
		_solidify(kind, list, box)


## The far land: puts the colliders in, or takes them out again.
func make_solid(on: bool) -> void:
	if on == solid or not lean:
		return
	solid = on
	if not on:
		for body: Node in get_children():
			if body is StaticBody3D and String(body.name).begins_with("Solid_"):
				remove_child(body)
				body.queue_free()
		for id: String in _tree_at:
			_tree_at[id][2] = null
		return
	for kind: String in _lists:
		if not (_shared.get(kind, []) as Array).is_empty():
			_solidify(kind, _lists[kind], _shared[kind][1])


## The colliders for every `kind` in `list` (COLLIDE), whose model fills `box`.
func _solidify(kind: String, list: Array, box: AABB) -> void:
	var collide: String = COLLIDE.get(kind, "")
	if collide == "":
		return
	var body := StaticBody3D.new()
	body.name = "Solid_" + kind
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var tree_ids := []  # P11: per collision shape, in order
	for i in list.size():
		var it: Dictionary = list[i]
		var sc := float(it.get("scale", 1.0))
		var cs := CollisionShape3D.new()
		if collide == "trunk":
			var cyl := CylinderShape3D.new()
			cyl.radius = TRUNK.x * sc
			cyl.height = TRUNK.y * sc
			cs.shape = cyl
			cs.position = (it["pos"] as Vector3) + Vector3(0, cyl.height / 2.0, 0)
			if kind in TREES:  # P11: which tree this trunk is, for the axe
				var id := Salvage.tree_id(it["pos"])
				tree_ids.append([id, kind, it["pos"]])
				_tree_at[id][2] = cs
				cs.disabled = _gone.has(id)
		else:
			var shape := BoxShape3D.new()
			shape.size = box.size * sc
			cs.shape = shape
			cs.transform = Transform3D(Basis(Vector3.UP, float(it["yaw"])), (it["pos"] as Vector3) + Vector3(0, box.size.y * sc / 2.0, 0))
		body.add_child(cs)
	if not tree_ids.is_empty():
		body.set_meta("trees", tree_ids)
	add_child(body)


## P11: the tree a melee hit or a look struck: [id, kind, foot], or [] if `col` (and its shape `shape`) isn't one.
static func tree_at(col: Object, shape: int) -> Array:
	if col == null:
		return []
	if col.has_meta("trees"):
		var list: Array = col.get_meta("trees")
		return list[shape] if shape >= 0 and shape < list.size() else []
	if col.has_meta("tree"):
		return col.get_meta("tree")
	return []


func _process(delta: float) -> void:
	if salvage != null and salvage.changes != _seen_changes:
		_seen_changes = salvage.changes
		var falls := salvage.last_felled
		for id: String in salvage.felled:
			if _tree_at.has(id) and not _gone.has(id):
				_gone[id] = true
				_block(id, false)
				if id == falls and is_inside_tree():
					_falling.append([id, maxf(hold_fall, 0.0) * FALL_TIME, _fall_axis(_tree_at[id][4])])
				else:
					_show_stage(id)
		for id: String in _gone.keys():  # R1a: saplings, and trees grown back
			if not salvage.felled.has(id):
				_gone.erase(id)
				var info: Array = _tree_at[id]
				(info[0] as MultiMesh).set_instance_transform(info[1], info[3])
				_block(id, true)
			elif salvage.stage(id) == "sapling" and not _falling.any(func(f: Array) -> bool: return f[0] == id):
				_show_stage(id)
	for f: Array in _falling:
		f[1] = float(f[1]) + delta
		var t := fall_fraction(float(f[1]))
		var info: Array = _tree_at[f[0]]
		if t >= 1.0:
			_show_stage(f[0])
			continue
		(info[0] as MultiMesh).set_instance_transform(info[1], tipped(info[3], info[4], f[2], t))
	_falling = _falling.filter(func(f: Array) -> bool: return fall_fraction(float(f[1])) < 1.0)


## Tree `id`'s trunk in the way or out of it, if it has one just now.
func _block(id: String, on: bool) -> void:
	if _tree_at[id][2] != null:
		(_tree_at[id][2] as CollisionShape3D).set_deferred("disabled", not on)


## P11: how far over a tree is `seconds` after it was felled (0-1; held at hold_fall for screenshots).
static func fall_fraction(seconds: float) -> float:
	var t := clampf(seconds / FALL_TIME, 0.0, 1.0)
	return minf(t, hold_fall) if hold_fall >= 0.0 else t


## P11: a standing tree's transform `xf` tipped over about its `foot` toward the horizontal `axis` side, `t` of the way
## (0-1, speeding up as it goes, like a falling tree).
static func tipped(xf: Transform3D, foot: Vector3, axis: Vector3, t: float) -> Transform3D:
	var turn := Transform3D(Basis(axis, deg_to_rad(88.0) * t * t), Vector3.ZERO)
	return Transform3D(Basis(), foot) * turn * Transform3D(Basis(), -foot) * xf


## The axis a tree at `foot` tips about so it falls away from the camera.
func _fall_axis(foot: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var away := (foot - cam.global_position) if cam != null else Vector3.FORWARD
	away.y = 0.0
	if away.length_squared() < 1e-4:
		away = Vector3.FORWARD
	return Vector3.UP.cross(away.normalized()).normalized()


func _hide(id: String) -> void:
	var info: Array = _tree_at[id]
	(info[0] as MultiMesh).set_instance_transform(info[1], Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))


## R1a: draw felled tree `id` as its stage: a stump is out of the picture, a sapling the tree at SAPLING_SCALE.
func _show_stage(id: String) -> void:
	if salvage == null or salvage.stage(id) != "sapling":
		_hide(id)
		return
	var info: Array = _tree_at[id]
	(info[0] as MultiMesh).set_instance_transform(info[1], scaled_about(info[3], info[4], SAPLING_SCALE))


## A standing tree's transform `xf` shrunk to `s` about its `foot`.
static func scaled_about(xf: Transform3D, foot: Vector3, s: float) -> Transform3D:
	return Transform3D(Basis(), foot) * Transform3D(Basis().scaled(Vector3.ONE * s), Vector3.ZERO) * Transform3D(Basis(), -foot) * xf


## Whether tree `id` has been taken out of the picture (tests).
func is_gone(id: String) -> bool:
	return _gone.has(id)


func _add_wrecks(list: Array) -> void:
	for w: Dictionary in list:
		var type := str(w["type"])
		var body := StaticBody3D.new()
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		body.position = w["pos"]
		body.rotation.y = float(w["yaw"])
		if w.has("id"):
			body.set_meta("container_id", w["id"])  # W3d: E searches its trunk
		if ResourceLoader.exists(WRECK_MODELS.get(type, "")):
			var model := (load(WRECK_MODELS[type]) as PackedScene).instantiate() as Node3D
			model.rotation.y = PI  # the car models face -Z like everything else; a wreck's way doesn't matter
			model.position.y = (WRECK_BOXES.get(type, Vector3(2, 1.6, 4.5)) as Vector3).y / 2.0  # kit models are centred on their box
			_rust(model)
			body.add_child(model)
		var box: Vector3 = WRECK_BOXES.get(type, Vector3(2, 1.6, 4.5))
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box
		cs.shape = shape
		cs.position.y = box.y / 2.0
		body.add_child(cs)
		add_child(body)


## A wreck's paint goes to rust and its glass dark.
static func _rust(model: Node3D) -> void:
	var rust := Surfaces.material("car_paint", 2.0, Color(0.42, 0.26, 0.17))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.09, 0.1, 0.85)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			if mat.resource_name == "Car Paint":
				mi.set_surface_override_material(s, rust)
			elif mat.resource_name == "Car Glass":
				mi.set_surface_override_material(s, glass)


## Four thin walls along the map's edge (WorldMap.EXTENT), behind the tree belt: nobody walks off the world.
func _add_edge_wall() -> void:
	var e := WorldMap.EXTENT
	var body := StaticBody3D.new()
	body.name = "MapEdge"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var sides := [
		[Vector3(e.get_center().x, WALL_HEIGHT / 2.0, e.position.y), Vector3(e.size.x, WALL_HEIGHT, 1.0)],
		[Vector3(e.get_center().x, WALL_HEIGHT / 2.0, e.end.y), Vector3(e.size.x, WALL_HEIGHT, 1.0)],
		[Vector3(e.position.x, WALL_HEIGHT / 2.0, e.get_center().y), Vector3(1.0, WALL_HEIGHT, e.size.y)],
		[Vector3(e.end.x, WALL_HEIGHT / 2.0, e.get_center().y), Vector3(1.0, WALL_HEIGHT, e.size.y)],
	]
	for side: Array in sides:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = side[1]
		cs.shape = box
		cs.position = side[0]
		body.add_child(cs)
	add_child(body)


## F1: the "Prop ..." materials on one model instance (NodeView's resource nodes), textured like the props here.
static func texture_props(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and PROP_LOOKS.has(mat.resource_name):
				var m: Dictionary = PROP_LOOKS[mat.resource_name]
				mi.set_surface_override_material(s, Shooter._gun_material(mat, String(m["texture"]), float(m["tile_m"]),
						mat.albedo_color, m))


## M16-style: the season's leaf colours on every countryside tree at once.
func apply_season(season: String) -> void:
	if _tree_mesh != null:
		_tint(_tree_mesh, _leaf_materials, season)


## The far land's leafy trees, every region's at once.
static func season_far(season: String) -> void:
	if not _shared.has("tree"):
		_shared["tree"] = _dressed("tree")
	if not (_shared["tree"] as Array).is_empty():
		_tint(_shared["tree"][0], _shared["tree"][3], season)


static func _tint(mesh: Mesh, leaves: Dictionary, season: String) -> void:
	var colors := SeasonLook.leaves(season)
	for s: int in leaves:
		var original: StandardMaterial3D = leaves[s]
		if not colors.has(original.resource_name):
			mesh.surface_set_material(s, original)
			continue
		var mat := original.duplicate() as StandardMaterial3D
		mat.albedo_color = colors[original.resource_name]
		mesh.surface_set_material(s, mat)
