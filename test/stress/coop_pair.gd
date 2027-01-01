extends SceneTree
## One half of a two-process co-op check (tools/coop_pair.sh runs both): the real main scene as the host or the joiner,
## over 127.0.0.1. Each walks its own player and prints whether it saw the other one move on screen (PeerView).
## Co-op C: then the joiner builds a floor, searches a container, takes what's in it, swings and drops something, and the
## host checks that all of it happened in its world, the joiner that its copy still agrees with the host's.
## -- --role=host|joiner --link-port=N [--fail-first] (a join to a dead port before the real one) [--rejoin] (leave, come back)
## [--reload] (then the host saves and loads with the joiner in the game: the joiner must land in the loaded world)
## [--sks] use the SKS instead of the hunting rifle for the paired repair and shot.

var opts := {}
var role := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=")
		opts[p[0]] = p[1] if p.size() > 1 else ""
	role = opts["role"]
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if current_scene != null and current_scene.is_node_ready() and what.call():
			return true
		await process_frame
	return false


func _port() -> int:
	return int(opts["link-port"])


## Walks the local player sideways and watches the other one's body: how far did it travel on this screen?
func _watch(seconds: float) -> float:
	var main := current_scene
	var other := 1 if role == "host" else 0
	var view: PeerView = main.find_children("*", "PeerView", true, false)[0]
	var last := Vector3.INF
	var travelled := 0.0
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var t := 0.0
	var home: Vector3 = main.player.global_position
	while Time.get_ticks_msec() < end and current_scene == main:
		t += 1.0 / 60.0
		main.player.global_position = home + Vector3(sin(t * 2.0) * 1.5, 0, 0)
		var body: Node3D = view.bodies.get(other)
		if body != null and body.visible:
			if last != Vector3.INF:
				travelled += body.position.distance_to(last)
			last = body.position
		await process_frame
	print("PAIR %s: %s | mine %s sim says %s | theirs %s body %s | paused %s sim paused %s slot %d of %d" % [role, NetSession.current.counts if NetSession.current != null else {},
			main.player.global_position, main.sim.players[main.sim.local].pos, main.sim.players[other].pos if main.sim.players.size() > other else null,
			last, paused, main.sim.paused, main.sim.local, main.sim.players.size()])
	return travelled


func _join(port: int) -> void:
	current_scene._listen_for_games()
	current_scene._start_join("127.0.0.1", port, "Kid")


func _in() -> bool:
	return NetSession.is_joiner() and NetSession.current.local_slot >= 0 and NetSession.current.sim != null \
			and current_scene.sim.local > 0


func _run() -> void:
	await _until(func() -> bool: return current_scene.sim != null, 60.0)
	await _wait(1.0)
	var ok := true
	paused = false
	if role == "host":
		_host()
		print("PAIR host: ready")
		var rounds := 2 if opts.has("rejoin") else 1
		for r in rounds:
			ok = await _until(func() -> bool: return not NetSession.current._live.is_empty(), 75.0) and ok  # loaded and walking
			var far := await _watch(6.0)
			print("PAIR host round %d: the joiner's body moved %.1f m" % [r + 1, far])
			ok = ok and far > 3.0
			ok = await _see_things_done(r) and ok
			if opts.has("reload"):
				ok = await _load_while_in() and ok
			_time_refreshes()
			await _until(func() -> bool: return NetSession.current.peers.is_empty(), 30.0)
			await _wait(1.0)
			var view: PeerView = current_scene.find_children("*", "PeerView", true, false)[0]
			var ghost: bool = view.bodies.has(1) and view.bodies[1].visible
			print("PAIR host round %d: body still standing there after they left: %s" % [r + 1, ghost])
			ok = ok and not ghost
	else:
		if opts.has("fail-first"):
			_join(_port() + 7)
			await _until(func() -> bool: return NetSession.current == null, 20.0)
			print("PAIR joiner: first try failed as planned")
		for r in (2 if opts.has("rejoin") else 1):
			_join(_port())
			var got := await _until(_in, 45.0)
			print("PAIR joiner round %d: in the host's world: %s" % [r + 1, got])
			ok = ok and got
			if got:
				await _wait(0.5)
				var far := await _watch(6.0)
				print("PAIR joiner round %d: the host's body moved %.1f m" % [r + 1, far])
				ok = ok and far > 3.0
				ok = await _do_things(r) and ok
				if opts.has("reload"):
					ok = await _follow_the_load(r) and ok
			if NetSession.current != null:
				NetSession.current.close()
			current_scene._reload_with("")
			GameSession.started = false
			await _wait(4.0)
			paused = false
	print("PAIR %s: %s" % [role, "OK" if ok else "FAILED"])
	quit(0 if ok else 1)


## A floor's cell for each round, clear of the start.
func _cell(r: int) -> Vector2i:
	return Vector2i(3 + r, 3)


func _floor(sim: SimWorld, r: int) -> bool:
	return sim.build.pieces.has(sim.build.key_for("foundation", _cell(r), BuildGrid.Side.NORTH))


## A separate aisle each round, with room to stand in front of either panel.
func _equipment(r: int) -> Dictionary:
	return {"nail_turret": Vector2i(3 + r * 2, 5), "smelter": Vector2i(3 + r * 2, 7),
			"workbench": Vector2i(3 + r * 2, 9), "window": Vector2i(3 + r * 2, 11)}


func _fixture(sim: SimWorld, id: String, cell: Vector2i, side: int = BuildGrid.Side.NORTH) -> bool:
	# Pre-existing fixtures. Leave the new player's recipes, resources and progression alone.
	var key := sim.build.key_for(id, cell, side)
	if sim.build.pieces.has(key):
		print("PAIR host: fixture already occupied at ", key)
		return false
	sim.build.restore(key, {"id": id, "cell": cell, "side": side, "hp": sim.data.buildables[id]["hp"]})
	return true


func _install(sim: SimWorld, r: int) -> bool:
	for id: String in _equipment(r):
		var cell: Vector2i = _equipment(r)[id]
		for piece: String in ["foundation", id]:
			if not _fixture(sim, piece, cell):
				return false
	sim.factory.machines[_equipment(r)["smelter"]].output["metal_plate"] = 2
	return _install_line(sim, r)


## A short line outside the panel test's supply radius. The host sends a load
## out, then the guest sends it back after the window shot in the same game.
func _rail_start(r: int) -> Vector2i:
	return Vector2i(-6, 15 + r * 5)


func _install_line(sim: SimWorld, r: int) -> bool:
	var at := _rail_start(r)
	for i in 7:
		var kind := "rail_station" if i == 0 or i == 6 else "rail"
		if not _fixture(sim, kind, at + Vector2i(i, 0), BuildGrid.Side.EAST):
			return false
	for cell: Vector2i in [at + Vector2i.DOWN, at + Vector2i(6, 1)]:
		for id: String in ["foundation", "storage"]:
			if not _fixture(sim, id, cell):
				return false
	sim.storages[sim.build.key_for("storage", at + Vector2i.DOWN)].add("scrap_metal", 12)
	return true


func _delivered(sim: SimWorld, r: int, back: bool) -> bool:
	var at := _rail_start(r)
	var station := sim.build.key_for("rail_station", at)
	var a: Inventory = sim.storages.get(sim.build.key_for("storage", at + Vector2i.DOWN))
	var b: Inventory = sim.storages.get(sim.build.key_for("storage", at + Vector2i(6, 1)))
	var cart: Dictionary = sim.rails.carts.get(station, {})
	return a != null and b != null and not cart.is_empty() and cart.cargo.is_empty() \
			and sim.rails.stations[station].load != back \
			and a.count("scrap_metal") == (12 if back else 0) and b.count("scrap_metal") == (0 if back else 12)


func _reverse_line(g: GuestWorld, r: int) -> bool:
	# At normal speed each leg has two five-second stops plus acceleration,
	# travel and braking. The far crates also need a full network sweep.
	if not await _until(func() -> bool: return _delivered(g, r, false), 23.0):
		print("PAIR joiner: first shipment never arrived")
		return false
	var key := g.build.key_for("rail_station", _rail_start(r) + Vector2i(6, 0))
	# Face the unloading dock and take the same path as pressing E in play.
	# Stay off the track so the guest doesn't stop the returning cart.
	var main := current_scene
	var center := g.build.piece_center(key)
	main.player.global_position = Vector3(center.x, 0.3, center.z - 2.6)
	await _wait(0.35)
	main.player.camera.look_at(center)
	var before := g.seq
	var result: String = main.interactor.interact()
	if main.interactor.target_key != key or g.seq != before + 1:
		print("PAIR joiner: failed to switch station ", key, " looking at ", main.interactor.target_key, " ", result)
		return false
	var done := await _until(func() -> bool: return g.acked >= g.seq and _delivered(g, r, true), 25.0)
	print("PAIR joiner: reversed the line once and got 12 scrap back: ", done and g.seq == before + 1)
	return done and g.seq == before + 1 and (r == 0 or _delivered(g, r - 1, true))


## Each visit starts with an empty new turret. While the guest reloads or returns
## to a noisy base it can already be firing. No nails can disappear or duplicate.
func _accounted(t: Factory.Turret, expected: int) -> bool:
	return t != null and t.ammo >= 0 and t.shots >= 0 and t.ammo + t.shots == expected


func _worked(sim: SimWorld, r: int, after_load := false) -> bool:
	var t: Factory.Turret = sim.factory.turrets.get(_equipment(r)["nail_turret"])
	var m: Factory.Machine = sim.factory.machines.get(_equipment(r)["smelter"])
	if t == null or m == null or m.output.get("metal_plate") != 1:
		return false
	if r == 0 and not after_load:
		return t.ammo == 4 and t.shots == 0
	print("PAIR ", role, ": ", "after load" if after_load else "return visit", ", ", t.ammo, " nails in turret, ", t.shots, " fired")
	return _accounted(t, 4)


func _use_panels(g: GuestWorld, r: int) -> bool:
	var main := current_scene
	var panel: FactoryScreen = main.factory_screen
	var buttons := {"nail_turret": ["Ammo_nails_Load_5", "Ammo_nails_Take_1"], "smelter": ["Output_metal_plate_Take_1"]}
	for id: String in buttons:
		var key := g.build.key_for(id, _equipment(r)[id])
		if not await _until(func() -> bool: return g.build.pieces.has(key), 5.0):
			return false
		var center := g.build.piece_center(key)
		main.player.global_position = Vector3(center.x, 0.3, center.z + 1.8)
		await _wait(0.3)
		main.player.camera.look_at(center)
		main.interactor.interact()
		if not panel.is_open() or panel.access.key != key:
			print("PAIR joiner: failed to open %s, looking at %s" % [id, main.interactor.target_key])
			return false
		for control: String in buttons[id]:
			panel.refresh()
			var button := panel.find_child(control, true, false) as Button
			if button == null or button.disabled:
				print("PAIR joiner: unavailable button ", control)
				panel.close()
				return false
			var seq := g.seq
			button.pressed.emit()
			if g.seq <= seq or not await _until(func() -> bool: return g.acked >= g.seq and g.held.is_empty(), 5.0):
				panel.close()
				return false
			if id == "nail_turret":
				var expected := 5 if control == "Ammo_nails_Load_5" else 4
				var turret: Factory.Turret = g.factory.turrets.get(_equipment(r)[id])
				if not _accounted(turret, expected) or g.inventory.count("nails") != 7 + 3 * r - expected:
					print("PAIR joiner: nails lost or duplicated after ", control)
					panel.close()
					return false
		panel.close()
	print("PAIR joiner: confirmed the turret and smelter buttons: ", _worked(g, r))
	return _worked(g, r) and g.inventory.count("nails") == 3 * (r + 1)


func _pane(sim: SimWorld, r: int) -> String:
	return sim.build.key_for("window", _equipment(r)["window"])


## Wait until the end of the original inventory checks before supplying a damaged rifle.
func _supply_rifle(kid: PlayerSlot) -> Dictionary:
	var rifle: Dictionary = kid.gear.equipped.get("primary", {})
	if rifle.is_empty():
		rifle = kid.gear.make("sks" if opts.has("sks") else "hunting_rifle", "civilian", "white")
		rifle.parts.sight = kid.gear.make("scope", "civilian", "white")
		kid.gear.pieces.append(rifle)
		kid.gear.equip(rifle.uid)
	rifle.condition = 0.35
	rifle.loaded = 1
	kid.inventory.give_all({"scrap_metal": 3, "nails": 6})
	return rifle.duplicate(true)


func _serviced(sim: SimWorld, r: int, original: Dictionary) -> bool:
	var kid: PlayerSlot = sim.players[1]
	var gun: Dictionary = kid.gear.equipped.get("primary", {})
	return sim.build.is_broken(_pane(sim, r)) and gun.get("uid") == original.uid and gun.loaded == 0 \
			and gun.parts.sight.uid == original.parts.sight.uid and gun.condition > 0.9 \
			and kid.inventory.count("nails") == 3 * (r + 1) and kid.inventory.count("repair_kit") == 0 \
			and kid.inventory.count("scrap_metal") == 0


func _bench_and_fire(g: GuestWorld, r: int) -> bool:
	var main := current_scene
	if not await _until(func() -> bool: return g.inventory.count("scrap_metal") >= 3 and g.gear.equipped.get("primary") is Dictionary, 10.0):
		print("PAIR guest: missing bench supplies")
		return false
	var gun: Dictionary = g.gear.equipped.primary.duplicate(true)
	var bench: WorkbenchScreen = main.workbench_screen
	var key := g.build.key_for("workbench", _equipment(r)["workbench"])
	var center := g.build.piece_center(key)
	main.player.global_position = Vector3(center.x, 0.3, center.z + 1.8)
	await _wait(0.3)
	main.player.camera.look_at(center)
	main.interactor.interact()
	if not bench.is_open() or bench.bench_key != key:
		print("PAIR guest: missed workbench, looking at ", main.interactor.target_key)
		return false
	for control: String in ["Make_bench_repair_kit", "Repair_%d" % gun.uid]:
		bench.refresh()
		var button := bench.button(control)
		if button == null or button.disabled:
			print("PAIR guest: disabled ", control)
			bench.close()
			return false
		var issued := g.seq
		button.pressed.emit()
		if g.seq != issued + 1 or not await _until(func() -> bool: return g.acked >= g.seq, 5.0):
			bench.close()
			return false
	bench.close()
	g.draw_weapon("primary")
	center = g.build.piece_center(_pane(g, r))
	main.player.global_position = Vector3(center.x, 0.3, center.z + 3.5)
	await _wait(1.0)
	main.player.camera.look_at(center + Vector3.UP * 0.1)
	var before := g.seq
	# The host's serial keeps increasing when this guest leaves and comes back.
	# Count actual callbacks, including the following refreshes, instead of serials.
	var impacts: Array[Dictionary] = []
	var record := func(event: Dictionary) -> void: impacts.append(event)
	g.flight.landed.connect(record)
	var quiet := g.last_impact == 0  # this new guest has seen no previous hits
	var fired: int = main.shooter.fire()
	var ok := quiet and fired == -1 and g.seq == before + 1 and g.flight.flying.is_empty()
	ok = await _until(func() -> bool: return not impacts.is_empty() and _serviced(g, r, gun), 6.0) and ok
	await _wait(0.35)
	g.flight.landed.disconnect(record)
	var expected := "sks" if opts.has("sks") else "hunting_rifle"
	ok = ok and impacts.size() == 1 and impacts[0].owner == g.local and impacts[0].base == expected \
			and impacts[0].fx == "glass" and impacts[0].serial == g.last_impact
	print("PAIR joiner: repaired rifle and one confirmed glass impact: %s, actions %d, impacts %d, serial %d" % [
			ok, g.seq - before, impacts.size(), g.last_impact])
	g.draw_weapon("weapon")
	await _until(func() -> bool: return g.acked >= g.seq, 5.0)
	return ok


## The joiner plays: through the same SimWorld methods the keys call.
func _do_things(r: int) -> bool:
	var main := current_scene
	var g: GuestWorld = main.sim
	var ok := true
	await _until(func() -> bool: return g.inventory.count("plank") >= 20, 10.0)  # the host hands some over
	var at: Vector3 = g.player_pos
	var why := g.place_piece("foundation", _cell(r), BuildGrid.Side.NORTH, at)
	print("PAIR joiner: builds a floor: '%s'" % why)
	ok = ok and why == ""
	var box := "pair_%d" % r
	ok = await _until(func() -> bool: return g.loot.containers.has(box), 10.0) and ok
	if ok:
		main.player.global_position = g.loot.containers[box]["pos"] + Vector3(0.6, 0.05, 0)
		await _wait(0.4)
		g.take_all(box)
		await _until(func() -> bool: return g.acked >= g.seq, 5.0)
		await _wait(0.3)
		print("PAIR joiner: took from the box: %d nails" % g.inventory.count("nails"))
		ok = ok and g.inventory.count("nails") == 7 + 3 * r  # three saved per earlier visit
		ok = await _use_panels(g, r) and ok
	for i in 3:
		g.player.swing_cooldown = 0.0
		g.swing()
		await _wait(0.4)
	g.drop_items("plank", 1)
	ok = await _until(func() -> bool: return g.acked >= g.seq and g.held.is_empty(), 5.0) and ok
	ok = await _bench_and_fire(g, r) and ok
	ok = await _reverse_line(g, r) and ok
	await _wait(1.0)
	print("PAIR joiner: %d actions done, %d planks and %d nails left, %d bags about, the floor stands: %s" % [g.acked,
			g.inventory.count("plank"), g.inventory.count("nails"), g.bags.size(), _floor(g, r)])
	return ok and _floor(g, r) and g.bags.size() >= 1


## The host hands the joiner a few things and sees what they do with them.
func _see_things_done(r: int) -> bool:
	var sim: SimWorld = current_scene.sim
	var kid: PlayerSlot = sim.players[1]
	if not _install(sim, r):
		print("PAIR host: failed to place the factory fixtures")
		return false
	var plates := kid.inventory.count("metal_plate")
	kid.inventory.give_all({"plank": 20 - kid.inventory.count("plank")})  # no more: full pockets take nothing
	var box := "pair_%d" % r
	sim.loot.add(box, "fridge", kid.pos + Vector3(0, 0, 1.0))
	sim.loot.reveal(box)
	sim.loot.inventory(box).take_all(NetSync.counts(sim.loot.inventory(box)))
	sim.loot.inventory(box).give_all({"nails": 7})
	var before := kid.acts
	var ok := await _until(func() -> bool: return _floor(sim, r), 20.0)
	print("PAIR host: the joiner's floor stands: %s" % ok)
	ok = await _until(func() -> bool: return sim.loot.inventory(box).count("nails") == 0, 10.0) and ok
	print("PAIR host: the joiner emptied the box: %s, has %d nails" % [ok, kid.inventory.count("nails")])
	var worked := await _until(func() -> bool: return _worked(sim, r), 12.0)
	print("PAIR host: four nails loaded, one plate collected: ", worked)
	ok = ok and worked and kid.inventory.count("nails") == 3 * (r + 1) and kid.inventory.count("metal_plate") == plates + 1
	ok = await _until(func() -> bool: return kid.acts >= before + 3 and not sim.bags.is_empty(), 10.0) and ok
	print("PAIR host: saw %d swings, %d bag(s) dropped; actions got %d" % [kid.acts - before, sim.bags.size(),
			NetSession.current.counts["actions_got"]])
	var original := _supply_rifle(kid)
	var fired := await _until(func() -> bool: return _serviced(sim, r, original), 18.0)
	print("PAIR host: same rifle, scope, one spent round and broken pane: ", fired)
	ok = ok and fired
	var returned := await _until(func() -> bool: return _delivered(sim, r, true), 47.0)
	print("PAIR host: guest reversed the line and all 12 scrap returned: ", returned)
	ok = ok and returned
	return ok


func _load_while_in() -> bool:
	await _wait(3.0)
	# Capture an ID. The scene being replaced is freed while _until is polling.
	var previous := current_scene.get_instance_id()
	GameSession.save_path = "user://pair_save.json"
	var why: String = current_scene.save_game()
	current_scene.load_game()
	var ok := await _until(func() -> bool: return current_scene.get_instance_id() != previous and current_scene.sim != null \
			and NetSession.current.sim == current_scene.sim and not NetSession.current._live.is_empty(), 60.0)
	print("PAIR host: saved ('%s') and loaded; the joiner is back in: %s" % [why, ok])
	if not ok:
		return false
	var sim: SimWorld = current_scene.sim
	ok = await _until(func() -> bool: return sim.players[1].acts >= 1, 20.0)
	print("PAIR host: and swings in the loaded world: %s" % ok)
	return ok and why == "" and _delivered(sim, 0, true) and _worked(sim, 0, true)


func _follow_the_load(r: int) -> bool:
	var previous := current_scene.get_instance_id()
	var ok := await _until(func() -> bool: return current_scene.get_instance_id() != previous and _in(), 60.0)
	await _wait(1.0)
	var g: GuestWorld = current_scene.sim
	ok = ok and _floor(g, r) and not g.players[g.local].stats.dead
	var swung := g.swing()
	var t0 := Time.get_ticks_msec()
	await _until(func() -> bool: return g.acked >= g.seq, 15.0)
	print("PAIR joiner: in the loaded world, floor there: %s, swung %s, %d of %d actions done after %d ms" % [ok, swung, g.acked, g.seq,
			Time.get_ticks_msec() - t0])
	return ok and swung and g.acked == g.seq and _worked(g, r, true) and _delivered(g, r, true) and g.inventory.count("nails") == 3 * (r + 1) \
			and g.build.is_broken(_pane(g, r)) and g.gear.equipped.primary.loaded == 0


## What a refresh costs the host with everything in it: a new NetSync's first (everything) and the ones after.
func _time_refreshes() -> void:
	var sim: SimWorld = current_scene.sim
	var s := NetSync.new(sim)
	s.forget()
	var worst := 0
	var total := 0
	var bytes := 0
	var first := 0
	for i in 41:
		var t0 := Time.get_ticks_usec()
		var packed := NetSession.pack(s.refresh(0.1))
		var took := Time.get_ticks_usec() - t0
		if i == 0:
			first = took
			continue
		total += took
		worst = maxi(worst, took)
		bytes = maxi(bytes, packed.size())
	print("PAIR host: a refresh takes %.1f ms on average, %.1f at worst (the first %.1f), %d bytes at most" % [total / 40000.0,
			worst / 1000.0, first / 1000.0, bytes])


func _host() -> void:
	var main := current_scene
	var net := NetSession.start(root)
	net.host("Dad", _port())
	net._beacon.set_dest_address("127.0.0.1", NetSession.BEACON_PORT)  # not onto the real network
	net.attach(main.sim)
