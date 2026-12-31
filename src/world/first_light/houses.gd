class_name StreetHouses
extends RefCounted
## Follow the plan that actually loaded, including cut-outs and skipped houses.
## The slab below each new roof still owns the original ceiling and collision.

const EAVE := TownView.WALL_TOP + TownView.ROOF
const TAR := Color("303538")
const LEAD := Color("576062")
const IVORY := Color("d1c6a8")
const WOOD := Color("754b39")
const TRIM := [Color("365358"), Color("8c4936"), Color("405849"), Color("3b4653")]
const SIDING := [Color("99b7b6"), Color("c5aa82"), Color("9fa391"), Color("97a6c0")]

var _boards := TownMesh.paint()
var _iron := TownMesh.paint(0.48, 0.32)
var _felt := TownMesh.paint()
var _roofs: Array[MeshInstance3D] = []
var _wall_tints := {}


func add_street(parent: Node3D, houses: Array) -> void:
	for house: Dictionary in houses:
		var seed := absi(str(house["name"]).hash())
		var boards := TownMesh.new()
		var felt := TownMesh.new()
		# Group equal, contiguous rows. Plan C gets a second lower roof over its wing.
		var strips := {}
		var g := BuildGrid.GRID
		for c: Vector2i in house["cells"]:
			var row: Vector2i = strips.get(c.x, Vector2i(c.y, c.y))
			strips[c.x] = Vector2i(mini(c.y, row.x), maxi(c.y, row.y))
		var rows := strips.keys()
		rows.sort()
		var i := 0
		while i < rows.size():
			var x: int = rows[i]
			var ends: Vector2i = strips[x]
			var stop := x + 1
			i += 1
			while i < rows.size() and rows[i] == stop and strips[stop] == ends:
				stop += 1
				i += 1
			var mid := Vector3((x + stop) * 0.5 * g, EAVE, (ends.x + ends.y + 1) * g * 0.5)
			var width := (stop - x) * g
			var length := (ends.y - ends.x + 1) * g
			var end_on := (seed % 3 == 0 or width < 5.0)
			_gable(boards, felt, mid, width, length, end_on, seed)
		if house.has("door_cell") and house.has("east"):
			var door: Vector2i = house["door_cell"]
			var side := 1.0 if house["east"] else -1.0
			var front := Vector3((door.x + 0.5 - 0.5 * side) * g, EAVE, (door.y + 0.5) * g)
			_porch(boards, front, side, seed)
		boards.finish(parent, "Fascia", _boards, 165.0)
		_roofs.append(felt.finish(parent, "Pitch", _felt, 175.0))


func season(id: String) -> void:
	for roof in _roofs:
		roof.material_override = SeasonLook.roof_material("winter") if id == "winter" else _felt


func _gable(b: TownMesh, skin: TownMesh, mid: Vector3, width: float, length: float,
		end_on: bool, seed: int) -> void:
	var across := Vector3.RIGHT if end_on else Vector3.BACK
	var along := Vector3.BACK if end_on else Vector3.RIGHT
	var span := (width if end_on else length) * 0.5 + 0.41
	var depth := (length if end_on else width) * 0.5 + 0.39
	var rise := clampf(span * (0.31 + (seed % 4) * 0.047), 0.85, 1.97)
	var ridge := mid + Vector3.UP * rise
	var tiles: Color = [Color("38464f"), Color("544d49"), Color("464b49"), Color("63483d")][seed % 4]
	var panel: Color = TRIM[seed % 4]
	var angle := atan2(rise, span)
	var slope := Vector2(span, rise).length()
	for side: float in [-1.0, 1.0]:
		var end := mid + along * depth * side
		var edge := mid + across * span * side
		var turn := Basis(Vector3.BACK if end_on else Vector3.RIGHT, angle * side * (-1.0 if end_on else 1.0))
		var roof_size := Vector3(slope, 0.12, depth * 2) if end_on else Vector3(depth * 2, 0.12, slope)
		skin.box((edge + ridge) / 2.0 + Vector3.UP * 0.045, roof_size, tiles, turn)
		# The shadow lines are shingle courses, not a light or a decal per row.
		for j in range(1, 9):
			var seam := edge.lerp(ridge, j / 9.0) + Vector3.UP * 0.116
			skin.rod(seam - along * depth, seam + along * depth, 0.033, tiles.darkened(0.24))
		b.rod(edge - along * depth, edge + along * depth, 0.175, IVORY)
		b.rod(edge - along * depth + Vector3.DOWN * 0.14, edge + along * depth + Vector3.DOWN * 0.14, 0.105, LEAD)
		var peak := end + Vector3.UP * rise
		# Two slopes meet a closed gable. Lapped boards, bargeboards, a louvred attic vent.
		for j in 8:
			var half := span * (1.0 - (j + 0.40) / 8.0)
			var row := end + Vector3.UP * ((j + 0.5) * rise / 8.0) - along * side * 0.08
			b.box(row, across * (2 * half) + along * 0.095 + Vector3.UP * (rise / 8.0 + 0.01),
					panel.lightened(0.12 if j % 2 else 0.16))
		for s: float in [-1.0, 1.0]:
			b.rod(end + across * span * s, peak, 0.16, IVORY)
		b.rod(end - across * span, end + across * span, 0.17, IVORY)
		var vent := end + Vector3.UP * rise * 0.43
		b.box(vent, across * 0.78 + Vector3.UP * 0.47 + along * 0.066, TAR)
		for j in 4:
			b.rod(vent - across * 0.36 + Vector3.UP * (j * 0.10 - 0.13) + along * 0.05 * side,
					vent + across * 0.36 + Vector3.UP * (j * 0.10 - 0.13) + along * 0.05 * side, 0.04, LEAD)
	skin.rod(ridge - along * depth + Vector3.UP * 0.07, ridge + along * depth + Vector3.UP * 0.07, 0.16, TAR)
	if seed % 3 == 1 and width >= 5.0:
		# Crooked rooftop TV aerials, with a few missing elements.
		var mast := ridge - along * depth * 0.44
		var top := mast + Vector3(0.19, 1.79, -0.14)
		b.rod(mast, top, 0.049, LEAD)
		b.rod(top - across * 0.93, top + across * 0.93, 0.039, TAR)
		for i in 7:
			if (seed + i) % 6 == 0:
				continue
			var center := top + across * (0.28 * i - 0.84)
			var arm := along * (0.79 - i * 0.066) + Vector3.UP * (0.04 if i != 2 else 0.26)
			b.rod(center - arm, center + arm, 0.032, LEAD)
	if seed % 4 != 1 and width >= 5.0:
		var flue := mid + along * depth * 0.54 - across * span * 0.37
		b.box(flue + Vector3.UP * (rise * 0.5 + 0.29), Vector3(0.78, rise + 0.58, 0.58), WOOD)
		b.box(flue + Vector3.UP * (rise + 0.53), Vector3(0.91, 0.13, 0.74), TAR)
		for s: float in [-0.19, 0.19]:
			b.pipe(flue + Vector3(s, rise + 0.59, 0), 0.105, 0.24, LEAD)


func _porch(b: TownMesh, front: Vector3, side: float, seed: int) -> void:
	if seed % 3 == 0:
		# Little timber pediment with a sunburst above a clear door swing.
		var lip := front + Vector3(-side * 1.13, -0.42, 0)
		var peak := lip + Vector3.UP * 0.71
		for s: float in [-1.0, 1.0]:
			var end := lip + Vector3.BACK * (1.26 * s)
			b.rod(end, peak, 0.105, IVORY)
			b.box((end + peak) * 0.5 + Vector3(side * 0.54, 0.007, 0), Vector3(1.11, 0.1, 1.455),
					TRIM[seed % 4], Basis(Vector3.RIGHT, s * 0.513))
			b.rod(end, end + Vector3.RIGHT * side * 1.05, 0.092, WOOD)
			for i in 3:
				b.rod(lip, peak.lerp(end, (i + 0.42) * 0.29), 0.039, IVORY)
		b.box(lip, Vector3(0.12, 0.119, 2.65), IVORY)
		return
	var run := 0.93 if seed % 2 else 0.72
	var center := front - Vector3(side * run * 0.57, 0.28 if seed % 3 == 2 else 0.39, 0)
	var turn := Basis(Vector3.BACK, 0.21 * side)
	b.box(center, Vector3(run, 0.095, 2.46), TRIM[(seed + 1) % 4], turn)
	b.rod(center + Vector3(-side * run * 0.5, -0.11, 1.23),
			center + Vector3(-side * run * 0.5, -0.11, -1.23), 0.085, IVORY)
	for s: float in [-1.0, 1.0]:
		var brace := front + Vector3(-side * 0.16, -0.26, 1.06 * s)
		b.rod(brace, brace + Vector3(-side * 0.59, -0.21, 0), 0.075, LEAD)
	# Small ribbed steel canopy over the entry, suspended from the eaves.
	for i in 9:
		b.box(center + Vector3(0, 0.046, i * 0.28 - 1.12), Vector3(run, 0.048, 0.046), LEAD, turn)
	if seed % 3 == 2:
		for i in 12:
			var stripe: Color = IVORY if i % 2 == 0 else TRIM[(seed + 1) % 4]
			b.box(center + Vector3(-side * run * 0.5, -0.165, i * 0.20 - 1.10),
					Vector3(0.045, 0.165, 0.199), stripe)


## Tint only a piece's own override. Shared materials and simulated visibility stay untouched.
func dress_piece(body: StaticBody3D, style: String, key: String) -> void:
	if style == "siding":
		var lot := roundi((body.position.z - TownPlan.FIRST_LOT_Z) / TownPlan.LOT_SPACING)
		var tint: Color = SIDING[posmod(lot * 3 + (1 if body.position.x > 0.0 else 0), 4)]
		if not _wall_tints.has(tint):
			_wall_tints[tint] = Surfaces.material("siding", 2.5, tint)
		for child in body.get_children():
			if child is MeshInstance3D and child.material_override == BuildView.town_material("siding"):
				child.material_override = _wall_tints[tint]
	var glass := body.get_node_or_null("Glass") as MeshInstance3D
	if glass == null:
		return
	var frame := TownMesh.new()
	var size := (glass.mesh as BoxMesh).size
	var p := glass.position
	var factory := style in ["factory", "corrugated", "park_brick"]
	var finish := LEAD if factory else IVORY
	for side: float in [-1.0, 1.0]:
		frame.box(p + Vector3(side * (size.x * 0.5 + 0.037), 0, 0), Vector3(0.10, size.y + 0.15, 0.25), finish)
		frame.box(p + Vector3(0, side * (size.y * 0.5 + 0.037), 0), Vector3(size.x + 0.22, 0.095, 0.25), finish)
	frame.box(p - Vector3.UP * (size.y * 0.5 + 0.084), Vector3(size.x + 0.33, 0.072, 0.35), LEAD)
	frame.finish(body, "Casing", _boards, 60.0)
	# Only these thin dividers disappear with the glass. Keep the climbing opening clear.
	var muntins := TownMesh.new()
	var variant := 3 if factory else posmod(key.hash(), 3)
	var color := TAR if factory else finish.darkened(0.26)
	var cross_y := size.y * 0.23 if variant == 1 else 0.0
	muntins.box(Vector3.UP * cross_y, Vector3(size.x, 0.037, 0.055), color)
	var count := [1, 0, 2, 3][variant] as int
	for i in count:
		var x := size.x * ((i + 1.0) / (count + 1.0) - 0.5)
		muntins.box(Vector3.RIGHT * x, Vector3(0.032, size.y, 0.053), color)
	var bars := muntins.finish(glass, "Dividers", _iron, 48.0)
	bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pane := glass.material_override as StandardMaterial3D
	pane.albedo_color = Color(0.40, 0.575, 0.62, 0.18)
	pane.roughness = 0.14
