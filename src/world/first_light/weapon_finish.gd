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
static var _meshes := {}


static func dress(root: Node3D, id: String, dropped := false) -> void:
	var key := id + ("_flat" if dropped and id == "hunting_rifle" else "")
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


static func _rifle(m: TownMesh, flat: bool) -> void:
	# Bridge the gaps in the original stock and sight silhouettes. Keep the
	# tops of both irons and the three attachment locations untouched.
	var channel := Color("472e21")
	m.box(Vector3(-0.0181, 0.021, -0.2), Vector3(0.021, 0.024, 0.292), channel)
	m.box(Vector3(-0.0181, 0.027, -0.19), Vector3(0.023, 0.004, 0.271), BLACK)
	m.box(Vector3(-0.0181, 0.051, -0.0858), Vector3(0.019, 0.013, 0.025), BLACK)
	m.box(Vector3(-0.0181, 0.048, -0.496), Vector3(0.008, 0.008, 0.016), BLACK)
	m.box(Vector3(-0.0071, 0.042, 0.148), Vector3(0.008, 0.041, 0.015), BLACK)
	# Curved saddle leather fitted to the cheek piece with hand lacing.
	var rows := [
		Vector3(0.297, 0.024, 0.038), Vector3(0.362, 0.026, 0.043),
		Vector3(0.429, 0.025, 0.033), Vector3(0.465, 0.024, 0.026)]
	for i in rows.size() - 1:
		var a: Vector3 = rows[i]
		var b: Vector3 = rows[i + 1]
		for j in 8:
			var pa := _saddle(a, j)
			var pb := _saddle(b, j)
			m.face(pa, pb, _saddle(b, j + 1), _saddle(a, j + 1), HIDE.lightened(0.035 * (j % 2)))
			if j in [1, 7]:
				m.rod(pa, pb, 0.003, Color("a66b42"))
	for side: int in [-1, 1]:
		for j in 13:
			var z := 0.307 + j * 0.011
			var x := -0.0181 + side * (0.026 if j < 10 else 0.025)
			m.rod(Vector3(x, -0.011, z), Vector3(x, -0.011, z + 0.006), 0.0018, BONE)
		# Inlaid border on the action, with a mountain motif.
		var edge := -0.0181 + side * 0.0173
		m.box(Vector3(edge, 0.032, 0.056), Vector3(0.001, 0.002, 0.139), BRASS)
		for j in 3:
			var peak := Vector3(edge, 0.049 - absf(j - 1) * 0.005, 0.038 + j * 0.02)
			m.rod(peak, peak + Vector3(0, -0.012, -0.012), 0.0016, BRASS)
			m.rod(peak, peak + Vector3(0, -0.012, 0.012), 0.0016, BRASS)
	for j in 2:
		m.box(Vector3(-0.0181, 0.0607, -0.009 + j * 0.127), Vector3(0.024, 0.001, 0.004), BRASS)
	for side: int in [-1, 1]:
		m.mark(Vector3(-0.0181 + side * 0.006, 0.063, -0.0745), 0.002, 0.0035, BONE)
	m.mark(Vector3(-0.0181, 0.059, -0.4885), 0.003, 0.006, ENAMEL)
	_sling(m, flat)


static func _saddle(profile: Vector3, j: int) -> Vector3:
	var angle := (j - 4) * PI / 8.0
	return Vector3(-0.0181 + profile.y * signf(angle) * pow(absf(sin(angle)), 0.34),
			lerpf(-0.022, profile.z, pow(maxf(0, cos(angle)), 0.25)), profile.x)


static func _sling(m: TownMesh, flat: bool) -> void:
	# The webbing rolls from vertical at each swivel to a wider shoulder pad
	# under the action. Pass the forward hand on the outside of the cradle.
	var front := Vector3(-0.0181, -0.038, -0.26475)
	var rear := Vector3(-0.0181, -0.094, 0.41525)
	var previous := PackedVector3Array()
	for i in 41:
		var t := i / 40.0
		var at := front.bezier_interpolate(Vector3(0.12, -0.394, -0.23),
				Vector3(-0.19, -0.315, 0.38), rear, t)
		if flat:
			at.x = front.x
		var along := front.bezier_derivative(Vector3(0.12, -0.394, -0.23),
				Vector3(-0.19, -0.315, 0.38), rear, t)
		if flat:
			along.x = 0.0
		along = along.normalized()
		var axis := Vector3.RIGHT.rotated(along, sin(t * PI) * (1.45 if flat else 1.15))
		var up := along.cross(axis).normalized()
		var across := up.cross(along)
		var width := 0.009 + 0.005 * smoothstep(0, 0.09, minf(t, 1 - t))
		var pad := smoothstep(0.26, 0.3, t) * (1.0 - smoothstep(0.62, 0.66, t))
		width += 0.008 * pad
		var u := across * width
		var v := up * (0.0016 + pad * 0.0025)
		var corners := PackedVector3Array([at - u - v, at + u - v, at + u + v, at - u + v])
		if i:
			var web := Color("766041") if pad > 0.25 else Color("61704a")
			for j in 4:
				var k := (j + 1) % 4
				m.face(previous[j], previous[k], corners[k], corners[j], web if j % 2 == 0 else BLACK)
				if j % 2 == 0:
					for seam in [0.12, 0.88]:
						var a := previous[j].lerp(previous[k], seam)
						var b := corners[j].lerp(corners[k], seam)
						m.rod(a, a.lerp(b, 0.72), 0.0017, Color("d0bb88"))
		if i in [4, 31, 33, 37]:
			m.box(at, Vector3(width * 2 + 0.005, 0.009, 0.006), BRASS, Basis(across, up, along))
		previous = corners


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
