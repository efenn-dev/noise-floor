class_name WeaponFinish
extends RefCounted
## Original cosmetic fittings in the held model's coordinate system. One shared
## surface per dressed model. The rifle has a separate flat drape when laid on its side.
const BRASS := Color("d6a45b")
const STEEL := Color("727f81")
const BLACK := Color("242c2e")
const ENAMEL := Color("db5e29")
const BONE := Color("eadcae")
const HIDE := Color("794127")
const WEBBING := Color("baa17e")
const BINDING := Color("e0c79d")
const HARDWARE := Color("282629")
const WOODLAND := [Color("4c392c"), Color("8c694a"), Color("352e24"), Color("af9267"), Color("645039")]
static var _meshes := {}


static func dress(root: Node3D, id: String, dropped := false) -> void:
	if id == "pistol":
		return  # The original dark slide, sights and grip are part of the GLB.
	var rifle := id in ["hunting_rifle", "sks"]
	var key := id + ("_flat" if dropped and rifle else "")
	if rifle:
		# Texturing and sight fade setup both finish before the model enters the tree.
		root.ready.connect(_warm_wood.bind(root), CONNECT_ONE_SHOT)
	if _meshes.has(key):
		var instance := MeshInstance3D.new()
		instance.name = "Fittings"
		instance.mesh = _meshes[key]
		root.add_child(instance)
		return
	var m := TownMesh.new()
	match id:
		"hunting_rifle", "sks":
			_rifle(m, dropped)
		"shotgun":
			_shotgun(m)
		"crossbow":
			_crossbow(m)
		_:
			return
	var mat := TownMesh.paint(0.54, 0.18)
	mat.resource_name = "Workshop"
	var part := m.finish(root, "Fittings", mat)
	# As with the GLB, allow Shooter's per-instance sight fade to replace this surface.
	part.mesh.surface_set_material(0, mat)
	part.material_override = null
	_meshes[key] = part.mesh


static func _warm_wood(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			if source == null or source.resource_name != "Gun Wood":
				continue
			var mat := mi.get_surface_override_material(i) as StandardMaterial3D
			if not mat:
				continue
			# The held rifle already has private copies that Shooter animates.
			# A dropped rifle shares a stock material with the other pickups.
			if mat.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED:
				mat = mat.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(i, mat)
			mat.resource_name = source.resource_name
			# Follow the stock's continuous grain around the curved sides and top.
			mat.uv1_triplanar = false
			mat.uv1_scale = Vector3.ONE
			mat.albedo_color = Color(1.21, 1.18, 1.09)
			mat.normal_scale = 0.28
			mat.roughness = 0.43
			return


static func _rifle(m: TownMesh, flat: bool) -> void:
	# Sight supports and paint stay at their previous locations.
	m.box(Vector3(-0.0181, 0.051, -0.0858), Vector3(0.019, 0.013, 0.025), BLACK)
	m.box(Vector3(-0.0181, 0.048, -0.496), Vector3(0.008, 0.008, 0.016), BLACK)
	m.box(Vector3(-0.0071, 0.042, 0.148), Vector3(0.008, 0.041, 0.015), BLACK)
	for side: int in [-1, 1]:
		var stud := Vector3(-0.0181 + side * 0.0201, 0.006, -0.041)
		m.box(stud, Vector3(0.0016, 0.007, 0.007), STEEL, Basis(Vector3.RIGHT, PI / 4))
		m.box(stud + Vector3(side * 0.0009, 0, 0), Vector3(0.0006, 0.0012, 0.006), BLACK)
		m.mark(Vector3(-0.0181 + side * 0.006, 0.063, -0.0745), 0.002, 0.0035, BONE)
	m.mark(Vector3(-0.0181, 0.059, -0.4885), 0.003, 0.006, ENAMEL)
	_sling(m, flat)


## Flat khaki tape, a thicker patterned shoulder panel and dark open-frame
## sliders. This is a fixed ribbon in two poses, with no per-frame work.
static func _sling(m: TownMesh, flat: bool) -> void:
	var front := Vector3(-0.0181, -0.038, -0.26475)
	var rear := Vector3(-0.0181, -0.094, 0.41525)
	var p := Vector3(0.12, -0.394, -0.23)
	var q := Vector3(-0.19, -0.315, 0.38)
	var previous := PackedVector3Array()
	for i in 49:
		var t := i / 48.0
		var at := front.bezier_interpolate(p, q, rear, t)
		var along := front.bezier_derivative(p, q, rear, t)
		if flat:
			at.x = front.x
			along.x = 0.0
		along = along.normalized()
		var axis := Vector3.RIGHT.rotated(along, sin(t * PI) * (1.45 if flat else 1.15))
		var up := along.cross(axis).normalized()
		var across := up.cross(along)
		var pad := smoothstep(0.23, 0.32, t) * (1.0 - smoothstep(0.64, 0.73, t))
		var width := 0.009 + 0.005 * smoothstep(0, 0.09, minf(t, 1 - t)) + 0.016 * pad
		var u := across * width
		var v := up * (0.0016 + pad * 0.004)
		var corners := PackedVector3Array([at - u - v, at + u - v, at + u + v, at - u + v])
		if i:
			for j in 4:
				var k := (j + 1) % 4
				var a := previous[j]
				var b := previous[k]
				var c := corners[k]
				var d := corners[j]
				if j % 2:
					m.face(a, b, c, d, BINDING if pad > 0.1 else Color("80664f"))
				elif pad > 0.54:
					_panel(m, a, b, c, d, i, j == (0 if flat else 2))
				else:
					m.face(a, b, c, d, WEBBING.darkened(0.035 * (i % 2)))
					var lift := (b - a).cross(d - a).normalized() * 0.00045
					var thread := (b - a).normalized() * 0.00065
					for seam in [0.075, 0.925]:
						var start := a.lerp(b, seam) + lift
						var end := start.lerp(d.lerp(c, seam) + lift, 0.66)
						m.face(start - thread, start + thread, end + thread, end - thread, BINDING)
		if i in [6, 10, 36, 43]:
			_slider(m, at, width, Basis(across, up, along))
		previous = corners


static func _panel(m: TownMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, row: int, print_side: bool) -> void:
	# Irregular, overlapping bands inspired by woodland fabric. The reverse
	# is a subdued ribbed lining with the same contrasting binding.
	m.face(a, a.lerp(b, 0.09), d.lerp(c, 0.09), d, BINDING)
	m.face(a.lerp(b, 0.91), b, c, d.lerp(c, 0.91), BINDING)
	var left := a.lerp(b, 0.09)
	var right := d.lerp(c, 0.09)
	if not print_side:
		m.face(left, a.lerp(b, 0.91), d.lerp(c, 0.91), right, HARDWARE.lightened(0.09 * (row % 2)))
		return
	for j in range(1, 11):
		var t := 0.09 + j * 0.082
		var wave := 0.033 * sin(PI * j / 10.0)
		var across := a.lerp(b, t + wave * sin(0.9 * j + (row - 1) * 1.7))
		var down := d.lerp(c, t + wave * sin(0.9 * j + row * 1.7))
		var patch := floori(row + sin(j * 0.92 + row * 0.63) * 2.5 + cos(j * 1.85 - row * 0.75))
		var ink: Color = WOODLAND[posmod(patch + (j >> 1), WOODLAND.size())]
		m.face(left, across, down, right, ink)
		left = across
		right = down


static func _slider(m: TownMesh, at: Vector3, width: float, axes: Basis) -> void:
	for sign_value in [-1, 1]:
		m.box(at + axes.x * (width + 0.002) * sign_value, Vector3(0.004, 0.008, 0.025), HARDWARE, axes)
		m.box(at + axes.z * 0.0105 * sign_value, Vector3(width * 2.0, 0.008, 0.004), HARDWARE, axes)
	m.box(at, Vector3(width * 2.0, 0.006, 0.003), Color("49443e"), axes)


static func _shotgun(m: TownMesh) -> void:
	# Leather side caddy with three staggered red hulls and one empty loop.
	m.box(Vector3(-0.034, 0.034, 0.086), Vector3(0.007, 0.056, 0.126), HIDE)
	for j in 4:
		var z := 0.044 + j * 0.028
		if j != 2:
			var y := 0.006 + (j % 2) * 0.007
			m.pipe(Vector3(-0.046, y, z), 0.010, 0.052, Color("ab3322"))
			m.pipe(Vector3(-0.046, y + 0.052, z), 0.0107, 0.009, BRASS)
			var cap := Vector3(-0.046, y + 0.061, z)
			for k in 16:
				var a := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 16)
				var b := Vector3.RIGHT.rotated(Vector3.UP, (k + 1) * TAU / 16)
				m.face(cap + a * 0.002, cap + a * 0.0107, cap + b * 0.0107, cap + b * 0.002, BRASS)
			m.box(cap, Vector3(0.004, 0.0005, 0.004), STEEL)
		m.pipe(Vector3(-0.046, 0.022, z), 0.012, 0.022, Color("43342b"))
	for side: int in [-1, 1]:
		m.box(Vector3(side * 0.022, 0.0756, 0.105), Vector3(0.002, 0.001, 0.172), STEEL)
		m.mark(Vector3(side * 0.006, 0.08, 0.1888), 0.002, 0.004, BRASS)
	m.box(Vector3(0, 0.070, -0.5635), Vector3(0.005, 0.005, 0.006), ENAMEL)


static func _crossbow(m: TownMesh) -> void:
	# Laminated limb faces, waxed bindings, matching bolt vanes.
	m.box(Vector3(0, 0.053, 0.145), Vector3(0.031, 0.014, 0.025), BLACK)
	m.box(Vector3(0, 0.054, -0.418), Vector3(0.009, 0.012, 0.022), BLACK)
	m.box(Vector3(0, 0.006, -0.035), Vector3(0.046, 0.056, 0.052), BLACK)
	for side: int in [-1, 1]:
		var hub := Vector3(side * 0.041, 0.032, -0.462)
		var elbow := Vector3(side * 0.255, 0.039, -0.435)
		var tip := Vector3(side * 0.365, 0.058, -0.385)
		for segment in [[hub, elbow], [elbow, tip]]:
			var a: Vector3 = segment[0]
			var b: Vector3 = segment[1]
			var along := (b - a).normalized()
			var front := along.cross(Vector3.UP).normalized()
			var basis := Basis(along, front.cross(along), front)
			m.box((a + b) * 0.5, Vector3(a.distance_to(b), 0.023, 0.028), HIDE, basis)
			for j in 6:
				var at := a.lerp(b, 0.15 + (j % 3) * 0.031 + (0.56 if j >= 3 else 0.0))
				m.box(at, Vector3(0.004, 0.032, 0.032), ENAMEL if j % 3 == 1 else BLACK, basis)
		m.box(Vector3(side * 0.005, 0.069, 0.065), Vector3(0.001, 0.015, 0.047), ENAMEL)
		m.box(Vector3(side * 0.018, 0.052, -0.184), Vector3(0.002, 0.001, 0.53), BRASS)
		m.mark(Vector3(side * 0.011, 0.068, 0.1553), 0.004, 0.004, BONE)
