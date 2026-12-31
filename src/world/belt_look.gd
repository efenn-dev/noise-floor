class_name BeltLook
extends RefCounted
## How the conveyor family looks and where things on it are: the rolling band (one shader every belt, slope, lift and
## chute shares), the item models that ride it, and the way an item takes through each kind of belt. Models:
## tools/art/belts.py; the band's picture: tools/art/make_belt_deck.py. Only draws; the rules are Factory's.

const BAND := "Belt Deck"  # the band's material name in the models
const SLOPE_LEAD := 0.3    # a slope runs level this far at each end (tools/art/belts.py LEAD)
const ITEM_LONG := 0.46    # an item on a belt is drawn this long at most (Factory.SPACING keeps them 0.5 m apart),
const ITEM_TALL := 0.36    # and this tall
const LIFT_DOWN := -2.0    # see SHADER
const THIN := 0.09         # something flatter than this rides as a stack of three (a plate alone hardly shows)
## `clock`: metres a running belt has rolled. `run`: (where this one's band is, 1 rolling / 0 stopped, which way), set
## only when a belt stops, starts or turns round. Which way: 1 as the model is laid out, -1 the other way (a slope
## carrying down), LIFT_DOWN the other way only up its shaft. A band always rolls the way its arrows point: their
## points are toward the top of the picture, so UV.y falls along the way things go (test_sloped_belts.gd).
const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D band : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float clock = 0.0;
instance uniform vec3 run = vec3(0.0, 1.0, 1.0);
varying float way;
void vertex() {
	way = run.z > -1.5 ? run.z : (abs(NORMAL.y) > 0.5 ? 1.0 : -1.0);
}
void fragment() {
	ALBEDO = texture(band, vec2(UV.x, UV.y * way + run.x + run.y * clock)).rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
}
"""

static var _band: ShaderMaterial
static var _items: Dictionary = {}  # item -> Mesh, standing on y = 0 and pointing along -Z


static func band() -> ShaderMaterial:
	if _band == null:
		var shader := Shader.new()
		shader.code = SHADER
		_band = ShaderMaterial.new()
		_band.shader = shader
		_band.set_shader_parameter("band", load("res://assets/textures/belt_deck.png"))
	return _band


## Every surface of `model` that's a band rolls. Returns the mesh, or null if it has none.
static func dress(model: Node3D) -> MeshInstance3D:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(s)
			if mat != null and mat.resource_name == BAND:
				mesh.set_surface_override_material(s, band())
				return mesh
	return null


## A flat piece of band `width` across and `length` along -Z, centred, for the short runs between a belt and what it joins.
static func band_mesh(width: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]
	for c: Vector2 in corners:  # x across, y along
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(c.x, -c.y * length))
		st.add_vertex(Vector3((c.x - 0.5) * width, 0, (0.5 - c.y) * length))
	st.set_material(band())
	return st.commit()


## The model an item is drawn with on a belt: its own prop, shrunk or grown to belt size, as one mesh.
static func item_mesh(item: String) -> Mesh:
	if _items.has(item):
		return _items[item]
	var root := BagView.make_model(item)
	var box := BagView.bounds(root)
	var turn := Basis(Vector3.UP, PI / 2.0) if box.size.x > box.size.z else Basis.IDENTITY  # its long side along the belt
	var size := minf(ITEM_LONG / maxf(maxf(box.size.x, box.size.z), 0.01), ITEM_TALL / maxf(box.size.y, 0.01))
	var out := ArrayMesh.new()
	if box.size.y * size < THIN:
		size *= 0.9  # three laid askew take a little more room
	var tall := box.size.y * size
	for copy in (3 if tall < THIN else 1):
		var askew := turn * Basis(Vector3.UP, [0.0, 0.14, -0.1][copy])
		_add_copy(out, root, Transform3D(askew.scaled(Vector3.ONE * size), Vector3(0, copy * (tall + 0.004), 0)))
	root.free()
	_items[item] = out
	return out


static func _add_copy(out: ArrayMesh, root: Node3D, where: Transform3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var at := Transform3D.IDENTITY
		var node: Node = mi
		while node != null and node != root:
			if node is Node3D:
				at = (node as Node3D).transform * at
			node = node.get_parent()
		for s in mi.mesh.get_surface_count():
			var st := SurfaceTool.new()
			st.append_from(mi.mesh, s, where * at)
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, _lit(mi.get_active_material(s)))


## An item's material for a belt: the dark metal ones brightened, or plates and nails vanish on a black band.
static func _lit(material: Material) -> Material:
	var mat := material as StandardMaterial3D
	if mat == null or not BagView.ITEM_LOOKS.has(mat.resource_name):
		return material
	var mean: float = Surfaces.TEXTURE_MEAN.get(BagView.ITEM_LOOKS[mat.resource_name]["texture"], 0.6)
	var more := clampf(0.62 / mean, 1.0, 2.4)
	mat = mat.duplicate()
	mat.albedo_color = Color(mat.albedo_color.r * more, mat.albedo_color.g * more, mat.albedo_color.b * more)
	mat.metallic *= 0.5
	return mat


## Drop the shared materials and meshes (at exit, so Godot doesn't report them as still in use).
static func clear_cache() -> void:
	_band = null
	_items.clear()


## Where something `dist` metres along `belt` is, resting on its band and facing the way it goes. Under 0 or over its
## length: on the straight bit before or after it. `from`: the side it came in on (-1: from behind). `bent`: that belt
## is drawn as a curve.
static func place(grid: BuildGrid, belt: Factory.Belt, dist: float, from: int = -1, bent: bool = false) -> Transform3D:
	var up := Vector3(0, PortView.DECK_TOP, 0)
	var ahead := _way(belt.facing)
	var half := BuildGrid.GRID / 2.0
	if belt.climbs():
		var low := grid.center_for("belt", belt.cell, belt.facing) + up - ahead * half
		var length := length_of(belt)
		var d := length - dist if belt.down and belt.slope else dist
		var way := -ahead if belt.down and belt.slope else ahead
		if belt.slope:
			return _face(low, way) * _climb(d, length, belt.down)
		var high := low + Vector3(0, BuildGrid.STOREY, 0)
		var a := high if belt.down else low
		var b := low if belt.down else high
		if dist <= half:
			return _face(a + ahead * dist, ahead)
		if dist >= length - half:
			return _face(b + ahead * (BuildGrid.GRID - (length - dist)), ahead)
		return _face(a.lerp(b, (dist - half) / (length - half * 2.0)) + ahead * half, ahead)
	var mid := grid.center_for("belt", belt.cell, belt.facing) + up
	if from < 0 or dist >= BuildGrid.GRID:
		return _face(mid + ahead * (dist - half), ahead)
	var back := _way(from)
	if dist <= 0.0:
		return _face(mid + back * (half - dist), -back)
	if bent:
		var turn := dist / BuildGrid.GRID * PI / 2.0
		return _face(mid + (back + ahead) * half - ahead * half * cos(turn) - back * half * sin(turn),
				ahead * sin(turn) - back * cos(turn))
	return _face(mid + back * (half - dist), -back) if dist < half else _face(mid + ahead * (dist - half), ahead)


## How long the way through `belt` is, in metres.
static func length_of(belt: Factory.Belt) -> float:
	return BuildGrid.GRID * belt.span


static func _way(side: int) -> Vector3:
	return Vector3(Factory.DIRS[side].x, 0, Factory.DIRS[side].y)


static func _face(at: Vector3, way: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), at)


## On a slope, `d` metres from its foot: level, up, level. In the frame of something at its foot facing the way it goes.
static func _climb(d: float, length: float, down: bool) -> Transform3D:
	var along := BuildGrid.GRID * 2.0 - SLOPE_LEAD * 2.0
	var steep := atan2(BuildGrid.STOREY, along)
	var rise := length - SLOPE_LEAD * 2.0
	var f := clampf((d - SLOPE_LEAD) / rise, 0.0, 1.0)
	var x := minf(d, SLOPE_LEAD) + f * along + maxf(0.0, d - length + SLOPE_LEAD)
	var tilt := steep if f > 0.0 and f < 1.0 else 0.0
	return Transform3D(Basis(Vector3.RIGHT, -tilt if down else tilt), Vector3(0, f * BuildGrid.STOREY, x if down else -x))
