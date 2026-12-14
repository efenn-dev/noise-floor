class_name HordeMind
extends RefCounted
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): the horde's brains, and how the horde learns
## between nights. There are pool_size brains (TinyBrain wires). Every zombie with a brain is born carrying a copy of
## one of them, in turn. Every listen tick its brain decides which of the two loudest sounds it hears is worth walking
## to (if either), how fast it goes, how wide it swings round a survivor it's after, and whether to groan for the
## others (listen). Each tick its score for the night adds up (note_tick): how close it got to a survivor, damage to
## survivors and to your pieces, damage by zombies that answered its groans, less time stuck, groans and hurrying.
## At dawn (end_night) each brain's score is the mean of the zombies that carried it and had anything to decide; the
## worst few (learn "replace_per_night": the cap on how fast the horde learns) are replaced by slightly changed copies
## of the better half. Zombies already out keep their brains; tomorrow's spawns get the new ones.
## probe() is the mind reader (tiny-minds' turn curve): every brain is shown the same few made-up moments (a loud
## machine nobody is near against a quieter place with people, that machine alone, people's sounds, a groan, a survivor
## in sight) and what they do is counted; describe() says how that changed in plain words. Brains run only in the
## host's sim (a joiner's sim is paused).

const CROWD_CELL := 10.0  # metres: zombies in the 3 x 3 cells round one count as its crowd
const CROWD_EVERY := 10   # ticks between crowd counts
const CROWD_FULL := 6.0   # this many others = crowd 1
const HISTORY := 60       # dawns of probe numbers kept
const SIGHT_FOR_NEAR := 25.0  # metres: "near" is 1 - distance / this
const LEVEL_RANGE := 40.0  # dB over its hearing threshold that a sound's "level" sense calls 1
## What the readout and the dawn lines say about each probe: [words, kind, threshold for a change worth saying].
## kind "pct" is the share of brains that would do it, "x" a speed factor, "m" metres.
const PROBES := {
	"decoy": ["pass up a louder machine nobody is near for a quieter place with people", "pct", 10.0],
	"lone_machine": ["go to a machine nobody is near when it's all they hear", "pct", 10.0],
	"people": ["go to people's sounds (steps, shots, work)", "pct", 10.0],
	"groan": ["answer another zombie's groan", "pct", 10.0],
	"groan_seen": ["groan for the others when they see you", "pct", 10.0],
	"pace_seen": ["walk speed when they see you", "x", 0.03],
	"pace_calm": ["walk speed on the way to a sound", "x", 0.03],
	"flank_crowd": ["swing out round you in a crowd", "m", 0.5],
}

var data: GameData
var cfg: Dictionary
var enabled := false
var life_senses := true  # the trainer turns it off: the two "life" senses then read 0 (no idea)
var pool: Array[PackedFloat32Array] = []
var gens := PackedInt32Array()  # how many times each brain's line has changed since night 1 (0: the starting horde)
var nights := 0   # dawns seen with brains on
var learned := 0  # of those, the dawns it learned on (enough zombies had something to decide)
var history: Array = []  # probe() at each dawn, oldest first
var start: Dictionary = {}  # probe() of the starting horde (night 1)
var lines := PackedStringArray()  # what changed at the last dawn, in plain words
var last: Dictionary = {}  # the last dawn: tested zombies, brains scored, best and mean score, brains replaced
var _banked: Array = []  # [brain index, score] of tonight's zombies already cleared away
var _next := 0
var _rng := RandomNumberGenerator.new()
var _crowd := {}
var _senses := TinyBrain.senses()
var _base := TinyBrain.actions()
var _out := TinyBrain.actions()


func _init(p_data: GameData, p_seed: int = 1) -> void:
	data = p_data
	cfg = data.horde
	_rng.seed = hash([p_seed, "horde_mind"])


func pool_size() -> int:
	return maxi(2, int(cfg.get("pool_size", 16)))


## The starting horde, if there isn't one: data/horde_start.json's pre-trained brains (tools/horde_train.sh), or random
## ones if that file has none that fit.
func ensure_pool() -> void:
	if not pool.is_empty():
		return
	var trained: Array = data.horde_start.get("pool", []) if data.horde_start is Dictionary else []
	for i in pool_size():
		var g := TinyBrain.from_array(trained[i % trained.size()]) if not trained.is_empty() else PackedFloat32Array()
		pool.append(g if g.size() == TinyBrain.SIZE else TinyBrain.random(_rng))
	gens.resize(pool.size())
	gens.fill(0)
	start = probe()


## Gives `z` the next brain in turn.
func assign(z: ZombieBrain) -> void:
	ensure_pool()
	give(z, _next % pool.size())
	_next += 1


## Gives `z` brain `i` (a saved zombie gets its own back).
func give(z: ZombieBrain, i: int) -> void:
	ensure_pool()
	z.mind = pool[i]
	z.mind_index = i
	z.glow = _glow_of(i)
	z.reset_score()
	z.last_pos = Vector3.INF


## How brightly the eyes of a zombie carrying brain `i` glow: its changes since night 1 over "glow_nights", 0..1.
func _glow_of(i: int) -> float:
	return clampf(float(gens[i]) / maxf(1.0, float(cfg.get("glow_nights", 6))), 0.0, 1.0)


## Brains off: every zombie walks, turns and looks like an ordinary one again (their brains stay with them, unused).
func calm(horde: Horde) -> void:
	for z: ZombieBrain in horde.zombies.values():
		z.pace = 1.0
		z.flank = 0.0
		z.groaning = 0.0
		z.glow = 0.0


## Brains on again: the eyes of zombies that carry one of the horde's brains glow again (calm put them out).
func wake(horde: Horde) -> void:
	for z: ZombieBrain in horde.zombies.values():
		if z.mind_index >= 0 and z.mind_index < pool.size():
			z.glow = _glow_of(z.mind_index)


## Once a tick before the zombies think (Horde.tick): counts the crowds every CROWD_EVERY ticks.
func begin_tick(horde: Horde, tick_no: int) -> void:
	if tick_no % CROWD_EVERY != 0 and not _crowd.is_empty():
		return
	_crowd.clear()
	for z: ZombieBrain in horde.zombies.values():
		if not z.is_dead():
			var c := Vector2i(floori(z.pos.x / CROWD_CELL), floori(z.pos.z / CROWD_CELL))
			_crowd[c] = int(_crowd.get(c, 0)) + 1


## How crowded it is round `at`, 0..1 (others in the 3 x 3 cells round it, at the last count).
func crowd_at(at: Vector3) -> float:
	var c := Vector2i(floori(at.x / CROWD_CELL), floori(at.z / CROWD_CELL))
	var n := -1  # itself
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			n += int(_crowd.get(c + Vector2i(dx, dz), 0))
	return clampf(n / CROWD_FULL, 0.0, 1.0)


## A zombie with a brain listens (instead of Horde's plain loudest-sound rule): fills its senses, lets its brain set
## its pace, flank and groan, then asks it about the loudest sound it hears and, if it doesn't want that one, the next
## loudest, and walks to the first it wants (if any). A brain that wants everything is an ordinary zombie: it always
## walks to the loudest. Like an ordinary zombie, only an idle, wandering or investigating one goes.
func listen(z: ZombieBrain, noise: NoiseField, ctx: Dictionary, horde: Horde) -> void:
	var night: bool = ctx["night"]
	var threshold := z.hearing(night)
	var heard := noise.heard_list(z.pos, threshold, 2, "groan:%d" % z.id)
	var s := _senses
	s[TinyBrain.S_LEVEL] = 0.0
	s[TinyBrain.S_STEADY] = 0.0
	s[TinyBrain.S_LIFE] = 0.0
	s[TinyBrain.S_GROAN] = 0.0
	s[TinyBrain.S_FAR] = 0.0
	s[TinyBrain.S_SEES] = 1.0 if z.sees_now else 0.0
	s[TinyBrain.S_NEAR] = clampf(1.0 - z.seen_dist / SIGHT_FOR_NEAR, 0.0, 1.0) if z.sees_now else 0.0
	s[TinyBrain.S_NIGHT] = 1.0 if night else 0.0
	s[TinyBrain.S_BLOCKED] = 1.0 if z.blocked_by != "" else 0.0
	s[TinyBrain.S_CROWD] = crowd_at(z.pos)
	var going := z.state == ZombieBrain.State.INVESTIGATE
	s[TinyBrain.S_GOING] = 1.0 if going else 0.0
	s[TinyBrain.S_GOING_LIFE] = _life_sense(noise.life_level(z.sound_pos)) if going else 0.0
	s[TinyBrain.S_HURT] = clampf(1.0 - z.hp / maxf(1.0, z.max_hp()), 0.0, 1.0)
	s[TinyBrain.S_BIAS] = 1.0
	TinyBrain.run(z.mind, s, _base)
	_apply(z, _base)
	if z.sees_now or not heard.is_empty():
		z.tested = true
	if _base[TinyBrain.A_GROAN] > 0.5 and z.groan_cd <= 0.0 and _awake(z):
		var g: Dictionary = cfg.get("groan", {})
		z.start_groan(float(g.get("seconds", 0.8)), float(g.get("cooldown", 12.0)))
		noise.emit(z.pos, float(g.get("loudness", 52.0)), "groan", "groan:%d" % z.id)
	var pick := {}
	for h: Dictionary in heard:  # loudest first
		_sound_senses(s, z, h, threshold, noise)
		TinyBrain.run(z.mind, s, _out)
		if _out[TinyBrain.A_FOLLOW] > 0.5:
			pick = h
			break
	if pick.is_empty():
		return
	var key: String = pick["key"]
	z.hear(pick["pos"], key if horde.breakable(ctx["pieces"], key) else "")
	if pick["kind"] == "groan" and z.state == ZombieBrain.State.INVESTIGATE:
		z.called_by = key.get_slice(":", 1).to_int()


## The senses that describe one heard sound `h` (the rest are the zombie's own).
func _sound_senses(s: PackedFloat32Array, z: ZombieBrain, h: Dictionary, threshold: float, noise: NoiseField) -> void:
	var p: Vector3 = h["pos"]
	s[TinyBrain.S_LEVEL] = clampf((float(h["heard"]) - threshold) / LEVEL_RANGE, 0.0, 1.0)
	s[TinyBrain.S_STEADY] = 0.0 if h.has("age") else 1.0
	s[TinyBrain.S_LIFE] = _life_sense(noise.life_level(p))
	s[TinyBrain.S_GROAN] = 1.0 if h["kind"] == "groan" else 0.0
	s[TinyBrain.S_FAR] = clampf(Vector2(p.x - z.pos.x, p.z - z.pos.z).length() / 100.0, 0.0, 1.0)


## A "life" sense from NoiseField.life_level (0..1): -1 nobody near .. 1 busy (0 with life_senses off).
func _life_sense(level: float) -> float:
	return level * 2.0 - 1.0 if life_senses else 0.0


## Pace and flank from the brain's answer.
func _apply(z: ZombieBrain, out: PackedFloat32Array) -> void:
	z.pace = pace_of(out[TinyBrain.A_PACE], cfg.get("pace", [0.85, 1.2]))
	z.flank = out[TinyBrain.A_FLANK] * float(cfg.get("flank_max", 6.0))


## The pace a brain's "pace" answer (0..1) means: 0.5 (a wire-less, neutral brain) is normal speed, 0 the range's low
## end, 1 its high end.
static func pace_of(answer: float, pace: Array) -> float:
	if answer >= 0.5:
		return lerpf(1.0, float(pace[1]), (answer - 0.5) * 2.0)
	return lerpf(float(pace[0]), 1.0, answer * 2.0)


## Only a zombie that's after something groans for the others (not a calm one).
static func _awake(z: ZombieBrain) -> bool:
	return z.state == ZombieBrain.State.CHASE or z.state == ZombieBrain.State.ATTACK \
			or z.state == ZombieBrain.State.BREAK or z.state == ZombieBrain.State.INVESTIGATE


## After a zombie with a brain thinks (Horde.tick): adds this tick to its score. `who` is the survivor it minds
## (Horde.nearest_player), `events` what it did this tick.
func note_tick(z: ZombieBrain, who: Dictionary, dt: float, events: Array, horde: Horde) -> void:
	if z.mind_index < 0:
		return  # it carries a brain the horde has since replaced: it no longer says anything about one
	if not who["dead"]:
		var d := Vector2(z.pos.x - who["pos"].x, z.pos.z - who["pos"].z).length()
		if d < z.best_dist:
			z.best_dist = d
	var speed := z.move_speed()
	if speed > 0.0 and (z.state == ZombieBrain.State.CHASE or z.state == ZombieBrain.State.INVESTIGATE):
		if z.last_pos != Vector3.INF and Vector2(z.pos.x - z.last_pos.x, z.pos.z - z.last_pos.z).length() < speed * dt * 0.25:
			z.stuck_time += dt
		if z.pace > 1.0:
			z.hurry_time += dt * (z.pace - 1.0) * 10.0  # in seconds at 0.1 over normal pace
	z.last_pos = z.pos
	for e: Dictionary in events:
		var target: String = e["target"]
		if target == "player":
			var dmg := z.attack_damage()
			z.hit_damage += dmg
			if z.called_by != 0:
				var caller: ZombieBrain = horde.zombies.get(z.called_by)
				if caller != null and caller.mind_index >= 0:
					caller.assist_damage += dmg
		elif target != "scream":
			z.break_damage += z.structure_damage()


## Tonight's score for one zombie (data/horde_brains.json "score").
func score(z: ZombieBrain) -> float:
	var w: Dictionary = cfg.get("score", {})
	var close := 0.0
	if z.best_dist < INF:
		close = maxf(0.0, 1.0 - z.best_dist / float(w.get("close_range", 30.0)))
	return close * float(w.get("close", 1.0)) + z.hit_damage * float(w.get("hit", 0.1)) \
			+ z.break_damage * float(w.get("structure", 0.005)) + z.assist_damage * float(w.get("assist", 0.05)) \
			- z.stuck_time * float(w.get("stuck", 0.01)) - z.groans * float(w.get("groan", 0.05)) \
			- z.hurry_time * float(w.get("tire", 0.001))


## A zombie is cleared away (Horde.tick): keeps its score for tonight's dawn.
func bank(z: ZombieBrain) -> void:
	if z.mind_index >= 0 and z.tested:
		_banked.append([z.mind_index, score(z)])
	z.reset_score()


## Dawn: scores every brain by the zombies that carried it tonight, replaces the worst few with changed copies of
## better ones (at most learn "replace_per_night"; none if fewer than learn "min_scored" brains were tested), starts
## everyone's score afresh and returns what changed, in plain words (also kept in `lines`).
func end_night(horde: Horde) -> PackedStringArray:
	ensure_pool()
	nights += 1
	var sums := {}
	var tested := 0
	for b: Array in _banked:
		_add_score(sums, int(b[0]), float(b[1]))
		tested += 1
	_banked.clear()
	for z: ZombieBrain in horde.zombies.values():
		if z.mind_index >= 0 and z.tested:
			_add_score(sums, z.mind_index, score(z))
			tested += 1
	var means := {}
	for i: int in sums:
		means[i] = sums[i][0] / sums[i][1]
	var ranked: Array = means.keys()
	ranked.sort_custom(func(a: int, b: int) -> bool: return means[a] > means[b] or (means[a] == means[b] and a < b))
	var learn: Dictionary = cfg.get("learn", {})
	var before := probe()
	var replaced := []
	if ranked.size() >= maxi(2, int(learn.get("min_scored", 6))):
		learned += 1
		var top: Array = ranked.slice(0, maxi(1, floori(ranked.size() / 2.0)))
		var n := mini(int(learn.get("replace_per_night", 4)), ranked.size() - top.size())
		for k in n:
			var slot: int = ranked[ranked.size() - 1 - k]
			var parent := _pick_parent(top, means)
			pool[slot] = TinyBrain.mutate(pool[parent], _rng, float(learn.get("rate", 0.12)), float(learn.get("size", 0.3)),
					float(learn.get("shrink", 1.0)))
			gens[slot] = gens[parent] + 1
			replaced.append(slot)
	for z: ZombieBrain in horde.zombies.values():
		if z.mind_index in replaced:
			z.mind_index = -1  # its brain isn't in the pool any more
		z.reset_score()
	var after := probe()
	history.append(after)
	if history.size() > HISTORY:
		history.pop_front()
	var best := -INF
	var total := 0.0
	for i: int in means:
		best = maxf(best, means[i])
		total += means[i]
	last = {"night": nights, "tested": tested, "scored": ranked.size(), "replaced": replaced.size(),
			"best": snappedf(best, 0.01) if not means.is_empty() else 0.0,
			"mean": snappedf(total / means.size(), 0.01) if not means.is_empty() else 0.0}
	lines = describe(before, after) if not replaced.is_empty() else PackedStringArray()
	if replaced.is_empty():
		lines.append("The horde learned nothing last night: too few of them had anything to go after (%d)." % tested)
	elif lines.is_empty():
		lines.append("The horde changed %d of its %d brains last night, but not so you'd notice yet." % [
				replaced.size(), pool.size()])
	return lines


static func _add_score(sums: Dictionary, i: int, v: float) -> void:
	if not sums.has(i):
		sums[i] = [0.0, 0]
	sums[i][0] += v
	sums[i][1] += 1


## Tournament of two from the better half.
func _pick_parent(top: Array, means: Dictionary) -> int:
	var a: int = top[_rng.randi_range(0, top.size() - 1)]
	var b: int = top[_rng.randi_range(0, top.size() - 1)]
	return a if means[a] >= means[b] else b


## The mind reader: each probe (PROBES) as a number over the whole pool: the share of brains (%) that would follow
## or groan, the mean speed factor, the mean swing in metres.
func probe() -> Dictionary:
	var out := {}
	for k: String in PROBES:
		out[k] = 0.0
	if pool.is_empty():
		return out
	var s := TinyBrain.senses()
	var a := TinyBrain.actions()
	var pace: Array = cfg.get("pace", [0.85, 1.2])
	for g: PackedFloat32Array in pool:
		# the decoy: a loud machine nobody is near, close by, and a quieter one with people near it, further off; it
		# passes the first up if it doesn't want it but wants the second (an ordinary zombie walks to the louder)
		var lone := _probe_follow(g, s, a, 0.8, 0.1, 1.0, 0.0, 0.0)
		var busy := _probe_follow(g, s, a, 0.3, 0.4, 1.0, 1.0, 0.0)
		out["decoy"] += 1.0 if lone <= 0.5 and busy > 0.5 else 0.0
		# one sound heard at night while idle, the only one: level 0.5, 30 m away (a groan: 0.3, 20 m)
		out["lone_machine"] += 1.0 if _probe_follow(g, s, a, 0.5, 0.3, 1.0, 0.0, 0.0) > 0.5 else 0.0
		out["people"] += 1.0 if _probe_follow(g, s, a, 0.5, 0.3, 0.0, 1.0, 0.0) > 0.5 else 0.0
		out["groan"] += 1.0 if _probe_follow(g, s, a, 0.3, 0.2, 0.0, 0.5, 1.0) > 0.5 else 0.0
		_probe_senses(s, {TinyBrain.S_SEES: 1.0, TinyBrain.S_NEAR: 0.6})
		TinyBrain.run(g, s, a)
		out["groan_seen"] += 1.0 if a[TinyBrain.A_GROAN] > 0.5 else 0.0
		out["pace_seen"] += pace_of(a[TinyBrain.A_PACE], pace)
		_probe_senses(s, {TinyBrain.S_GOING: 1.0})
		TinyBrain.run(g, s, a)
		out["pace_calm"] += pace_of(a[TinyBrain.A_PACE], pace)
		_probe_senses(s, {TinyBrain.S_SEES: 1.0, TinyBrain.S_NEAR: 0.3, TinyBrain.S_CROWD: 0.8})
		TinyBrain.run(g, s, a)
		out["flank_crowd"] += absf(a[TinyBrain.A_FLANK]) * float(cfg.get("flank_max", 6.0))
	var n := float(pool.size())
	for k: String in out:
		out[k] = snappedf(out[k] / n * (100.0 if PROBES[k][1] == "pct" else 1.0), 0.01)
	return out


## A probe brain's "follow" for one made-up sound heard at night by an idle zombie (`life` 0..1 as life_level).
static func _probe_follow(g: PackedFloat32Array, s: PackedFloat32Array, a: PackedFloat32Array, level: float, far: float,
		steady: float, life: float, groan: float) -> float:
	_probe_senses(s, {TinyBrain.S_LEVEL: level, TinyBrain.S_FAR: far, TinyBrain.S_STEADY: steady,
			TinyBrain.S_LIFE: life * 2.0 - 1.0, TinyBrain.S_GROAN: groan})
	TinyBrain.run(g, s, a)
	return a[TinyBrain.A_FOLLOW]


## Probe senses: night, the constant 1, and `values` (index -> value); everything else 0.
static func _probe_senses(s: PackedFloat32Array, values: Dictionary) -> void:
	for i in TinyBrain.NI:
		s[i] = float(values.get(i, 0.0))
	s[TinyBrain.S_NIGHT] = 1.0
	s[TinyBrain.S_BIAS] = 1.0


## Plain words for what changed between two probe() results (only changes over each probe's threshold).
static func describe(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for k: String in PROBES:
		if not before.has(k) or not after.has(k):
			continue
		var was := float(before[k])
		var now := float(after[k])
		if absf(now - was) < float(PROBES[k][2]):
			continue
		match k:
			"decoy":
				out.append(("They're learning your decoys: %s would pass up a louder machine nobody is near for a quieter "
						+ "place with people (%s before)." if now > was
						else "Your decoys work on more of them again: only %s pass one up for a place with people (%s before).") % [
						_pct(now), _pct(was)])
			"lone_machine":
				out.append(("They've stopped going to a machine nobody is near, even when it's all they hear: %s still go "
						+ "(%s before)." if now < was
						else "More of them go to a machine nobody is near when it's all they hear: %s (%s before).") % [
						_pct(now), _pct(was)])
			"people":
				out.append(("More of them follow people's sounds (steps, shots, work): %s (%s before)." if now > was
						else "Fewer of them follow people's sounds: %s (%s before).") % [_pct(now), _pct(was)])
			"groan":
				out.append(("They answer each other's groans more: %s (%s before)." if now > was
						else "They answer each other's groans less: %s (%s before).") % [_pct(now), _pct(was)])
			"groan_seen":
				out.append(("More of them groan for the others when they see you: %s (%s before)." if now > was
						else "Fewer of them groan when they see you: %s (%s before).") % [_pct(now), _pct(was)])
			"pace_seen":
				out.append(("They hurry more when they see you: %.2fx speed (%.2fx before)." if now > was
						else "They hurry less when they see you: %.2fx speed (%.2fx before).") % [now, was])
			"pace_calm":
				out.append(("They walk faster to sounds: %.2fx (%.2fx before)." if now > was
						else "They walk slower to sounds: %.2fx (%.2fx before).") % [now, was])
			"flank_crowd":
				out.append(("In a crowd they swing out wider round you: %.1f m (%.1f m before)." if now > was
						else "In a crowd they come straighter at you: %.1f m out (%.1f m before).") % [now, was])
	return out


static func _pct(v: float) -> String:
	return "%d%%" % roundi(v)


## The readout (the base log screen): one line per probe, now against the starting horde.
func readout() -> PackedStringArray:
	var out := PackedStringArray()
	if pool.is_empty():
		return out
	var now := probe()
	out.append(("%d nights with brains, %d of them learned on; its most-changed brain has changed %d times since "
			+ "night 1.") % [nights, learned, _max_gen()])
	for k: String in PROBES:
		var kind: String = PROBES[k][1]
		var fmt := "%s" if kind == "pct" else ("%.2fx" if kind == "x" else "%.1f m")
		var a: String = _pct(now[k]) if kind == "pct" else fmt % now[k]
		var b: String = _pct(start.get(k, 0.0)) if kind == "pct" else fmt % float(start.get(k, 0.0))
		var words: String = PROBES[k][0]
		out.append("%s: %s (night 1: %s)" % [words.substr(0, 1).to_upper() + words.substr(1), a, b])
	return out


func _max_gen() -> int:
	var m := 0
	for g in gens:
		m = maxi(m, g)
	return m


## For saves: the brains, their ages, what the horde has learned, and where its dice are.
func to_dict() -> Dictionary:
	var brains := []
	for g: PackedFloat32Array in pool:
		brains.append(TinyBrain.to_array(g))
	var banked := []
	for b: Array in _banked:
		banked.append([b[0], snappedf(float(b[1]), 0.0001)])
	return {"pool": brains, "gens": Array(gens), "nights": nights, "learned": learned, "next": _next,
			"history": history.duplicate(true), "start": start.duplicate(), "lines": Array(lines), "last": last.duplicate(),
			"banked": banked, "rng": [str(_rng.seed), str(_rng.state)]}


## Back from to_dict (anything missing or the wrong shape is left as a fresh horde would have it).
func load_dict(d: Dictionary) -> void:
	var brains: Array = d.get("pool", [])
	var loaded: Array[PackedFloat32Array] = []
	for a: Variant in brains:
		var g := TinyBrain.from_array(a)
		if g.size() != TinyBrain.SIZE:
			return  # a broken pool: keep the one we have
		loaded.append(g)
	if loaded.is_empty():
		return
	pool = loaded
	gens.resize(pool.size())
	var saved_gens: Array = d.get("gens", [])
	for i in pool.size():
		gens[i] = int(saved_gens[i]) if i < saved_gens.size() else 0
	nights = int(d.get("nights", 0))
	learned = int(d.get("learned", 0))
	_next = int(d.get("next", 0))
	history = (d.get("history", []) as Array).duplicate(true)
	start = (d.get("start", {}) as Dictionary).duplicate()
	if start.is_empty():
		start = probe()
	lines = PackedStringArray(d.get("lines", []))
	last = (d.get("last", {}) as Dictionary).duplicate()
	_banked.clear()
	for b: Variant in d.get("banked", []):
		if b is Array and (b as Array).size() == 2 and int(b[0]) < pool.size():
			_banked.append([int(b[0]), float(b[1])])
	var r: Array = d.get("rng", [])
	if r.size() == 2:
		_rng.seed = str(r[0]).to_int()
		_rng.state = str(r[1]).to_int()
