class_name TownMesh
extends RefCounted
## Small static details share one vertex-coloured surface per building or street
## section. No physics, extra light sources, or one draw call per board or bolt.

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


# Corners in right-handed order around the outward normal. Godot wants clockwise indices.
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var start := _points.size()
	var normal := (b - a).cross(c - a).normalized()
	var tint := color.srgb_to_linear()
	for point: Vector3 in [a, b, c, d]:
		_points.append(point)
		_normals.append(normal)
		_colors.append(tint)
	for i: int in [0, 2, 1, 0, 3, 2]:
		_indices.append(start + i)


func box(at: Vector3, size: Vector3, color: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x * (size.x * 0.5)
	var y := axes.y * (size.y * 0.5)
	var z := axes.z * (size.z * 0.5)
	for side: float in [-1.0, 1.0]:
		_plane(at + x * side, y * side, z, color)
		_plane(at + y * side, z * side, x, color)
		_plane(at + z * side, x * side, y, color)


func _plane(at: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	face(at - u - v, at + u - v, at + u + v, at - u + v, color)


## Flat markings on a local +Z surface. Used for paint, paper and sign motifs.
func mark(at: Vector3, width: float, height: float, color: Color, angle := 0.0) -> void:
	var right := Vector3.RIGHT.rotated(Vector3.BACK, angle)
	_plane(at, right * (width * 0.5), Vector3.BACK.cross(right) * (height * 0.5), color)


func ring(at: Vector3, radius: float, width: float, color: Color, steps := 20) -> void:
	for i in steps:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / steps)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / steps)
		face(at + a * (radius - width), at + a * radius,
				at + b * radius, at + b * (radius - width), color)


## Sloped rafters, conduit, drainpipes and cables.
func rod(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var along := (b - a).normalized()
	var cross := Vector3.UP if absf(along.y) < 0.98 else Vector3.RIGHT
	var across := along.cross(cross).normalized()
	box((a + b) * 0.5, Vector3(width, width, a.distance_to(b)), color,
			Basis(across, along.cross(across), along))


func pipe(base: Vector3, radius: float, height: float, color: Color, taper := 1.0) -> void:
	for i in 16:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16) * radius
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 16) * radius
		var end := base + Vector3.UP * height
		face(base + a, base + b, end + b * taper, end + a * taper, color)


func finish(parent: Node3D, label: String, mat: Material, distance := 0.0) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.material_override = mat
	instance.mesh = mesh
	instance.visibility_range_end = distance
	instance.visibility_range_end_margin = minf(6.0, distance * 0.12)
	parent.add_child(instance, true)
	return instance


static func paint(roughness := 0.68, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	mat.metallic = metallic
	return mat
