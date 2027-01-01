class_name NodeView
extends Node3D
## F1: draws the resource nodes (SimWorld.resource_nodes): each node's own model beside its spot (a scrap heap, a
## farm well, a crashed fuel tanker, a stack of felled logs), solid, and the spot itself painted yellow on the ground
## with a picture of the machine that goes there. Looking at either (the Interactor reads "resource_node") says what
## it is and what to build there. No rules live here.
## Deposits (2026-12-31): a tall sign stands in every one, seen from far off: a pole with orange flags (one = poor,
## two = normal, three = rich), a picture box of what's there on all four sides, framed in its colour on the map, and
## a lamp that blinks at night. Up close with a melee weapon, a glowing spot shows on it (`sweet_at`): Melee asks
## `strike` whether a swing met it, and it moves on when one does.

const MARK_COLOR := Color(0.95, 0.75, 0.15)
const MARK_SIZE := 1.9
const PROP_BOXES := {  # the models' boxes (tools/art/f1_models.py), for colliders and placeholders
	"scrap_heap": Vector3(3.6, 1.7, 3.2), "well": Vector3(1.7, 1.5, 1.7),
	"fuel_tanker": Vector3(8.4, 3.2, 2.8), "timber_stand": Vector3(3.4, 1.3, 2.2),
	"coal_seam": Vector3(4.2, 2.4, 3.4), "oil_seep": Vector3(4.3, 0.5, 3.2),  # tools/art/far_land.py
}
const PROP_SURFACES := {"scrap_heap": "Steel", "fuel_tanker": "Steel", "well": "Concrete", "timber_stand": "Timber",
	"coal_seam": "Concrete", "oil_seep": "Ground"}
## Where the sign's foot stands inside its model's box: a corner the model leaves empty.
const SIGN_AT := {
	"scrap_heap": Vector3(1.55, 0, 1.35), "well": Vector3(0.78, 0, 0.78),
	"fuel_tanker": Vector3(-3.9, 0, 1.25), "timber_stand": Vector3(1.5, 0, 0.95),
	"coal_seam": Vector3(-2.0, 0, 1.6), "oil_seep": Vector3(1.0, 0, 1.45),
}
const SIGN_HEIGHT := 7.4  # to the lamp: over the roofs
const PICTURE_AT := {"fuel_tanker": 4.4}  # height of the picture box's middle: just over the model (3.4 for the rest)
const FLAGS := {"poor": 1, "normal": 2, "rich": 3}
const FLAG_COLOR := Color(1.0, 0.42, 0.06)
const PICTURE_BOX := 1.5  # metres across the picture box
const SEEN_TO := 260.0  # metres a sign is drawn to
const BLINK := 1.6  # seconds between the night lamp's blinks
const SWEET_REACH := 2.8  # metres from the deposit's side at which the glowing spot shows
const SWEET_R := 0.3  # how near the spot's middle a swing must land
const SWEET_SIZE := 0.5

const FLAG_SHADER := "shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.42, 0.06, 1.0);
void vertex() {
	VERTEX.z += sin(TIME * 4.5 - VERTEX.x * 3.2 + VERTEX.y * 2.0) * 0.2 * UV.x;
	VERTEX.y += sin(TIME * 3.1 + VERTEX.x * 3.0) * 0.04 * UV.x;
}
void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = 0.9;
	EMISSION = tint.rgb * 0.22;
}"
const SWEET_SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float beat = 0.5 + 0.5 * sin(TIME * 6.0);
	float ring = smoothstep(0.14, 0.0, abs(d - mix(0.62, 0.8, beat)));
	float core = smoothstep(0.34, 0.12, d);
	ALBEDO = mix(vec3(1.0, 0.72, 0.1), vec3(1.0, 0.98, 0.75), core);
	ALPHA = clamp(ring + core, 0.0, 1.0) * 0.95;
}"

var sim: SimWorld
var props: Array = []  # one StaticBody3D per node, in order (tests)
var spots: Array = []  # and its painted spot's body
var signs: Dictionary = {}  # node id -> its sign (a MeshInstance3D)
var sweet_id := ""  # the deposit showing a glowing spot, "" when none does
var sweet_at := Vector3.ZERO  # where it glows, in the world
var _sweet_local := Vector3.ZERO
var _sweet: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _sign_meshes: Dictionary = {}  # "kind:purity" -> its sign's mesh, shared by every node like it
var _lamp_mat: StandardMaterial3D
var _board_mat: StandardMaterial3D
var _clock := 0.0


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	_rng.seed = sim.seed_value
	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = MARK_COLOR
	mark_mat.roughness = 0.7
	mark_mat.emission_enabled = true
	mark_mat.emission = MARK_COLOR * 0.35
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(0.5, 0.2, 0.08)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.45, 0.1)
	_lamp_mat.emission_energy_multiplier = 0.0
	_board_mat = StandardMaterial3D.new()
	_board_mat.albedo_color = Color(0.93, 0.9, 0.8)
	_board_mat.roughness = 0.85
	_board_mat.emission_enabled = true
	_board_mat.emission = Color(0.93, 0.88, 0.72)
	_board_mat.emission_energy_multiplier = 0.0
	for n: Dictionary in sim.resource_nodes:
		_add_prop(n)
		_add_mark(n, mark_mat)
	_sweet = MeshInstance3D.new()
	_sweet.name = "GlowingSpot"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SWEET_SIZE
	quad.material = _shader(SWEET_SHADER)
	_sweet.mesh = quad
	_sweet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sweet.visible = false
	add_child(_sweet)


## A save can do without a deposit the map has (SimWorld.settle_nodes): take down what was drawn for it.
func drop_missing() -> void:
	for list: Array in [props, spots]:
		for i in range(list.size() - 1, -1, -1):
			var body: StaticBody3D = list[i]
			if not sim.resource_nodes.any(func(n: Dictionary) -> bool: return n["id"] == body.get_meta("resource_node")):
				signs.erase(body.get_meta("resource_node"))
				list.remove_at(i)
				remove_child(body)  # now, so the zombies' map (baked right after) doesn't walk round it
				body.queue_free()


func _process(delta: float) -> void:
	if sim == null:
		return
	_clock += delta
	var night := sim.clock.is_night()
	_lamp_mat.emission_energy_multiplier = 4.0 if night and fmod(_clock, BLINK) < BLINK * 0.45 else 0.0
	_board_mat.emission_energy_multiplier = 0.35 if night else 0.0
	_tick_sweet()


static func _shader(code: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	return mat


func _add_prop(n: Dictionary) -> void:
	var model_id := str(n["model"])
	var box: Vector3 = PROP_BOXES.get(model_id, Vector3(2, 1.5, 2))
	var body := StaticBody3D.new()
	body.name = "Node_" + str(n["id"])
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = n["prop_pos"]
	body.rotation.y = float(n["yaw"])
	body.set_meta("resource_node", n["id"])
	body.set_meta("shot_surface", PROP_SURFACES.get(model_id, "Cover"))
	var path := "res://assets/models/%s.glb" % model_id
	if ResourceLoader.exists(path):
		var model := (load(path) as PackedScene).instantiate() as Node3D
		model.position.y = box.y / 2.0  # kit models are centred on their box
		CountryView.texture_props(model)
		body.add_child(model)
	else:
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box
		mesh.mesh = bm
		mesh.position.y = box.y / 2.0
		body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box
	cs.shape = shape
	cs.position.y = box.y / 2.0
	body.add_child(cs)
	var sign_post := MeshInstance3D.new()
	sign_post.name = "Sign"
	sign_post.mesh = _sign_mesh(n)
	sign_post.position = SIGN_AT.get(model_id, Vector3(box.x * 0.45, 0, box.z * 0.45))
	sign_post.visibility_range_end = SEEN_TO
	body.add_child(sign_post)
	signs[n["id"]] = sign_post
	add_child(body)
	props.append(body)


## The sign for a node like `n`: one mesh, a surface per material, foot at the origin.
func _sign_mesh(n: Dictionary) -> ArrayMesh:
	var key := "%s:%s" % [n["kind"], n["purity"]]
	if _sign_meshes.has(key):
		return _sign_meshes[key]
	var mesh := ArrayMesh.new()
	var box_y := float(PICTURE_AT.get(n["model"], 3.4))
	var high := SIGN_HEIGHT + box_y - 3.4
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.42, 0.43, 0.42)
	metal.metallic = 0.6
	metal.roughness = 0.55
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.08
	pole.height = high
	pole.radial_segments = 8
	_surface(mesh, metal, [[pole, Transform3D(Basis(), Vector3(0, high / 2.0, 0))]])
	var core := BoxMesh.new()
	core.size = Vector3.ONE * PICTURE_BOX
	_surface(mesh, _board_mat, [[core, Transform3D(Basis(), Vector3(0, box_y, 0))]])
	# The frame: twelve edges in the colour this deposit has on the map.
	var frame := StandardMaterial3D.new()
	frame.albedo_color = (MapScreen.NODE_COLORS.get(n["kind"], Color.WHITE) as Color).darkened(0.12)
	frame.roughness = 0.7
	var h := PICTURE_BOX / 2.0
	var edges := []
	for axis in 3:
		var bar := BoxMesh.new()
		bar.size = Vector3.ONE * 0.16
		bar.size[axis] = PICTURE_BOX + 0.16
		for a: float in [-h, h]:
			for b: float in [-h, h]:
				var at := Vector3(0, box_y, 0)
				at[(axis + 1) % 3] += a
				at[(axis + 2) % 3] += b
				edges.append([bar, Transform3D(Basis(), at)])
	_surface(mesh, frame, edges)
	var item := str(sim.hand_gather(n).get("item", ""))
	var icon := "res://assets/icons/%s.png" % item
	if ResourceLoader.exists(icon):
		var picture := StandardMaterial3D.new()
		picture.albedo_texture = load(icon)
		picture.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		picture.alpha_scissor_threshold = 0.4
		picture.roughness = 0.9
		picture.emission_enabled = true  # the item pictures are dark: lift them so they read from afar
		picture.emission_texture = picture.albedo_texture
		picture.emission_energy_multiplier = 0.45
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * PICTURE_BOX * 0.84
		var sides := []
		for i in 4:
			var turn := Basis(Vector3.UP, i * PI / 2.0)
			sides.append([quad, Transform3D(turn, Vector3(0, box_y, 0) + turn * Vector3(0, 0, h + 0.012))])
		_surface(mesh, picture, sides)
	var flags := SurfaceTool.new()
	flags.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in int(FLAGS.get(n["purity"], 1)):
		_add_flag(flags, high - 0.1 - i * 0.95)
	flags.commit(mesh)
	var cloth := _shader(FLAG_SHADER)
	cloth.set_shader_parameter("tint", FLAG_COLOR)
	mesh.surface_set_material(mesh.get_surface_count() - 1, cloth)
	var lamp := SphereMesh.new()
	lamp.radius = 0.17
	lamp.height = 0.34
	lamp.radial_segments = 10
	lamp.rings = 5
	_surface(mesh, _lamp_mat, [[lamp, Transform3D(Basis(), Vector3(0, high + 0.08, 0))]])
	_sign_meshes[key] = mesh
	return mesh


## One surface of `mesh` in `mat`, made of `parts`: [[a primitive mesh, its transform], ...].
static func _surface(mesh: ArrayMesh, mat: Material, parts: Array) -> void:
	var st := SurfaceTool.new()
	for p: Array in parts:
		st.append_from(p[0], 0, p[1])
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


## A pennant flying from the pole, its top edge at `top`: tapered, in strips so the shader can wave it.
static func _add_flag(st: SurfaceTool, top: float) -> void:
	const LONG := 2.1
	const TALL := 0.85
	const STRIPS := 7
	for i in STRIPS:
		var a := float(i) / STRIPS
		var b := float(i + 1) / STRIPS
		var corners := []
		for t: float in [a, b]:
			var half := TALL / 2.0 * (1.0 - 0.75 * t)
			corners.append([Vector3(0.05 + t * LONG, top - TALL / 2.0 + half, 0), Vector2(t, 0)])
			corners.append([Vector3(0.05 + t * LONG, top - TALL / 2.0 - half, 0), Vector2(t, 1)])
		for c: int in [0, 2, 1, 1, 2, 3]:
			st.set_normal(Vector3.BACK)
			st.set_uv(corners[c][1])
			st.add_vertex(corners[c][0])


## The spot: painted corner brackets and a picture of the machine that goes there, seen by the look ray.
func _add_mark(n: Dictionary, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = "Spot_" + str(n["id"])
	body.collision_layer = Layers.TRAP  # walk over it; only rays see it
	body.collision_mask = 0
	body.position = n["pos"]
	body.set_meta("resource_node", n["id"])
	var half := MARK_SIZE / 2.0
	var parts := []
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:  # an L in each corner
			for long_x: bool in [true, false]:
				var bar := BoxMesh.new()
				bar.size = Vector3(0.62, 0.03, 0.17) if long_x else Vector3(0.17, 0.03, 0.62)
				var at := Vector3(x * (half - (0.31 if long_x else 0.085)), 0.035, z * (half - (0.085 if long_x else 0.31)))
				parts.append([bar, Transform3D(Basis(), at)])
	var mesh := ArrayMesh.new()
	_surface(mesh, mat, parts)
	var icon := "res://assets/icons/piece_%s.png" % n["extractor"]
	if ResourceLoader.exists(icon):  # what to build here, for someone who can't read yet
		var paint := StandardMaterial3D.new()
		paint.albedo_texture = load(icon)
		paint.albedo_color = Color(1, 1, 1, 0.9)
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.roughness = 1.0
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 1.35
		_surface(mesh, paint, [[quad, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.03, 0))]])
	var painted := MeshInstance3D.new()
	painted.mesh = mesh
	painted.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	painted.visibility_range_end = 90.0
	var to_prop: Vector3 = n["prop_pos"] - n["pos"]
	painted.rotation.y = snappedf(atan2(-to_prop.x, -to_prop.z), PI / 2.0)  # the picture's top is toward the deposit
	body.add_child(painted)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(MARK_SIZE, 0.1, MARK_SIZE)
	cs.shape = shape
	cs.position.y = 0.05
	body.add_child(cs)
	add_child(body)
	spots.append(body)


# --- The glowing spot ------------------------------------------------------------

## Shows the glowing spot on the deposit you stand at with a melee weapon (or fists) up, on the side facing you.
func _tick_sweet() -> void:
	var near := _deposit_at_hand()
	if near == null:
		sweet_id = ""
		_sweet.visible = false
		return
	var id := str(near.get_meta("resource_node"))
	var box := _box_of(near)
	var me := near.to_local(sim.player_pos)
	if id != sweet_id or not still_good(box, me, _sweet_local):
		sweet_id = id
		_place_sweet(near, pick_spot(box, me, _rng.randf(), _rng.randf()))


## The deposit within reach that a swing can take from, or null: only on foot, with no gun, throwable or piece up.
func _deposit_at_hand() -> StaticBody3D:
	if sim.player.dead or sim.player.asleep or sim.vehicles.driving != "" or sim.guns.in_hand() \
			or sim.ready_throw != "":
		return null
	for body: StaticBody3D in props:
		if body.position.distance_squared_to(sim.player_pos) > 64.0:
			continue
		if sim.node_hit(sim.resource_node(str(body.get_meta("resource_node")))).is_empty():
			continue
		var me := body.to_local(sim.player_pos)
		var box := _box_of(body)
		if Vector2(maxf(absf(me.x) - box.x / 2.0, 0.0), maxf(absf(me.z) - box.z / 2.0, 0.0)).length() < SWEET_REACH:
			return body
	return null


func _box_of(body: StaticBody3D) -> Vector3:
	return ((body.get_child(1) as CollisionShape3D).shape as BoxShape3D).size


func _place_sweet(body: StaticBody3D, local: Vector3) -> void:
	_sweet_local = local
	sweet_at = body.to_global(local)
	var out := Vector3(signf(local.x), 0, 0) if absf(absf(local.x) - _box_of(body).x / 2.0) < 0.01 else Vector3(0, 0, signf(local.z))
	_sweet.global_position = body.to_global(local + out * 0.04)
	_sweet.visible = true


## A swing hit deposit `id` at `at`: whether it met the glowing spot, which then moves on.
func strike(id: String, at: Vector3) -> bool:
	if id != sweet_id or at.distance_to(sweet_at) > SWEET_R:
		return false
	for body: StaticBody3D in props:
		if body.get_meta("resource_node") == id:
			var was := _sweet_local
			var next := was
			for i in 8:  # somewhere else, not a hair to the side
				next = pick_spot(_box_of(body), body.to_local(sim.player_pos), _rng.randf(), _rng.randf())
				if next.distance_to(was) > 0.5:
					break
			_place_sweet(body, next)
	return true


## Which side of `box` faces someone at `me` (both in the deposit's own space): the axis (0 x, 2 z) and its sign.
static func side_facing(box: Vector3, me: Vector3) -> Array:
	var x := absf(me.x) - box.x / 2.0
	var z := absf(me.z) - box.z / 2.0
	return [0, signf(me.x) if me.x != 0.0 else 1.0] if x > z else [2, signf(me.z) if me.z != 0.0 else 1.0]


## A point on the side of `box` facing `me`, within an easy swing of where they stand; `r1`, `r2` in 0..1 pick it.
static func pick_spot(box: Vector3, me: Vector3, r1: float, r2: float) -> Vector3:
	var side := side_facing(box, me)
	var axis: int = side[0]
	var along := 2 - axis
	var edge := box[along] / 2.0 - 0.25
	var here := clampf(me[along], -edge, edge)
	var out := Vector3.ZERO
	out[axis] = box[axis] / 2.0 * float(side[1])
	out[along] = clampf(here + lerpf(-0.8, 0.8, r1), -edge, edge)
	out.y = lerpf(0.75, minf(box.y - 0.15, 1.5), r2)
	return out


## Whether the glowing spot at `spot` is still on the side facing `me` and close enough to swing at.
static func still_good(box: Vector3, me: Vector3, spot: Vector3) -> bool:
	var side := side_facing(box, me)
	var axis: int = side[0]
	var along := 2 - axis
	var edge := box[along] / 2.0 - 0.25
	return absf(spot[axis] - box[axis] / 2.0 * float(side[1])) < 0.01 \
			and absf(spot[along] - clampf(me[along], -edge, edge)) < 1.6
