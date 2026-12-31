class_name StreetCanopy
extends RefCounted
## Mature crowns above the original low branches. Attach to the scaled
## model, so chopping, tipping, stumps and regrowth all follow StreetView.
## Three shared mesh pairs cover Main, West and East streets.

var _variants := {}
var _wood := TownMesh.paint()
var _leaves := TownMesh.paint(0.94)
var _crowns: Array[MeshInstance3D] = []
var _winter := false
var _quality := "high"


func add_trees(street: StreetView) -> void:
	_leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	for tree: StaticBody3D in street.bodies:
		if tree.get_meta("street_kind") != "tree":
			continue
		for model in tree.get_children():
			if not model.has_meta("stood_scale"):
				continue
			var variant := posmod(hash(tree.position), 3)
			if not _variants.has(variant):
				_variants[variant] = _build(model, variant)
			else:
				for source: MeshInstance3D in _variants[variant]:
					var part := MeshInstance3D.new()
					part.name = source.name
					part.mesh = source.mesh
					part.material_override = source.material_override
					part.visibility_range_end = source.visibility_range_end
					part.visibility_range_end_margin = source.visibility_range_end_margin
					model.add_child(part)
			_crowns.append(model.get_node("Crown"))


func season(id: String) -> void:
	_winter = id == "winter"
	_leaves.albedo_color = {"autumn": Color(1.9, 0.77, 0.41), "spring": Color("c3fc98")}.get(id, Color.WHITE)
	quality(_quality)


func quality(q: String) -> void:
	_quality = q
	for crown in _crowns:
		crown.visible = not _winter
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q == "high" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build(model: Node3D, variant: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8031 + variant
	var limbs := TownMesh.new()
	var leaves := TownMesh.new()
	var bark := Color("56402f")
	var height := 6.15 + variant * 1.08
	var peak := Vector3(0.48 - variant * 0.36, height, 0.33)
	limbs.rod(Vector3.ZERO, peak * 0.64, 0.214, bark)
	limbs.rod(peak * 0.64, peak, 0.133, bark)
	for i in 12:
		var t := i / 12.0
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var fork := peak * (0.28 + t * 0.54)
		var elbow := fork + out * 0.83 + Vector3.UP * 0.87
		var tip := fork + out * (2.18 - t * 1.03) + Vector3.UP * (1.82 + 0.8 * t)
		limbs.rod(fork, elbow, 0.124, bark)
		limbs.rod(elbow, tip, 0.071, bark)
		for side: float in [-1.0, 1.0]:
			var end := tip + out.cross(Vector3.UP) * side * 0.83 + Vector3.UP * rng.randf_range(0.21, 1.1)
			limbs.rod(elbow.lerp(tip, 0.48), end, 0.043, bark)
			limbs.rod(end, end + out * 0.44 + Vector3.UP * 0.32, 0.025, bark)
			var tint := Color("3d5a35").lerp(Color("879538"), rng.randf_range(0.0, 0.44) + t * 0.42)
			_cluster(leaves, end, rng.randf_range(0.82, 1.57), tint, rng)
	return [limbs.finish(model, "Boughs", _wood, 162.0), leaves.finish(model, "Crown", _leaves, 162.0)]


## Irregular lobes, darker underneath, with loose leaf sprays along the outline.
static func _cluster(b: TownMesh, center: Vector3, radius: float, tint: Color, rng: RandomNumberGenerator) -> void:
	var rim: Array[Vector3] = []
	for i in 8:
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8.0)
		var edge := center + (out * rng.randf_range(0.79, 1.21) + Vector3.UP * rng.randf_range(-0.19, 0.18)) * radius
		rim.append(edge)
		for j in 4:
			var p := edge + Vector3.UP * rng.randf_range(-0.33, 0.36)
			var across := out.cross(Vector3.UP) * rng.randf_range(0.16, 0.36)
			var up := Vector3.UP * rng.randf_range(0.12, 0.34)
			b.face(p - across, p - up, p + across, p + up + out * 0.15, tint.lightened(j * 0.031))
	for i in 8:
		var edge := rim[i]
		var next := rim[(i + 1) % 8]
		var back := rim[(i + 7) % 8]
		if i % 2 == 0:
			b.face(edge, next, center + Vector3.UP * radius * 0.84, back, tint.lightened(0.064))
			b.face(edge, back, center - Vector3.UP * radius * 0.78, next, tint.darkened(0.2))
