class_name NoiseField
extends RefCounted
## Every sound in the world this tick, and how loud each one is wherever a zombie stands.
##   heard level = loudness - 20 * log10(max(distance, 1)) - 10 * (walls in between)
## F5: a soundproof wall counts as two walls for sound (BuildGrid.edge_sound); heard_radii() turns the formula
## round for the build ghost's rings: how far each way a sound carries before it's too quiet to hear.
## Continuous sounds: machines while they work and generators while they run (a muffler takes 15 off). One-off sounds: footsteps,
## pipe hits, zombies bashing and wrecking things. One-offs stay audible for HEAR_WINDOW so every
## zombie (they listen every HEAR_WINDOW) gets one chance to hear each.
## Walls are built walls, closed doors, barricades and whole windows on the 2 m grid. Since W1a the
## town's houses are made of the same pieces, so they muffle too.

const HEAR_WINDOW := 0.5
const RADII := 32         # F5: directions heard_radii() looks in
const HEARD_MAX := 400.0  # F5: rays stop here (the map is 720 m across: past this a sound is heard everywhere)
const DRAW_TIME := 1.5  # one-offs stay in `recent` this long so the overlay can show them

var data: GameData
## Set by SimWorld (M12): Dampened Gears makes machines quieter.
var skills: Skills
var build: BuildGrid
## {pos: Vector3, loudness: float, key: String (piece key or ""), kind: String}
var continuous: Array = []
var recent: Array = []  # one-offs, each with an extra "age" in seconds
var _pending: Array = []
var actor := 0  # co-op C: the player whose doing a new one-off is (SimWorld's active player); kept on it as "by"
var told := -1  # co-op C: the joiner who already heard a new one-off on their own PC (-1 = nobody); kept as "told"
## M16: dB every sound carries farther by right now: on cold, still nights (autumn +3, winter +6 in
## data/seasons.json "hearing_night"), 0 otherwise. Set by SimWorld every tick. level() adds it, and every
## listener (zombies, the Director's heat, noise sensors, the overlay's rings) goes through level().
var carry_bonus := 0.0
## Horde brains (an experiment, OFF by default; HordeMind): while `track_life` is on, every one-off sound people make
## (not zombies, machines or traps: data/horde_brains.json life "not") is remembered for life "seconds" in `life`
## ({pos, t}), so a zombie's brain can tell a busy place from a machine nobody is near (life_level). Off, nothing is
## kept and nothing else changes.
var track_life := false
var life: Array = []
var _life_clock := 0.0
const LIFE_MERGE := 3.0  # metres: a sound this close to the last one remembered, within LIFE_MERGE_S, adds nothing
const LIFE_MERGE_S := 1.0


func _init(p_data: GameData, p_build: BuildGrid) -> void:
	data = p_data
	build = p_build


static func heard_level(loudness: float, distance: float, walls: int) -> float:
	return loudness - 20.0 * log(maxf(distance, 1.0)) / log(10.0) - 10.0 * walls


## M16: how loud a sound is to a listener now: heard_level plus tonight's carry_bonus. The one place the
## season's bonus is added.
func level(loudness: float, distance: float, walls: int) -> float:
	return heard_level(loudness, distance, walls) + carry_bonus


## Queues a one-off sound; it becomes audible on the next tick.
func emit(pos: Vector3, loudness: float, kind: String, key: String = "") -> void:
	_pending.append({"pos": pos, "loudness": loudness, "key": key, "kind": kind, "age": 0.0, "by": actor, "told": told})


func emit_kind(pos: Vector3, kind: String) -> void:
	emit(pos, float(data.noise["sounds"][kind]), kind)


## Once per tick: lists the machines that are working, ages one-offs and takes in new ones.
func refresh(factory: Factory, dt: float, power: PowerGrid = null, vehicles: Vehicles = null) -> void:
	continuous.clear()
	if power != null:
		continuous.append_array(power.noise_sources())  # running generators
	if vehicles != null:
		continuous.append_array(vehicles.noise_sources())  # running car engines
	var quiet := machine_quiet()  # P2: once per tick (Skills.bonus walks skills, perks and gear)
	for cell: Vector2i in factory.machines:
		var m: Factory.Machine = factory.machines[cell]
		if m.crafting and m.powered and not m.frozen:  # M15: a stopped machine (brownout, quiet mode) is silent; M16: a frozen planter too
			continuous.append({"pos": BuildGrid.cell_mid(cell, 1.0),
					"loudness": machine_loudness(m, quiet), "key": "o:%d:%d" % [cell.x, cell.y], "kind": m.id})
	var kept := []
	for s: Dictionary in recent:
		s["age"] += dt
		if s["age"] < DRAW_TIME:
			kept.append(s)
	recent = kept
	if track_life:
		_remember_life(dt)
	recent.append_array(_pending)
	_pending.clear()


## Horde brains: notes this tick's new one-offs that people made, and forgets those older than life "seconds".
func _remember_life(dt: float) -> void:
	_life_clock += dt
	var cfg: Dictionary = data.horde.get("life", {})
	var keep := float(cfg.get("seconds", 30.0))
	while not life.is_empty() and _life_clock - float(life[0]["t"]) > keep:
		life.pop_front()
	var lifeless: Array = cfg.get("not", [])
	for s: Dictionary in _pending:
		if s["kind"] in lifeless:
			continue
		if not life.is_empty():
			var last: Dictionary = life.back()
			if _life_clock - float(last["t"]) < LIFE_MERGE_S and _flat(last["pos"], s["pos"]) < LIFE_MERGE:
				continue  # footsteps every few tenths of a second: one is enough
		life.append({"pos": s["pos"], "t": _life_clock})


## Horde brains: how busy with people the place round `at` has been lately, 0..1: the people's sounds remembered
## within life "radius" metres, over life "full".
func life_level(at: Vector3) -> float:
	if life.is_empty():
		return 0.0
	var cfg: Dictionary = data.horde.get("life", {})
	var r := float(cfg.get("radius", 15.0))
	var r2 := r * r
	var n := 0
	for e: Dictionary in life:
		var p: Vector3 = e["pos"]
		if (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z) <= r2:
			n += 1
	return minf(1.0, n / maxf(1.0, float(cfg.get("full", 3))))


## Horde brains: like loudest_heard, but the `count` loudest sounds a listener at `at` hears over `threshold`, loudest
## first (each a copy with "heard"), leaving out the sound whose key is `skip` (a zombie doesn't answer its own groan).
func heard_list(at: Vector3, threshold: float, count: int = 2, skip: String = "") -> Array:
	var out: Array = []
	for s: Dictionary in continuous + recent:
		if s.has("age") and s["age"] >= HEAR_WINDOW:
			continue
		if skip != "" and s["key"] == skip:
			continue
		var d := Vector2(s["pos"].x - at.x, s["pos"].z - at.z).length()
		var open := level(s["loudness"], d, 0)
		if open < threshold or (out.size() >= count and open <= float(out.back()["heard"])):
			continue
		var heard := open - 10.0 * walls_between(s["pos"], at)
		if heard < threshold or (out.size() >= count and heard <= float(out.back()["heard"])):
			continue
		var e := s.duplicate()
		e["heard"] = heard
		var i := out.size()
		while i > 0 and float(out[i - 1]["heard"]) < heard:
			i -= 1
		out.insert(i, e)
		if out.size() > count:
			out.pop_back()
	return out


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## `quiet` is machine_quiet() when the caller already has it (refresh), so it's worked out once a tick.
func machine_loudness(m: Factory.Machine, quiet: float = -1.0) -> float:
	var base: float = data.buildables[m.id]["loudness"]
	var q := quiet if quiet >= 0.0 else machine_quiet()
	return maxf(0.0, base - muffle_cut(m.muffled, m.boxed) - q)


## F5: how much a muffler, and a sound box over it, take off a machine's or generator's loudness.
func muffle_cut(muffled: bool, boxed: bool) -> float:
	return (float(data.noise["muffler"]["cut"]) if muffled else 0.0) + (float(data.noise["sound_box"]["cut"]) if boxed else 0.0)


## How much quieter Dampened Gears makes machines and generators (M12; skills set by SimWorld).
func machine_quiet() -> float:
	return skills.bonus("machine_quiet") if skills != null else 0.0


## The loudest sound a listener at `at` can hear over `threshold`, with "heard" (its level) added.
## Returns {} if nothing is loud enough.
func loudest_heard(at: Vector3, threshold: float) -> Dictionary:
	var best := {}
	var best_level := -INF
	for s: Dictionary in continuous + recent:
		if s.has("age") and s["age"] >= HEAR_WINDOW:
			continue
		var d := Vector2(s["pos"].x - at.x, s["pos"].z - at.z).length()
		var open := level(s["loudness"], d, 0)
		if open < threshold or open <= best_level:
			continue  # too quiet even before walls: skip the wall count
		var level := open - 10.0 * walls_between(s["pos"], at)
		if level >= threshold and level > best_level:
			best_level = level
			best = s.duplicate()
			best["heard"] = level
	return best


## How loud a sound is to the world outside: the loudest it gets at `distance` in any of 8 directions,
## so a gap in your walls lets it out.
func outdoor_level(s: Dictionary, distance: float) -> float:
	return level(s["loudness"], distance, outdoor_walls(s["pos"], distance))


## The fewest walls between `pos` and a point `distance` away, over 8 directions (the gap sound leaks out of).
## The Director caches this per source (M15), since it only changes when the build grid does.
func outdoor_walls(pos: Vector3, distance: float) -> int:
	var best := 1 << 30
	for i in 8:
		var a := TAU * i / 8.0
		best = mini(best, walls_between(pos, pos + Vector3(cos(a), 0.0, sin(a)) * distance))
		if best == 0:
			break  # an open side: it can't get any lower
	return best


## F5: how far a sound of `loudness` (plus `bonus`, the season's night carry) at `pos` carries before it drops under
## `threshold`, in each of RADII directions (direction i is the angle TAU * i / RADII from +X, as in outdoor_walls),
## walls on the way included. Each ray stops at HEARD_MAX. Returns the radii in metres.
func heard_radii(pos: Vector3, loudness: float, threshold: float, bonus: float = 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var spare := loudness + bonus - threshold  # dB to lose before it's too quiet
	var open := pow(10.0, spare / 20.0)
	for i in RADII:
		var a := TAU * i / RADII
		var walls := 0
		var last := 0.0  # where the last wall it got through stands
		var r := open
		for c: Vector2 in sound_crossings(pos, pos + Vector3(cos(a), 0.0, sin(a)) * minf(open, HEARD_MAX)):
			r = pow(10.0, (spare - 10.0 * walls) / 20.0)
			if r < c.x:
				break  # too quiet before it reaches this wall
			walls += int(c.y)
			last = c.x
			r = pow(10.0, (spare - 10.0 * walls) / 20.0)
		out.append(minf(HEARD_MAX, maxf(last, r) if spare > 0.0 else 0.0))
	return out


## F5: the walls a sound crosses on the straight line from a to b, nearest first: Vector2(distance from a in metres,
## walls' worth of sound it stops). The same grid walk as walls_between.
func sound_crossings(a: Vector3, b: Vector3) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if maxf(a.y, b.y) >= BuildGrid.STOREY:
		for c: Array in crossings_upstairs(a, b, false):
			out.append(Vector2(float(c[0]) * Vector2(b.x - a.x, b.z - a.z).length(), int(c[1])))
		return out
	var g := BuildGrid.GRID
	var x0 := a.x / g
	var z0 := a.z / g
	var dx := b.x / g - x0
	var dz := b.z / g - z0
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var cx := floori(x0)
	var cz := floori(z0)
	var steps := absi(floori(b.x / g) - cx) + absi(floori(b.z / g) - cz)
	var step_x := 1 if dx > 0.0 else -1
	var step_z := 1 if dz > 0.0 else -1
	var t_max_x := INF if dx == 0.0 else ((cx + 1 - x0) / dx if dx > 0.0 else (x0 - cx) / -dx)
	var t_max_z := INF if dz == 0.0 else ((cz + 1 - z0) / dz if dz > 0.0 else (z0 - cz) / -dz)
	var t_dx := INF if dx == 0.0 else absf(1.0 / dx)
	var t_dz := INF if dz == 0.0 else absf(1.0 / dz)
	for i in steps:
		var key := ""
		var t := 0.0
		if t_max_x < t_max_z:
			key = "w:%d:%d:w" % [cx + (1 if step_x > 0 else 0), cz]
			t = t_max_x
			cx += step_x
			t_max_x += t_dx
		else:
			key = "w:%d:%d:n" % [cx, cz + (1 if step_z > 0 else 0)]
			t = t_max_z
			cz += step_z
			t_max_z += t_dz
		if build.pieces.has(key):
			var w := build.edge_sound(key)
			if w > 0:
				out.append(Vector2(t * length, w))
	return out


## Built walls crossed by the straight line from a to b (walks the grid cell by cell). Closed doors
## count; open doors don't. Barricades count for sound but not for sight (`for_sight`). F5: for sound, a soundproof
## wall counts twice (BuildGrid.edge_sound).
func walls_between(a: Vector3, b: Vector3, for_sight: bool = false) -> int:
	if maxf(a.y, b.y) >= BuildGrid.STOREY:
		return crossings_upstairs(a, b, for_sight).reduce(func(n: int, c: Array) -> int: return n + int(c[1]), 0)
	var g := BuildGrid.GRID
	var x0 := a.x / g
	var z0 := a.z / g
	var dx := b.x / g - x0
	var dz := b.z / g - z0
	var cx := floori(x0)
	var cz := floori(z0)
	var steps := absi(floori(b.x / g) - cx) + absi(floori(b.z / g) - cz)
	var step_x := 1 if dx > 0.0 else -1
	var step_z := 1 if dz > 0.0 else -1
	var t_max_x := INF if dx == 0.0 else ((cx + 1 - x0) / dx if dx > 0.0 else (x0 - cx) / -dx)
	var t_max_z := INF if dz == 0.0 else ((cz + 1 - z0) / dz if dz > 0.0 else (z0 - cz) / -dz)
	var t_dx := INF if dx == 0.0 else absf(1.0 / dx)
	var t_dz := INF if dz == 0.0 else absf(1.0 / dz)
	var count := 0
	for i in steps:
		if t_max_x < t_max_z:
			var line_x := cx + (1 if step_x > 0 else 0)  # crossing the west edge of cell (line_x, cz)
			count += _wall_count("w:%d:%d:w" % [line_x, cz], for_sight)
			cx += step_x
			t_max_x += t_dx
		else:
			var line_z := cz + (1 if step_z > 0 else 0)  # crossing the north edge of cell (cx, line_z)
			count += _wall_count("w:%d:%d:n" % [cx, line_z], for_sight)
			cz += step_z
			t_max_z += t_dz
	return count


## The same walk for a line with an end upstairs: at each edge it crosses it meets the wall of the floor it's at the
## height of, and going from floor to floor it meets the slab between them, if there is one (one wall's worth).
## [how far along the line (0-1), walls' worth] each, nearest `a` first.
func crossings_upstairs(a: Vector3, b: Vector3, for_sight: bool) -> Array:
	var g := BuildGrid.GRID
	var x0 := a.x / g
	var z0 := a.z / g
	var dx := b.x / g - x0
	var dz := b.z / g - z0
	var out := []
	for level in range(1, BuildGrid.MAX_LEVEL + 1):
		var t := (level * BuildGrid.STOREY - a.y) / (b.y - a.y) if b.y != a.y else -1.0
		if t > 0.0 and t < 1.0:
			var at := Vector2i(floori(x0 + dx * t), floori(z0 + dz * t))
			if build.has_floor(BuildGrid.on_level(at, level)):
				out.append([t, 1])
	for along_x: bool in [true, false]:
		var from := x0 if along_x else z0
		var d := dx if along_x else dz
		if d == 0.0:
			continue
		for line in range(ceili(minf(from, from + d)), floori(maxf(from, from + d)) + 1):
			var t := (line - from) / d
			if t <= 0.0 or t >= 1.0:
				continue
			var level := clampi(floori(lerpf(a.y, b.y, t) / BuildGrid.STOREY), 0, BuildGrid.MAX_LEVEL)
			var cell := Vector2i(line, floori(z0 + dz * t)) if along_x else Vector2i(floori(x0 + dx * t), line)
			cell = BuildGrid.on_level(cell, level)
			var n := _wall_count("w:%d:%d:%s" % [cell.x, cell.y, "w" if along_x else "n"], for_sight)
			if n > 0:
				out.append([t, n])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	return out


## One edge's part in walls_between: for sight 1 if it blocks the view, for sound its walls' worth (F5).
func _wall_count(key: String, for_sight: bool) -> int:
	if not build.pieces.has(key):
		return 0
	if for_sight:
		return 1 if build.edge_blocks(key, true) else 0
	return build.edge_sound(key)
