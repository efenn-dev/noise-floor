extends "res://test/base_test.gd"
## Co-op B: the link itself, host and joiner in this one process (two multiplayer branches under the tree's root, ENet
## over 127.0.0.1): the joiner says hello and gets a slot, the world arrives as a save file, refreshes flow into the
## joiner's copy, the joiner's position flows up, and the host's beacon is heard.

const PORT := 40711
const WAIT := 900  # frames, at most (15 s at 60 fps)


## A branch under the tree's root with its own multiplayer (the runner's root isn't in the tree until a frame passes).
func _branch(p_name: String) -> Node:
	var root := Node.new()
	root.name = p_name
	tree.root.add_child(root)
	await tree.process_frame
	tree.set_multiplayer(SceneMultiplayer.new(), root.get_path())
	return root


func _until(what: Callable) -> bool:
	for i in WAIT:
		if what.call():
			return true
		await tree.process_frame
	return what.call()


func _world(seed_value: int) -> SimWorld:
	var sim := SimWorld.new(12.0, null, seed_value, "normal")
	_lay(sim, seed_value)
	return sim


func _lay(sim: SimWorld, seed_value: int) -> void:
	var plan := TownPlan.generate(seed_value, sim.data)
	sim.place_town(plan)
	sim.place_factory(plan)
	sim.place_props(plan)
	sim.horde.spawn_town(6)  # the plan alone spawns nobody; main.gd does that
	sim.director.first_night_warning_sent = true
	sim.director.first_night_wave_sent = true
	sim.director.first_morning_sent = true


func test_a_joiner_gets_a_slot_the_world_refreshes_and_the_host_gets_its_position() -> void:
	var a: Node = await _branch("NetA")
	var b: Node = await _branch("NetB")
	var host := NetSession.new()
	host.name = "NetSession"
	host.beacon_address = "127.0.0.1"
	a.add_child(host)
	var joiner := NetSession.new()
	joiner.name = "NetSession"
	b.add_child(joiner)
	await tree.process_frame  # both links are ready
	var sim := _world(4)
	eq(host.host("Dad", PORT), "", "hosting")
	host.attach(sim)
	check(NetSession.pack({"a": 1}).size() > 0 and NetSession.unpack(NetSession.pack({"a": Vector3(1, 2, 3)}))["a"] == Vector3(1, 2, 3),
			"dictionaries pack and unpack")
	eq(joiner.listen(), "", "the joiner listens for games")
	eq(joiner.join("127.0.0.1", PORT, "Kid"), "", "joining")
	check(await _until(func() -> bool: return joiner.local_slot >= 0), "the joiner is welcomed (%s)" % joiner.status)
	eq(joiner.local_slot, 1, "into slot 1")
	eq(sim.players.size(), 2, "the host added a player")
	if sim.players.size() == 2:
		eq(sim.players[1].name, "Kid", "by name")
	check(sim.messages.any(func(m: Dictionary) -> bool: return "Kid joined" in str(m["text"])), "and says so")
	check(await _until(func() -> bool: return joiner.snapshot_ready), "the world arrives (%s)" % joiner.status)
	var d := SaveGame.read(NetSession.JOIN_FILE)
	eq(int(d.get("version", 0)), SaveGame.VERSION, "as a save of the current version")
	eq((d.get("players", []) as Array).size(), 2, "with both players")
	var copy := GuestWorld.new(12.0, null, 4, "normal")
	_lay(copy, 4)
	eq(SaveGame.apply(copy, d), "", "the joiner's copy loads from it")
	copy.local = 1
	copy.active = 1
	copy.paused = true
	joiner.attach(copy)
	for i in 60:
		sim.step()  # the host's world moves on 3 s
	check(await _until(func() -> bool: return joiner.counts["refreshes_got"] >= 3), "refreshes arrive (%d)" % joiner.counts["refreshes_got"])
	near(copy.clock.time_of_day, sim.clock.time_of_day, "the copy's clock follows the host's", 0.01)
	eq(copy.horde.zombies.size(), sim.horde.zombies.size(), "and its zombies")
	copy.players[1].pos = Vector3(5, 0, 9)
	check(await _until(func() -> bool: return sim.players[1].pos.distance_to(Vector3(5, 0, 9)) < 0.01),
			"the host has where the joiner walked to (%s)" % str(sim.players[1].pos))
	check(copy.send.is_valid(), "what the joiner does goes up the link")
	var before: int = sim.players[1].inventory.count("plank")
	sim.players[1].inventory.give_all({"plank": 3})
	check(await _until(func() -> bool: return copy.inventory.count("plank") == before + 3), "the host's rules fill their pockets")
	copy.drop_items("plank", 2)
	check(await _until(func() -> bool: return sim.players[1].inventory.count("plank") == before + 1), "what they drop is gone on the host")
	check(await _until(func() -> bool: return copy.acked == copy.seq), "and the host says it's done")
	check(await _until(func() -> bool: return not joiner.games.is_empty()), "the joiner heard the host's beacon")
	if not joiner.games.is_empty():
		var g: Dictionary = joiner.games.values()[0]
		eq(g["name"], "Dad", "whose game it is")
		eq(int(g["port"]), PORT, "and its port")
	check(host.counts["refreshes_sent"] >= 3 and host.counts["states_got"] >= 1, "the host counted refreshes out and states in")
	copy.players[1].away = true  # wrong on purpose: the host's word fixes it
	check(await _until(func() -> bool: return not copy.players[1].away), "a refresh says who is in the game")
	joiner.snapshot_ready = false
	var loaded := SimWorld.new(9.0, null, 5, "normal")  # the host loads another save with the joiner in the game
	host.attach(loaded)
	check(await _until(func() -> bool: return joiner.snapshot_ready), "the joiner is sent the loaded world")
	eq(loaded.players[1].name, "Kid", "with a place in it")
	check(joiner.sim == null and not copy.send.is_valid(), "and nothing more goes to or from the old one")
	joiner.close()
	check(await _until(func() -> bool: return host.peers.is_empty()), "the host hears the joiner leave")
	check(loaded.players[1].away, "and the player who left is away")
	host.close()
	eq(joiner.role, "", "closed")
	tree.set_multiplayer(null, a.get_path())
	tree.set_multiplayer(null, b.get_path())
	a.queue_free()
	b.queue_free()
	await tree.process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(NetSession.JOIN_FILE))


func test_a_second_link_gets_the_same_name() -> void:
	var a := NetSession.start(tree.root)
	await tree.process_frame
	eq(str(a.name), "NetSession", "the first link's name")
	a.close()
	var b := NetSession.start(tree.root)  # the same frame, as after a failed join
	check(b != a, "a closed link isn't used again")
	eq(str(b.name), "NetSession", "the next one has the name the other PC looks for")
	b.close()
	await tree.process_frame


func test_changes_missed_while_loading_are_kept_in_order() -> void:
	var a := {"clock": [1.0, 1], "pieces": [["add", "k", {}]], "searched": ["fridge"], "supplies": {"n": 1}}
	var b := {"clock": [2.0, 1], "pieces": [["remove", "k"]], "hp": [["w", 5]]}
	var m := NetSync.merge_changes(a, b)
	eq(m["pieces"], [["add", "k", {}], ["remove", "k"]], "piece changes stay in order")
	eq(m["searched"], ["fridge"], "searched containers are kept")
	eq(m["hp"], [["w", 5]], "and damage")
	eq(m["supplies"], {"n": 1}, "and the last supplies")
	check(not m.has("clock"), "what every refresh carries isn't")
	var c := NetSync.merge_changes({"own": {1: {"bag": 1, "skill": 1}}, "boxes": {"a": 1}, "world": {"power": 1}},
			{"own": {1: {"bag": 2}}, "boxes": {"b": 2}, "world": {"power": 2}})
	eq(c["own"], {1: {"bag": 2, "skill": 1}}, "of pockets, the newest of each part")
	eq(c["boxes"], {"a": 1, "b": 2}, "every container that changed")
	eq(c["world"], {"power": 2}, "and the newest of the rest")


func test_two_builds_are_told_apart() -> void:
	var was := GameSession.version_path
	GameSession.version_path = "user://test_version.txt"
	var f := FileAccess.open(GameSession.version_path, FileAccess.WRITE)
	f.store_line("d54b7b9 Deposits")
	f.close()
	check(GameSession.same_version("d54b7b9e1 Deposits you can see"), "the same commit written longer")
	check(not GameSession.same_version("6966ea6 Survivors"), "an older build")
	check(GameSession.same_version(""), "a copy that doesn't say passes")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.version_path))
	GameSession.version_path = was


func test_a_player_who_left_is_out_of_the_world() -> void:
	var sim := SimWorld.new()
	sim.add_player("Kid")
	sim.players[1].away = true
	var food: float = sim.players[1].stats.food
	for i in 200:
		sim.step()
	eq(sim.players[1].stats.food, food, "they don't get hungry while away")
	check(sim.players[0].stats.food < 100.0, "the host does")
	var view := PeerView.new(sim)
	tree.root.add_child(view)
	view._process(0.016)
	check(not view.bodies[1].visible, "nobody stands where they left")
	sim.players[1].away = false
	view._process(0.016)
	check(view.bodies[1].visible, "and they're there once they're back")
	view.free()


func test_a_joiner_with_nobody_there_is_told() -> void:
	var b: Node = await _branch("NetLonely")
	var joiner := NetSession.new()
	joiner.name = "NetSession"
	b.add_child(joiner)
	await tree.process_frame
	var why := [""]  # a lambda copies a plain local; an array it can write into
	joiner.link_failed.connect(func(w: String) -> void: why[0] = w)
	eq(joiner.join("127.0.0.1", PORT + 5, "Kid"), "", "joining a port with nobody on it starts")
	check(await _until(func() -> bool: return why[0] != ""), "and fails in words (%s)" % why[0])
	check("Nobody answered" in why[0], "which say nobody answered")
	joiner.close()
	tree.set_multiplayer(null, b.get_path())
	b.queue_free()
	await tree.process_frame
