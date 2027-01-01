class_name Foundry
extends RefCounted
## The hall marks the north end of Main Street. Leave all new metal above
## the breakable walls and both doorways, including the hanging crane.

const STEEL := Color("495858")
const IRON := Color("293439")
const RUST := Color("8c4630")
const BAND := Color("d2c7ab")
const SAFETY := Color("d89331")
const HOT := Color("ffb65e")
const MACHINE_FINISH := {
	"Painted Green-Grey Steel": [Color("577670"), 0.46, 0.31],
	"Worn Dark Green Steel": [Color("344a49"), 0.54, 0.43],
	"Bare Dark Steel": [Color("596468"), 0.72, 0.34],
	"Scuffed Steel": [Color("99a39e"), 0.78, 0.27],
	"Rust": [Color("8e4c30"), 0.17, 0.85],
	"Hazard Yellow": [Color("ffbb3b"), 0.21, 0.44],
}

var _coatings := {}
var _spill: Array[OmniLight3D] = []


func setup(parent: Node3D) -> void:
	var wall := TownPlan.factory_rect()
	var front := wall.end.y
	var back := wall.position.y
	var roof := TownView.FACTORY_TOP
	var frame := TownMesh.new()
	var light := TownMesh.new()
	var towers := TownMesh.new()
	# Two different heights are identifiable even in fog, looking back from the park.
	for i in 2:
		var base := Vector3(-11.2 + i * 3.8, roof, back + 3.6)
		var height := 15.2 if i == 0 else 11.8
		towers.pipe(base, 1.29, height, RUST, 0.64)
		for j in 3:
			var y := height - 1.28 - j * 1.93
			var radius := 1.32 * (1.0 - 0.36 * y / height)
			towers.pipe(base + Vector3.UP * y, radius, 0.83, BAND, 0.98)
		for y: float in [0.4, height * 0.40, height - 5.6, height - 0.16]:
			towers.pipe(base + Vector3.UP * y, 1.44 * (1 - 0.36 * y / height), 0.23, IRON)
		for s: float in [-0.24, 0.24]:
			towers.rod(base + Vector3(s, 0, 1.34), base + Vector3(s, height, 0.9), 0.055, STEEL)
		for j in int(height * 2.5):
			towers.box(base + Vector3(0, 0.4 * j, 1.34 - 0.44 * j * 0.4 / height), Vector3(0.53, 0.045, 0.045), STEEL)
	towers.finish(parent, "Kilns", TownMesh.paint(0.78), 300.0)
	for s: float in [-1.0, 1.0]:
		var end := front if s > 0 else back
		frame.box(Vector3(-1, roof, end), Vector3(wall.size.x + 1.0, 0.4, 0.96), STEEL)
		frame.box(Vector3(-1, 2.99, end), Vector3(wall.size.x + 0.4, 0.26, 0.33), IRON)
		for side: float in [-1.0, 1.0]:
			# Recessed ventilation bays over the masonry.
			for i in 3:
				var mid := Vector3(side * (5.25 + 3.38 * i), 4.46, end + 0.15 * s)
				frame.box(mid, Vector3(3.08, 1.85, 0.085), IRON)
				for j in 6:
					frame.box(mid + Vector3(0, -0.76 + 0.304 * j, 0.1 * s),
							Vector3(3.04, 0.084, 0.24), STEEL, Basis(Vector3.RIGHT, 0.36 * s))
		var top := Vector3(0, 3.26, end + s * 0.81)
		frame.box(top, Vector3(6.3, 0.18, 1.94), STEEL)
		frame.box(top + Vector3(0, 0, 0.96 * s), Vector3(6.36, 0.25, 0.09), SAFETY)
		for j in 16:
			frame.box(top + Vector3(-2.94 + 0.39 * j, 0, 1.01 * s), Vector3(0.14, 0.255, 0.022),
					IRON, Basis(Vector3.BACK, 0.37))
		for x: float in [-2.74, 2.74]:
			frame.rod(Vector3(x, 4.8, end), top + Vector3(x, 0, s * 0.73), 0.07, IRON)
		light.box(top + Vector3.DOWN * 0.114, Vector3(2.38, 0.065, 0.16), HOT)
		_lamp(parent, top + Vector3.DOWN * 0.36, 4.8)
	# Ceiling trusses, rails and suspended service lamps. No light per bulb.
	for j in 5:
		var z := back + 2.0 + j * 5.0
		for y: float in [4.86, 5.88]:
			frame.box(Vector3(-1, y, z), Vector3(wall.size.x, 0.145, 0.21), STEEL)
		for i in 20:
			var a := Vector3(wall.position.x + 1.5 * i, 5.88 if i % 2 else 4.86, z)
			frame.rod(a, a + Vector3(1.5, -1.02 if i % 2 else 1.02, 0), 0.1, IRON)
		for x: float in [-9.0, 0.0, 9.0]:
			var mount := Vector3(x, 4.51, z)
			frame.rod(mount, mount + Vector3.UP * 0.35, 0.068, IRON)
			frame.box(mount, Vector3(2.15, 0.19, 0.45), STEEL)
			if (j + int(x)) % 3 != 1:
				light.box(mount + Vector3.DOWN * 0.11, Vector3(1.96, 0.06, 0.31), HOT)
		if j == 1 or j == 3:
			_lamp(parent, Vector3(0.0, 4.02, z), 9.5)
	for x: float in [-13.8, -5.8, 5.8, 11.8]:
		var rail := Vector3(x, 4.64, wall.get_center().y)
		frame.box(rail, Vector3(0.26, 0.36, wall.size.y), IRON)
		frame.box(rail - Vector3.UP * 0.2, Vector3(0.42, 0.09, wall.size.y), RUST)
	var bridge := Vector3(0, 4.03, front - 8.0)
	frame.box(bridge, Vector3(12.46, 0.65, 0.61), SAFETY)
	for s: float in [-1.0, 1.0]:
		frame.box(bridge + Vector3.UP * s * 0.31, Vector3(12.47, 0.095, 0.73), RUST)
	frame.box(bridge + Vector3(3.8, -0.31, 0), Vector3(1.42, 0.56, 1.17), STEEL)
	# Raised enamel lettering visible from the end of the street.
	var sign := Vector3(0, 6.98, front - 0.34)
	frame.box(sign, Vector3(11.88, 1.62, 0.24), IRON)
	for s: float in [-1.0, 1.0]:
		frame.box(sign + Vector3.UP * s * 0.79, Vector3(12.06, 0.09, 0.37), RUST)
		frame.rod(sign + Vector3.RIGHT * s * 4.6, sign + Vector3(4.6 * s, -0.8, -1.6), 0.128, STEEL)
	frame.finish(parent, "HallSteel", TownMesh.paint(0.5, 0.32), 182.0)
	var bulb := TownMesh.paint(0.36)
	bulb.emission_enabled = true
	bulb.emission = HOT
	bulb.emission_energy_multiplier = 4.6
	light.finish(parent, "WorkLamps", bulb, 155.0)
	var letters := MeshInstance3D.new()
	var type := TextMesh.new()
	type.text = "F O U N D R Y"
	type.font_size = 90
	type.pixel_size = 0.017
	type.depth = 0.09
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = BAND
	enamel.emission_enabled = true
	enamel.emission = HOT
	enamel.emission_energy_multiplier = 0.68
	letters.mesh = type
	letters.position = sign + Vector3.BACK * 0.19
	letters.material_override = enamel
	letters.visibility_range_end = 180.0
	parent.add_child(letters)


func _lamp(parent: Node3D, at: Vector3, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_color = HOT
	lamp.light_energy = 1.65 if reach > 5.0 else 1.16
	lamp.light_volumetric_fog_energy = 0.42
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 25.0
	lamp.distance_fade_length = 20.0
	parent.add_child(lamp)
	_spill.append(lamp)


func set_quality(q: String) -> void:
	for lamp in _spill:
		lamp.visible = q != "low"


## Preserve the port colours, direction arrows and per-machine live status
## lamps. Only the named steel finishes in the kit get a new material.
func finish_machine(body: Node3D) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.name == "Lamp":
			var indicator := part.material_override as StandardMaterial3D
			if indicator != null:
				indicator.emission_energy_multiplier = 4.3
			continue
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as StandardMaterial3D
			if original == null or not MACHINE_FINISH.has(original.resource_name):
				continue
			var id := original.resource_name
			if not _coatings.has(id):
				var spec: Array = MACHINE_FINISH[id]
				var mat := original.duplicate() as StandardMaterial3D
				mat.albedo_color = spec[0]
				mat.metallic = spec[1]
				mat.roughness = spec[2]
				mat.normal_enabled = true
				mat.normal_texture = load("res://assets/textures/gun_metal_normal.jpg")
				mat.normal_scale = 0.28
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3.ONE * 1.6
				_coatings[id] = mat
			part.set_surface_override_material(i, _coatings[id])
