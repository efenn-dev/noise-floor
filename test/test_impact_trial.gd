extends "res://test/base_test.gd"
## Ballistics III. Exercise the real shooter, the host's sound field and the listener's decision.
var events: Array[Dictionary] = []
var material := "Steel"


func _surface(a: Vector3, b: Vector3) -> Dictionary:
	if a.z > -16.0 and b.z <= -16.0:
		return {"pos": a.lerp(b, (-16.0 - a.z) / (b.z - a.z)), "surface": material, "normal": Vector3.BACK}
	return {}


func _record(e: Dictionary) -> void:
	events.append(e)


func _shot(base: String, wall: String) -> SimWorld:
	var sim := SimWorld.new(10.0)
	sim.player_pos = Vector3.ZERO
	events.clear()
	material = wall
	var gun := sim.gear.make(base, "civilian", "white")
	sim.gear.pieces.append(gun)
	sim.equip_gear(gun.uid)
	sim.draw_weapon(sim.gear.slot_of(gun))
	sim.guns.raising = 0.0
	gun.loaded = 1
	sim.flight.cover = _surface
	sim.flight.landed.connect(_record)
	sim.flight.straight = true
	eq(sim.fire_round(Vector3.UP * 1.65, Vector3.FORWARD, gun.uid, true, 1), "", "fires")
	return sim


func _strikes(sim: SimWorld) -> Array:
	return sim.noise.recent.filter(func(s: Dictionary) -> bool: return str(s.kind).begins_with("strike_"))


func test_steel_pulls_listeners_but_wood_is_quiet_and_a_rifle_exposes_you() -> void:
	for case in [["crossbow", "Steel", "strike_steel"], ["crossbow", "Timber", ""],
			["hunting_rifle", "Steel", "gunshot_rifle"]]:
		var sim := _shot(case[0], case[1])
		var listener := Vector3(9, 0, -16)
		var z := sim.horde.spawn("shambler", listener)
		z.los_clear = false
		for tick in 21:
			sim.step()
			if tick < 5 and case[0] == "crossbow":
				check(_strikes(sim).is_empty(), "nothing rings in mid-air")
			if tick == 7:
				var best := sim.noise.loudest_heard(listener, 20)
				eq(best.get("kind", ""), case[2], "distance decides between launch and impact")
		eq(_strikes(sim).size(), 1, "one world sound")
		if case[0] == "crossbow" and case[1] == "Steel":
			eq(z.state, ZombieBrain.State.INVESTIGATE, "actual horde investigated")
			near(z.sound_pos.z, -16.0, "hears the shutter, not the player")
			near(z.sound_pos.x, 0, "impact point")
		elif case[1] == "Timber":
			check(z.state != ZombieBrain.State.INVESTIGATE, "too far from the wood")
		else:
			near(z.sound_pos.z, 0.0, "loud shot pulls towards shooter")


func test_pellets_dont_multiply_noise_or_bypass_walls() -> void:
	var sim := _shot("shotgun", "Steel")
	for i in 4:
		sim.step()
	eq(events.size(), 8, "eight contacts")
	eq(_strikes(sim).size(), 1, "single clang")
	if _strikes(sim).is_empty():
		return
	var hit: Dictionary = _strikes(sim).front()
	eq(hit.pos, events.front().pos, "impact has a world position")
	sim.noise.recent = [hit]
	var ear := Vector3(1, 0.1, -4)
	check(not sim.noise.loudest_heard(ear, 20).is_empty(), "open yard")
	var cell := Vector2i(0, -4)
	sim.build.restore(sim.build.key_for("soundproof_wall", cell), {"id": "soundproof_wall",
			"cell": cell, "side": 0, "hp": 80})
	check(sim.noise.loudest_heard(ear, 20).is_empty(), "soundproof wall blocks the clang")


func test_arm_stops_the_next_swing_without_cancelling_chase() -> void:
	var sim := _shot("pistol", "Steel")
	var z := sim.horde.spawn("shambler", Vector3.FORWARD)
	z.state = ZombieBrain.State.ATTACK
	z._cooldown = 0.0
	sim.flight.actors = func(_a: Vector3, _b: Vector3) -> Dictionary:
		return {"pos": Vector3(0, 1.65, -1), "zombie": z.id, "zone": "arm"}
	sim.flight.advance(sim, SimWorld.TICK)
	eq(events.front().zone, "arm", "actual round contacted the arm")
	check(z.think(0.05, Vector3.ZERO, true, false, {}).is_empty(), "hit arm interrupts")
	z.hear(Vector3(7,0,0))
	eq(z.state, ZombieBrain.State.ATTACK, "an active fight cannot be lured away")
	var attacks := 0
	for i in 16:
		attacks += z.think(0.05, Vector3.ZERO, true, false, {}).size()
	eq(attacks, 1, "attack resumes")
	sim._zone_effect(z, "leg")
	check(z.limp > 0.0, "leg still slows it")
	z._cooldown = 0.0
	sim.hit_zombie(z.id, "arm")
	eq(z._cooldown, 0.0, "existing melee balance is separate")


func test_misses_stay_silent_and_contacts_have_distinct_materials() -> void:
	for row in [["Steel","spark"],["Frame","wood"],["Concrete","dust"],["Brick","dust"],["Ground","grit"]]:
		var sim := _shot("pistol", row[0])
		for i in 4:
			sim.step()
		eq(events.front().fx, row[1], "material " + row[0])
		eq(_strikes(sim).size(), 1, "one noise on " + row[0])
	var miss := _shot("pistol", "Steel")
	miss.flight.cover = Callable()
	for i in 17:
		miss.step()
	eq(events.front().surface, "Miss", "end of travel")
	eq(_strikes(miss).size(), 0, "no phantom sound")


func test_live_drill_tracks_real_bodies_and_the_escape() -> void:
	var path := "res://scenes/diversion.tscn"
	check(ResourceLoader.exists(path), "diversion route exists")
	if not ResourceLoader.exists(path):
		return
	var drill := (load(path) as PackedScene).instantiate() as Node3D
	tree.root.add_child(drill)
	drill.player.use_device_input = false
	drill.shooter.no_spread = true
	for i in 12:
		await tree.physics_frame
	eq(drill.sim.guns.base_id(), "crossbow", "starts quiet")
	eq(drill.remaining, 6, "six at the crossing")
	var from: Vector3 = drill.player.camera.global_position
	drill.player.camera.look_at(Vector3(8, 2.0, -16))
	eq(drill.shooter.fire(), -1, "wood shot")
	for i in 89:
		await tree.physics_frame
	eq(drill.last_surface, "Timber", "right bay")
	eq(drill.remaining, 6, "wood does not move the group")
	drill.reset_lane()
	for i in 8:
		await tree.physics_frame
	drill.player.camera.look_at(Vector3(-8, 2, -16))
	eq(drill.shooter.fire(), -1, "steel shot")
	for i in 55:
		await tree.physics_frame
	eq(drill.last_surface, "Steel", "left bay")
	check(drill.listening > 0, "zombies turned first")
	check(drill.remaining > 0, "the route is not clear just because we hit metal")
	for i in 293:
		await tree.physics_frame
	eq(drill.remaining, 0, "walked out of the lane")
	eq(drill.outcome, "", "player must still get through")
	drill.player.camera.look_at(from + Vector3.FORWARD)
	drill.player.wish_move = Vector2(0, 1)
	for i in 375:
		await tree.physics_frame
		if drill.outcome != "":
			break
	if drill.outcome != "clear":
		print("at ", drill.player.position, " elapsed ", drill._elapsed)
		for z: ZombieBrain in drill.sim.horde.zombies.values():
			print(z.pos, " ", z.facing, " ", z.state_name(), " ", z.sound_pos)
	eq(drill.outcome, "clear", "walk through without an alert or a kill")
	drill.player.wish_move = Vector2.ZERO
	drill.reset_lane()
	drill.select_gun(1)
	for i in 65:
		await tree.physics_frame
	drill.player.camera.look_at(Vector3(-8, 2, -16))
	drill.shooter.fire()
	for i in 112:
		await tree.physics_frame
	eq(drill.outcome, "spotted", "the rifle gives the player away")
	drill.reset_lane()
	eq(drill.outcome, "", "can retry")
	check(drill.shooter._scars.is_empty(), "reset clears impact marks")
	for i in 8:
		await tree.physics_frame
	drill.player.camera.look_at(Vector3(7, 1.65, -10))
	drill.shooter.fire()
	for i in 21:
		await tree.physics_frame
	eq(drill.last_surface, "Glass", "hit actual pane")
	eq(drill.sim.noise.recent.filter(func(s: Dictionary) -> bool: return s.kind == "glass_break").size(), 1, "one shatter")
	eq(_strikes(drill.sim).size(), 0, "glass already emitted the breaking sound")
	check(drill.shooter._scars.is_empty(), "no marks on empty space")
	drill.reset_lane()
	check(drill.sim.build.pieces[drill.WINDOW].hp > 0, "T replaces the pane")
	drill.queue_free()
	await tree.process_frame


func test_only_the_listener_on_the_free_segment_hears_one_pass() -> void:
	for base in ["shotgun", "crossbow"]:
		var host := _shot(base, "Steel")
		host.add_player("Ear")
		host.add_player("Behind cover")
		host.players[1].pos = Vector3(0.5, 0, -7)
		host.players[2].pos = Vector3(0, 0, -16.5)
		var guest := GuestWorld.new(10)
		eq(SaveGame.apply(guest, JSON.parse_string(JSON.stringify(NetSync.snapshot(host)))), "", "joined")
		guest.local = 1
		guest.active = 1
		var passes: Array = []
		guest.flight.passed.connect(func(which: int, where: Vector3, bolt: bool) -> void:
			passes.append([which, where, bolt]))
		var link := NetSync.new(host)
		link.forget()
		for i in 9:
			host.step()
		var d: Dictionary = NetSession.unpack(NetSession.pack(link.refresh(0.1)))
		eq(d.get("flybys", []).size(), 1, "only one near ear, no shooter or listener past steel")
		NetSync.apply_refresh(guest, d, 1)
		eq(_strikes(guest).size(), 1, "guest receives a single positional clang")
		NetSync.apply_refresh(guest, d, 1)
		eq(passes.size(), 1, "duplicate message cannot replay the pass")
		if passes.size() == 1:
			eq(passes[0][0], 1, "correct listener")
			check(absf(passes[0][1].z + 7.0) < 0.1, "whizz is beside your ear")
			eq(passes[0][2], base == "crossbow", "separate bolt and round sounds")
		check(not link.refresh(0.1).has("flybys"), "cleared on the next refresh")


func test_town_uses_its_visible_material_and_distant_impacts_are_not_survivors() -> void:
	for row in [["town_wall","corrugated","Steel"],["town_wall","factory","Brick"],
			["town_wall","cabin","Timber"],["wall","","Steel"],["table","","Timber"],
			["ramp","","Concrete"],["window","brick","Brick"],["window","","Frame"]]:
		eq(BuildView.impact_surface(row[0], row[1]), row[2], "surface for " + row[0] + " " + row[1])
	var sim := _shot("crossbow", "Steel")
	sim.noise.track_life = true
	for i in 12:
		sim.step()
	check(not _strikes(sim).is_empty(), "ordinary hearing receives the impact")
	eq(sim.noise.life.size(), 1, "only the launch is evidence of a nearby survivor")


func test_the_first_particle_is_already_at_the_impact_when_it_enters_the_tree() -> void:
	var rig := Node3D.new()
	tree.root.add_child(rig)
	rig.position = Vector3(1, 0, 2)
	var entered: Array = []
	rig.child_entered_tree.connect(func(child: Node) -> void:
		if child is CPUParticles3D:
			entered.append(child.global_position))
	for kind in ["spark", "wood", "glass", "dust", "grit"]:
		var at := Vector3(9.0, 1.6, -15.9)
		var p := ImpactFx.spawn(rig, at, Vector3.BACK, kind)
		check(entered.back().distance_to(at) < 0.05, "first frame already at " + kind + " contact")
		check(p.local_coords and p.top_level, "burst stays in the impact frame while the camera moves")
		check(p.emitting and p.one_shot, "one burst")
	rig.free()
