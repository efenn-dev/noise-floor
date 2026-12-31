extends SceneTree
## One half of a two-process co-op check (tools/coop_pair.sh runs both): the real main scene as the host or the joiner,
## over 127.0.0.1. Each walks its own player and prints whether it saw the other one move on screen (PeerView).
## -- --role=host|joiner --link-port=N [--fail-first] (a join to a dead port before the real one) [--rejoin] (leave, come back)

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
			if NetSession.current != null:
				NetSession.current.close()
			current_scene._reload_with("")
			GameSession.started = false
			await _wait(4.0)
			paused = false
	print("PAIR %s: %s" % [role, "OK" if ok else "FAILED"])
	quit(0 if ok else 1)


func _host() -> void:
	var main := current_scene
	var net := NetSession.start(root)
	net.host("Dad", _port())
	net._beacon.set_dest_address("127.0.0.1", NetSession.BEACON_PORT)  # not onto the real network
	net.attach(main.sim)
