extends "res://test/base_test.gd"


func test_listen_ping_and_relay() -> void:
	var w := SimWorld.new()
	var radio := w.homeward
	w.player_pos = Vector3(3, 0, 6)
	var fix: Dictionary = radio.reading(w, "scrap_heap")
	eq(fix.id, "town_scrap", "lead a new player to the nearest permanent scrap source")
	check(not fix.has("metres"), "listening withholds exact distance")
	eq(w.noise._pending.size(), 0, "the receiver stays silent to the horde")
	eq(w.locator_pulse(false), "", "first fix")
	eq(w.noise._pending[0].pos, w.player_pos, "local pulse gives away the player")
	check(w.locator_pulse(false) != "", "capacitor must recharge")
	eq(w.noise._pending.size(), 1, "holding the button makes one sound")
	check(radio.reading(w, "scrap_heap").has("metres"), "the fix gives range")
	eq(w.locator_pulse(true), "", "the relay can be used independently")
	eq(w.noise._pending[1].pos, Homeward.GATE, "remote call originates at the speaker")
	for i in 13 * SimWorld.TICK_RATE:
		w.step()
	check(not radio.reading(w, "scrap_heap").has("metres"), "the fix fades")
	w.player_pos = Vector3(505, 0, 505)
	check(w.locator_pulse(true) != "", "no relay from across the county")
	check(radio.contacts(w).is_empty(), "no remote wall hack")


func test_the_gate_counts_crossings_even_without_a_broadcast() -> void:
	var w := SimWorld.new()
	var gate: Vector3 = Homeward.GATE
	w.player_pos = gate + Vector3.LEFT * 18
	var dead := w.horde.spawn("shambler", gate + Vector3.RIGHT * 5)
	var walker := w.horde.spawn("shambler", gate + Vector3.LEFT * 6)
	var already := w.horde.spawn("shambler", gate)
	var high := w.horde.spawn("shambler", gate + Vector3.BACK * 4)
	w.step()
	eq(w.homeward.total, 0, "standing inside at first sight is not a crossing")
	dead.take_hit(500.0, Vector3.ZERO, 0.0)
	dead.pos = gate
	high.pos = gate + Vector3.UP * BuildGrid.STOREY
	walker.pos = gate
	w.step()
	eq(w.homeward.total, 1, "only one live ground-level arrival")
	already.pos = gate + Vector3.RIGHT * 4
	walker.pos = already.pos
	w.step()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.to_dict(w)))
	var loaded := SimWorld.new()
	eq(SaveGame.apply(loaded, saved), "", "load the ledger")
	loaded.horde.zombies[already.id].pos = gate
	loaded.horde.zombies[walker.id].pos = gate
	loaded.step()
	eq(loaded.homeward.total, 2, "a second visitor counts after reload but the same one never counts twice")
	check(loaded.noise.recent.is_empty(), "a reload plays no signal")
	saved.erase("homeward")
	var old := SimWorld.new()
	eq(SaveGame.apply(old, saved), "", "legacy save loads")
	eq(old.homeward.total, 0, "no forged receipts in old saves")


func test_real_hearing_and_contact_limits() -> void:
	var w := SimWorld.new()
	var radio := w.homeward
	var gate: Vector3 = Homeward.GATE
	w.player_pos = gate + Vector3.LEFT * 28
	var walker := w.horde.spawn("shambler", gate + Vector3.LEFT * 11)
	var far := w.horde.spawn("shambler", gate + Vector3.RIGHT * 120)
	walker.facing = Vector3.RIGHT
	eq(radio.contacts(w).size(), 1, "only motion inside the gate sensor")
	w.locator_pulse(false)
	for i in 10:
		w.step()
	eq(walker.target_pos, w.player_pos, "the shambler investigates the ping")
	w.locator_pulse(true)
	for i in 10:
		w.step()
	eq(walker.target_pos, gate, "louder nearby PA takes precedence")
	check(far.state != ZombieBrain.State.INVESTIGATE, "too far away to hear either")
	eq(w.horde.zombies.size(), 2, "no scripted spawns")
	walker.take_hit(1000, Vector3.ZERO, 0)
	check(radio.contacts(w).is_empty(), "dead contacts disappear")


func test_two_players_share_one_circuit_and_one_receipt() -> void:
	var w := SimWorld.new()
	var guest := GuestWorld.new()
	var slot := w.add_player("Second shift")
	var gate: Vector3 = Homeward.GATE
	w.players[slot].pos = gate + Vector3.LEFT * 10
	w.player_pos = gate + Vector3.LEFT * 15
	var walker := w.horde.spawn("shambler", gate + Vector3.LEFT * 4)
	w.step()
	var sync := NetSync.new(w)
	eq(SaveGame.apply(guest, JSON.parse_string(JSON.stringify(NetSync.snapshot(w)))), "", "join")
	guest.local = slot
	guest.active = slot
	guest.paused = true
	var wire := []
	guest.send = func(packet: Dictionary) -> void: wire.append(packet)
	eq(guest.locator_pulse(true), "", "ask the host to sound the PA")
	eq(wire.size(), 1, "one action")
	var packet: Dictionary = wire[0]
	sync.run_action(slot, {"do": "locator_pulse", "args": ["bad"], "n": 1})
	eq(w.noise._pending.size(), 0, "bad packet has no effect")
	sync.run_action(slot, packet)
	sync.run_action(slot, packet)
	check(w.locator_pulse(true) != "", "host must also wait for the relay")
	eq(w.noise._pending.size(), 1, "one sound from two requests")
	walker.pos = gate
	w.step()
	NetSync.apply_refresh(guest, sync.refresh(0.1), slot)
	eq(guest.homeward.total, 1, "both players read the crossing")
	check(guest.homeward.pa_left > 0, "both read the same cooldown")
	eq(guest.noise.recent.size(), 1, "requester hears the horn exactly once")
	sync.run_action(slot, {"do": "locator_pulse", "args": [false], "n": 2})
	check(w.homeward.remaining(slot) > 0 and w.homeward.remaining(0) == 0,
			"the guest's range fix belongs to them alone")
	w.players[slot].pos = gate + Vector3.RIGHT * 200
	w.homeward.pa_left = 0
	sync.run_action(slot, {"do": "locator_pulse", "args": [true], "n": 3, "at": gate, "face": Vector3.RIGHT})
	eq(w.homeward.pa_left, 0, "an action cannot move the sender into radio range")


func test_legacy_base_outranks_the_yard() -> void:
	var w := SimWorld.new()
	var gate := Homeward.new()
	var cell := BuildGrid.world_to_cell(Homeward.GATE)
	gate.site(w.build, {"pieces": [{"cell": [cell.x, cell.y]}]})
	check(not gate.linked(Homeward.GATE), "no equipment through a legacy base")
	eq(w.build.reserved_pad.size, Vector2i.ZERO, "legacy builders keep their spot")
	var second := Homeward.new()
	second.site(w.build, {"homeward": gate.to_dict()})
	check(not second.installed, "decision lasts across joins")
	var fresh := Homeward.new()
	fresh.site(w.build, {})
	w.give_debug_kit()
	check("evacuation gate" in w.build.can_place("foundation", cell, 0, w.inventory), "the gate stays clear")
	check(not w.build.reserved_pad.has_point(w.resource_node("town_scrap").cell), "the salvager still fits")


func test_each_band_matches_its_real_resource_and_respects_omissions() -> void:
	var w := SimWorld.new()
	var radio := Homeward.new()
	w.player_pos = Vector3(0, 0, 6)
	for kind: String in Homeward.BANDS:
		var pick := radio.reading(w, kind)
		check(not pick.is_empty() and w.resource_node(pick.id).kind == kind, "tune %s" % kind)
	w.player_pos = Vector3(-17, 0, 43)
	eq(radio.reading(w, "scrap_heap").id, "yard_scrap_south", "choose the closer spot")
	w.settle_nodes([], ["yard_scrap_south"])
	check(radio.reading(w, "scrap_heap").id != "yard_scrap_south", "never guide to a missing deposit")
	w.resource_nodes.clear()
	check(radio.reading(w, "scrap_heap").is_empty(), "no fake target")


func test_signals_respect_walls_and_share_no_cooldown() -> void:
	var w := SimWorld.new()
	w.give_debug_kit()
	var gate: Vector3 = Homeward.GATE
	var cell := BuildGrid.world_to_cell(gate) + Vector2i(2, 0)
	eq(w.build.place("foundation", cell, 0, w.inventory), "", "place a floor by the gate")
	eq(w.build.place("wall", cell, BuildGrid.Side.WEST, w.inventory), "", "block the sensor")
	w.player_pos = gate
	w.horde.spawn("shambler", gate + Vector3.RIGHT * 12)
	check(w.homeward.contacts(w).is_empty(), "the motion sensor cannot see through the wall")
	eq(w.locator_pulse(false), "", "ping")
	w.step()
	check(w.noise.loudest_heard(gate + Vector3.RIGHT * 12, 20).is_empty(), "one wall masks a near-limit fix")
	check(not w.noise.loudest_heard(gate + Vector3.LEFT * 12, 20).is_empty(), "same distance outdoors hears it")
	w.player.dead = true
	check(w.locator_pulse(true) != "", "a dead operator cannot use the PA")


func test_bearings_and_instrument_markings() -> void:
	eq(Wayline.bearing(Vector2.UP), "N", "town looks down -Z")
	eq(Wayline.bearing(Vector2(1, -1)), "NE", "diagonal bearing")
	eq(Wayline.bearing(Vector2.LEFT), "W", "wrap on the compass")
	eq(Wayline.bearing(Vector2.DOWN), "S", "behind the starting player")
	var dial := Wayline.new()
	dial._forward = Vector2.RIGHT
	dial._right = Vector2.DOWN
	eq(dial._local(Vector2.RIGHT), Vector2.UP, "facing east, the heap to the east is straight up the dial")
	eq(dial._local(Vector2.UP), Vector2.LEFT, "north is to the player's left")
	dial.free()
	var brands := {}
	for id: String in ["motion_sensor", "press", "nail_turret", "cart_stop", "hub"]:
		brands[FactoryBadge.maker(id)] = true
	eq(brands.size(), 5, "instruments, foundry, defense, delivery and evacuation")
	eq(FactoryBadge.maker("foundation"), "", "plain lumber has no maker's plate")
	var station := HomewardGate.new()
	var radio := Homeward.new()
	station.setup(radio)
	tree.root.add_child(station)
	await tree.process_frame
	check(not station._paper.visible, "the printer starts closed")
	check(not station.ticket.is_visible_in_tree(), "no paper before a crossing")
	radio.total = 3
	station._process(.1)
	check(station.ticket.is_visible_in_tree() and "03 RECEIVED" in station.ticket.text, "print the actual result")
	station.free()
