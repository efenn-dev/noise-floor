class_name StreetDetail
extends RefCounted
## Shared finishes and draw distances for the second pass. Large shapes get
## their own permanent batches. Only these small, unshadowed details scale down.

const IVORY := Color("e4d5b3")
const INK := Color("27373b")
const GOLD := Color("e7a941")
const OXIDE := Color("97482f")
const STEEL := Color("5b6968")

var enamel := TownMesh.paint(0.54, 0.16)
var paint := TownMesh.paint(0.82)
var leaves := TownMesh.paint(0.91)
var _fine: Array[MeshInstance3D] = []
var _quality := "high"
var _winter := false


func _init() -> void:
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Weather-stained boards, canvas and enamel. Use the existing seamless
	# concrete grain at a small scale without changing the town's materials.
	for finish: StandardMaterial3D in [enamel, paint]:
		finish.uv1_triplanar = true
		finish.uv1_world_triplanar = true
		finish.uv1_scale = Vector3.ONE * 0.74
		finish.normal_enabled = true
		finish.normal_texture = load("res://assets/textures/concrete_floor_normal.jpg")
		finish.normal_scale = 0.20 if finish == enamel else 0.46


func fine(batch: TownMesh, parent: Node3D, label: String, mat: Material) -> MeshInstance3D:
	var mesh := batch.finish(parent, label, mat, 46.0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fine.append(mesh)
	mesh.tree_exiting.connect(_fine.erase.bind(mesh), CONNECT_ONE_SHOT)
	_set_distance(mesh)
	return mesh


func quality(q: String) -> void:
	_quality = q
	for mesh in _fine:
		_set_distance(mesh)


func _set_distance(mesh: MeshInstance3D) -> void:
	mesh.visible = _quality != "low" and not (_winter and mesh.material_override == leaves)
	mesh.visibility_range_end = 46.0 if _quality == "high" else 24.0


func season(id: String) -> void:
	_winter = id == "winter"
	leaves.albedo_color = {"spring": Color("d3f89e"), "autumn": Color(1.55, 0.75, 0.43)}.get(id, Color.WHITE)
	quality(_quality)


## Local X is right as seen from the street, Z is out towards the viewer.
static func frontage(parent: Node3D, label: String, origin: Vector3, yaw: float) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = origin
	node.rotation.y = yaw
	parent.add_child(node, true)
	return node


static func lettering(parent: Node3D, words: String, at: Vector3, scale_m: float,
		ink: Color, distance: float, yaw := 0.0) -> Label3D:
	var sign := Label3D.new()
	sign.text = words
	sign.font_size = 96
	sign.pixel_size = scale_m / 96.0
	sign.modulate = ink
	sign.outline_size = 0
	sign.double_sided = false
	sign.shaded = true
	sign.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	sign.position = at
	sign.rotation.y = yaw
	sign.visibility_range_end = distance
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sign)
	return sign
