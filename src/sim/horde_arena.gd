class_name HordeArena
extends RefCounted
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): a made-up night with no scene tree, where the
## horde practises. tools/horde_train.sh teaches the starting horde in it (data/horde_start.json), tools/horde_nights.sh
## reports what a horde learns over N nights in it, and --horde-learned=N gives a game a horde that has practised N.
## The real rules think (Horde, ZombieBrain, HordeMind, NoiseField, BuildGrid's walls); the arena only stands in for the
## world round them: zombies walk straight to where they want (no navmesh), a wall in the way stops them and they bash
## it, and one survivor (a bot) lives at a generator. It walks between jobs (footsteps), works (chopping, hammering),
## turns to and shoots the nearest zombie it can see (a pistol: it can miss) and is bitten when they reach it; downed,
## it's back after DOWN_TIME. Waves come every WAVE_EVERY from WAVE_MIN..WAVE_MAX metres out, sent (like the Director's)
## to the loudest machine outside, until LAST_WAVE. Scenarios:
##   "field"  the survivor and its generator in the open
##   "yard"   the same inside a walled yard (YARD_CELLS a side), so zombies must break in
##   "decoy"  the yard, plus a louder machine alone out in the field (DECOY_AT): a decoy, with nobody near it

const DT := 0.1  # the arena steps at 10 Hz (the game at 20): the same rules, half the cost
const NIGHT := 180.0  # seconds of night
const WAVE_EVERY := 20.0
const WAVE_SIZE := 5
const WAVE_MIN := 45.0
const WAVE_MAX := 65.0
const LAST_WAVE := 120.0  # no waves after this: they wouldn't arrive before dawn
const IDLERS := 6  # zombies standing about 25..60 m out when the night starts
const YARD_CELLS := 6  # cells (2 m) a side, centred on the origin
const GENERATOR := 80.0  # dB (a generator in data/buildables.json)
const DECOY := 80.0
const DECOY_AT := Vector3(44.0, 0.0, 0.0)
const JOBS := [Vector3(-2.5, 0.0, -2.5), Vector3(2.5, 0.0, -1.5), Vector3(0.5, 0.0, 2.5)]
const WALK := 1.4
const JOB_TIME := 12.0
const STEP_EVERY := 0.5
const WORK_EVERY := 3.0
const WORK_SOUNDS := ["chop", "wood_hit", "metal_strip"]
const GUN := 85.0  # a pistol's loudness
const GUN_DAMAGE := 40.0
const GUN_RANGE := 20.0
const GUN_COOLDOWN := 0.5
const TURN := deg_to_rad(270.0)  # how fast the survivor turns to a target, per second
const AIM := deg_to_rad(10.0)    # it fires once the target is this close to straight ahead
const HP := 100.0
const DOWN_TIME := 20.0
const SIGHT := 30.0
const NEAR_DECOY := 8.0
const REACHED := 3.0

var data: GameData
var mind: HordeMind
var scenario: String
var classic := false  # ordinary zombies (no brains, nothing learned): the baseline (tools/horde_nights.sh --classic)
var life := true  # people's sounds are remembered (NoiseField.track_life); the trainer turns it off
var build: BuildGrid
var noise: NoiseField
var horde: Horde
var factory: Factory
var time := 0.0
var sources: Array = []  # the machines: {pos, loudness, key, kind}
var survivor := {}
var _rng := RandomNumberGenerator.new()
var _ticks := 0
var _next_wave := 0.0
## Tonight's tallies (run_night returns them): per zombie the closest it got to the decoy and to the survivor.
var _near_decoy := {}
var _near_survivor := {}
var _bites := 0.0
var _downs := 0
var _walls := 0
var _shots := 0
var _kills := 0
var _groans := 0
var _spawned := 0


func _init(p_mind: HordeMind, p_seed: int = 1, p_scenario: String = "decoy") -> void:
	mind = p_mind
	data = mind.data
	scenario = p_scenario
	_rng.seed = hash([p_seed, "horde_arena", p_scenario])


## Runs `nights` arena nights with `mind` (switching it on), each with its own seed; returns run_night()'s tallies.
## Scenarios alternate if `scenarios` names more than one.
static func learn_nights(p_mind: HordeMind, nights: int, p_seed: int = 1, scenarios: Array = ["decoy"]) -> Array:
	p_mind.enabled = true
	p_mind.ensure_pool()
	var out := []
	for n in nights:
		var arena := HordeArena.new(p_mind, hash([p_seed, n]), str(scenarios[n % scenarios.size()]))
		out.append(arena.run_night())
	return out


## One night: a fresh arena (walls, machines, the survivor, a few zombies standing about), NIGHT seconds of waves, then
## the horde's dawn (HordeMind.end_night). Returns what happened.
func run_night() -> Dictionary:
	_setup()
	var ticks := roundi(NIGHT / DT)
	for i in ticks:
		step()
	for z: ZombieBrain in horde.zombies.values():
		_groans += z.groans  # before the dawn clears their scores (no corpse is cleared within a night)
	if not classic:
		mind.end_night(horde)
	var decoyed := 0
	var reached := 0
	for id: int in _near_survivor:
		if float(_near_survivor[id]) <= REACHED:
			reached += 1
	for id: int in _near_decoy:
		if float(_near_decoy[id]) <= NEAR_DECOY:
			decoyed += 1
	var probe: Dictionary = mind.history.back() if not mind.history.is_empty() and not classic else {}
	var last: Dictionary = mind.last if not classic else {}
	return {"night": mind.nights, "scenario": scenario, "zombies": _spawned, "tested": last.get("tested", 0),
			"scored": last.get("scored", 0), "replaced": last.get("replaced", 0),
			"score_mean": last.get("mean", 0.0), "score_best": last.get("best", 0.0),
			"decoy_pct": roundi(100.0 * decoyed / maxi(1, _spawned)) if scenario == "decoy" else -1,
			"reached_pct": roundi(100.0 * reached / maxi(1, _spawned)), "bites": roundi(_bites), "downs": _downs,
			"walls": _walls, "shots": _shots, "kills": _kills, "groans": _groans, "probe": probe,
			"lines": Array(mind.lines)}


func _setup() -> void:
	build = BuildGrid.new(data)
	noise = NoiseField.new(data, build)
	noise.track_life = life
	factory = Factory.new(data)
	horde = Horde.new(data, _rng.randi(), null)
	horde.mind = null if classic else mind
	if not classic:
		mind.enabled = true
	time = 0.0
	_ticks = 0
	_next_wave = 2.0
	_near_decoy.clear()
	_near_survivor.clear()
	_bites = 0.0
	_downs = 0
	_walls = 0
	_shots = 0
	_kills = 0
	_groans = 0
	_spawned = 0
	sources = [{"pos": Vector3(0.0, 1.0, 0.5), "loudness": GENERATOR, "key": "", "kind": "generator"}]
	if scenario == "decoy":
		sources.append({"pos": DECOY_AT + Vector3(0.0, 1.0, 0.0), "loudness": DECOY, "key": "", "kind": "salvager"})
	if scenario != "field":
		_build_yard()
	survivor = {"pos": JOBS[0], "facing": Vector3.FORWARD, "hp": HP, "down": 0.0, "job": 0, "job_left": JOB_TIME,
			"step": 0.0, "work": WORK_EVERY * _rng.randf(), "cooldown": 0.0}
	for i in IDLERS:
		var a := _rng.randf_range(0.0, TAU)
		var z := horde.spawn("shambler", Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(25.0, 60.0))
		_spawned += 1
		z.facing = Vector3(-sin(a), 0.0, cos(a))


## The walled yard: YARD_CELLS x YARD_CELLS cells round the origin, a wall on every outer edge.
func _build_yard() -> void:
	var lo := -(YARD_CELLS >> 1)
	var hi := lo + YARD_CELLS
	for c in range(lo, hi):
		_wall(Vector2i(c, lo), BuildGrid.Side.NORTH)
		_wall(Vector2i(c, hi), BuildGrid.Side.NORTH)
		_wall(Vector2i(lo, c), BuildGrid.Side.WEST)
		_wall(Vector2i(hi, c), BuildGrid.Side.WEST)


func _wall(cell: Vector2i, side: int) -> void:
	build.restore(BuildGrid.key_for_wall_edge(cell, side),
			{"id": "wall", "cell": cell, "side": side, "hp": int(data.buildables["wall"]["hp"])})


## One arena tick: the survivor, the sounds, the horde (the real rules), its bites and bashes, the survivor's gun,
## the zombies' feet and eyes, the waves.
func step() -> void:
	_ticks += 1
	time += DT
	_tick_survivor()
	noise.refresh(factory, DT)
	noise.continuous.append_array(sources)
	var down := float(survivor["down"]) > 0.0
	var ctx := {"player_pos": survivor["pos"], "player_dead": down, "night": true, "player_lit": true,
			"pieces": build.pieces, "noise": noise,
			"players": [{"index": 0, "pos": survivor["pos"], "dead": down, "lit": true}]}
	for e: Dictionary in horde.tick(DT, ctx):
		var z: ZombieBrain = horde.zombies.get(e["zombie"])
		if z == null:
			continue
		if e["target"] == "player":
			_bite(z)
		elif build.pieces.has(e["target"]):
			noise.emit_kind(z.pos, "zombie_bash")
			if build.damage(e["target"], int(z.structure_damage())):
				_walls += 1
				noise.emit_kind(z.pos, "wreck")
	_shoot()
	_move_zombies()
	_waves()


func _tick_survivor() -> void:
	if float(survivor["down"]) > 0.0:
		survivor["down"] = float(survivor["down"]) - DT
		if float(survivor["down"]) <= 0.0:
			survivor["hp"] = HP
			survivor["pos"] = JOBS[0]
		return
	survivor["cooldown"] = maxf(0.0, float(survivor["cooldown"]) - DT)
	var goal: Vector3 = JOBS[int(survivor["job"])]
	var pos: Vector3 = survivor["pos"]
	var to := goal - pos
	if to.length() > 0.1:
		survivor["pos"] = pos + to.limit_length(WALK * DT)
		survivor["step"] = float(survivor["step"]) - DT
		if float(survivor["step"]) <= 0.0:
			survivor["step"] = STEP_EVERY
			noise.emit_kind(survivor["pos"], "footstep_walk")
		return
	survivor["job_left"] = float(survivor["job_left"]) - DT
	if float(survivor["job_left"]) <= 0.0:
		survivor["job_left"] = JOB_TIME
		survivor["job"] = (int(survivor["job"]) + 1 + _rng.randi_range(0, JOBS.size() - 2)) % JOBS.size()
	survivor["work"] = float(survivor["work"]) - DT
	if float(survivor["work"]) <= 0.0:
		survivor["work"] = WORK_EVERY
		noise.emit_kind(survivor["pos"], WORK_SOUNDS[_rng.randi_range(0, WORK_SOUNDS.size() - 1)])


func _bite(z: ZombieBrain) -> void:
	if float(survivor["down"]) > 0.0:
		return
	survivor["hp"] = float(survivor["hp"]) - z.attack_damage()
	_bites += z.attack_damage()
	if float(survivor["hp"]) <= 0.0:
		survivor["down"] = DOWN_TIME
		_downs += 1


## Turns toward the nearest zombie it can see and fires when it's lined up: a miss is likelier further out.
func _shoot() -> void:
	if float(survivor["down"]) > 0.0:
		return
	var pos: Vector3 = survivor["pos"]
	var best: ZombieBrain = null
	var best_d := GUN_RANGE
	for z: ZombieBrain in horde.zombies.values():
		if z.is_dead():
			continue
		var d := Vector2(z.pos.x - pos.x, z.pos.z - pos.z).length()
		if d < best_d and noise.walls_between(pos, z.pos, true) == 0:
			best = z
			best_d = d
	if best == null:
		return
	var want := Vector3(best.pos.x - pos.x, 0.0, best.pos.z - pos.z).normalized()
	var facing: Vector3 = survivor["facing"]
	var angle := facing.signed_angle_to(want, Vector3.UP)
	survivor["facing"] = facing.rotated(Vector3.UP, clampf(angle, -TURN * DT, TURN * DT))
	if absf(angle) > AIM or float(survivor["cooldown"]) > 0.0:
		return
	survivor["cooldown"] = GUN_COOLDOWN
	_shots += 1
	noise.emit(pos, GUN, "pistol")
	if _rng.randf() < lerpf(0.75, 0.3, best_d / GUN_RANGE):
		if best.take_hit(GUN_DAMAGE, pos, 1.5):
			_kills += 1


## Feet and eyes: each zombie walks straight to its target at its speed unless a wall is in the way (then it's
## "blocked by" that wall, which the real rules turn into bashing it), faces the way it goes, and every third tick
## checks whether anything blocks its view of the survivor.
func _move_zombies() -> void:
	var spos: Vector3 = survivor["pos"]
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if z.is_dead():
			continue
		if z.knockback != Vector3.ZERO:
			var shoved := z.pos + z.knockback * 0.15
			if _wall_crossed(z.pos, shoved) == "":
				z.pos = shoved
			z.knockback = Vector3.ZERO
		var speed := z.move_speed()
		var to := Vector3(z.target_pos.x - z.pos.x, 0.0, z.target_pos.z - z.pos.z)
		var d := to.length()
		if speed > 0.0 and d > 0.05:
			var step := to / d * minf(speed * DT, d)
			var wall := _wall_crossed(z.pos, z.pos + step)
			if wall != "":
				z.blocked_by = wall
			else:
				z.pos += step
				z.blocked_by = ""
			z.facing = to / d
		elif d > 0.05:
			z.facing = to / d
		var sd := Vector2(z.pos.x - spos.x, z.pos.z - spos.z).length()
		if (_ticks + id) % 3 == 0:
			z.los_clear = sd <= SIGHT and noise.walls_between(z.pos, spos, true) == 0
		if sd < float(_near_survivor.get(id, INF)):
			_near_survivor[id] = sd
		if scenario == "decoy":
			var dd := Vector2(z.pos.x - DECOY_AT.x, z.pos.z - DECOY_AT.z).length()
			if dd < float(_near_decoy.get(id, INF)):
				_near_decoy[id] = dd


## The first wall (a blocking edge on the 2 m grid) a short step from a to b crosses, or "".
func _wall_crossed(a: Vector3, b: Vector3) -> String:
	var ca := BuildGrid.world_to_cell(a)
	var cb := BuildGrid.world_to_cell(b)
	if ca == cb:
		return ""
	if cb.x != ca.x:
		var key := "w:%d:%d:w" % [maxi(ca.x, cb.x), ca.y]
		if build.edge_blocks_walk(key):
			return key
	if cb.y != ca.y:
		var key := "w:%d:%d:n" % [cb.x, maxi(ca.y, cb.y)]
		if build.edge_blocks_walk(key):
			return key
	return ""


## Every WAVE_EVERY seconds WAVE_SIZE shamblers come from a random side, WAVE_MIN..WAVE_MAX metres out, sent to the
## loudest machine outside (what the Director does), like the game's waves.
func _waves() -> void:
	if time < _next_wave or time > LAST_WAVE:
		return
	_next_wave += WAVE_EVERY
	var lure: Dictionary = {}
	var best := -INF
	for s: Dictionary in sources:
		var heard := noise.outdoor_level(s, 50.0)
		if heard > best:
			best = heard
			lure = s
	var a := _rng.randf_range(0.0, TAU)
	var start := Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(WAVE_MIN, WAVE_MAX)
	for i in WAVE_SIZE:
		var z := horde.spawn("shambler", start + Vector3(_rng.randf_range(-4.0, 4.0), 0.0, _rng.randf_range(-4.0, 4.0)))
		_spawned += 1
		z.facing = (lure["pos"] - z.pos).normalized()
		z.hear_via([], lure["pos"], "", 120.0)
