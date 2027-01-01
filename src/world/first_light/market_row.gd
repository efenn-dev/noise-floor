class_name MarketRow
extends RefCounted
## Dead businesses on Market Street. Read the live sign locations and
## sidewalk edges. Nothing goes across a pane, a doorway or a pump.

const BOTTLE := Color("275948")
const BLUE := Color("244459")
const RED := Color("a93828")
const TILE := Color("b9b099")
const TEAL := Color("247b70")


func setup(parent: Node3D, view: DowntownView, detail: StreetDetail) -> void:
	for i in view.plan.shops.size():
		var shop: Dictionary = view.plan.shops[i]
		var label: Label3D = view.signs[i]
		var pivot := Vector3(shop.rect.get_center().x, 0, shop.front_z)
		var face := StreetDetail.frontage(parent, "Shop_" + shop.name, pivot, label.rotation.y)
		var sx := face.to_local(label.global_position).x
		var width: float = shop.rect.size.x
		var b := TownMesh.new()
		var wear := TownMesh.new()
		var paint: Color = DowntownView.SIGN_COLORS[shop.name][0]
		var half := DowntownView.sign_width(shop) * 0.5
		# Reveal around the existing enamel board. Keep the label in front.
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(sx, 3.4 + s * 0.465, 0.189), Vector3(half * 2 + 0.16, 0.065, 0.108), StreetDetail.INK)
			b.box(Vector3(sx + s * (half + 0.04), 3.4, 0.171), Vector3(0.08, 0.92, 0.12), StreetDetail.INK)
			for y: float in [3.06, 3.74]:
				b.mark(Vector3(sx + s * (half - 0.11), y, 0.195), 0.042, 0.042, StreetDetail.STEEL, PI / 4)
		b.box(Vector3(0, 4.14, 0.31), Vector3(width + 0.76, 0.26, 0.22), paint)
		b.box(Vector3(0, 4.30, 0.27), Vector3(width + 0.89, 0.084, 0.44), StreetDetail.IVORY)
		match shop.name:
			"grocery":
				_grocery(face, b, width, sx)
			"pharmacy":
				_pharmacy(b, width)
			"hardware":
				_hardware(b, width, sx)
			"police":
				label.position.y += 0.078
				_precinct(face, b, width, sx)
			"gas_station":
				_service_station(face, b, view.plan.canopy)
		_decay(wear, width, paint, shop.name)
		b.finish(face, "Front", detail.enamel, 145.0)
		detail.fine(wear, face, "PeelingPaint", detail.paint)


static func _grocery(face: Node3D, b: TownMesh, width: float, sx: float) -> void:
	# Raised false front with two flanking prices once lettered on the brick.
	b.box(Vector3(sx, 4.57, 0.02), Vector3(6.41, 0.71, 0.4), BOTTLE)
	b.box(Vector3(sx, 4.97, 0.03), Vector3(6.63, 0.12, 0.55), StreetDetail.IVORY)
	StreetDetail.lettering(face, "F A R M   •   F R E S H", Vector3(sx, 4.63, 0.23), 0.365, StreetDetail.IVORY, 75)
	for side: float in [-1.0, 1.0]:
		var x := sx + side * 6.05
		b.box(Vector3(x, 3.41, 0.145), Vector3(3.96, 0.69, 0.074), BOTTLE)
		StreetDetail.lettering(face, "BAKERY" if side < 0 else "PRODUCE", Vector3(x, 3.4, 0.205), 0.39, StreetDetail.IVORY, 58)
		for j in 3:
			b.box(Vector3(sx + (3.5 + 0.56 * j) * side, 4.43 - j * 0.061, 0.05),
					Vector3(0.58, 0.37 - 0.09 * j, 0.29), BOTTLE)
	# Alternating, bowed strips of canvas. A torn bay exposes the iron supports.
	var step := (width + 0.16) / 43.0
	for i in 43:
		var x := (i - 21) * step
		var colour := BOTTLE if i % 2 == 0 else StreetDetail.IVORY.darkened((i % 4) * 0.03)
		var rip := i in [6, 7, 8, 32]
		var a := Vector3(x, 2.889, 0.08)
		for j in (1 if rip else 3):
			var end := Vector3(x, 2.889 - 0.024 * (j + 1) * (j + 1), 0.08 + 0.45 * (j + 1))
			b.box((a + end) * 0.5, Vector3(step, 0.041, a.distance_to(end) + 0.006), colour,
					Basis(Vector3.RIGHT, atan2(a.y - end.y, 0.45)))
			a = end
		b.box(a + Vector3(0, -0.056, 0), Vector3(step, 0.138, 0.04), colour, Basis(Vector3.RIGHT, -0.066))
		b.box(a + Vector3(0, -0.136, 0), Vector3(step * 0.73, 0.046, 0.039), colour)
	b.box(Vector3(0, 2.632, 1.391), Vector3(width, 0.049, 0.046), StreetDetail.INK)
	for i in 8:
		var x := (i - 3.5) * (width - 0.1) / 7.0
		b.rod(Vector3(x, 2.82, 0.12), Vector3(x, 2.627, 1.419), 0.05, StreetDetail.INK)


static func _pharmacy(b: TownMesh, width: float) -> void:
	# Wraparound red tile courses and a projecting, double-sided enamel cross.
	for y: float in [3.05, 3.42, 3.79]:
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(s * (width / 2 - 0.95), y, 0.129), Vector3(2.15, 0.083, 0.044), RED)
			b.box(Vector3(s * (width / 2 + 0.125), y, -1.0), Vector3(0.048, 0.083, 2.26), RED)
	var beam := Vector3(-width * 0.5 + 0.68, 4.59, 0)
	for y: float in [-0.75, 0.69]:
		b.box(beam + Vector3(0, y, 0.72), Vector3(0.117, 0.077, 1.64), StreetDetail.INK)
	b.box(beam + Vector3(0, 0, -0.19), Vector3(0.148, 1.96, 0.152), StreetDetail.STEEL)
	var center := beam + Vector3.BACK * 1.52
	for i in 3:
		var colour: Color = [StreetDetail.INK, StreetDetail.IVORY, TEAL][i]
		for j in 2:
			var long := 2.18 - i * 0.203
			var short := 0.91 - i * 0.18
			b.box(center, Vector3(0.215 + i * 0.041 + j * 0.004, long if j else short, short if j else long), colour)
	var top := Vector3(2.66, 4.49, 0.04)
	b.box(top, Vector3(2.91, 0.58, 0.37), StreetDetail.IVORY)
	for j in 3:
		b.box(top + Vector3(0, j * 0.14 - 0.087, 0.212), Vector3(2.54 - 0.42 * j, 0.069, 0.061), RED)
	b.box(Vector3(0, 2.79, 0.58), Vector3(width - 0.4, 0.14, 1.17), TEAL)
	b.box(Vector3(0, 2.755, 1.15), Vector3(width - 0.35, 0.077, 0.091), StreetDetail.IVORY)


static func _hardware(b: TownMesh, width: float, sx: float) -> void:
	# Timber valance, soot-coloured sawteeth and a forged open-ended wrench.
	for i in 4:
		var x := (i - 1.5) * 3.88
		b.box(Vector3(x, 4.87, -1.92), Vector3(3.97, 0.16, 4.15), StreetDetail.STEEL, Basis(Vector3.BACK, 0.26))
		b.box(Vector3(x + 1.86, 4.81, -1.92), Vector3(0.14, 1.15, 4.12), StreetDetail.INK)
		for j in 6:
			var h := 0.16 * (j + 1)
			b.box(Vector3(x - 1.62 + 0.63 * j, 4.25 + h * 0.5, 0.02), Vector3(0.63, h, 0.12),
					StreetDetail.OXIDE.darkened(j * 0.04))
	b.box(Vector3(0, 2.804, 0.72), Vector3(width, 0.15, 1.48), StreetDetail.STEEL)
	for i in 7:
		var x := (i - 3) * 2.49
		if absf(x - sx) < 3.15:
			continue
		b.rod(Vector3(x, 3.97, 0.18), Vector3(x, 2.83, 1.37), 0.036, StreetDetail.INK)
	b.box(Vector3(0, 2.75, 1.43), Vector3(width, 0.23, 0.114), StreetDetail.OXIDE)
	var start := Vector3(sx + 4.89, 3.1, 0.17)
	var jaw := start + Vector3(1.47, 0.59, 0)
	b.ring(start, 0.265, 0.12, StreetDetail.GOLD)
	b.rod(start, jaw, 0.129, StreetDetail.GOLD)
	for s: float in [-1.0, 1.0]:
		var elbow := jaw + Vector3(0.12, s * 0.23, 0)
		b.rod(jaw, elbow, 0.12, StreetDetail.GOLD)
		b.rod(elbow, elbow + Vector3.RIGHT * 0.28, 0.123, StreetDetail.GOLD)


static func _precinct(face: Node3D, b: TownMesh, width: float, sx: float) -> void:
	for j in 3:
		var span := width - 2.6 - 3.7 * j
		b.box(Vector3(0, 4.48 + j * 0.32, 0.12), Vector3(span, 0.37, 0.4), TILE)
		b.box(Vector3(0, 4.61 + j * 0.32, 0.13), Vector3(span + 0.13, 0.07, 0.54), BLUE)
	b.box(Vector3(0, 4.91, 0.42), Vector3(2.13, 0.53, 0.12), TILE)
	StreetDetail.lettering(face, "1 9 3 2", Vector3(0, 4.91, 0.495), 0.375, StreetDetail.INK, 55)
	for s: float in [-1.0, 1.0]:
		var pin := Vector3(sx + s * 3.78, 3.4, 0.212)
		b.box(pin, Vector3(1.36, 1.09, 0.16), BLUE)
		b.ring(pin + Vector3.BACK * 0.09, 0.456, 0.043, StreetDetail.GOLD)
		var center := pin + Vector3.BACK * 0.102
		for i in 5:
			var spoke := Vector3.UP.rotated(Vector3.BACK, i * TAU / 5.0)
			b.face(center, center + spoke.rotated(Vector3.BACK, -PI / 5) * 0.155,
					center + spoke * 0.385, center + spoke.rotated(Vector3.BACK, PI / 5) * 0.155, StreetDetail.GOLD)
		# A shallow lintel keeps the whole name visible from across the road.
		b.box(Vector3(sx + s * 2.05, 2.665, 0.42), Vector3(0.245, 0.215, 0.79), TILE)
	b.box(Vector3(sx, 2.74, 0.425), Vector3(4.71, 0.105, 0.91), BLUE)
	var foot := Vector3(-5.3, 4.25, -2.38)
	b.rod(foot, foot + Vector3.UP * 5.04, 0.083, StreetDetail.STEEL)
	for x: float in [-1.6, 1.6]:
		b.rod(foot + Vector3.RIGHT * x, foot + Vector3.UP * 3.15, 0.037, StreetDetail.INK)
	for i in 3:
		var p := foot + Vector3.UP * (2.77 + 0.91 * i)
		b.box(p, Vector3(1.64, 0.062, 0.055), StreetDetail.INK)
		b.box(p + Vector3(0.79, 0.41, 0), Vector3(0.052, 0.89, 0.052), StreetDetail.OXIDE)


static func _service_station(face: Node3D, b: TownMesh, canopy: Dictionary) -> void:
	if canopy.is_empty():
		return
	var r: Rect2 = canopy.rect
	var top := face.to_local(Vector3(r.get_center().x, canopy.top, r.get_center().y))
	for s: float in [-1.0, 1.0]:
		b.box(top + Vector3(0, -0.15, s * (r.size.y * 0.5 + 0.067)), Vector3(r.size.x + 0.18, 0.136, 0.064), StreetDetail.IVORY)
		b.box(top + Vector3(s * (r.size.x * 0.5 + 0.067), -0.15, 0), Vector3(0.064, 0.136, r.size.y + 0.18), StreetDetail.IVORY)
	var board := top + Vector3(0, 0.935, r.size.y * 0.5 - 0.21)
	b.box(board, Vector3(3.22, 1.61, 0.33), RED)
	StreetDetail.lettering(face, "G A S", board + Vector3.BACK * 0.191, 0.943, StreetDetail.IVORY, 96)
	for i in 3:
		b.box(board + Vector3(0, 0.43 * (i - 1), -0.214), Vector3(5.3 + i * 1.25, 0.231, 0.14),
				StreetDetail.IVORY if i == 1 else RED)
	for i in 2:
		var rail := board + Vector3.UP * (0.74 if i else -0.74)
		b.box(rail + Vector3.BACK * 0.167, Vector3(3.27, 0.097, 0.09), StreetDetail.GOLD)
		b.rod(board + Vector3(i * 2 - 1, 0.34, 0), board + Vector3(i * 2 - 1, -0.82, -1.39), 0.078, StreetDetail.INK)


static func _decay(b: TownMesh, width: float, paint: Color, shop: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shop.hash()
	for i in int(width * 3.0):
		var x := rng.randf_range(-width / 2, width / 2)
		var h := rng.randf_range(0.009, 0.171)
		b.mark(Vector3(x, 4.257 - h * 0.5, 0.424), rng.randf_range(0.016, 0.082), h,
				paint.lerp(StreetDetail.OXIDE, rng.randf_range(0.18, 0.63)), rng.randf_range(-0.068, 0.068))
	# Torn circulars blown up against the shop corners. Above the 8 cm walk.
	if shop == "gas_station":
		return
	for i in 21:
		var x := (1.0 if i % 2 else -1.0) * (width / 2.0 - rng.randf_range(0.11, 1.85))
		var p := Vector3(x, 0.084 + i * 0.0008, rng.randf_range(0.24, 2.72))
		var turn := Basis(Vector3.UP, rng.randf_range(-PI, PI))
		var u := turn.x * rng.randf_range(0.05, 0.128)
		var v := turn.z * rng.randf_range(0.068, 0.16)
		b.face(p - u - v, p - u + v, p + u + v + Vector3.UP * 0.024, p + u - v,
				StreetDetail.IVORY.darkened(rng.randf_range(0.08, 0.48)))
