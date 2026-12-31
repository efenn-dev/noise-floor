class_name FrontGardens
extends RefCounted
## One side of the block has gone to seed. Work from the real, surviving
## frontage keys so a salvaged wall takes its ivy, bicycle or trellis with it.

const RUBBER := Color("27292a")
const PAINT := [Color("2e625c"), Color("944632"), Color("485871"), Color("6b723f")]
const GREEN := [Color("556632"), Color("687438"), Color("879143"), Color("314b37")]
const NOTES := ["JUNE,\nAT THE MILL\n— MA", "GONE\nTO GET DAD", "KEEP\nTHE LIGHT ON", "BACK\nBY SIX", "SAM,\nWE GOT OUT"]
var _fronts := {}
var _detail: StreetDetail


func _init(detail: StreetDetail) -> void:
	_detail = detail


func index_house(house: Dictionary, walls: Dictionary) -> void:
	var door: Vector2i = house.door_cell
	var seed := absi(String(house.name).hash())
	var side: int = house.door_side
	var first := true
	for cell: Vector2i in house.cells:
		if cell.x != door.x or cell == door:
			continue
		var key := BuildGrid.key_for_wall_edge(cell, side)
		_fronts[key] = [house.east, seed, first, house.name]
		# Every plan has a solid panel in the middle. Mark just the first
		# solid bay for a memento, irrespective of the plan's mirroring.
		if walls.has(key):
			first = false


func dress(body: StaticBody3D, key: String, window: bool) -> void:
	if not _fronts.has(key):
		return
	var info: Array = _fronts[key]
	var seed: int = info[1]
	# Canonical west edges face +X. The east row looks the other way.
	var face := StreetDetail.frontage(body, "StreetSide", Vector3.DOWN * body.position.y, PI if info[0] else 0.0)
	var colour: Color = PAINT[seed % PAINT.size()]
	if window:
		_shutters(face, colour, seed)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var bed := TownMesh.new()
	var growth := TownMesh.new()
	var story: int = seed % 7
	if info[3] == "house_0_w":
		story = 0
	if info[3] == "house_0_e":
		story = 1
	if info[2] and story == 0:
		_bicycle(bed)
	elif info[2] and story == 1:
		_quilt(bed, colour)
	elif info[2] and story == 2:
		_notices(bed)
	else:
		_lattice(bed, growth, rng)
	# Wild rosettes and seed heads. The bike has only a few weeds at the tyres.
	var count := 3 if info[2] and story == 0 else rng.randi_range(8, 13)
	for i in count:
		var foot := Vector3(rng.randf_range(-0.80, 0.80), 0.015, rng.randf_range(0.24, 0.52))
		rosette(growth, foot, rng, rng.randf_range(0.17, 0.42))
		if i % 2 == 0 and count > 3:
			flower(growth, foot, rng)
	var objects := _detail.fine(bed, face, "LeftBehind", _detail.paint)
	if info[2] and story == 2:
		var words: String = NOTES[seed % NOTES.size()]
		var note := StreetDetail.lettering(objects, words, Vector3(-0.1, 1.54, 0.13), 0.104, StreetDetail.INK, 16)
		note.rotation.z = -0.045
	_detail.fine(growth, face, "Overgrowth", _detail.leaves)


func _shutters(parent: Node3D, paint: Color, seed: int) -> void:
	var b := TownMesh.new()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.896 * s, 1.65, 0.149)
		if seed % 5 == 0 and s > 0:
			for t: float in [-0.52, 0.52]:
				b.box(at + Vector3(-0.06, t, 0), Vector3(0.105, 0.05, 0.08), StreetDetail.INK)
			continue
		b.box(at, Vector3(0.195, 1.46, 0.07), paint.darkened(0.25))
		for i in 10:
			if seed % 3 == 0 and i == 3:
				continue
			b.mark(at + Vector3(0, -0.57 + i * 0.128, 0.037), 0.154, 0.098, paint)
		for t: float in [-0.43, 0.43]:
			b.mark(at + Vector3(0, t, 0.04), 0.20, 0.06, StreetDetail.INK)
	if seed % 3 != 1:
		b.box(Vector3(0, 2.48, 0.17), Vector3(1.95, 0.13, 0.15), paint)
		b.box(Vector3(0, 2.56, 0.21), Vector3(1.99, 0.045, 0.23), StreetDetail.IVORY)
	b.finish(parent, "Shutters", _detail.paint, 64.0)


static func rosette(b: TownMesh, p: Vector3, rng: RandomNumberGenerator, height: float) -> void:
	for i in 10:
		var out := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + p.x)
		var across := out.cross(Vector3.UP) * height * 0.24
		var tip := p + (out * rng.randf_range(0.27, 0.78) + Vector3.UP * rng.randf_range(0.5, 1.3)) * height
		var mid := p.lerp(tip, 0.58) + Vector3.UP * height * 0.24
		var colour: Color = GREEN[rng.randi_range(0, 3)]
		b.face(p, mid - across, tip, mid + across, colour.lightened(i * 0.017))


static func flower(b: TownMesh, p: Vector3, rng: RandomNumberGenerator) -> void:
	var head := p + Vector3(rng.randf_range(-0.21, 0.21), rng.randf_range(0.41, 0.79), 0.07)
	var edge := Vector3.RIGHT * 0.009
	b.face(p - edge, p + edge, head + edge, head - edge, GREEN[0])
	var tint := StreetDetail.GOLD if rng.randf() < 0.68 else StreetDetail.IVORY
	for i in 7:
		var ray := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 7.0)
		var wing := ray.cross(Vector3.BACK) * 0.019
		b.face(head, head + ray * 0.041 + wing, head + ray * 0.066 + Vector3.BACK * 0.018,
				head + ray * 0.041 - wing, tint)
	b.mark(head + Vector3.BACK * 0.014, 0.039, 0.04, StreetDetail.OXIDE, 0.7)


static func _lattice(b: TownMesh, vines: TownMesh, rng: RandomNumberGenerator) -> void:
	var wood := Color("73533c")
	var height := rng.randf_range(1.1, 2.48)
	for i in 5:
		b.box(Vector3(i * 0.34 - 0.68, height * 0.5, 0.131), Vector3(0.037, height, 0.047), wood)
	for i in 6:
		b.box(Vector3(0, (i + 0.8) * height / 6.0, 0.165), Vector3(1.48, 0.034, 0.028), wood.lightened(0.12))
	for j in 5:
		var base := j * 0.33 - 0.66
		var peak := height * rng.randf_range(0.48, 1.04)
		for i in 16:
			var y := peak * i / 16.0
			var pt := Vector3(base + 0.13 * sin(5 * y + j), y, rng.randf_range(0.18, 0.25))
			var tint: Color = GREEN[rng.randi_range(0, 3)]
			var size := rng.randf_range(0.07, 0.16)
			var dx := Vector3.RIGHT * size
			var dy := Vector3.UP * size
			vines.face(pt - dy, pt + dx, pt + dy * 0.4 + Vector3.BACK * 0.07, pt - dx, tint)


## A sun-faded patchwork quilt left over a rail. The loops show the weight
## of the cloth and keep the pinwheel blocks off the siding.
static func _quilt(b: TownMesh, paint: Color) -> void:
	b.box(Vector3(0, 2.06, 0.2), Vector3(1.9, 0.05, 0.06), StreetDetail.INK)
	for x: float in [-0.85, 0.85]:
		b.box(Vector3(x, 2.06, 0.15), Vector3(0.05, 0.09, 0.13), StreetDetail.INK)
	for i in 7:
		var z := 0.226 + 0.019 * sin(i * 2.0)
		var mid := Vector3((i - 3) * 0.22, 1.458 + 0.029 * cos(i), z)
		b.mark(mid, 0.223, 1.21, StreetDetail.IVORY.darkened(0.02 * (i % 3)))
		b.box(Vector3(mid.x, 2.06, z + 0.025), Vector3(0.036, 0.098, 0.042), StreetDetail.GOLD)
		for j in 5:
			var p := mid + Vector3(0, (j - 2) * 0.22, 0.005)
			b.mark(p, 0.149, 0.149, paint if (i + j) % 2 else StreetDetail.OXIDE, PI / 4)
			b.mark(p + Vector3.BACK * 0.003, 0.058, 0.058, StreetDetail.IVORY)
		b.mark(mid + Vector3(0, -0.572, 0.004), 0.22, 0.036, paint)


static func _bicycle(b: TownMesh) -> void:
	var red := Color("ba5036")
	for x: float in [-0.54, 0.54]:
		var hub := Vector3(x, 0.328, 0.31)
		b.ring(hub, 0.326, 0.041, RUBBER, 28)
		b.ring(hub + Vector3.BACK * 0.002, 0.285, 0.016, StreetDetail.IVORY, 28)
		for i in 9:
			b.mark(hub, 0.55, 0.006, StreetDetail.STEEL, PI * i / 9.0)
		b.box(hub, Vector3(0.068, 0.068, 0.079), StreetDetail.INK)
	var rear := Vector3(-0.54, 0.328, 0.324)
	var pedal := Vector3(-0.105, 0.296, 0.325)
	var seat := Vector3(-0.263, 0.844, 0.242)
	var bar := Vector3(0.344, 0.819, 0.242)
	b.rod(rear, pedal, 0.028, red)
	b.rod(pedal, seat, 0.043, red)
	b.rod(rear, seat, 0.026, red)
	b.rod(seat, bar, 0.041, red)
	b.rod(pedal, bar, 0.046, red)
	b.rod(Vector3(0.54, 0.328, 0.324), bar, 0.04, red)
	b.rod(bar, bar + Vector3(0.07, 0.18, 0), 0.028, StreetDetail.STEEL)
	b.box(bar + Vector3(0.07, 0.18, 0), Vector3(0.035, 0.035, 0.28), RUBBER)
	b.box(seat + Vector3(-0.022, 0.044, 0), Vector3(0.24, 0.068, 0.147), RUBBER)
	b.ring(pedal + Vector3.BACK * 0.03, 0.105, 0.021, StreetDetail.STEEL)
	b.rod(pedal + Vector3.BACK * 0.03, pedal + Vector3(0.09, -0.102, 0.04), 0.02, StreetDetail.STEEL)
	b.box(pedal + Vector3(0.09, -0.102, 0.07), Vector3(0.064, 0.032, 0.09), RUBBER)


static func _notices(b: TownMesh) -> void:
	var at := Vector3(-0.1, 1.54, 0.112)
	b.mark(at, 0.89, 0.59, StreetDetail.IVORY, -0.045)
	for side: float in [-1.0, 1.0]:
		b.mark(at + Vector3(side * 0.36, 0.26, 0.009), 0.13, 0.051, StreetDetail.GOLD, side * -0.56)
		b.mark(at + Vector3(side * 0.37, -0.23, 0.009), 0.12, 0.04, StreetDetail.STEEL, side * 0.24)
