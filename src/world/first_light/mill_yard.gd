class_name MillYard
extends RefCounted
## Four dispatch bays and a pair of steam mains. The doors move between
## seeds, so the lintels follow the plan. The racks land on both roofs.

const BAY := [Color("94402a"), Color("336569"), Color("926322"), Color("405476")]
const ZINC := Color("81918e")


func setup(parent: Node3D, plan: Dictionary, detail: StreetDetail) -> void:
	var halls: Array = plan.warehouses
	for i in halls.size():
		var wh: Dictionary = halls[i]
		var r: Rect2 = wh.rect
		var cell: Vector2i = wh.door_cells[0]
		var front := Vector3(r.position.x if wh.east else r.end.x, 0, (cell.y + 1) * BuildGrid.GRID)
		var dock := StreetDetail.frontage(parent, "Dispatch_" + str(i + 1), front, -PI / 2 if wh.east else PI / 2)
		var mid := dock.to_local(Vector3(r.get_center().x, 0, r.get_center().y))
		var b := TownMesh.new()
		var trim: Color = BAY[i % BAY.size()]
		b.box(Vector3(mid.x, 5.14, 0.35), Vector3(r.size.y + 0.89, 0.38, 0.25), trim)
		b.box(Vector3(mid.x, 4.871, 0.135), Vector3(r.size.y + 0.22, 0.143, 0.112), StreetDetail.INK)
		# The roller is stuck open. Channel, shadow line, exposed slats and an ochre lip.
		b.box(Vector3(0, 3.83, 0.129), Vector3(4.59, 1.93, 0.124), StreetDetail.INK)
		for j in 8:
			b.box(Vector3(0, 2.984 + 0.216 * j, 0.212), Vector3(4.12, 0.191, 0.076),
					ZINC.darkened(0.13 if j % 2 else 0.07))
		b.box(Vector3(0, 2.91, 0.24), Vector3(4.33, 0.185, 0.235), StreetDetail.GOLD)
		for j in 9:
			var p := Vector3(-1.98 + j * 0.463, 2.824, 0.362)
			var slant := Vector3(-0.108, 0.172, 0)
			var across := Vector3.RIGHT * 0.2
			b.face(p, p + across, p + across + slant, p + slant, StreetDetail.INK)
		b.box(Vector3(0, 4.61, 1.12), Vector3(5.11, 0.16, 2.35), trim, Basis(Vector3.RIGHT, 0.094))
		for s: float in [-1.0, 1.0]:
			b.rod(Vector3(2.37 * s, 4.94, 0.18), Vector3(2.37 * s, 4.49, 2.22), 0.068, StreetDetail.INK)
			for j in 2:
				var p := Vector3(s * (3.43 + j * 1.88), 3.94, 0.137)
				b.box(p, Vector3(1.67, 1.16, 0.135), StreetDetail.INK)
				for k in 5:
					b.box(p + Vector3(0, k * 0.216 - 0.45, 0.108), Vector3(1.58, 0.082, 0.19),
							StreetDetail.STEEL, Basis(Vector3.RIGHT, 0.41))
		var sign := Vector3(0, 5.81, 0.227)
		b.box(sign, Vector3(4.29, 1.28, 0.19), trim)
		b.box(sign + Vector3.UP * 0.634, Vector3(4.36, 0.084, 0.24), StreetDetail.IVORY)
		StreetDetail.lettering(dock, "BAY   %02d" % (i + 1), sign + Vector3.BACK * 0.11, 0.845, StreetDetail.IVORY, 105)
		for s: float in [-1.0, 1.0]:
			b.rod(sign + Vector3(1.81 * s, 0.55, 0), sign + Vector3(1.81 * s, -0.59, -1.08), 0.077, StreetDetail.INK)
		_extractors(b, mid, trim, i)
		b.finish(dock, "Dock", detail.enamel, 180.0)
	# Bridge one pair only. An open sky frames the water tower between the rows.
	if halls.size() >= 2:
		_rack(parent, halls[0].rect, halls[1].rect, detail)


static func _extractors(b: TownMesh, mid: Vector3, tint: Color, index: int) -> void:
	var roof := ParkView.TOP + ParkView.ROOF
	for i in (3 if index % 2 else 2):
		var p := Vector3(mid.x - 5.8 + i * 3.64, roof, -6.96)
		var height := 2.44 + (index + i) % 3 * 0.84
		b.pipe(p, 1.18, height, tint)
		b.pipe(p + Vector3.UP * height, 1.21, 0.47, ZINC, 0.48)
		b.pipe(p + Vector3.UP * (height + 0.47), 0.57, 0.37, StreetDetail.INK)
		b.pipe(p + Vector3.UP * (height + 0.84), 0.92, 0.26, StreetDetail.STEEL, 0.24)
		b.box(p + Vector3.UP * (height + 1.095), Vector3(0.41, 0.038, 0.41), StreetDetail.INK)
		for y: float in [0.14, 0.58, height - 0.15]:
			b.pipe(p + Vector3.UP * y, 1.21, 0.13, StreetDetail.INK if y < 0.51 else ZINC)


static func _rack(parent: Node3D, a: Rect2, b: Rect2, detail: StreetDetail) -> void:
	var rails := TownMesh.new()
	var start := a.end.x - 1.36
	var end := b.position.x + 1.36
	var z := maxf(a.position.y, b.position.y) + 2.52
	var roof := ParkView.TOP + ParkView.ROOF
	for x: float in [start, end]:
		for offset: float in [-0.87, 0.87]:
			rails.box(Vector3(x, roof + 1.04, z + offset), Vector3(0.25, 2.12, 0.25), StreetDetail.STEEL)
		rails.box(Vector3(x, 7.12, z), Vector3(0.44, 0.24, 2.18), StreetDetail.OXIDE)
	for s: float in [-1.0, 1.0]:
		var off := z + 0.87 * s
		for y: float in [7.31, 8.71]:
			rails.box(Vector3(0, y, off), Vector3(end - start + 0.24, 0.156, 0.17), StreetDetail.OXIDE)
		var step := (end - start) / 16.0
		for j in 16:
			var from := Vector3(start + step * j, 7.31 if j % 2 == 0 else 8.71, off)
			rails.rod(from, from + Vector3(step, 1.4 if j % 2 == 0 else -1.4, 0), 0.093, StreetDetail.STEEL)
		var pipe := Vector3(0, 7.91, z + s * 0.35)
		rails.box(pipe, Vector3(end - start, 0.48, 0.48), StreetDetail.GOLD if s > 0 else ZINC)
		for j in 9:
			rails.box(pipe + Vector3.RIGHT * (start + step * 2 * j), Vector3(0.136, 0.58, 0.58), StreetDetail.INK)
		for x: float in [start, end]:
			rails.box(pipe + Vector3(x, -1.24, 0), Vector3(0.48, 2.85, 0.48), StreetDetail.STEEL)
	rails.finish(parent, "SteamBridge", detail.enamel, 204.0)
