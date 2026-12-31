class_name FirstLight
extends Node3D
## View-only art for the live world. BuildView receives piece_added first,
## so this also covers a rebuilt window, a loaded base or a new co-op machine.

const SKY := preload("res://src/world/first_light/storm_break.gdshader")
const ROAD := preload("res://src/world/first_light/blacktop.gdshader")
const MACHINES := ["belt", "smelter", "press", "purifier", "canner", "generator", "salvager",
		"fuel_pump", "water_pump", "sawmill", "assembler", "workbench", "storage"]

var houses := StreetHouses.new()
var street := MainStreet.new()
var hall := Foundry.new()
var detail := StreetDetail.new()
var gardens := FrontGardens.new(detail)
var canopy := StreetCanopy.new()
var _pieces: BuildView
var _engine_sky: Sky
var _sky := Sky.new()
var _clouds := ShaderMaterial.new()
var _asphalt := ShaderMaterial.new()
var _road: MeshInstance3D
var _dry: Material
var _last := Vector3.ZERO


func setup(env: Environment, road: MeshInstance3D, view: BuildView, town: Dictionary,
		suburbs: Dictionary, rural: Dictionary, lamps: StreetView) -> void:
	_pieces = view
	_engine_sky = env.sky
	_road = road
	_dry = road.material_override
	# One tile for the sky and the road, fixed to this look. No generator,
	# physics, noise simulation or gameplay RNG is touched.
	var noise := FastNoiseLite.new()
	noise.seed = 428
	noise.frequency = 0.021
	noise.fractal_octaves = 5
	var tile := noise.get_seamless_image(256, 256, false, false, 0.18)
	tile.generate_mipmaps()
	var weather := ImageTexture.create_from_image(tile)
	_clouds.shader = SKY
	_clouds.set_shader_parameter("weather", weather)
	_sky.sky_material = _clouds
	_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_sky.radiance_size = Sky.RADIANCE_SIZE_128
	_asphalt.shader = ROAD
	_asphalt.set_shader_parameter("stone", load("res://assets/textures/asphalt_albedo.jpg"))
	_asphalt.set_shader_parameter("grain", load("res://assets/textures/asphalt_normal.jpg"))
	_asphalt.set_shader_parameter("weather", weather)
	env.tonemap_exposure = 1.18
	env.adjustment_contrast = 1.075
	env.adjustment_saturation = 1.02
	env.fog_sky_affect = 0.13
	env.fog_sun_scatter = 0.13
	env.glow_bloom = 0.015
	env.ssao_radius = 0.78
	env.ssao_intensity = 2.5
	for plan: Dictionary in [town, suburbs, rural]:
		houses.add_street(self, plan["houses"])
		var walls := {}
		for piece: Dictionary in plan.pieces:
			if piece.id == "town_wall":
				walls[TownPlan.piece_key(piece)] = true
		for house: Dictionary in plan.houses:
			gardens.index_house(house, walls)
	hall.setup(self)
	street.setup(self, town, lamps, detail)
	# These views have already been built from the loaded plans, including
	# any omitted lots. Don't roll a second map or assume their seed.
	for node in get_parent().get_children():
		if node is StreetView:
			canopy.add_trees(node)
		elif node is DowntownView:
			MarketRow.new().setup(self, node, detail)
		elif node is ParkView:
			MillYard.new().setup(self, node.plan, detail)
	for key: String in view.grid.pieces:
		_dress_piece(key)
	view.grid.piece_added.connect(_dress_piece)


func _dress_piece(key: String) -> void:
	var piece: Dictionary = _pieces.grid.pieces[key]
	var id: String = piece["id"]
	if id in ["town_wall", "window"]:
		houses.dress_piece(_pieces.body_for(key), _pieces.styles.get(key, "siding"), key)
		gardens.dress(_pieces.body_for(key), key, id == "window")
	elif id in MACHINES:
		hall.finish_machine(_pieces.body_for(key))


func quality(env: Environment, sun: DirectionalLight3D, q: String) -> void:
	var simple := q == "low"
	env.sky = _engine_sky if simple else _sky
	_road.material_override = _dry if simple else _asphalt
	sun.light_angular_distance = 1.05 if q == "high" else 0.0
	sun.directional_shadow_blend_splits = q == "high"
	hall.set_quality(q)
	street.set_quality(q)
	detail.quality(q)
	canopy.quality(q)


func season(id: String) -> void:
	houses.season(id)
	street.season(id)
	detail.season(id)
	canopy.season(id)


func light(env: Environment, sun: DirectionalLight3D, moon: DirectionalLight3D, arc: float, elev: float) -> void:
	# Sunrise over the foundry, sunset behind the player. Keep the existing
	# day length, lamp schedule, indoor falloff and darkness for stealth.
	sun.rotation_degrees = Vector3(-arc, 156.0, 0.0)
	moon.rotation_degrees = Vector3(180.0 - arc, 156.0, 0.0)
	var day := Atmosphere.sky_light(elev)
	var gold := 1.0 - smoothstep(6.0, 56.0, absf(elev))
	sun.light_color = Color("fff3db").lerp(Color("ffb26c"), gold)
	sun.light_energy = lerpf(1.64, 2.64, gold) * Atmosphere.sun_strength(elev)
	sun.light_volumetric_fog_energy = 0.49
	moon.light_color = Color("8fbce9")
	env.background_energy_multiplier = lerpf(0.069, 1.11, day)
	env.ambient_light_energy = lerpf(0.08, 0.76, day)
	env.fog_light_color = env.fog_light_color.lerp(Color("a6b6bb"), day * (1.0 - gold) * 0.42)
	# Updating the reflection cubemap for every clock tick is expensive. Only
	# refresh after a small movement. The directional shadows still move smoothly.
	var ray := sun.basis.z
	if ray.distance_squared_to(_last) > 0.000015:
		_clouds.set_shader_parameter("solar", ray)
		_clouds.set_shader_parameter("daylight", day)
		_clouds.set_shader_parameter("ember", gold * day)
		_last = ray
