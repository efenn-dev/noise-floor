extends Node3D
## A practice apron behind the foundry. Static scenery is batched. The targets and cover
## have their own exact colliders. Painted stripes and lamps never stop a round.

const IRON := Color("233237")
const STEEL := Color("50666a")
const PAINT := Color("e39630")
const BONE := Color("e8debe")
const HOT := Color("ffc578")
const CYAN := Color("6bd9c6")
const RED := Color("b74523")

var _env := Environment.new()
var _sky := ShaderMaterial.new()
var _sun := DirectionalLight3D.new()
var _frame := TownMesh.new()
var _lit := TownMesh.new()
var _lamps: Array[OmniLight3D] = []
var _bulbs := {}
var _active := {}
var _ink := {}


func _ready() -> void:
	_build_sky()
	_build_floor()
	_boundary()
	_foundry()
	_booth()
	_plate(10, -46, 0.95)
	_plate(25, 0, 1.45)
	_plate(50, 10, 1.85)
	_plate(80, 17, 2.3)
	# Runner crosses behind the right edge of this concrete divider.
	block(Vector3(-2.75, 0.62, -10.5), Vector3(1.56, 1.24, 0.6), "Concrete", "concrete_floor")
	_frame.box(Vector3(-2.75, 1.16, -10.19), Vector3(1.56, 0.12, 0.02), PAINT)
	for i in 6:
		_frame.box(Vector3(-3.38 + i * 0.25, 1.16, -10.177), Vector3(0.11, 0.13, 0.012), IRON, Basis(Vector3.BACK, 0.4))
	_lamp(Vector3(-6.4, 3.45, -8.3), HOT, 5.8)
	_lamp(Vector3(-5.2, 4.15, -14), Color("aecee8"), 7.5)
	_lamp(Vector3(7.7, 3.8, -8.3), HOT, 6.0)
	_lamp(Vector3(5.35, 2.6, -3.8), Color("aecee8"), 4.5)
	_frame.finish(self, "Ironwork", TownMesh.paint(0.64, 0.25))
	var glow := TownMesh.paint()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lit.finish(self, "PilotLamps", glow)
	set_night(false)


func _build_sky() -> void:
	var world := WorldEnvironment.new()
	world.environment = _env
	add_child(world)
	var noise := FastNoiseLite.new()
	noise.seed = 428
	noise.frequency = 0.021
	noise.fractal_octaves = 5
	var weather := noise.get_seamless_image(256, 256, false, false, 0.18)
	weather.generate_mipmaps()
	_sky.shader = FirstLight.SKY
	_sky.set_shader_parameter("weather", ImageTexture.create_from_image(weather))
	_env.sky = Sky.new()
	_env.sky.sky_material = _sky
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	Atmosphere.setup_environment(_env)
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.09
	_env.glow_enabled = true
	_env.tonemap_exposure = 1.18
	_env.adjustment_saturation = 1.03
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 92.0
	_sun.light_angular_distance = 0.95
	add_child(_sun)


func set_night(night: bool) -> void:
	_sun.rotation_degrees = Vector3(-29, -38, 0) if night else Vector3(-19, 146, 0)
	_sun.light_color = Color("a2c8fa") if night else Color("ffc080")
	_sun.light_energy = 0.43 if night else 2.08
	_env.background_energy_multiplier = 0.13 if night else 1.03
	_env.ambient_light_energy = 0.35 if night else 0.86
	_env.fog_light_color = Color("17233a") if night else Color("c4b7a1")
	_env.fog_density = 0.008 if night else 0.004
	_sky.set_shader_parameter("solar", -_sun.basis.z if night else _sun.basis.z)
	_sky.set_shader_parameter("daylight", 0.0 if night else 1.0)
	_sky.set_shader_parameter("ember", 0.0 if night else 0.84)
	for lamp: OmniLight3D in _lamps:
		lamp.light_energy = 3.7 if night else 0.56


func _lamp(at: Vector3, color: Color, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = reach
	add_child(lamp)
	_lamps.append(lamp)


func _paint(color: Color, lit := false) -> StandardMaterial3D:
	var key := color.to_html() + str(lit)
	if not _ink.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		if lit:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink[key] = mat
	return _ink[key]


func _mesh(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	m.mesh = cube
	m.position = at
	m.material_override = mat
	parent.add_child(m)
	return m


func block(at: Vector3, size: Vector3, surface: String, texture: String, model: PackedScene = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.set_meta("shot_surface", surface)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	if model == null:
		_mesh(body, Vector3.ZERO, size, Surfaces.material(texture, 2.6))
	else:
		body.add_child(model.instantiate())
		body.set_meta("skip_marks", true)  # the silhouette can sit inside this box
	add_child(body)
	return body


func _build_floor() -> void:
	var slab := block(Vector3(0, -0.4, -41), Vector3(84, 0.8, 96), "Ground", "asphalt")
	var road := ShaderMaterial.new()
	road.shader = FirstLight.ROAD
	road.set_shader_parameter("stone", load("res://assets/textures/asphalt_albedo.jpg"))
	road.set_shader_parameter("grain", load("res://assets/textures/asphalt_normal.jpg"))
	road.set_shader_parameter("weather", _sky.get_shader_parameter("weather"))
	(slab.get_child(1) as MeshInstance3D).material_override = road
	_mesh(self, Vector3(0, -0.055, 0.85), Vector3(12, 0.122, 5), Surfaces.material("concrete_floor"))
	for z: float in [-1.47, -1.26, 2.5]:
		_frame.box(Vector3(0, 0.009, z), Vector3(11.9, 0.003, 0.071), PAINT)
	for i in range(-5, 6):
		_frame.box(Vector3(i, 0.009, -1.04), Vector3(0.04, 0.003, 0.33), BONE)
	for z: int in [5, 10, 15, 20, 25, 35, 50, 65, 80]:
		_frame.box(Vector3(0, 0.005, -z), Vector3(minf(z * 1.6, 62), 0.01, 0.077), STEEL)
	for x: float in [-1.7, 1.7]:
		for i in 27:
			_frame.box(Vector3(x, 0.011, -3.5 - 3 * i), Vector3(0.068, 0.01, 1.3), BONE)


func _boundary() -> void:
	block(Vector3(0, 2.95, -86), Vector3(82, 6, 1), "Backstop", "scrap_wall")
	for s: float in [-1, 1]:
		block(Vector3(s * 38, 2.0, -39), Vector3(1, 4, 93), "Wall", "scrap_wall")
		for i in 9:
			var x := s * (18 + i * 2.15)
			var z := -12.0 - i * 7.9
			var size := Vector3(5.4, 3.1, 7.6)
			block(Vector3(x, 1.55, z), size, "Freight", "scrap_wall")
			for h: float in [0.16, 2.97]:
				_frame.box(Vector3(x, h, z), Vector3(5.55, 0.20, 7.74), RED if i % 2 else STEEL)
			for j in 10:
				_frame.box(Vector3(x - 2.52 + j * 0.56, 1.54, z + 3.84), Vector3(0.065, 2.72, 0.12), STEEL)
		for i in 12:
			var pine := (preload("res://assets/models/pine_tree.glb") as PackedScene).instantiate() as Node3D
			pine.position = Vector3(s * (23 + i * 1.71), -0.28, -10.0 - i * 7.1)
			pine.scale = Vector3.ONE * (1.5 + 0.22 * (i % 4))
			pine.rotation.y = i * 1.31
			add_child(pine)


func _foundry() -> void:
	# The twin stacks put this service yard on the same skyline as Main Street.
	_mesh(self, Vector3(-8, 5, -93), Vector3(59, 10, 13), Surfaces.material("brick", 3.8))
	for i in 2:
		var p := Vector3(-16 - i * 6, 9, -92)
		var h := 19.0 - i * 4.5
		_frame.pipe(p, 1.97, h, Foundry.RUST, 0.65)
		for j in 3:
			_frame.pipe(p + Vector3.UP * (h - 1.7 - j * 2.1), 1.4 + j * 0.11, 0.95, BONE)
		_frame.pipe(p + Vector3.UP * h, 1.47, 0.4, IRON)
	for i in 33:
		_lit.box(Vector3(-36 + i * 1.73, 8, -86.42), Vector3(1.38, 1.4, 0.12), HOT if i % 6 < 4 else STEEL)
	for z: int in [-21, -49, -83]:
		for s: float in [-1, 1]:
			var x := s * (14.0 + absf(z) * 0.25)
			_frame.pipe(Vector3(x, 0, z), 0.16, 10.0, STEEL)
			_frame.box(Vector3(x, 9.46, z), Vector3(2.8, 0.6, 0.35), IRON)
			for i in 5:
				_lit.box(Vector3(x - 1.04 + i * 0.52, 9.45, z + 0.23), Vector3(0.43, 0.34, 0.13), HOT)
	# A trussed gantry over the distant catch wall.
	for y: float in [11, 12.8]:
		_frame.box(Vector3(0, y, -82), Vector3(78, 0.32, 0.52), PAINT)
	for i in 38:
		_frame.rod(Vector3(-38 + i * 2, 11 if i % 2 else 12.8, -82),
				Vector3(-36 + i * 2, 12.8 if i % 2 else 11, -82), 0.21, PAINT)
	for x: float in [-33, 33]:
		_frame.box(Vector3(x, 5.8, -82), Vector3(0.64, 11.6, 0.5), PAINT)


func _booth() -> void:
	block(Vector3(0, 1.9, 3.6), Vector3(12, 3.8, 0.3), "Wall", "scrap_wall")
	block(Vector3(0, 3.4, 0.67), Vector3(12.5, 0.25, 6.1), "Roof", "scrap_wall")
	block(Vector3(0, 0.43, -1.9), Vector3(12, 0.86, 0.32), "Bench", "concrete_floor")
	_frame.box(Vector3(0, 0.86, -1.9), Vector3(12, 0.065, 0.44), IRON)
	_frame.box(Vector3(0, 0.81, -1.73), Vector3(12, 0.045, 0.025), PAINT)
	for side: float in [-1, 1]:
		block(Vector3(5.9 * side, 1.6, 0.65), Vector3(0.26, 3.2, 5.9), "Wall", "scrap_wall")
		_frame.box(Vector3(3 * side, 3.17, -2.14), Vector3(6, 0.22, 0.24), STEEL)
		_frame.rod(Vector3(5.65 * side, 2, -2.14), Vector3(4.1 * side, 3.17, -2.14), 0.15, PAINT)
		_lit.box(Vector3(2.7 * side, 3.09, -1.86), Vector3(2.5, 0.07, 0.12), HOT)
	_lamp(Vector3(0, 2.96, 0.9), HOT, 5.5)


func _plate(metres: int, degrees: float, width: float) -> void:
	var angle := deg_to_rad(degrees)
	var center := Vector3(sin(angle) * metres, 1.65, -cos(angle) * metres)
	var plate := block(center, Vector3(width, 2.35, 0.09), "Steel", "gun_metal")
	plate.rotation.y = -angle
	plate.set_meta("plate", metres)
	var scale_mark := maxf(0.75, metres / 24.0)
	var cap := 1.42 + 0.26 * scale_mark
	for s: float in [-1.0, 1.0]:
		var p := plate.to_global(Vector3(s * (width * 0.5 + 0.08), -1.65, -0.13))
		_frame.pipe(p, 0.063, cap + 1.77, STEEL)
		_frame.pipe(p, 0.095, 0.36, PAINT)
	var sign := Vector3(0, cap, 0)
	_mesh(plate, sign, Vector3(1.65, 0.53, 0.10) * scale_mark, _paint(IRON))
	var label := Label3D.new()
	label.text = "%d m" % metres
	label.position = sign + Vector3.BACK * (scale_mark * 0.063)
	label.pixel_size = scale_mark * 0.0063
	label.font_size = 58
	label.outline_size = 0
	label.modulate = HOT
	label.shaded = false
	plate.add_child(label)
	var radius := minf(1.04, width * 0.455)
	for i in 5:
		var ring := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = radius * (1.0 - i * 0.2)
		disc.bottom_radius = disc.top_radius
		disc.height = 0.006
		ring.mesh = disc
		ring.rotation.x = PI / 2
		ring.position.z = 0.05 + i * 0.009
		ring.material_override = _paint([BONE, IRON, BONE, IRON, RED][i])
		plate.add_child(ring)
	_bulbs[metres] = _mesh(plate, sign + Vector3(0, -0.29, 0.04) * scale_mark,
			Vector3(1.65, 0.05, 0.045) * scale_mark, _paint(HOT, true))
	_lamp(plate.to_global(Vector3(0, 2, 1.8)), Color("fff2cc"), 5.8)


func ping(metres: int) -> void:
	_active[metres] = 0.55
	_bulbs[metres].material_override = _paint(CYAN * 3.0, true)


func _process(delta: float) -> void:
	for metres: int in _active.keys():
		_active[metres] -= delta
		if _active[metres] <= 0:
			_bulbs[metres].material_override = _paint(HOT, true)
			_active.erase(metres)
