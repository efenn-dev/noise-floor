extends "res://src/world/range/range_yard.gd"
## Foundry loading apron. The shutter, stacked wood and glass are real shot colliders.
const GREEN := Color("80dfbc")
var signal_bar: MeshInstance3D
var _last_color := Color.TRANSPARENT


func _ready() -> void:
	_build_sky()
	_build_floor()
	_boundary()
	_foundry()
	# A short, open lane between two loading bays. Keep the aisle walkable.
	for side in [-1, 1]:
		_bay(side)
		# A short return of cargo protects the last few steps if a listener
		# finishes searching the shutter and turns back towards the gate.
		var stack := Vector3(side * 3.95, 1.24, -20.05)
		block(stack, Vector3(2.8, 2.48, 6.35), "Freight", "scrap_wall")
		for h in [0.15, 2.34]:
			_frame.box(Vector3(stack.x, h, stack.z), Vector3(2.87, 0.17, 6.42), STEEL)
		for bar in [-1.24, -0.21, 0.21, 1.24]:
			_frame.box(Vector3(stack.x + bar, 1.24, -16.84), Vector3(0.065, 2.18, 0.08), IRON)
		_frame.box(Vector3(stack.x, 1.82, -16.78), Vector3(0.78, 0.21, 0.035), PAINT)
		_frame.box(Vector3(side * 2.27, 0.016, -12.0), Vector3(0.09, 0.01, 22), PAINT)
		for i in 11:
			_frame.box(Vector3(side * 2.13, 0.02, -2.5 - 2 * i), Vector3(0.14, 0.01, 0.48), PAINT)
		block(Vector3(side * 10.0, 2.65, -24), Vector3(15.1, 5.3, 0.45), "Brick", "brick")
		for h in [0.19, 4.92, 5.25]:
			_frame.box(Vector3(side * 10.0, h, -23.68), Vector3(15.3, 0.15, 0.26), STEEL)
		for z in [-6, -10, -17, -21]:
			_frame.box(Vector3(side * 0.36, 0.021, z), Vector3(0.96, 0.01, 0.12), BONE,
					Basis(Vector3.UP, side * -0.65))
		_frame.box(Vector3(side * 2.49, 2.4, -23.55), Vector3(0.32, 4.8, 0.35), IRON)
		for j in 5:
			_frame.box(Vector3(side * 2.49, 0.39 + j * 0.43, -23.36), Vector3(0.32, 0.16, 0.025), PAINT)
		_lamp(Vector3(side * 6.8, 4.1, -13), HOT, 8.5)
		_lamp(Vector3(side * 2.55, 3.85, -22.6), GREEN, 6.8)
		# A steel return fence keeps a missed crossbow bolt from travelling out of the yard.
		block(Vector3(side * 14, 2.2, -10), Vector3(0.32, 4.4, 28), "Steel", "scrap_wall")
	block(Vector3(0, 2.3, 4), Vector3(29, 4.6, 0.3), "Brick", "brick")
	_pickup_bay()
	_frame.box(Vector3(0, 4.61, -23.6), Vector3(5.5, 1.2, 0.55), IRON)
	_sign("EXIT   02", Vector3(0, 4.65, -23.29), 0.0115, GREEN)
	signal_bar = _mesh(self, Vector3(0, 3.93, -23.3), Vector3(4.52, 0.13, 0.17), _paint(HOT, true))
	for i in 12:
		_frame.box(Vector3(-2.15 + 0.39 * i, 0.02, -23.3), Vector3(0.21, 0.019, 0.63), GREEN,
				Basis(Vector3.UP, -0.36))
	# A pane on a short return wall. Aim at the glass, sill or exposed brick separately.
	block(Vector3(8.9, 1.42, -10), Vector3(1.8, 2.84, 0.2), "Brick", "brick")
	_frame.box(Vector3(8.47, 3.12, -10), Vector3(2.72, 0.59, 0.38), IRON)
	_sign("GLASS", Vector3(8.47, 3.12, -9.8), 0.0058, BONE)
	_lamp(Vector3(7.0, 3.35, -8.5), Color("adcbed"), 4.7)
	_lamp(Vector3(0, 5.9, -10.5), Color("b0cbe6"), 10)
	_frame.finish(self, "LoadingBays", TownMesh.paint(0.64, 0.25))
	var glow := TownMesh.paint()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lit.finish(self, "GuideLights", glow)
	set_night(false)


## The escape should lead somewhere visible beyond the gate. This parked prop
## uses the existing pickup and a solid shot collider without any driving logic.
func _pickup_bay() -> void:
	block(Vector3(0, 2.7, -36), Vector3(14, 5.4, 0.4), "Brick", "brick")
	for side in [-1, 1]:
		block(Vector3(side * 6.8, 2.7, -30), Vector3(0.4, 5.4, 12), "Brick", "brick")
		_frame.box(Vector3(side * 2.27, 0.016, -27), Vector3(0.09, 0.01, 7), PAINT)
		for i in 3:
			_lit.box(Vector3(side * (1.1 + 2 * i), 4.32, -35.73), Vector3(1.78, 0.72, 0.04), HOT)
		_lamp(Vector3(side * 3, 3.9, -29), HOT, 7)
	var truck := block(Vector3(0.45, 0.925, -31.8), Vector3(2, 1.85, 5.2), "Steel", "",
			preload("res://assets/models/pickup.glb"))
	truck.rotation.y = -1.07


func _bay(side: int) -> void:
	var metal := side < 0
	var x := -9.5 if metal else 8.0
	var kind := "Steel" if metal else "Timber"
	var color := PAINT if metal else BONE
	block(Vector3(x, 1.8, -16), Vector3(5.0, 3.6, 0.24), kind, "gun_metal" if metal else "siding")
	for i in 2:
		var edge := x + (i * 2 - 1) * 2.45
		_frame.box(Vector3(edge, 2.16, -15.98), Vector3(0.23, 4.32, 0.5), STEEL)
		for j in 7:
			_frame.box(Vector3(edge, 0.24 + j * 0.36, -15.71), Vector3(0.21, 0.16, 0.034), PAINT)
	for i in 13:
		_frame.box(Vector3(x, 0.14 + 0.27 * i, -15.879), Vector3(4.7, 0.025, 0.002),
				STEEL if metal else Color("3b2716"))
	_frame.box(Vector3(x, 4.04, -16.0), Vector3(5.3, 0.93, 0.72), IRON)
	_frame.box(Vector3(x, 4.49, -15.89), Vector3(5.58, 0.1, 1.18), color)
	_lit.box(Vector3(x, 3.53, -15.65), Vector3(3.85, 0.05, 0.08), HOT)
	_sign("STEEL" if metal else "TIMBER", Vector3(x, 4.02, -15.61), 0.0105, color)
	for side_x in [-1, 1]:
		for side_y in [-1, 1]:
			var corner := Vector3(x + side_x * 0.79, 1.85 + side_y * 0.81, -15.877)
			_frame.box(corner + Vector3.LEFT * side_x * 0.23, Vector3(0.56, 0.094, 0.002), color)
			_frame.box(corner + Vector3.DOWN * side_y * 0.23, Vector3(0.094, 0.56, 0.002), color)
	_frame.box(Vector3(x, 1.85, -15.877), Vector3(0.33, 0.33, 0.002), color, Basis(Vector3.BACK, PI / 4))


func _sign(words: String, where: Vector3, scale_px: float, ink: Color) -> void:
	var sign := Label3D.new()
	sign.position = where
	sign.text = words
	sign.font_size = 74
	sign.pixel_size = scale_px
	sign.modulate = ink
	sign.outline_size = 0
	sign.shaded = false
	add_child(sign)


func set_signal(ink: Color) -> void:
	if ink != _last_color:
		_last_color = ink
		signal_bar.material_override = _paint(ink, true)
