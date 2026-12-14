extends "res://test/base_test.gd"
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): TinyBrain, HordeMind (listening, groans, the
## score, the dawn, the mind reader), NoiseField's memory of people's sounds, ZombieBrain's flank and groan, saves (and
## a version-27 save from before), the co-op refresh, the practice arena, and that the experiment OFF changes nothing.

var data := GameData.load_default()


## A brain with every wire 0 except `wires` (index -> weight).
static func _brain(wires: Dictionary) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	g.resize(TinyBrain.SIZE)
	for i: int in wires:
		g[i] = wires[i]
	return g


## The wire from sense `sense` to inner neuron `h`.
static func _in(sense: int, h: int) -> int:
	return sense * TinyBrain.NH + h


## The wire from inner neuron `h` to action `action`.
static func _to(h: int, action: int) -> int:
	return TinyBrain.NI * TinyBrain.NH + h * TinyBrain.NO + action


## A horde whose brains are `brains`, with a NoiseField that remembers people's sounds.
func _world(brains: Array) -> Dictionary:
	var build := BuildGrid.new(data)
	var noise := NoiseField.new(data, build)
	noise.track_life = true
	var horde := Horde.new(data, 1, null)
	var mind := HordeMind.new(data, 1)
	mind.enabled = true
	for g: PackedFloat32Array in brains:
		mind.pool.append(g)
	mind.gens.resize(mind.pool.size())
	mind.start = mind.probe()
	horde.mind = mind
	return {"noise": noise, "horde": horde, "mind": mind, "factory": Factory.new(data)}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _round_trip(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func test_the_data_and_the_starting_horde() -> void:
	var horde_errors := Array(data.validate()).filter(func(e: String) -> bool: return e.contains("horde"))
	eq(horde_errors, [], "horde_brains.json and horde_start.json validate")
	eq(int(data.horde["pool_size"]), 16, "16 brains")
	var trained: Array = data.horde_start.get("pool", [])
	eq(trained.size(), 16, "the starting horde has 16 trained brains")
	check(trained.all(func(b: Variant) -> bool: return b is Array and (b as Array).size() == TinyBrain.SIZE),
			"each with all %d wires" % TinyBrain.SIZE)
	var bad := GameData.load_default()
	bad.horde["learn"]["replace_per_night"] = 9
	check(Array(bad.validate()).any(func(e: String) -> bool: return e.contains("replace_per_night")),
			"learning more than half the pool a night is refused")
	# night 1 is like ordinary zombies: it walks to every machine, normal speed, straight at you, no groans
	var mind := HordeMind.new(data)
	mind.ensure_pool()
	var p := mind.probe()
	eq(p, mind.start, "the starting horde is what night 1 is measured against")
	near(p["lone_machine"], 100.0, "every brain goes to a machine nobody is near")
	near(p["decoy"], 0.0, "and none can tell it from a place with people yet")
	near(p["people"], 100.0, "every brain goes to people's sounds")
	near(p["groan_seen"], 0.0, "none groans")
	near(p["pace_seen"], 1.0, "normal speed when they see you")
	near(p["pace_calm"], 1.0, "and on the way to a sound")
	near(p["flank_crowd"], 0.0, "straight at you")


func test_a_tiny_brain_runs_like_the_plain_loops() -> void:
	eq(TinyBrain.SIZE, 108, "14 senses x 6 inner neurons + 6 x 4 actions")
	eq(TinyBrain.SENSES.size(), TinyBrain.NI, "a name for every sense")
	eq(TinyBrain.ACTIONS.size(), TinyBrain.NO, "and every action")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var a := TinyBrain.actions()
	var b := TinyBrain.actions()
	var worst := 0.0
	for n in 60:
		var g := TinyBrain.random(rng)
		var s := TinyBrain.senses()
		for i in TinyBrain.NI - 1:
			s[i] = 0.0 if rng.randf() < 0.3 else rng.randf_range(-1.0, 1.0)
		TinyBrain.run(g, s, a)
		TinyBrain.run_slow(g, s, b)
		for k in TinyBrain.NO:
			worst = maxf(worst, absf(a[k] - b[k]))
	near(worst, 0.0, "the hand-written run() gives what the plain loops give", 0.00001)
	TinyBrain.run(_brain({}), TinyBrain.senses(), a)
	near(a[TinyBrain.A_FOLLOW], 0.5, "a wire-less brain is undecided about following")
	near(a[TinyBrain.A_FLANK], 0.0, "and doesn't swing")
	near(HordeMind.pace_of(a[TinyBrain.A_PACE], [0.85, 1.2]), 1.0, "and walks at normal speed")
	near(HordeMind.pace_of(0.0, [0.85, 1.2]), 0.85, "its slowest")
	near(HordeMind.pace_of(1.0, [0.85, 1.2]), 1.2, "its fastest")


func test_a_child_changes_a_few_wires_and_a_save_keeps_them() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var g := TinyBrain.random(rng)
	eq(TinyBrain.mutate(g, rng, 0.0, 0.3), g, "with no chance of change: an exact copy")
	var c := TinyBrain.mutate(g, rng, 0.12, 0.3)
	var changed := 0
	for i in TinyBrain.SIZE:
		if c[i] != g[i]:
			changed += 1
	check(changed > 0 and changed < 30, "a few wires change (%d of %d)" % [changed, TinyBrain.SIZE])
	var half := TinyBrain.mutate(g, rng, 0.0, 0.3, 0.5)
	near(half[7], g[7] * 0.5, "shrink pulls every wire toward 0", 0.00001)
	var back := TinyBrain.from_array(JSON.parse_string(JSON.stringify(TinyBrain.to_array(g))))
	eq(back.size(), TinyBrain.SIZE, "a saved brain comes back whole")
	var worst := 0.0
	for i in TinyBrain.SIZE:
		worst = maxf(worst, absf(back[i] - g[i]))
	near(worst, 0.0, "to 4 places", 0.0001)
	eq(TinyBrain.from_array([1.0, 2.0]).size(), 0, "a brain of the wrong size is refused")
	eq(TinyBrain.from_array("brain").size(), 0, "and anything that isn't a list")


func test_noise_remembers_where_people_have_been() -> void:
	var w := _world([])
	var noise: NoiseField = w["noise"]
	var at := Vector3(-25, 0, 0)
	near(noise.life_level(at), 0.0, "nobody yet")
	for i in 3:
		noise.emit_kind(at + Vector3(0, 0, i * 4.0), "footstep_walk")
		noise.refresh(w["factory"], 1.1)
	near(noise.life_level(at), 1.0, "three steps: a busy place")
	noise.emit_kind(at + Vector3(0, 0, 8.5), "footstep_walk")
	noise.refresh(w["factory"], 0.1)
	eq(noise.life.size(), 3, "a step beside the last one a moment later adds nothing")
	near(noise.life_level(Vector3(25, 0, 0)), 0.0, "50 m away nobody has been")
	noise.emit_kind(at, "zombie_bash")
	noise.emit(at, 52.0, "groan", "groan:1")
	noise.refresh(w["factory"], 1.1)
	eq(noise.life.size(), 3, "zombies' bashing and groans aren't people")
	noise.refresh(w["factory"], 31.0)
	near(noise.life_level(at), 0.0, "after half a minute of quiet it's forgotten")
	var off := NoiseField.new(data, BuildGrid.new(data))
	off.emit_kind(at, "footstep_walk")
	off.refresh(w["factory"], 1.0)
	eq(off.life.size(), 0, "with the experiment off nothing is kept")


func test_a_brain_picks_which_sound_is_worth_walking_to() -> void:
	var ordinary := _brain({_in(TinyBrain.S_BIAS, 0): 2.0, _to(0, TinyBrain.A_FOLLOW): 3.0})  # follows anything it hears
	var seeker := _brain({_in(TinyBrain.S_LIFE, 0): 3.0, _to(0, TinyBrain.A_FOLLOW): 3.0})  # only where people have been
	var w := _world([ordinary, seeker])
	var noise: NoiseField = w["noise"]
	var horde: Horde = w["horde"]
	var mind: HordeMind = w["mind"]
	var busy := Vector3(-25, 1, 0)
	var lone := Vector3(15, 1, 0)
	for i in 3:
		noise.emit_kind(busy + Vector3(2, -1, i * 4.0), "footstep_walk")
		noise.refresh(w["factory"], 1.1)
	noise.continuous.append_array([{"pos": lone, "loudness": 80.0, "key": "", "kind": "salvager"},
			{"pos": busy, "loudness": 70.0, "key": "", "kind": "generator"}])
	var ctx := {"night": true, "pieces": {}}
	var a := horde.spawn("shambler", Vector3.ZERO)
	var heard := noise.heard_list(a.pos, a.hearing(true), 2)
	eq(heard.size(), 2, "it hears both machines")
	check(_flat(heard[0]["pos"], lone) < 0.1 and _flat(heard[1]["pos"], busy) < 0.1, "the lone one louder")
	mind.give(a, 0)
	mind.listen(a, noise, ctx, horde)
	eq(a.state, ZombieBrain.State.INVESTIGATE, "an ordinary brain goes")
	check(_flat(a.sound_pos, lone) < 0.1, "to the louder machine, like any zombie")
	near(a.pace, 1.0, "at normal speed")
	near(a.flank, 0.0, "with no swing")
	check(a.tested, "it had something to decide: it counts tonight")
	var b := horde.spawn("shambler", Vector3.ZERO)
	mind.give(b, 1)
	mind.listen(b, noise, ctx, horde)
	check(_flat(b.sound_pos, busy) < 0.1,
			"a brain that learned decoys passes up the lone machine for the place with people")
	noise.continuous = [{"pos": lone, "loudness": 80.0, "key": "", "kind": "salvager"}]
	var c := horde.spawn("shambler", Vector3.ZERO)
	mind.give(c, 1)
	mind.listen(c, noise, ctx, horde)
	check(c.state != ZombieBrain.State.INVESTIGATE, "and with only the lone machine to hear, it stays where it is")
	var p := mind.probe()
	near(p["decoy"], 50.0, "the mind reader: one brain of two passes up the decoy")
	near(p["lone_machine"], 50.0, "one of two goes to a machine nobody is near")


func test_a_zombie_that_sees_you_can_groan_and_others_answer() -> void:
	var caller_brain := _brain({_in(TinyBrain.S_SEES, 1): 3.0, _to(1, TinyBrain.A_GROAN): 3.0})
	var answer_brain := _brain({_in(TinyBrain.S_GROAN, 0): 3.0, _to(0, TinyBrain.A_FOLLOW): 3.0})
	var w := _world([caller_brain, answer_brain])
	var noise: NoiseField = w["noise"]
	var horde: Horde = w["horde"]
	var mind: HordeMind = w["mind"]
	var ctx := {"night": true, "pieces": {}}
	var caller := horde.spawn("shambler", Vector3(0, 0, -10))
	mind.give(caller, 0)
	caller.state = ZombieBrain.State.CHASE
	caller.sees_now = true
	caller.seen_dist = 6.0
	noise.refresh(w["factory"], 0.05)
	mind.listen(caller, noise, ctx, horde)
	check(caller.groaning > 0.0, "it groans")
	eq(caller.groans, 1, "once")
	eq(caller.move_speed(), 0.0, "standing still while it groans")
	mind.listen(caller, noise, ctx, horde)
	eq(caller.groans, 1, "and not again until its cooldown is over")
	noise.refresh(w["factory"], 0.05)  # the groan is out
	var other := horde.spawn("shambler", Vector3(8, 0, -10))
	mind.give(other, 1)
	mind.listen(other, noise, ctx, horde)
	eq(other.state, ZombieBrain.State.INVESTIGATE, "another zombie answers it")
	check(_flat(other.sound_pos, caller.pos) < 0.1, "walking to the one that groaned")
	eq(other.called_by, caller.id, "and remembers who called it")
	var who := {"dead": false, "pos": Vector3(4, 0, -16), "index": 0}
	mind.note_tick(other, who, 0.05, [{"target": "player"}], horde)
	near(other.hit_damage, other.attack_damage(), "its bite counts for its own brain")
	near(caller.assist_damage, other.attack_damage(), "and for the brain that called it")
	var calm := horde.spawn("shambler", Vector3(-20, 0, 0))
	mind.give(calm, 0)
	calm.sees_now = true
	mind.listen(calm, noise, ctx, horde)
	eq(calm.groans, 0, "a zombie that isn't after anything doesn't groan")
	for i in 20:
		caller.think(0.05, Vector3(0, 0, -16), true, false, {})
	near(caller.groaning, 0.0, "a groan lasts under a second", 0.0001)
	check(caller.groan_cd > 0.0, "the cooldown is longer")


func test_a_flanker_swings_out_far_off_and_comes_straight_in_close() -> void:
	var z := Horde.new(data, 1, null).spawn("shambler", Vector3.ZERO)
	z.flank = 6.0
	var aim := z.flanked(Vector3(0, 0, -14))
	near(_flat(aim, Vector3(0, 0, -14)), 6.0, "14 m off: 6 m out to the side")
	near(aim.z, -14.0, "to the side, not nearer or further")
	eq(z.flanked(Vector3(0, 0, -3)), Vector3(0, 0, -3), "within 4 m: straight at you")
	z.flank = -6.0
	check(z.flanked(Vector3(0, 0, -14)).x > 0.0, "a negative flank swings the other way")
	z.flank = 0.0
	eq(z.flanked(Vector3(0, 0, -14)), Vector3(0, 0, -14), "no flank: straight at you")
	z.flank = 6.0
	for i in 5:
		z.think(0.05, Vector3(0, 0, -14), true, false, {})
	eq(z.state, ZombieBrain.State.CHASE, "it sees you and chases")
	near(_flat(z.target_pos, Vector3(0, 0, -14)), 6.0, "aiming at the flanked spot", 0.05)
	var normal := z.move_speed()
	z.pace = 1.2
	near(z.move_speed(), normal * 1.2, "pace scales its chase speed")


func test_a_zombie_scores_for_getting_close_and_biting() -> void:
	var mind := HordeMind.new(data)
	var z := Horde.new(data, 1, null).spawn("shambler", Vector3.ZERO)
	var w: Dictionary = data.horde["score"]
	near(mind.score(z), 0.0, "nothing done: nothing scored")
	z.best_dist = 0.0
	near(mind.score(z), float(w["close"]), "right up to you: all of 'close'")
	z.best_dist = float(w["close_range"]) / 2.0
	near(mind.score(z), float(w["close"]) / 2.0, "half way: half")
	z.hit_damage = 20.0
	z.break_damage = 100.0
	z.assist_damage = 10.0
	var gained := 20.0 * float(w["hit"]) + 100.0 * float(w["structure"]) + 10.0 * float(w["assist"])
	near(mind.score(z), float(w["close"]) / 2.0 + gained, "bites, broken pieces and bites it called in add up")
	var high := mind.score(z)
	z.stuck_time = 10.0
	z.groans = 2
	z.hurry_time = 30.0
	near(mind.score(z), high - 10.0 * float(w["stuck"]) - 2.0 * float(w["groan"]) - 30.0 * float(w["tire"]),
			"time stuck, groans and hurrying cost a little")


func test_at_dawn_the_worst_brains_are_replaced_by_children_of_the_best() -> void:
	var horde := Horde.new(data, 1, null)
	var mind := HordeMind.new(data, 3)
	mind.enabled = true
	horde.mind = mind
	mind.ensure_pool()
	var before: Array[PackedFloat32Array] = mind.pool.duplicate()
	var zs: Array[ZombieBrain] = []
	for i in 16:
		var z := horde.spawn("shambler", Vector3(i * 3.0, 0, 0))
		mind.assign(z)
		zs.append(z)
		z.tested = true
		z.best_dist = float(i)  # brain i got i metres from you: brain 0 did best, brain 15 worst
	eq(zs.map(func(z: ZombieBrain) -> int: return z.mind_index), range(16), "brains handed out in turn")
	for i in range(8, 16):
		mind.bank(zs[i])  # half of them cleared away during the night: their scores still count
		eq(zs[i].best_dist, INF, "a cleared zombie's score is banked")
	var lines := mind.end_night(horde)
	eq(mind.nights, 1, "a dawn")
	eq(mind.learned, 1, "it learned")
	eq(int(mind.last["replaced"]), 4, "at most 4 brains a night (the cap on how fast it learns)")
	eq(int(mind.last["scored"]), 16, "every brain had a score")
	for i in 12:
		check(mind.pool[i] == before[i], "brain %d kept" % i)
	for i in range(12, 16):
		check(mind.pool[i] != before[i], "brain %d (among the worst) replaced" % i)
		eq(mind.gens[i], 1, "by a child one change on")
		var closest := TinyBrain.SIZE
		for parent in 8:
			var differ := 0
			for k in TinyBrain.SIZE:
				if mind.pool[i][k] != before[parent][k]:
					differ += 1
			closest = mini(closest, differ)
		check(closest < 40, "of one of the better half, with a few changes (%d wires)" % closest)
	eq(zs[0].mind_index, 0, "a zombie with a kept brain keeps it")
	eq(zs[13].mind_index, -1, "one whose brain was replaced no longer speaks for any")
	check(zs.all(func(z: ZombieBrain) -> bool: return not z.tested and z.best_dist == INF), "scores start afresh")
	eq(mind.history.size(), 1, "the mind reader's numbers are kept for the dawn")
	check(not lines.is_empty() and lines == mind.lines, "and what changed is said in words")
	var nz := horde.spawn("shambler", Vector3.ZERO)
	mind.assign(nz)
	eq(nz.mind_index, 0, "tomorrow's zombies get brains in turn again, the new ones too")


func test_with_too_few_zombies_to_judge_it_learns_nothing() -> void:
	var horde := Horde.new(data, 1, null)
	var mind := HordeMind.new(data, 3)
	mind.enabled = true
	mind.ensure_pool()
	var before: Array[PackedFloat32Array] = mind.pool.duplicate()
	for i in 3:
		var z := horde.spawn("shambler", Vector3(i * 3.0, 0, 0))
		mind.assign(z)
		z.tested = true
		z.best_dist = float(i)
	for i in 5:
		mind.assign(horde.spawn("shambler", Vector3(i * 3.0, 0, 9)))  # heard nothing, saw nobody
	var lines := mind.end_night(horde)
	eq(int(mind.last["replaced"]), 0, "nothing replaced")
	eq(mind.learned, 0, "a dawn it didn't learn on")
	eq(mind.pool, before, "every brain as it was")
	check(lines.size() == 1 and lines[0].contains("learned nothing"), "and it says so")


func test_the_mind_reader_says_what_changed_in_plain_words() -> void:
	var before := {"decoy": 0.0, "lone_machine": 100.0, "people": 100.0, "groan": 94.0, "groan_seen": 0.0,
			"pace_seen": 1.0, "pace_calm": 1.0, "flank_crowd": 0.0}
	eq(HordeMind.describe(before, before).size(), 0, "nothing moved: nothing said")
	var after := before.duplicate()
	after["decoy"] = 63.0
	after["groan_seen"] = 5.0  # under the 10% worth saying
	after["pace_seen"] = 1.1
	after["flank_crowd"] = 2.4
	var lines := HordeMind.describe(before, after)
	eq(lines.size(), 3, "three changes worth saying")
	check(lines[0].contains("learning your decoys") and lines[0].contains("63%") and lines[0].contains("0% before"),
			"the decoys: %s" % lines[0])
	check(lines[1].contains("hurry more") and lines[1].contains("1.10x"), "the pace: %s" % lines[1])
	check(lines[2].contains("swing out wider") and lines[2].contains("2.4 m"), "the flank: %s" % lines[2])
	var mind := HordeMind.new(data)
	eq(mind.readout().size(), 0, "no brains, no readout")
	mind.ensure_pool()
	var out := mind.readout()
	eq(out.size(), 1 + HordeMind.PROBES.size(), "a line about the nights, then one per probe")
	check(out[1].begins_with("Pass up a louder machine") and out[1].contains("(night 1: 0%)"), out[1])


func test_off_by_default_and_off_changes_nothing() -> void:
	var sim := SimWorld.new(21.0)
	check(not sim.horde_mind.enabled and not sim.noise.track_life, "off in a new world")
	check(not Settings.horde_brains, "and in the settings")
	var z := sim.horde.spawn("shambler", sim.player_pos + Vector3(0, 0, -20))
	for i in 40:
		sim.step()
	check(z.mind.is_empty() and z.mind_index == -1, "an ordinary zombie has no brain")
	check(z.pace == 1.0 and z.flank == 0.0 and z.groaning == 0.0, "and walks and turns as ever")
	eq(sim.noise.life.size(), 0, "no memory of people's sounds")
	eq(sim.horde_mind.pool.size(), 0, "no horde brains made")
	var d := SaveGame.to_dict(sim)
	check(not d.has("horde_mind"), "a save has no horde brains")
	check((d["zombies"] as Array).all(func(e: Dictionary) -> bool: return not e.has("mind")), "nor its zombies")
	sim.enable_horde_brains(true)
	for i in 4:
		sim.step()
	check(not z.mind.is_empty() and z.mind_index >= 0, "on: it gets a brain")
	z.pace = 1.2
	z.flank = 3.0
	z.groaning = 0.5
	sim.horde_mind.gens[z.mind_index] = 3
	z.glow = 0.5
	sim.enable_horde_brains(false)
	check(z.pace == 1.0 and z.flank == 0.0 and z.groaning == 0.0, "off again: an ordinary zombie at once")
	eq(z.glow, 0.0, "its eyes stop glowing")
	check(not z.mind.is_empty(), "keeping its brain, unused")
	eq(sim.noise.life.size(), 0, "and the memory of people's sounds is dropped")
	sim.enable_horde_brains(true)
	near(z.glow, 0.5, "on again: they glow as its brain has changed (3 of 6)")


func test_at_dawn_the_base_log_says_what_the_horde_learned() -> void:
	var sim := SimWorld.new(3.0)
	sim.enable_horde_brains(true)
	var zs: Array[ZombieBrain] = []
	for i in 8:
		zs.append(sim.horde.spawn("shambler", sim.player_pos + Vector3(i * 6.0 - 20.0, 0, -60)))
	sim.step()
	for i in 8:
		zs[i].tested = true
		zs[i].best_dist = 5.0 + i
	sim.clock.time_of_day = sim.clock.sunrise_hour - 0.01
	var logged := sim.base_log.entries.size()
	for i in 40:
		sim.step()
	eq(sim.horde_mind.nights, 1, "the horde had a dawn")
	var said: Array = sim.base_log.entries.slice(logged).filter(func(e: Dictionary) -> bool:
		return str(e["text"]).begins_with("The horde: "))
	check(not said.is_empty(), "the base log says what it learned")
	check(sim.messages.any(func(m: Dictionary) -> bool: return str(m["text"]).begins_with("The horde learned")),
			"and a message says to look")
	for i in 400:
		sim.step()
	eq(sim.horde_mind.nights, 1, "one dawn a day")


func test_what_the_horde_learned_goes_through_a_save() -> void:
	var sim := SimWorld.new(21.0)
	sim.enable_horde_brains(true)
	for i in 10:
		sim.horde.spawn("shambler", sim.player_pos + Vector3(i * 5.0 - 25.0, 0, -50))
	sim.step()
	var n := 0
	for z: ZombieBrain in sim.horde.zombies.values():
		z.tested = true
		z.best_dist = 3.0 * n
		n += 1
	sim.horde_mind.end_night(sim.horde)
	sim.step()
	var d := _round_trip(SaveGame.to_dict(sim))
	check(d.has("horde_mind"), "the save keeps the horde's brains")
	eq(int(d["version"]), 27, "in a version-27 save (an added key: the main game loads it and ignores it)")
	var b := SimWorld.new(21.0)
	eq(SaveGame.apply(b, d), "", "it loads")
	check(not b.horde_mind.enabled, "loading doesn't switch the experiment on (the setting does)")
	var m := sim.horde_mind
	eq(b.horde_mind.pool.size(), m.pool.size(), "every brain")
	var worst := 0.0
	for i in m.pool.size():
		for k in TinyBrain.SIZE:
			worst = maxf(worst, absf(b.horde_mind.pool[i][k] - m.pool[i][k]))
	near(worst, 0.0, "wire for wire", 0.0001)
	eq(b.horde_mind.gens, m.gens, "how often each has changed")
	eq(b.horde_mind.nights, 1, "the nights")
	eq(b.horde_mind.history.size(), 1, "the mind reader's numbers")
	eq(b.horde_mind.lines, m.lines, "what changed at the last dawn")
	eq(b.horde_mind.start, m.start, "night 1's numbers")
	eq(b.horde_mind.to_dict()["rng"], m.to_dict()["rng"], "and its dice carry on where they were")
	var kept := 0
	for id: int in sim.horde.zombies:
		var z: ZombieBrain = sim.horde.zombies[id]
		if z.mind_index < 0:
			continue
		var bz: ZombieBrain = b.horde.zombies[id]
		eq(bz.mind_index, z.mind_index, "zombie %d keeps its brain" % id)
		check(bz.mind == b.horde_mind.pool[bz.mind_index], "and carries it")
		kept += 1
	check(kept > 0, "zombies with brains were saved")
	b.enable_horde_brains(true)
	b.step()
	check(b.horde.zombies.values().all(func(z: ZombieBrain) -> bool: return not z.mind.is_empty()),
			"switched on, every zombie has a brain (those whose brain was replaced get a new one)")


func test_a_version_27_save_from_before_horde_brains_loads() -> void:
	var d := SaveGame.read("res://test/fixtures/save_v27.json")
	eq(int(d["version"]), 27, "the fixture is a version-27 save")
	check(not d.has("horde_mind"), "from before horde brains")
	var sim := SimWorld.new(8.0, null, int(d["seed"]))
	var plan := TownPlan.generate(sim.seed_value, sim.data)
	sim.place_town(plan)
	sim.place_factory(plan)
	sim.place_props(plan)
	eq(SaveGame.apply(sim, d), "", "it loads")
	eq(sim.horde_mind.pool.size(), 0, "with no brains")
	eq(sim.horde.zombies.size(), (d["zombies"] as Array).size(), "and its zombies")
	sim.enable_horde_brains(true)
	sim.step()
	check(sim.horde.zombies.values().all(func(z: ZombieBrain) -> bool: return not z.mind.is_empty()),
			"switched on, its zombies get the starting horde's brains")
	var again := _round_trip(SaveGame.to_dict(sim))
	check(again.has("horde_mind"), "saved again, it holds them")


func test_a_joiner_sees_the_hosts_groans_and_glowing_eyes() -> void:
	var host := SimWorld.new(21.0, null, 3)
	host.enable_horde_brains(true)
	var kid := host.add_player("Kid")
	var z := host.horde.spawn("shambler", host.player_pos + Vector3(0, 0, -30))
	host.step()
	var copy := SimWorld.new(21.0, null, 3)
	eq(SaveGame.apply(copy, _round_trip(NetSync.snapshot(host))), "", "the joiner's copy loads")
	copy.local = kid
	copy.active = kid
	copy.paused = true
	var sync := NetSync.new(host)
	sync.refresh(0.5)
	z.groaning = 0.6
	z.glow = 0.5
	NetSync.apply_refresh(copy, NetSession.unpack(NetSession.pack(sync.refresh(0.1))), kid)
	var cz: ZombieBrain = copy.horde.zombies[z.id]
	near(cz.groaning, 0.6, "the groan (the joiner's body moans and stands still)")
	near(cz.glow, 0.5, "and the eye glow")
	check(not copy.horde_mind.enabled, "the brains themselves run on the host only")


func test_the_practice_arena_runs_the_same_night_twice() -> void:
	var a := HordeMind.new(data, 4)
	var b := HordeMind.new(data, 4)
	var ra: Array = HordeArena.learn_nights(a, 1, 11)
	var rb: Array = HordeArena.learn_nights(b, 1, 11)
	eq(ra[0]["bites"], rb[0]["bites"], "the same bites")
	eq(ra[0]["decoy_pct"], rb[0]["decoy_pct"], "the same zombies fooled by the decoy")
	eq(a.pool, b.pool, "and the same brains after its dawn")
	eq(a.nights, 1, "an arena night ends in a dawn")
	check(int(ra[0]["zombies"]) >= HordeArena.IDLERS + HordeArena.WAVE_SIZE, "with waves")
	var c := HordeMind.new(data, 4)
	var arena := HordeArena.new(c, 11, "decoy")
	arena.classic = true
	arena.run_night()
	eq(c.nights, 0, "ordinary zombies (the baseline) leave the brains alone")
