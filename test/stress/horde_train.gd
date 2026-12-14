extends SceneTree
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): teaches the starting horde in the practice
## arena (HordeArena) and writes its brains to data/horde_start.json, so a game's first night isn't random brains.
## Not a test_*.gd; run it with tools/horde_train.sh [--nights=N] [--seed=S] [--out=PATH].
## It starts from random brains and learns faster than a game is allowed to (half the brains replaced each night,
## bigger changes; every child's wires also shrink 5% toward 0, so no habit grows too strong for the game to change),
## on "field" and "yard" nights only, with the "life" senses off (they read 0, HordeMind.life_senses): there are no decoys
## there, nobody is ever away from their machines, so there's nothing to tell apart. Then every brain's "life" wires
## (those senses to the inner neurons) and its pace, flank and groan wires (inner neurons to those actions) are set to
## 0: the starting horde walks to every machine, walks at normal speed, comes straight at you and never groans, like
## ordinary zombies; it has only learned what's worth walking to. Telling a decoy from a place with people, and the
## rest, it learns in the game, a little each dawn.

const LEARN := {"replace_per_night": 8, "min_scored": 4, "rate": 0.2, "size": 0.4, "shrink": 0.95}
const SCENARIOS := ["field", "yard"]


func _initialize() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var parts := a.substr(2).split("=", true, 1)
			args[parts[0]] = parts[1] if parts.size() > 1 else ""
	var nights := maxi(2, int(args.get("nights", "40")))
	var seed_value := int(args.get("seed", "1"))
	var path := str(args.get("out", "res://data/horde_start.json"))
	var data := GameData.load_default()
	if not data.load_errors.is_empty():
		print("ERROR: horde_train: %s" % ", ".join(data.load_errors))
		quit(1)
		return
	data.horde_start = {}  # from random brains
	var mind := HordeMind.new(data, seed_value)
	mind.cfg = data.horde.duplicate(true)
	mind.cfg["learn"] = LEARN.duplicate()
	mind.enabled = true
	mind.life_senses = false
	mind.ensure_pool()
	var t0 := Time.get_ticks_msec()
	var tail := []
	for n in nights:
		var arena := HordeArena.new(mind, hash([seed_value, "train", n]), SCENARIOS[n % SCENARIOS.size()])
		arena.life = false
		var r := arena.run_night()
		if n % 10 == 9 or n == nights - 1:
			print("night %d (%s): reached %d%%, bites %d, downs %d, groans %d, score mean %.2f" % [n + 1, r["scenario"],
					r["reached_pct"], r["bites"], r["downs"], r["groans"], float(r["score_mean"])])
		if n >= nights - 10:
			tail.append(r)
	var trained := mind.probe()
	for i in mind.pool.size():
		var g := mind.pool[i]
		for h in TinyBrain.NH:
			for s: int in [TinyBrain.S_LIFE, TinyBrain.S_GOING_LIFE]:
				g[s * TinyBrain.NH + h] = 0.0
			for k: int in [TinyBrain.A_PACE, TinyBrain.A_FLANK, TinyBrain.A_GROAN]:
				g[TinyBrain.NI * TinyBrain.NH + h * TinyBrain.NO + k] = 0.0
		mind.pool[i] = g
	var probe := mind.probe()
	print("before the life, pace, flank and groan wires were cleared: %s" % JSON.stringify(trained))
	print("trained %d nights in %.1f s; mind reader: %s" % [nights, (Time.get_ticks_msec() - t0) / 1000.0,
			JSON.stringify(probe)])
	var brains := PackedStringArray()
	for g: PackedFloat32Array in mind.pool:
		brains.append("\t\t" + JSON.stringify(TinyBrain.to_array(g)))
	var reached := 0.0
	var bites := 0.0
	for r: Dictionary in tail:
		reached += float(r["reached_pct"]) / tail.size()
		bites += float(r["bites"]) / tail.size()
	var about := ("Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): the starting horde's %d brains "
			+ "(TinyBrain wires), taught in the practice arena by tools/horde_train.sh --nights=%d --seed=%d (field and yard "
			+ "nights, no decoys, no memory of people's sounds; then the life, pace, flank and groan wires cleared, so it starts "
			+ "walking to every machine, chasing and calling like ordinary zombies). HordeMind.ensure_pool reads them; without this file a game starts with random brains.") % [
			mind.pool.size(), nights, seed_value]
	var text := "{\n\t\"_about\": %s,\n\t\"trained\": %s,\n\t\"pool\": [\n%s\n\t]\n}\n" % [JSON.stringify(about),
			JSON.stringify({"nights": nights, "seed": seed_value, "scenarios": SCENARIOS, "learn": LEARN, "probe": probe,
			"last_ten": {"reached_pct": snappedf(reached, 0.1), "bites": snappedf(bites, 0.1)}}), ",\n".join(brains)]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("ERROR: horde_train: can't write %s" % path)
		quit(1)
		return
	f.store_string(text)
	f.close()
	print("Wrote %s" % path)
	quit(0)
