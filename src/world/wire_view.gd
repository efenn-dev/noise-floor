class_name WireView
extends Node3D
## Draws the power lines (PowerGrid.wires): each hangs between an insulator on a pole or a tower and a little post on
## the machine it feeds, sagging more the longer it is; two towers are joined by a pair, one off each arm. Over
## everything of yours that needs power and has no line from a generator or a solar panel, a yellow lightning bolt
## bobs (no reading needed). Drawn again only when a line or a piece changes. No rules live here.

## Where lines sit on a pole's model, from its middle (tools/art/power_pole.py, power_tower.py). Two lines share each
## lane, so one line runs straight on through; a tower's lane with two points takes a pair from another tower.
const LANES := {
	"power_pole": [[Vector3(0, 1.48, 0)], [Vector3(-0.37, 1.48, 0)], [Vector3(0.37, 1.48, 0)]],
	"power_tower": [[Vector3(-2.05, 2.86, 0), Vector3(2.05, 2.86, 0)], [Vector3(-1.45, 4.56, 0), Vector3(1.45, 4.56, 0)],
			[Vector3(0, 5.97, 0)]],
}
const POST := 0.42  # how far a machine's post stands over it
const SAG := 0.02  # of a line's length...
const SAG_MOST := 3.0  # ...up to this many metres
const WIRE_COLOR := Color(0.045, 0.045, 0.05)
const POST_COLOR := Color(0.25, 0.27, 0.27)
const GLASS := Color(0.46, 0.6, 0.53)
const BOLT := [Vector2(0.06, 0.34), Vector2(-0.2, -0.04), Vector2(-0.02, -0.04), Vector2(-0.08, -0.34),
		Vector2(0.2, 0.08), Vector2(0.02, 0.08), Vector2(0.14, 0.34)]
const BOLT_SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float far = distance(at, CAMERA_POSITION_WORLD);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(at, 1.0));
	VERTEX *= (1.0 - smoothstep(38.0, 46.0, far)) * (1.0 + 0.1 * sin(TIME * 5.0));
	VERTEX.y += 0.07 * sin(TIME * 2.5);
}
void fragment() {
	ALBEDO = COLOR.rgb;
}"

var sim: SimWorld
var unfed: Array = []  # the pieces that show a bolt (their keys)
var _seen := [-1, -1, false]  # wire_changes, build.changes and power.free as last drawn
var _mesh: MeshInstance3D
var _bolts: MultiMeshInstance3D


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	_mesh = MeshInstance3D.new()
	_mesh.name = "Wires"
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_bolts = MultiMeshInstance3D.new()
	_bolts.name = "Bolts"
	_bolts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolts.multimesh = MultiMesh.new()
	_bolts.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_bolts.multimesh.mesh = bolt_mesh()
	_bolts.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)  # the shader moves and hides them
	add_child(_bolts)


func _process(_delta: float) -> void:
	if sim == null:
		return
	var now := [sim.power.wire_changes, sim.build.changes, sim.power.free]
	if now != _seen:
		_seen = now
		rebuild()


func rebuild() -> void:
	var wires := Tubes.new()
	var posts := Tubes.new()
	var glass := Tubes.new()
	for id: String in sim.power.wires:
		var w: Array = sim.power.wires[id]
		if not sim.build.pieces.has(w[0]) or not sim.build.pieces.has(w[1]):
			continue  # a joiner can hear of a line before the piece it ends at
		for run: Array in runs(sim, id):
			wires.hang(run[0], run[1])
		for key: String in [w[0], w[1]]:
			if not LANES.has(sim.build.pieces[key]["id"]):
				var top := post_top(sim, key)
				posts.rod(top - Vector3(0, POST + 0.55, 0), top, 0.028)
				glass.rod(top - Vector3(0, 0.05, 0), top + Vector3(0, 0.05, 0), 0.05)
	var mesh := ArrayMesh.new()
	wires.commit(mesh, _paint(WIRE_COLOR, 0.0, 0.6))
	posts.commit(mesh, _paint(POST_COLOR, 0.7, 0.5))
	glass.commit(mesh, _paint(GLASS, 0.05, 0.2))
	_mesh.mesh = mesh
	_show_bolts()


## The runs of wire line `id` is drawn as: [[from, to], ...], two between a pair of towers' arms.
static func runs(p_sim: SimWorld, id: String) -> Array:
	var w: Array = p_sim.power.wires[id]
	var a := ends(p_sim, w[0], p_sim.power.wires_on(w[0]).find(id))
	var b := ends(p_sim, w[1], p_sim.power.wires_on(w[1]).find(id))
	if a.size() == 2 and b.size() == 2:
		if a[0].distance_to(b[0]) + a[1].distance_to(b[1]) > a[0].distance_to(b[1]) + a[1].distance_to(b[0]):
			b.reverse()  # side by side, not crossed
		return [[a[0], b[0]], [a[1], b[1]]]
	var best := [a[0], b[0]]
	for p: Vector3 in a:
		for q: Vector3 in b:
			if p.distance_to(q) < (best[0] as Vector3).distance_to(best[1]):
				best = [p, q]
	return [best]


## Where the `nth` line on piece `key` may sit, in the world.
static func ends(p_sim: SimWorld, key: String, nth: int) -> Array:
	var piece: Dictionary = p_sim.build.pieces[key]
	if not LANES.has(piece["id"]):
		return [post_top(p_sim, key)]
	var lanes: Array = LANES[piece["id"]]
	var turn := Basis(Vector3.UP, deg_to_rad(p_sim.build.yaw_for(piece["id"], piece["cell"], piece["side"])))
	var at := p_sim.build.piece_center(key)
	return (lanes[(maxi(nth, 0) / 2) % lanes.size()] as Array).map(func(p: Vector3) -> Vector3: return at + turn * p)


## The top of the post a machine's line ends at: over its back corner, clear of what moves on it.
static func post_top(p_sim: SimWorld, key: String) -> Vector3:
	var piece: Dictionary = p_sim.build.pieces[key]
	var size: Vector3 = p_sim.data.buildables[piece["id"]]["size"]
	var turn := Basis(Vector3.UP, deg_to_rad(p_sim.build.yaw_for(piece["id"], piece["cell"], piece["side"])))
	return p_sim.build.piece_center(key) + Vector3(0, size.y / 2.0 + POST, 0) \
			+ turn * Vector3(maxf(0.0, size.x / 2.0 - 0.16), 0, maxf(0.0, size.z / 2.0 - 0.16))


## The mesh of one line hanging from `a` to `b` (the one in your hand).
static func span(a: Vector3, b: Vector3) -> ArrayMesh:
	var tubes := Tubes.new()
	tubes.hang(a, b)
	var mesh := ArrayMesh.new()
	tubes.commit(mesh, null)
	return mesh


static func bolt_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shape := PackedVector2Array(BOLT)
	for layer: Array in [[Geometry2D.offset_polygon(shape, 0.055)[0], Color(0.03, 0.03, 0.03), 0.0], [shape, Color(1.0, 0.8, 0.08), 0.02]]:
		for i: int in Geometry2D.triangulate_polygon(layer[0]):
			st.set_color(layer[1])
			st.add_vertex(Vector3(layer[0][i].x, layer[0][i].y, layer[2]))
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BOLT_SHADER
	st.set_material(mat)
	return st.commit()


func _show_bolts() -> void:
	unfed = []
	sim.power.refresh()
	for net: Dictionary in ([] if sim.power.free else sim.power.networks):
		if int(net["sources"]) > 0:
			continue
		for key: String in net["keys"]:
			var piece: Dictionary = sim.build.pieces[key]
			if float(sim.data.buildables[piece["id"]]["watts"]) > 0.0 and not piece.get("town", false):
				unfed.append(key)
	var mm := _bolts.multimesh
	mm.instance_count = unfed.size()
	for i in unfed.size():
		var size: Vector3 = sim.data.buildables[sim.build.pieces[unfed[i]]["id"]]["size"]
		mm.set_instance_transform(i, Transform3D(Basis(), sim.build.piece_center(unfed[i]) + Vector3(0, size.y / 2.0 + 0.75, 0)))


static func _paint(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	return mat


## Square tubes gathered into one surface.
class Tubes:
	var _verts := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _index := PackedInt32Array()

	## A wire from `a` to `b`, sagging. Longer ones are thicker, so they still show from afar.
	func hang(a: Vector3, b: Vector3) -> void:
		var far := a.distance_to(b)
		var n := clampi(ceili(far / 5.0), 5, 24)
		var drop := minf(far * SAG, SAG_MOST)
		var path := PackedVector3Array()
		for i in n + 1:
			var t := float(i) / n
			path.append(a.lerp(b, t) - Vector3(0, drop * 4.0 * t * (1.0 - t), 0))
		_tube(path, 0.026 + 0.0004 * far)

	func rod(a: Vector3, b: Vector3, r: float) -> void:
		_tube(PackedVector3Array([a, b]), r)

	func commit(mesh: ArrayMesh, mat: Material) -> void:
		if _index.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_INDEX] = _index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

	func _tube(path: PackedVector3Array, r: float) -> void:
		var along := (path[-1] - path[0]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
		var up := side.cross(along)
		var first := _verts.size()
		for p: Vector3 in path:
			for out: Vector3 in [side, up, -side, -up]:
				_verts.append(p + out * r)
				_normals.append(out)
		for i in path.size() - 1:
			for k in 4:
				var a := first + i * 4 + k
				var b := first + i * 4 + (k + 1) % 4
				_index.append_array([a, b, a + 4, b, b + 4, a + 4])
		for end: int in [first, first + (path.size() - 1) * 4]:  # its two cut ends
			var order := [0, 2, 1, 0, 3, 2] if end == first else [0, 1, 2, 0, 2, 3]
			for k: int in order:
				_index.append(end + k)
