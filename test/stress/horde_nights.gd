extends SceneTree
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): what a horde learns over N nights in the
## practice arena (HordeArena), as a markdown table. Numbers only; not a test_*.gd, so tools/test.sh never runs it.
## Run it with tools/horde_nights.sh [--nights=N] [--scenario=decoy|yard|field] [--seed=S] [--fresh] [--classic]
## [--out=PATH]: --fresh starts from random brains instead of the pre-trained ones in data/horde_start.json; --classic
## runs ordinary zombies (no brains) in the same nights, the baseline; --out also writes the report to PATH.
## Each row is one night: what the zombies did with the brains they had that night (the mind reader's numbers for
## those brains on the right), then the horde learns at its dawn.

func _initialize() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var parts := a.substr(2).split("=", true, 1)
			args[parts[0]] = parts[1] if parts.size() > 1 else ""
	var nights := maxi(1, int(args.get("nights", "20")))
	var scenario := str(args.get("scenario", "decoy"))
	var seed_value := int(args.get("seed", "1"))
	var data := GameData.load_default()
	if not data.load_errors.is_empty():
		print("ERROR: horde_nights: %s" % ", ".join(data.load_errors))
		quit(1)
		return
	if args.has("fresh"):
		data.horde_start = {}
	var mind := HordeMind.new(data, seed_value)
	mind.enabled = true
	mind.ensure_pool()
	var out := PackedStringArray()
	var classic := args.has("classic")
	out.append("# Horde brains: %d nights in the %s arena (seed %d, %s)" % [nights, scenario, seed_value,
			"ordinary zombies, no brains" if classic else ("random brains" if args.has("fresh") else "pre-trained brains")])
	out.append("")
	out.append("Each row is one night with the brains the horde had then. decoy = zombies that went to the lone "
			+ "machine; reached = zombies that got to the survivor (3 m); bites = damage to the survivor; downs = times it "
			+ "went down; walls = yard walls broken. Mind reader (the share of the horde's 16 brains): pass = pass up a "
			+ "louder machine nobody is near for a quieter place with people (an ordinary zombie: never); lone = go to a "
			+ "machine nobody is near when it's all they hear; people = follow people's sounds; answer = follow a groan; "
			+ "call = groan on seeing you; pace = speed when seeing you; flank = swing in a crowd.")
	out.append("")
	out.append("| night | zombies | decoy % | reached % | bites | downs | walls | kills | groans | score mean | brains replaced | pass % | lone % | people % | answer % | call % | pace | flank m |")
	out.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for line in out:
		print(line)
	var first := mind.probe()
	var t0 := Time.get_ticks_msec()
	var results := []
	for n in nights:
		var played := mind.probe()
		var arena := HordeArena.new(mind, hash([seed_value, n]), scenario)
		arena.classic = classic
		var r := arena.run_night()
		results.append(r)
		var row := "| %d | %d | %s | %d | %d | %d | %d | %d | %d | %.2f | %d | %d | %d | %d | %d | %d | %.2fx | %.1f |" % [
				n + 1, r["zombies"], str(r["decoy_pct"]) if int(r["decoy_pct"]) >= 0 else "-", r["reached_pct"], r["bites"],
				r["downs"], r["walls"], r["kills"], r["groans"], float(r["score_mean"]), r["replaced"],
				roundi(played["decoy"]), roundi(played["lone_machine"]), roundi(played["people"]),
				roundi(played["groan"]), roundi(played["groan_seen"]), played["pace_seen"], played["flank_crowd"]]
		if classic:
			row = "| %d | %d | %s | %d | %d | %d | %d | %d | - | - | - | - | - | - | - | - | - | - |" % [n + 1, r["zombies"],
					str(r["decoy_pct"]) if int(r["decoy_pct"]) >= 0 else "-", r["reached_pct"], r["bites"], r["downs"],
					r["walls"], r["kills"]]
		out.append(row)
		print(row)
	var last := mind.probe()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	out.append("")
	out.append("%d nights in %.1f s of wall time (%.2f s a night)." % [nights, secs, secs / nights])
	var w := mini(5, maxi(1, floori(nights / 2.0)))
	out.append("Averages, first %d nights against the last %d: %s; %s." % [w, w, _avg(results.slice(0, w)),
			_avg(results.slice(nights - w))])
	out.append("")
	out.append("What the horde learned (night 1's brains against the brains after night %d's dawn):" % nights)
	var said := HordeMind.describe(first, last)
	if said.is_empty():
		said.append("Nothing worth saying: no number moved past its threshold.")
	for line: String in said:
		out.append("- " + line)
	for line: String in out.slice(out.size() - said.size() - 5):
		print(line)
	if args.has("out") and str(args["out"]) != "":
		var f := FileAccess.open(str(args["out"]), FileAccess.WRITE)
		if f == null:
			print("ERROR: horde_nights: can't write %s" % args["out"])
			quit(1)
			return
		f.store_string("\n".join(out) + "\n")
		f.close()
		print("Report written to %s" % args["out"])
	quit(0)


## One window of nights in words: the means of decoy %, reached %, bites and downs.
static func _avg(rows: Array) -> String:
	var keys := ["decoy_pct", "reached_pct", "bites", "downs"]
	var sums := {}
	for k: String in keys:
		sums[k] = 0.0
	for r: Dictionary in rows:
		for k: String in keys:
			sums[k] += float(r[k]) / rows.size()
	return "decoy %s, reached %d%%, bites %d, downs %.1f" % [
			"%d%%" % roundi(sums["decoy_pct"]) if sums["decoy_pct"] >= 0.0 else "-", roundi(sums["reached_pct"]),
			roundi(sums["bites"]), sums["downs"]]
