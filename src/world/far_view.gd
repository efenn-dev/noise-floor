class_name FarView
extends Node3D
## Draws the far land (FarPlan). What grows there comes and goes with you: each region is worked out and drawn when the
## camera gets within SEE of it, at most one a frame, and dropped again past DROP; its trunks and rocks turn solid when any
## player is within SOLID (a zombie out of everybody's sight may walk through a tree). So the map can be as big as it
## likes and costs what's near you. What was built out there is always here: the landmarks, the wrecks, the signs, the
## bare ground of the coal hills and the oil field.
## No rules live here.

const SEE := 430.0  # metres from the camera to a region's nearest edge; the haze hides the rest
const DROP := 520.0
const SOLID := 70.0
const PATCHES := {  # bare ground: [colour, how rough its edge is in metres]
	"coal": [Color(0.17, 0.16, 0.16), 26.0], "oil": [Color(0.5, 0.42, 0.29), 30.0], "gravel": [Color(0.42, 0.4, 0.37), 5.0],
}
const SNOW := Color(0.8, 0.83, 0.88)
const PATCH_LIFT := 0.006  # over the ground, under every road
const BIG_BOXES := {  # the solid parts of what you can walk under or between: [middle, size], for a scale of 1
	"headframe": [[Vector3(-2.6, 8, -3.4), Vector3(0.9, 16, 0.9)], [Vector3(2.6, 8, -3.4), Vector3(0.9, 16, 0.9)],
			[Vector3(-2.6, 8, 0.2), Vector3(0.9, 16, 0.9)], [Vector3(2.6, 8, 0.2), Vector3(0.9, 16, 0.9)], [Vector3(0, 0.6, -1.6), Vector3(3.6, 1.2, 3.2)]],
	"derrick": [[Vector3(-2.1, 9, -2.1), Vector3(0.6, 18, 0.6)], [Vector3(2.1, 9, -2.1), Vector3(0.6, 18, 0.6)],
			[Vector3(-2.1, 9, 2.1), Vector3(0.6, 18, 0.6)], [Vector3(2.1, 9, 2.1), Vector3(0.6, 18, 0.6)], [Vector3(0, 0.7, 0), Vector3(1.6, 1.4, 1.6)]],
	"spoil_heap": [[Vector3(0, 0.9, 0), Vector3(13, 1.8, 10)], [Vector3(0, 2.6, 0), Vector3(9, 1.8, 6.6)], [Vector3(0, 4.2, 0), Vector3(5, 1.6, 3.4)]],
}
const PATCH_SHADER := "shader_type spatial;
uniform sampler2D picture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color;
uniform vec2 half_size;
uniform float ragged;
varying vec3 world;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1.0, 0.0)), f.x), mix(rnd(i + vec2(0.0, 1.0)), rnd(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0 * half_size;
	vec2 d = half_size - abs(p);
	float edge = min(d.x, d.y) / ragged;
	float n = soft(world.xz * 0.045) * 0.65 + soft(world.xz * 0.21) * 0.35;
	ALBEDO = texture(picture, world.xz / 6.0).rgb * tint.rgb * (0.8 + 0.4 * soft(world.xz * 0.11)) * 1.6;
	ROUGHNESS = 0.96;
	ALPHA = smoothstep(0.0, 0.28, edge - n * 0.9);
}"

var sim: SimWorld
var plan: Dictionary
var regions: Dictionary = {}  # Vector2i -> CountryView
var big: Array = []  # the landmarks' bodies, in the plan's order
var _keep_out: Array = []  # the resource nodes out there
var _patches: Array = []  # [material, its own colour]


func setup(p_sim: SimWorld, p_plan: Dictionary) -> void:
	sim = p_sim
	plan = p_plan
	for n: Dictionary in sim.resource_nodes:
		_keep_out.append(Vector2(n["pos"].x, n["pos"].z))
		_keep_out.append(Vector2(n["prop_pos"].x, n["prop_pos"].z))
	for p: Dictionary in plan["patches"]:
		_patch(p)
	for b: Dictionary in plan["big"]:
		_big(b)
	var fixed := CountryView.new()
	fixed.name = "FarFixed"
	add_child(fixed)
	fixed.setup({"props": plan["outdoor"], "wrecks": plan["wrecks"]}, false)


## Brings in every region near `at` now (the start, a load), not one a frame.
func catch_up(at: Vector3) -> void:
	for r: Vector2i in wanted(at):
		if not regions.has(r):
			_bring(r)
	_firm()


## The far regions within SEE of `at`, nearest first.
static func wanted(at: Vector3) -> Array:
	var here := Vector2(at.x, at.z)
	var mid := FarPlan.region_of(here)
	var reach := ceili(SEE / FarPlan.REGION)
	var out: Array = []
	for z in range(mid.y - reach, mid.y + reach + 1):
		for x in range(mid.x - reach, mid.x + reach + 1):
			var r := Vector2i(x, z)
			if FarPlan.is_far(r) and gap_to(r, here) <= SEE:
				out.append(r)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return gap_to(a, here) < gap_to(b, here))
	return out


## Metres from `at` to region `r`'s nearest edge (0 inside it).
static func gap_to(r: Vector2i, at: Vector2) -> float:
	var rect := FarPlan.region_rect(r)
	return at.distance_to(at.clamp(rect.position, rect.end))


func apply_season(season: String) -> void:
	CountryView.season_far(season)
	for m: Array in _patches:  # snow lies on the bare ground too
		m[0].set_shader_parameter("tint", (m[1] as Color).lerp(SNOW, 0.55) if season == "winter" else m[1])


func _process(_delta: float) -> void:
	if sim == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var here := Vector2(cam.global_position.x, cam.global_position.z)
	for r: Vector2i in regions.keys():
		if gap_to(r, here) > DROP:
			regions[r].queue_free()
			regions.erase(r)
	for r: Vector2i in wanted(cam.global_position):
		if not regions.has(r):
			_bring(r)
			break
	_firm()


func _bring(r: Vector2i) -> void:
	var view := CountryView.new()
	view.name = "Far_%d_%d" % [r.x, r.y]
	view.lean = true
	add_child(view)
	view.setup(FarPlan.region(sim.seed_value, r, _keep_out), false)
	view.salvage = sim.salvage
	regions[r] = view


## Solid where somebody is, at most one region a frame unless they're standing in it.
func _firm() -> void:
	var one := false
	for r: Vector2i in regions:
		var near := INF
		for s: PlayerSlot in sim.players:
			if not s.away:
				near = minf(near, gap_to(r, Vector2(s.pos.x, s.pos.z)))
		var view: CountryView = regions[r]
		if near > SOLID + 20.0:
			view.make_solid(false)
		elif near < SOLID and not view.solid and (not one or near < 12.0):
			view.make_solid(true)
			one = true


## What a shot hits on each landmark (Shooter reads "shot_surface" off the body).
const SHOT_SURFACES := {"headframe": "Timber", "spoil_heap": "Ground", "derrick": "Timber", "oil_tank": "Steel", "old_pumpjack": "Steel"}


## A landmark: its model, solid where BIG_BOXES says (all of its box without an entry).
func _big(b: Dictionary) -> void:
	var id := str(b["model"])
	var size: Vector3 = FarPlan.SIZES[id]
	var sc := float(b["scale"])
	var body := StaticBody3D.new()
	body.name = "Big_%s_%d" % [id, big.size()]
	body.set_meta("shot_surface", SHOT_SURFACES[id])
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = b["pos"]
	body.rotation.y = float(b["yaw"])
	var path := "res://assets/models/%s.glb" % id
	if ResourceLoader.exists(path):
		var model := (load(path) as PackedScene).instantiate() as Node3D
		model.position.y = size.y / 2.0 * sc
		model.scale = Vector3.ONE * sc
		CountryView.texture_props(model)
		body.add_child(model)
	for part: Array in BIG_BOXES.get(id, [[Vector3(0, size.y / 2.0, 0), size]]):
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = (part[1] as Vector3) * sc
		cs.shape = shape
		cs.position = (part[0] as Vector3) * sc
		body.add_child(cs)
	add_child(body)
	big.append(body)


func _patch(p: Dictionary) -> void:
	var rect: Rect2 = p["rect"]
	var look: Array = PATCHES[p["kind"]]
	var mesh := MeshInstance3D.new()
	mesh.name = "Patch_" + str(p["kind"])
	var plane := PlaneMesh.new()
	plane.size = rect.size
	mesh.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = PATCH_SHADER
	mat.set_shader_parameter("picture", Surfaces.material("ground", 6.0).albedo_texture)
	mat.set_shader_parameter("tint", look[0])
	mat.set_shader_parameter("half_size", rect.size / 2.0)
	mat.set_shader_parameter("ragged", look[1])
	_patches.append([mat, look[0]])
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = Vector3(rect.get_center().x, PATCH_LIFT, rect.get_center().y)
	add_child(mesh)
