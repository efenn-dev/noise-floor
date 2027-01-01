class_name ResidentDetails
extends RefCounted
## Bind-space portraits and salvaged work clothes. Only the two nearest detail
## surfaces follow the rig. No skin, extra animation tracks or collision shapes.
const EYES := {
	"default": Vector3(0, 1.650, 0.1574), "heavy": Vector3(0, 1.669, 0.1596),
	"short": Vector3(0, 1.499, 0.1487), "slim": Vector3(0, 1.7065, 0.1605),
	"woman": Vector3(0, 1.575, 0.1483),
}
# Front of the work shirts at 55 mm intervals down from each clavicle.
const PROFILES := {
	"default": [0.078, 0.109, 0.138, 0.161, 0.163, 0.159, 0.156],
	"heavy": [0.095, 0.126, 0.158, 0.179, 0.184, 0.182, 0.183],
	"short": [0.082, 0.107, 0.139, 0.155, 0.155, 0.15, 0.149],
	"slim": [0.072, 0.099, 0.132, 0.151, 0.155, 0.153, 0.15],
	"woman": [0.08, 0.117, 0.147, 0.18, 0.182, 0.165, 0.162],
}
const DARK := Color("2e3333")
const LEATHER := Color("704329")
const CANVAS := Color("c2ab7f")
const BRASS := Color("b6975d")
const RUST := Color("903f2d")
const DENIM := Color("364b55")
static var _cache := {}


static func dress(model: Node3D, variant: String, dim: float) -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	for bone: String in ["Head", "Chest"]:
		var attachment := BoneAttachment3D.new()
		attachment.name = "Portrait" if bone == "Head" else "Workwear"
		skeleton.add_child(attachment)
		attachment.bone_name = bone
		var key := variant + bone
		var item: MeshInstance3D
		if not _cache.has(key):
			var mesh := TownMesh.new()
			if bone == "Head":
				_face(mesh, variant)
			else:
				_clothes(mesh, variant)
			var mat := TownMesh.paint(0.88)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			item = mesh.finish(attachment, "Details", mat)
			item.mesh.surface_set_material(0, mat)
			item.material_override = null
			_cache[key] = item.mesh
		else:
			item = MeshInstance3D.new()
			item.name = "Details"
			item.mesh = _cache[key]
			attachment.add_child(item)
		item.transform = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse()
		item.visibility_range_end = 12.0 if bone == "Head" else 26.0
		item.visibility_range_end_margin = 1.0
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if dim > 0.0 and bone == "Chest":
			var shade := key + str(dim)
			if not _cache.has(shade):
				var mat := item.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
				mat.albedo_color = Color.WHITE.darkened(dim)
				_cache[shade] = mat
			item.material_override = _cache[shade]


static func _face(m: TownMesh, variant: String) -> void:
	var eye: Vector3 = EYES[variant]
	var n := EYES.keys().find(variant)
	# A ragged curved opening follows the lip line and tapers at the corners.
	var gap := [0.016, 0.021, 0.012, 0.024, 0.019]
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for i in 11:
		var t := (i - 5) / 5.0
		var x := t * 0.033
		var y := -0.062 - 0.017 * t * t - (0.005 if n % 2 else -0.005) * t
		var z := 0.009 - 0.021 * t * t
		var point := eye + Vector3(x, y, z)
		top.append(point)
		bottom.append(point + Vector3(0.002, -float(gap[n]) * (1.09 - t * t), -0.003))
		if i == 0:
			continue
		var a := top[i - 1]
		var b := top[i]
		var c := bottom[i]
		var d := bottom[i - 1]
		m.face(d, c, b, a, Color("23161a"))
		m.face(a, b, b + Vector3(0, 0.004, -0.003), a + Vector3(0, 0.004, -0.003), Color("513334"))
		m.face(d, c, c + Vector3(0, -0.005, -0.004), d + Vector3(0, -0.005, -0.004), Color("593635"))
		if i in [1, 10] or (i + 2 * n) % 5 == 0:
			continue
		var drop := Vector3(0, -0.004 - 0.001 * ((i + n) % 4), 0)
		var lift := Vector3(0, 0, 0.001)
		m.face(a + drop + lift, b.lerp(a, 0.14) + drop + lift, b + lift, a + lift, Color("ad9e78"))
		if (i + n) % 3 == 0:
			m.face(d + lift, c + lift, c.lerp(d, 0.2) - drop * 0.57 + lift, d - drop * 0.52 + lift, Color("897b5e"))
	for side: int in [-1, 1]:
		var socket := eye + Vector3(0.033 * side, 0, 0)
		var tilt := 0.003 * side * (1 if n % 2 else -1)
		var outer := socket + Vector3(0.023 * side, 0.012 + tilt, -0.003)
		var inner := socket + Vector3(-0.019 * side, 0.004 - tilt, 0.003)
		m.face(inner, outer, outer + Vector3(0, 0.01, -0.007), inner + Vector3(0, 0.011, -0.008),
				Color("43442c"))
		m.face(inner, outer, outer - Vector3(0, 0.004, 0.001), inner - Vector3(0, 0.003, 0.001), Color("26221e"))
		var lid := socket + Vector3(0, -0.009, 0.001)
		m.face(lid - Vector3(0.015, 0, 0.001), lid + Vector3(0.015, 0, -0.001),
				lid + Vector3(0.011, -0.008, -0.009), lid + Vector3(-0.013, -0.006, -0.009), Color("43312a"))
		if variant == "slim":
			var rim := socket + Vector3(0, tilt, 0.011)
			m.ring(rim, 0.026, 0.003, Color("67503a"), 12)
			m.rod(rim + Vector3(0.025 * side, 0, 0), eye + Vector3(0.077 * side, 0, -0.086), 0.0035, DARK)
	if variant == "slim":
		m.rod(eye + Vector3(-0.01, 0, 0.011), eye + Vector3(0.01, 0, 0.011), 0.0035, BRASS)


static func _front(variant: String, x: float, row: int, rise := 0.0) -> Vector3:
	var depth := float(PROFILES[variant][row]) - maxf(0, absf(x) - 0.075) * 0.26
	return Vector3(x, EYES[variant].y - 0.16 - row * 0.055, depth + 0.007 + rise)


static func _band(m: TownMesh, variant: String, start: float, end: float, width: float,
		tint: Color, offset := 0.0) -> void:
	# Fold over the shoulder and tuck the ends into the shirt. The lanyard
	# stops where it meets the pass and the apron straps stop at the rivets.
	var l := _front(variant, start - width, 0, offset)
	var r := _front(variant, start + width, 0, offset)
	var curve := Vector3(0, 0.037, -0.047)
	var back := Vector3(0, 0.01, -0.121)
	m.face(l, r, r + curve, l + curve, tint)
	m.face(l + curve, r + curve, r + back, l + back, tint)
	var rows := 3 if variant == "default" else 5 if variant == "woman" else 6
	for i in rows:
		var a := lerpf(start, end, i / 6.0)
		var b := lerpf(start, end, (i + 1) / 6.0)
		m.face(_front(variant, a - width, i, offset), _front(variant, a + width, i, offset),
				_front(variant, b + width, i + 1, offset), _front(variant, b - width, i + 1, offset), tint)
	if rows == 6:
		var foot := Vector3(0, -0.042, -0.064)
		l = _front(variant, end - width, 6, offset)
		r = _front(variant, end + width, 6, offset)
		m.face(l, r, r + foot, l + foot, tint)


static func _clothes(m: TownMesh, v: String) -> void:
	match v:
		"default": # Tool apron and wax pencil
			for side in [-1, 1]:
				_band(m, v, side * 0.082, side * 0.065, 0.015, LEATHER)
				m.mark(_front(v, side * 0.074, 3, 0.006), 0.016, 0.018, BRASS)
			for i in range(3, 6):
				m.face(_front(v, -0.104, i, 0.002), _front(v, 0.104, i, 0.002),
						_front(v, 0.104, i + 1, 0.002), _front(v, -0.104, i + 1, 0.002), DENIM)
			for side in [-1, 1]:
				var a := _front(v, side * 0.104, 3, 0.002)
				var b := _front(v, side * 0.104, 6, 0.002)
				var turn := Vector3(0.026 * side, 0, -0.068)
				m.face(a, b, b + turn, a + turn, DENIM)
			var pocket := _front(v, 0.017, 5, 0.006)
			m.box(pocket, Vector3(0.112, 0.081, 0.012), Color("49616a"))
			m.mark(pocket + Vector3(0, 0.03, 0.007), 0.107, 0.004, CANVAS)
			m.rod(pocket + Vector3(0.031, 0.041, 0.002), pocket + Vector3(0.026, 0.092, 0.002), 0.009, BRASS)
		"heavy": # Road crew, silver safety tape and a clipped radio
			for side in [-1, 1]:
				_band(m, v, side * 0.102, side * 0.084, 0.032, Color("bf742d"))
				_band(m, v, side * 0.102, side * 0.084, 0.016, Color("c0bea4"), 0.002)
			var radio := _front(v, -0.082, 4, 0.017)
			m.box(radio, Vector3(0.073, 0.12, 0.037), DARK)
			m.rod(radio + Vector3(-0.022, 0.055, 0), radio + Vector3(-0.032, 0.146, -0.014), 0.008, DARK)
			m.mark(radio + Vector3(0, 0.034, 0.019), 0.05, 0.02, Color("768572"))
			for j in 5:
				m.mark(radio + Vector3(0, 0.005 - j * 0.009, 0.019), 0.05, 0.004, Color("141d1f"))
		"short": # Canvas messenger strap and a worn buckle
			_band(m, v, 0.113, -0.105, 0.032, LEATHER)
			_band(m, v, 0.113, -0.105, 0.022, CANVAS, 0.002)
			var latch := _front(v, -0.033, 4, 0.009)
			m.box(latch, Vector3(0.075, 0.046, 0.014), BRASS, Basis(Vector3.BACK, -0.56))
			m.mark(latch + Vector3(0, 0, 0.008), 0.058, 0.027, LEATHER, -0.56)
		"slim": # Grocery clerk, braces and a name patch
			for side in [-1, 1]:
				_band(m, v, side * 0.087, side * 0.122, 0.018, RUST)
				_band(m, v, side * 0.087, side * 0.122, 0.003, CANVAS, 0.001)
			var patch := _front(v, 0.049, 4, 0.004)
			m.mark(patch, 0.08, 0.036, CANVAS)
			m.mark(patch + Vector3(0, 0.012, 0.001), 0.078, 0.008, RUST)
			m.mark(patch + Vector3(-0.007, -0.004, 0.001), 0.049, 0.004, DARK)
		"woman": # Clinic lanyard, crooked photo ID and pass stripe
			for side in [-1, 1]:
				_band(m, v, side * 0.065, -side * 0.027, 0.008, Color("287370"))
			var card := _front(v, 0.0, 5, 0.017)
			m.box(card + Vector3(0, 0.041, -0.01), Vector3(0.022, 0.032, 0.026), DARK)
			m.box(card, Vector3(0.089, 0.104, 0.008), DENIM, Basis(Vector3.BACK, 0.1))
			m.mark(card + Vector3(0, 0, 0.005), 0.078, 0.092, Color("c7c3aa"), 0.1)
			m.mark(card + Vector3(-0.015, 0.007, 0.006), 0.03, 0.04, Color("726557"), 0.1)
			m.mark(card + Vector3(0, -0.031, 0.006), 0.077, 0.015, Color("287370"), 0.1)
			for j in 3:
				m.mark(card + Vector3(0.017, 0.021 - j * 0.01, 0.006), 0.024, 0.004, DARK, 0.1)
