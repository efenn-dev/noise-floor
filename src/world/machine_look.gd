class_name MachineLook
extends RefCounted
## The finish on machines, belts and furniture-like pieces (Emmitt: "our building items/machines could do with an
## overhaul"): their models are made of a few shared paints (tools/art/kit.py PALETTE), and each paint gets a photo of
## worn metal or wood laid under its own colour here, so every piece has scratches, rust specks and grain without being
## remodelled. One shared material per paint. Pictures: tools/art/make_machine_textures.py.

const FINISHES := {  # finish -> its photo, the bumps that go with it, and the photo's average brightness (0-1)
	"paint": ["worn_paint", "car_paint", 0.79],
	"steel": ["worn_steel", "gun_metal", 0.66],
	"wood": ["worn_wood", "gun_wood", 0.72],
}
## A paint's name in the models -> [finish, how many metres one copy of the photo covers, metallic].
const PAINTS := {
	"Painted Green-Grey Steel": ["paint", 1.1, 0.2],
	"Worn Dark Green Steel": ["paint", 1.1, 0.2],
	"Bare Dark Steel": ["steel", 0.6, 0.55],
	"Scuffed Steel": ["steel", 0.5, 0.6],
	"Sheet Metal": ["steel", 0.8, 0.55],
	"Engine Grey": ["steel", 0.5, 0.45],
	"Hazard Yellow": ["paint", 0.7, 0.1],
	"Hazard Black": ["paint", 0.7, 0.1],
	"OUTPUT_ORANGE": ["paint", 0.7, 0.1],
	"INPUT_BLUE": ["paint", 0.7, 0.1],
	"Fuel Tank Red": ["paint", 0.7, 0.15],
	"Mains Blue": ["paint", 0.7, 0.2],
	"Rust": ["paint", 0.5, 0.1],
	"Cart Red Paint": ["paint", 0.7, 0.15],
	"Rail Tread": ["steel", 0.4, 0.7],
	"Rail Iron": ["paint", 0.5, 0.2],
	"Weathered Wood": ["wood", 0.7, 0.0],
	"Crate Wood": ["wood", 0.8, 0.0],
	"Prop Wood": ["wood", 0.8, 0.0],
	"Board Wood": ["wood", 0.8, 0.0],
}
const DEPTH := 0.8  # a shade darker than the flat paint was: old machines, not new ones
const STEEL := Color(0.437, 0.506, 0.485)  # the green-grey most machines wear (kit.py "body"), for parts made in code
const LIP := Color(0.537, 0.557, 0.557)    # and its scuffed steel ("bare_edge")

static var _made: Dictionary = {}


## Lays the finish under every paint `model` uses.
static func dress(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(s) as StandardMaterial3D
			if source != null and PAINTS.has(source.resource_name):
				mesh.set_surface_override_material(s, paint(source.resource_name, source.albedo_color, source.roughness))


static func paint(name: String, color: Color, roughness: float = 0.72) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [name, color.to_html(), roughness]
	if not _made.has(key):
		var p: Array = PAINTS[name]
		var finish: Array = FINISHES[p[0]]
		var mat := StandardMaterial3D.new()
		mat.resource_name = name
		var k: float = DEPTH / finish[2]  # the photo averages the paint's own colour
		mat.albedo_color = Color(color.r * k, color.g * k, color.b * k)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # as the models come: stripes and arrows are single faces
		mat.albedo_texture = load("res://assets/textures/%s_albedo.jpg" % finish[0])
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/%s_normal.jpg" % finish[1])
		mat.normal_scale = 0.7
		mat.metallic = p[2]
		mat.roughness = roughness
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE / float(p[1])
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_made[key] = mat
	return _made[key]


## Drop the shared materials (at exit, so Godot doesn't report them as still in use).
static func clear_cache() -> void:
	_made.clear()
