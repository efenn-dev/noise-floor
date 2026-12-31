class_name WeaponFinish
extends RefCounted
## Original cosmetic fittings in the held model's coordinate system. One shared
## surface per weapon. The rifle has a separate flat drape when laid on its side.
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
	var key := id + ("_flat" if dropped and id == "hunting_rifle" else "")
	if id == "hunting_rifle":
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
		"hunting_rifle":
			_rifle(m, dropped)
		"pistol":
			_pistol(m)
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
			mat.albedo_color = Color(1.32, 1.15, 0.96)
			mat.roughness = 0.44
			return


static func _rifle(m: TownMesh, flat: bool) -> void:
	# Bridge the gaps in the original stock and sight silhouettes. Keep the
	# tops of both irons and the three attachment locations untouched.
	var channel := Color("472e21")
	m.box(Vector3(-0.0181, 0.021, -0.2), Vector3(0.021, 0.024, 0.292), channel)
	m.box(Vector3(-0.0181, 0.027, -0.19), Vector3(0.023, 0.004, 0.271), BLACK)
	m.box(Vector3(-0.0181, 0.051, -0.0858), Vector3(0.019, 0.013, 0.025), BLACK)
	m.box(Vector3(-0.0181, 0.048, -0.496), Vector3(0.008, 0.008, 0.016), BLACK)
	m.box(Vector3(-0.0071, 0.042, 0.148), Vector3(0.008, 0.041, 0.015), BLACK)
	_walnut(m)
	for side: int in [-1, 1]:
		m.mark(Vector3(-0.0181 + side * 0.006, 0.063, -0.0745), 0.002, 0.0035, BONE)
	m.mark(Vector3(-0.0181, 0.059, -0.4885), 0.003, 0.006, ENAMEL)
	_sling(m, flat)


## A continuous, gently tapered amber fore-end. The silhouette and grain are
## original game art. Keep the base mesh for the wrist and the bare wood butt.
static func _walnut(m: TownMesh) -> void:
	# Longitudinal position, half breadth and height of the curved cap.
	var rows := [
		Vector3(-0.344, 0.0137, 0.043), Vector3(-0.331, 0.0144, 0.047),
		Vector3(-0.287, 0.0162, 0.049), Vector3(-0.224, 0.0178, 0.05),
		Vector3(-0.162, 0.019, 0.05), Vector3(-0.128, 0.0196, 0.048),
		Vector3(-0.105, 0.020, 0.041), Vector3(-0.067, 0.0195, 0.033)]
	var rings := []
	for i in rows.size():
		var row: Vector3 = rows[i]
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(-1, 0), Vector2(-1, 0.43), Vector2(-0.91, 0.73),
				Vector2(-0.66, 0.91), Vector2(0, 1), Vector2(0.66, 0.91),
				Vector2(0.91, 0.73), Vector2(1, 0.43), Vector2(1, 0)]:
			ring.append(Vector3(-0.0181 + row.y * p.x, lerpf(0.005, row.z, p.y), row.x))
		if i > 0:
			var last: PackedVector3Array = rings.back()
			for j in 8:
				if i == 1 or i == rows.size() - 1:
					m.face(last[j], ring[j], ring[j + 1], last[j + 1], BLACK)
				else:
					_grain(m, last[j], ring[j], ring[j + 1], last[j + 1], i, j)
		rings.append(ring)
	var back: PackedVector3Array = rings.back()
	back.reverse()
	for ring: PackedVector3Array in [rings.front(), back]:
		for j in range(1, 7):
			var low := Vector3(ring[j].x, 0.005, ring[j].z)
			var high := Vector3(ring[j + 1].x, 0.005, ring[j].z)
			m.face(low, ring[j], ring[j + 1], high, BLACK)
	for side: int in [-1, 1]:
		# Recessed-looking oval rub mark with a lighter lower edge.
		for j in 15:
			var t := j / 15.0
			var q := (j + 1) / 15.0
			var a := Vector3(-0.0181 + side * (0.0166 + t * 0.0037), 0.004, -0.277 + 0.135 * t)
			var b := Vector3(-0.0181 + side * (0.0166 + q * 0.0037), 0.004, -0.277 + 0.135 * q)
			var ha := Vector3.UP * (0.001 + 0.005 * sqrt(sin(PI * t)))
			var hb := Vector3.UP * (0.001 + 0.005 * sqrt(maxf(0, sin(PI * q))))
			if side == 1:
				m.face(a - ha, a + ha, b + hb, b - hb, Color("63341e"))
			else:
				m.face(a - ha, b - hb, b + hb, a + ha, Color("63341e"))
			m.rod(a - ha, b - hb, 0.0012, Color("cb8a51"))
		var stud := Vector3(-0.0181 + side * 0.0203, 0.006, -0.041)
		m.box(stud, Vector3(0.0016, 0.009, 0.009), STEEL, Basis(Vector3.RIGHT, PI / 4))
		m.box(stud + Vector3(side * 0.0009, 0, 0), Vector3(0.0006, 0.0014, 0.008), BLACK)


## Wavy longitudinal streaks in the same vertex-coloured surface as the sling.
static func _grain(m: TownMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, row: int, side: int) -> void:
	var left := a
	var right := b
	for i in range(1, 7):
		var t := i / 6.0
		var wave := 0.06 * sin(PI * t)
		var end_left := a.lerp(d, t + wave * sin(i + row - 1))
		var end_right := b.lerp(c, t + wave * sin(i + row))
		var light := 0.45 + 0.34 * sin(3.8 * i + side + 0.6 * row) + 0.13 * sin(row * i)
		m.face(left, right, end_right, end_left, Color("713017").lerp(Color("ab5627"), light))
		left = end_left
		right = end_right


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


static func _pistol(m: TownMesh) -> void:
	# Two-tone slide with inset side panels, brass medallion and three paint dots.
	for side: int in [-1, 1]:
		var x := side * 0.0161 - 0.000125
		m.box(Vector3(x, 0.053, -0.057), Vector3(0.001, 0.021, 0.049), BLACK)
		for i in 5:
			m.box(Vector3(x + side * 0.00065, 0.053, -0.071 + i * 0.007),
					Vector3(0.001, 0.017, 0.0026), STEEL, Basis(Vector3.RIGHT, -0.37))
		m.box(Vector3(x, 0.041, -0.004), Vector3(0.001, 0.0014, 0.118), BRASS)
		m.mark(Vector3(side * 0.0075 - 0.000125, 0.075, 0.08965), 0.003, 0.003, BONE)
		m.box(Vector3(side * 0.010, 0.07125, 0.001), Vector3(0.0012, 0.0007, 0.131), STEEL)
	m.mark(Vector3(0, 0.075, -0.0702), 0.003, 0.004, ENAMEL)
	m.box(Vector3(-0.0165, 0.054, 0.008), Vector3(0.001, 0.013, 0.013), BRASS, Basis(Vector3.LEFT, PI / 4))
	m.box(Vector3(-0.0171, 0.054, 0.008), Vector3(0.001, 0.008, 0.008), BLACK, Basis(Vector3.LEFT, PI / 4))
	m.box(Vector3(0, 0.052, 0.094), Vector3(0.022, 0.021, 0.003), BLACK)
	m.ring(Vector3(0, 0.052, 0.0956), 0.006, 0.0013, BRASS, 12)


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
