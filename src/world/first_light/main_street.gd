class_name MainStreet
extends RefCounted
## Small landmarks at walking height. Geometry only. Distances are in metres.

const IRON := Color("333b3c")
const MOSS := Color("737246")
const STRAW := Color("b89d61")
const PAVERS := Color("928c7b")

var _weeds := TownMesh.paint()
var _iron := TownMesh.paint(0.48, 0.35)
var _stone := TownMesh.paint()
var _grass: Array[MeshInstance3D] = []


func setup(parent: Node3D, town: Dictionary, street: StreetView, detail: StreetDetail) -> void:
	_weeds.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 412
	for i_house in town["houses"].size():
		var house: Dictionary = town["houses"][i_house]
		var side := 1.0 if house["east"] else -1.0
		var door_z := (float(house["door_cell"].y) + 0.5) * BuildGrid.GRID
		var walk := TownMesh.new()
		for i in 5:
			var at := Vector3(side * (4.67 + i * 0.73), 0.011, door_z + rng.randf_range(-0.025, 0.025))
			walk.box(at, Vector3(0.717, 0.059, 1.26), PAVERS.darkened(rng.randf_range(0.0, 0.2)),
					Basis(Vector3.UP, rng.randf_range(-0.016, 0.016)))
		walk.finish(parent, "Doorstep", _stone, 67.0)
		_verge(parent, rng, side, TownPlan.lot_z(i_house >> 1), door_z, detail)
	for side: float in [-1.0, 1.0]:
		_wires(parent, street, side)
		_drains(parent, side)
	_banners(parent, street)


func set_quality(q: String) -> void:
	for patch in _grass:
		patch.visible = q != "low"
		patch.visibility_range_end = 55.0 if q == "high" else 27.0


func season(id: String) -> void:
	_weeds.albedo_color = {"winter": Color("d7e6f7") * 1.65, "autumn": Color("f4ab76"),
			"spring": Color("bded9d")}.get(id, Color.WHITE)


func _verge(parent: Node3D, rng: RandomNumberGenerator, side: float, z: float, door: float, detail: StreetDetail) -> void:
	var patch := TownMesh.new()
	# Keep flowers separate from the dry blades that stand through the snow.
	var blooms := TownMesh.new()
	var planted := false
	for i in 8:
		var center := Vector3(side * rng.randf_range(4.62, 4.96), 0, rng.randf_range(z - 7.1, z + 7.1))
		if absf(center.z - door) < 1.72:
			continue
		planted = true
		for j in 6:
			var p := center + Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.42, 0.42))
			FrontGardens.rosette(blooms, p, rng, rng.randf_range(0.19, 0.52))
			if j == 1 or j == 4:
				FrontGardens.flower(blooms, p, rng)
	if planted:
		detail.fine(blooms, parent, "Wildflowers", detail.leaves)
	# Clumps leave the door path and the kerb clear. More at the wall and in the gutter.
	for i in 105:
		var x := rng.randf_range(4.32, 7.75)
		var along := rng.randf_range(z - 8.0, z + 8.0)
		if absf(along - door) < 0.81 or (x > 5.1 and x < 7.2 and rng.randf() < 0.55):
			continue
		var peak := rng.randf_range(0.09, 0.39)
		var stem := MOSS.lerp(STRAW, rng.randf_range(0, 0.73)).darkened(rng.randf_range(0, 0.32))
		for blade in 8:
			var foot := Vector3(side * x + rng.randf_range(-0.16, 0.16), 0.0, along + rng.randf_range(-0.17, 0.17))
			var spread := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
			var wide := spread * 0.022
			var tip := foot + (Vector3.UP + spread.cross(Vector3.UP) * rng.randf_range(0.08, 0.85)) * peak * rng.randf_range(0.55, 1.1)
			patch.face(foot - wide, foot + wide, tip + wide * 0.08, tip - wide * 0.08, stem)
	for i in 42:
		var pos := Vector3(side * rng.randf_range(3.23, 3.94), 0.028, rng.randf_range(z - 8.0, z + 8.0))
		var u := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.035, 0.092)
		var v := u.cross(Vector3.UP) * 0.46
		patch.face(pos - u, pos + v, pos + u + Vector3.UP * 0.018, pos - v, STRAW.lerp(IRON, rng.randf()))
	var view := patch.finish(parent, "Weeds", _weeds, 55.0)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass.append(view)


## Faded mill festival pennants on the existing lamp posts. The fabric
## hangs outside the carriageway, on the side away from the lamps.
func _banners(parent: Node3D, street: StreetView) -> void:
	for post: StaticBody3D in street.bodies:
		if post.get_meta("street_kind") != "lamp_post":
			continue
		var side := signf(post.position.x)
		var at := post.position + Vector3(0.69 * side, 0, 0)
		var b := TownMesh.new()
		var tint := Color("af4229") if side > 0 else Color("24525a")
		b.box(at + Vector3(-0.04 * side, 4.36, 0), Vector3(1.46, 0.069, 0.067), IRON)
		b.box(at + Vector3(0.66 * side, 4.36, 0), Vector3.ONE * 0.136, StreetDetail.GOLD)
		for j in 9:
			var x := (j - 4) * 0.118
			var hem := 2.73 + 0.34 * absf(x) - (0.105 if j == 2 else 0.0)
			if j == 7 and side < 0:
				hem += 0.23
			b.box(at + Vector3(x, (4.35 + hem) / 2.0, 0), Vector3(0.118, 4.35 - hem, 0.037),
					tint.lightened(0.022 * (j % 3)))
		for face: float in [-1.0, 1.0]:
			var center := at + Vector3(0, 3.65, 0.027 * face)
			b.box(center + Vector3.UP * 0.55, Vector3(1.06, 0.054, 0.01), StreetDetail.GOLD)
			b.box(center + Vector3.DOWN * 0.61, Vector3(1.06, 0.054, 0.01), StreetDetail.GOLD)
			# Twin stacks in a setting sun, repeated on both sides.
			for j in 12:
				var x := (j - 5.5) * 0.061
				var h := sqrt(0.37 * 0.37 - x * x)
				b.box(center + Vector3(x, h * 0.5, 0), Vector3(0.061, h, 0.012), StreetDetail.GOLD)
			for j in 3:
				b.box(center + Vector3(0, -0.048 - j * 0.079, 0), Vector3(0.72 - j * 0.103, 0.041, 0.012), StreetDetail.GOLD)
			for j in 2:
				b.box(center + Vector3((j - 0.5) * 0.18, 0.074 - j * 0.052, 0.017 * face),
						Vector3(0.097, 0.66 - j * 0.104, 0.012), StreetDetail.INK)
			if post.position.z > -25.0 or post.position.z < -62.0:
				var mark := at + Vector3(0, 2.31, face * 0.06)
				b.box(mark, Vector3(1.595, 0.422, 0.074), StreetDetail.INK)
				StreetDetail.lettering(parent, "MAIN ST" if post.position.z > -25.0 else "FOUNDRY",
						mark + Vector3.BACK * face * 0.046, 0.278, StreetDetail.IVORY, 60, PI if face < 0 else 0.0)
		b.finish(parent, "MillPennant", _iron, 112.0)


func _wires(parent: Node3D, street: StreetView, side: float) -> void:
	var posts: Array[Vector3] = []
	for body: StaticBody3D in street.bodies:
		if body.get_meta("street_kind", "") == "lamp_post" and body.position.x * side > 0:
			posts.append(body.position + Vector3(0, 5.26, 0))
	if posts.is_empty():
		return
	posts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	var mesh := TownMesh.new()
	for i in posts.size():
		var head := posts[i]
		mesh.box(head + Vector3.DOWN * 0.96, Vector3(0.086, 1.93, 0.086), IRON)
		mesh.box(head, Vector3(1.36, 0.09, 0.10), IRON)
		for off: float in [-0.57, 0.57]:
			var knob := Vector3(off, 0.115, 0)
			mesh.box(head + knob, Vector3(0.085, 0.20, 0.085), Color("a9987f"))
			if i == 0:
				continue
			var start := posts[i - 1] + knob
			var last := start
			for k in range(1, 13):
				var t := k / 12.0
				var p := start.lerp(head + knob, t) - Vector3.UP * (4.0 * t * (1.0 - t) * (0.75 + 0.22 * off))
				mesh.rod(last, p, 0.026, IRON)
				last = p
	mesh.finish(parent, "Utilities", _iron, 143.0)


func _drains(parent: Node3D, side: float) -> void:
	var mesh := TownMesh.new()
	for i in 7:
		var at := Vector3(side * 3.75, 0.025, -i * 16.0 - (3.0 if side > 0 else 8.0))
		mesh.box(at, Vector3(0.44, 0.011, 0.88), Color("171c1c"))
		for j in 11:
			mesh.box(at + Vector3(0, 0.014, (j - 5) * 0.081), Vector3(0.42, 0.02, 0.032), Color("63605a"))
		for x: float in [-0.2, 0.2]:
			mesh.box(at + Vector3(x, 0.017, 0), Vector3(0.03, 0.025, 0.88), IRON)
	mesh.finish(parent, "StormDrains", _iron, 48.0)
