class_name ImpactFx
extends RefCounted
## V3 (Sprint 4): a one-shot puff where something was struck. "blood" (dark red droplets that fall) on a
## zombie, "dust" (a slow grey cloud) on walls, ground and anything else. CPU particles, so they also run
## in the Compatibility renderer and headless; each frees itself when done.
## V7: blood stains (Decal nodes with tools/art/make_blood_splat.py's splat) on the ground under a hit and
## spreading under a body; they fade after a while and only MAX_STAINS exist at once (oldest go first).
## Decals need Forward+ or Mobile; the Compatibility renderer (cloud screenshots) doesn't draw them.
## V32: with Settings.blood off, a blood puff becomes a dust puff and no stains are made (one gate for every
## caller: guns, melee, thrown things, bodies).

const KINDS := {
	"grit": {"amount": 14, "lifetime": 0.56, "speed": Vector2(0.8, 2.5), "gravity": -6.0, "spread": 62.0,
			"size": Vector2(0.04, 0.11), "color": Color(0.42, 0.33, 0.23, 0.8)},
	"blood": {"amount": 24, "lifetime": 0.55, "speed": Vector2(1.6, 3.6), "gravity": -9.8, "spread": 38.0,
			"size": Vector2(0.05, 0.11), "color": Color(0.32, 0.02, 0.02)},
	"blood_head": {"amount": 40, "lifetime": 0.7, "speed": Vector2(2.2, 5.0), "gravity": -9.8, "spread": 60.0,
			"size": Vector2(0.06, 0.14), "color": Color(0.36, 0.02, 0.02)},
	"glass": {"amount": 34, "lifetime": 0.9, "speed": Vector2(1.2, 3.6), "gravity": -9.8, "spread": 75.0,
			"size": Vector2(0.02, 0.05), "color": Color(0.82, 0.92, 0.97, 0.9)},
	"wood": {"amount": 18, "lifetime": 0.8, "speed": Vector2(1.0, 3.0), "gravity": -9.8, "spread": 60.0,
			"size": Vector2(0.03, 0.074), "color": Color(0.79, 0.55, 0.29)},
	"spark": {"amount": 22, "lifetime": 0.36, "speed": Vector2(2.4, 5.5), "gravity": -9.8, "spread": 55.0,
			"size": Vector2(0.026, 0.06), "color": Color(1.0, 0.72, 0.28)},
	"sweet": {"amount": 34, "lifetime": 0.5, "speed": Vector2(2.6, 6.0), "gravity": -6.0, "spread": 70.0,
			"size": Vector2(0.03, 0.08), "color": Color(1.0, 0.92, 0.45)},
	"dust": {"amount": 12, "lifetime": 0.9, "speed": Vector2(0.4, 1.4), "gravity": -0.6, "spread": 55.0,
			"size": Vector2(0.1, 0.26), "color": Color(0.55, 0.52, 0.47, 0.75)},
}

static var _meshes: Dictionary = {}
const MAX_SCARS := 48
const SCAR_TIME := 12.0

const SPLAT := preload("res://assets/textures/blood_splat.png")
const MAX_STAINS := 48
const STAIN_LIFE := 180.0  # seconds before a stain starts to fade
const STAIN_FADE := 12.0
static var _stains: Array = []  # oldest first


## A basis whose +Y is `up` (a Decal projects along its local -Y, so +Y points out of the surface).
static func basis_facing(up: Vector3) -> Basis:
	var n := up.normalized() if up.length() > 0.1 else Vector3.UP
	var ref := Vector3.FORWARD if absf(n.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(n).normalized()
	return Basis(x, n, x.cross(n))


## A blood stain on the surface at `pos` (`normal` points out of it), size_m across. With grow_s > 0 it
## spreads from a quarter of that size over grow_s seconds (a pool under a body). Fades after `life` s.
static func stain(parent: Node, pos: Vector3, normal: Vector3, size_m: float, life: float = STAIN_LIFE, grow_s: float = 0.0) -> Decal:
	if not Settings.blood:
		return null
	_stains = _stains.filter(func(d: Variant) -> bool: return is_instance_valid(d))
	var d := Decal.new()
	d.name = "BloodStain"
	d.top_level = true
	d.texture_albedo = SPLAT
	d.upper_fade = 0.25
	d.lower_fade = 0.25
	d.cull_mask = 1  # the world, not the first-person weapons
	var b := basis_facing(normal)
	d.transform = Transform3D(b.rotated(b.y, randf() * TAU), pos)
	d.size = Vector3(size_m, 0.5, size_m) * (0.25 if grow_s > 0.0 else 1.0)
	d.size.y = 0.5
	parent.add_child(d)
	if d.is_inside_tree():
		var tw := d.create_tween()
		if grow_s > 0.0:
			tw.tween_property(d, "size", Vector3(size_m, 0.5, size_m), grow_s).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_interval(maxf(0.0, life - STAIN_FADE - grow_s))
		tw.tween_property(d, "modulate:a", 0.0, STAIN_FADE)
		tw.tween_callback(d.queue_free)
	_stains.append(d)
	while _stains.size() > MAX_STAINS:
		var old: Variant = _stains.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	return d


static func stain_count() -> int:
	_stains = _stains.filter(func(d: Variant) -> bool: return is_instance_valid(d) and not (d as Node).is_queued_for_deletion())
	return _stains.size()


## V32: the kind actually shown: blood turns to dust when blood is off in the settings.
static func shown_kind(kind: String) -> String:
	return "dust" if kind.begins_with("blood") and not Settings.blood else kind


## V32: removes every blood stain at once (the setting was just turned off).
static func clear_stains() -> void:
	for d: Variant in _stains:
		if is_instance_valid(d):
			(d as Node).queue_free()
	_stains.clear()


static func spawn(parent: Node, pos: Vector3, normal: Vector3, kind: String) -> CPUParticles3D:
	kind = shown_kind(kind)
	var k: Dictionary = KINDS.get(kind, KINDS["dust"])
	var p := CPUParticles3D.new()
	p.name = "Impact_" + kind
	# The emitter may advance on tree entry. Anchor the entire burst before that
	# first frame, even under a moving camera or a translated scene root.
	p.emitting = false
	p.top_level = true
	p.local_coords = true
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = k["amount"]
	p.lifetime = k["lifetime"]
	p.direction = normal if normal.length() > 0.1 else Vector3.UP
	p.position = pos + p.direction * 0.03
	p.spread = k["spread"]
	p.initial_velocity_min = k["speed"].x
	p.initial_velocity_max = k["speed"].y
	p.gravity = Vector3(0.0, k["gravity"], 0.0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = k["size"].x
	p.scale_amount_max = k["size"].y
	var fade := Gradient.new()
	fade.set_color(0, k["color"])
	fade.set_color(1, Color(k["color"], 0.0))
	p.color_ramp = fade
	p.mesh = _mesh(kind)
	if kind in ["glass", "wood", "spark"]:
		p.particle_flag_align_y = true
		p.angular_velocity_min = -620
		p.angular_velocity_max = 620
		p.angle_min = -180
		p.angle_max = 180
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.emitting = true
	return p


static func _mesh(kind: String) -> Mesh:
	if not _meshes.has(kind):
		if kind in ["glass", "wood", "spark"]:
			var chip: PrimitiveMesh = PrismMesh.new() if kind == "glass" else BoxMesh.new()
			if kind == "glass":
				(chip as PrismMesh).size = Vector3(0.68, 1.65, 0.12)
			else:
				(chip as BoxMesh).size = Vector3(0.28, 2.6, 0.28) if kind == "spark" else Vector3(0.27, 1.58, 0.17)
			var finish := StandardMaterial3D.new()
			finish.vertex_color_use_as_albedo = true
			finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			finish.roughness = 0.14 if kind == "glass" else 0.67
			if kind == "spark":
				finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				finish.albedo_color = Color(3.4, 1.65, 0.5)
				finish.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			chip.material = finish
			_meshes[kind] = chip
			return chip
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var mat := StandardMaterial3D.new()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true  # without it every particle is a full 1 m quad
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = _soft_dot()  # round and soft-edged, not a square
		q.material = mat
		_meshes[kind] = q
	return _meshes[kind]


## Two irregular rings share a mesh per surface. No projection onto an object behind the hit.
static func scar(parent: Node, event: Dictionary) -> MeshInstance3D:
	var kind: String = event.fx
	var key := "scar_" + kind
	if not _meshes.has(key):
		var rim := Color("bcbaba") if kind == "spark" else (Color("d29a5e") if kind == "wood" else Color("b8b09f"))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 11:
			var a := float(i) * TAU / 11.0
			var b := float(i + 1) * TAU / 11.0
			for layer in 2:
				var scale := 1.0 if layer == 0 else 0.64
				var ra := (0.052 + 0.009 * sin(i * 7.2)) * scale
				var rb := (0.052 + 0.009 * sin(((i + 1) % 11) * 7.2)) * scale
				st.set_color(rim if layer == 0 else Color("201e19"))
				for pt: Vector3 in [Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * ra, Vector3(cos(b), 0, sin(b)) * rb]:
					st.set_normal(Vector3.UP)
					st.add_vertex(pt + Vector3.UP * layer * 0.001)
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.roughness = 0.92
		st.set_material(paint)
		_meshes[key] = st.commit()
	var mark := MeshInstance3D.new()
	mark.name = "RoundStrike"
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.mesh = _meshes[key]
	mark.top_level = true
	parent.add_child(mark)
	var basis := basis_facing(event.normal)
	mark.global_transform = Transform3D(basis, event.pos + basis.y * 0.006)
	if kind == "wood":
		mark.scale = Vector3(0.65, 1, 1.65)
	if event.base == "shotgun":
		mark.scale *= 0.56
	mark.set_meta("key", event.get("piece", ""))
	mark.set_meta("time", SCAR_TIME)
	return mark


## A white dot fading to clear at its edge.
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


static func clear_cache() -> void:
	_meshes.clear()
	_stains.clear()
