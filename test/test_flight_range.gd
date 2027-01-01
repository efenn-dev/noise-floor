extends "res://test/base_test.gd"
## Real game input path, animated targets and Jolt cover. No save, network or title screen.

var rig: Node3D
var sim: SimWorld
var eye: Camera3D
var shooter: Shooter
var view: ZombieView


func _start(base: String) -> void:
	rig = Node3D.new()
	tree.root.add_child(rig)
	sim = SimWorld.new(12.0)
	eye = Camera3D.new()
	rig.add_child(eye)
	eye.position.y = 1.65
	var builder := BuildController.new()
	rig.add_child(builder)
	builder.setup(sim, eye, [])
	shooter = Shooter.new()
	rig.add_child(shooter)
	shooter.setup(sim, eye, builder, [])
	shooter.no_spread = true
	view = ZombieView.new()
	rig.add_child(view)
	view.setup(sim, eye)
	var gun := sim.gear.make(base, "civilian", "white")
	sim.gear.pieces.append(gun)
	sim.equip_gear(int(gun["uid"]))
	gun["loaded"] = 1
	sim.swap_hands()
	sim.guns.raising = 0.0


func _target(kind: String, pos: Vector3) -> ZombieBody:
	var z := sim.horde.spawn(kind, pos)
	z.facing = Vector3.BACK
	z.hp = 1000.0
	view.sync()
	var body := view.body_for(z.id)
	body.set_physics_process(false)
	body._animate(0.016)
	for i in (32 if kind == "crawler" else 4):
		await tree.physics_frame
	body._anim.pause()
	return body


func _bone(body: ZombieBody, bone: String) -> Vector3:
	var mount := body._model.find_child("Hit_" + bone, true, false)
	return (mount.get_child(0).get_child(0) as Node3D).global_position


func _stop() -> void:
	rig.queue_free()
	await tree.process_frame


func test_bolt_can_reach_the_brutes_actual_head() -> void:
	_start("crossbow")
	var brute := await _target("brute", Vector3(0, 0, -6))
	eye.look_at(_bone(brute, "Head") + Vector3.UP * 0.055)
	shooter.fire()
	sim.flight.flying[0].stats.bolt_survival = 1.0
	sim.step()
	near(brute.brain.hp, 1000.0, "still in flight")
	sim.step()
	sim.step()
	near(brute.brain.hp, 800.0, "the actual Brute head gets double damage")
	eq(brute._bolts.size(), 1, "a surviving bolt remains visible")
	eq(sim.embedded_bolts.get(brute.brain.id, 0), 1, "one bolt in the existing recovery path")
	if not brute._bolts.is_empty():
		var bolt: Node3D = brute._bolts[0]
		eq(str(bolt.get_parent().name), "Hit_Head", "attached to the moving head")
		near(bolt.global_basis.z.length(), 1.0, "no inherited scale from the brute")
		check(bolt.global_position.distance_to(_bone(brute, "Head")) < 0.65, "embedded in the hit")
		check(bolt.global_basis.z.z > 0.9, "fletching faces back toward the shooter")
		brute._animate(0.08)
		check(brute._model.global_basis.y.normalized().dot(Vector3.FORWARD) > 0.08,
				"leans along the incoming shot, away from the shooter")
		brute.clear_reactions()
		check(brute._bolts.is_empty(), "T clears the bolt display")
	await _stop()


func test_pistol_checks_the_moving_target_at_arrival() -> void:
	_start("pistol")
	var body := await _target("shambler", Vector3(0, 0, -32))
	eye.look_at(_bone(body, "Chest") + Vector3.UP * 0.10)
	shooter.fire()
	near(body.brain.hp, 1000.0, "pulling the trigger cannot hit a distant target yet")
	sim.step()
	body.position.x += 3.0
	body.brain.pos = body.position
	for i in 4:
		sim.step()
	near(body.brain.hp, 1000.0, "a target that moved clear was missed")
	await _stop()


func test_rifle_uses_the_distant_head_even_after_switching_weapons() -> void:
	_start("hunting_rifle")
	var body := await _target("shambler", Vector3(0, 0, -75))
	check(not body.hitboxes_on(), "beyond the near physics region")
	eye.look_at(_bone(body, "Head") + Vector3.UP * 0.136)
	shooter.fire()
	sim.swap_hands()
	for i in 3:
		sim.step()
	near(body.brain.hp, 1000.0, "three ticks have not reached the far lane yet")
	sim.step()
	near(body.brain.hp, 810.0, "the rifle's head damage survives a swap")
	await _stop()


func test_only_a_successful_hunting_rifle_shot_cycles_the_bolt() -> void:
	for base: String in ["hunting_rifle", "sks"]:
		_start(base)
		shooter.fire()
		sim.guns.tick(0.45, sim.inventory)
		var cycle := shooter._cycle_bolt(base, true)
		eq(cycle > 0.0, base == "hunting_rifle", base + " uses the right firing action")
		shooter._cycle_bolt(base, false)
		near(shooter._cycle_bolt(base, true), 0.0, "holstering cancels the bolt cues")
		sim.guns.tick(1.0, sim.inventory)
		eq(shooter.fire(), -2, "empty")
		eq(shooter._bolt_uid, -1, "dry fire does not cycle")
		await _stop()


func test_thin_cover_stops_every_weapon_including_all_pellets() -> void:
	for base: String in ["pistol", "hunting_rifle", "sks", "shotgun", "crossbow"]:
		_start(base)
		var wall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4, 4, 0.01)
		cs.shape = box
		wall.add_child(cs)
		wall.position = Vector3(0, 1, -0.22)
		rig.add_child(wall)
		var body := await _target("shambler", Vector3(0, 0, -5))
		eye.look_at(_bone(body, "Chest"))
		shooter.fire()
		for i in 5:
			sim.step()
		near(body.brain.hp, 1000.0, base + " cannot skip a thin barrier by the muzzle")
		await _stop()


func test_slab_stops_both_directions_and_the_opening_stays_clear() -> void:
	await tree.process_frame
	_start("crossbow")
	var upper := BuildGrid.on_level(Vector2i.ZERO, 1)
	var side := BuildGrid.Side.NORTH
	var kit := Inventory.new()
	kit.give_all({"plank": 200, "nails": 200, "metal_plate": 200, "scrap_metal": 200})
	eq(sim.build.place("foundation", Vector2i.ZERO, side, kit), "", "ground")
	eq(sim.build.place("wall", Vector2i.ZERO, side, kit), "", "support")
	eq(sim.build.place("foundation", upper, side, kit), "", "upper slab")
	var walls := BuildView.new()
	rig.add_child(walls)
	walls.setup(sim.build)
	await tree.physics_frame
	await tree.physics_frame
	var bottom := BuildGrid.cell_mid(Vector2i.ZERO, 1.4)
	var top := BuildGrid.cell_mid(upper, 1.6)
	var slab := sim.build.key_for("foundation", upper)
	eq(shooter._trace_cover(bottom, top).get("piece"), slab, "the ceiling stops a shot from below")
	eq(shooter._trace_cover(top, bottom).get("piece"), slab, "the floor stops a shot from above")
	var gap := Vector3.BACK * BuildGrid.GRID
	check(shooter._trace_cover(top + gap, bottom + gap).is_empty(), "open landing has no invisible blocker")
	eye.position = top
	eye.look_at(bottom, Vector3.RIGHT)
	sim.player_pos = BuildGrid.cell_mid(upper)
	shooter.fire()
	if not sim.flight.flying.is_empty():
		sim.flight.flying[0].stats.bolt_survival = 1.0
	sim.step()
	eq(sim.projectile_pickups.size(), 1, "stopped bolt recovered")
	for pos: Vector3 in sim.projectile_pickups.values():
		eq(BuildGrid.cell_at(pos), upper, "pickup stays on the correct floor")
		check(pos.y > BuildGrid.STOREY, "bolt rests on top of the slab")
	var rifle := sim.gear.make("hunting_rifle", "civilian", "white")
	sim.gear.pieces.append(rifle)
	var landing := BuildGrid.cell_mid(upper, sim.build.foundation_top())
	eq(sim.place_gear(rifle.uid, landing, 0.0), "", "place the new rifle upstairs")
	var bags := BagView.new()
	rig.add_child(bags)
	bags.setup(sim)
	bags._process(0.0)
	if not sim.bags.is_empty():
		var id: int = sim.bags[0].id
		var on_top: StaticBody3D = bags._bodies[id]
		eq(on_top.position, landing, "rifle and hitbox start on the upper slab")
		near(BagView.bounds(on_top.get_node("Look")).position.y, 0.0, "stock rests on the surface", 0.002)
		sim.build.destroy(slab)
		bags._process(0.0)
		var below: StaticBody3D = bags._bodies[id]
		near(below.position.y, sim.build.foundation_top(), "rifle falls onto the ground floor")
		for key: String in sim.projectile_pickups:
			var resting: Vector3 = sim.projectile_pickups[key]
			near(resting.y, sim.build.foundation_top() + 0.08, "bolt falls with the rifle")
			eq(sim.loot.containers[key].pos, resting, "looting follows the bolt")
	await _stop()


func test_broken_glass_has_a_real_opening_and_a_solid_sill() -> void:
	_start("hunting_rifle")
	var key := "w:0:0:n"
	sim.build.restore(key, {"id": "window", "cell": Vector2i.ZERO, "side": BuildGrid.Side.NORTH, "hp": 40})
	var walls := BuildView.new()
	rig.add_child(walls)
	walls.setup(sim.build)
	var at := walls.body_for(key).position
	eye.position = at + Vector3.BACK * 2.0
	var body := await _target("shambler", Vector3(at.x, 0, at.z - 3))
	eye.look_at(_bone(body, "Chest"))
	shooter.fire()
	sim.step()
	check(sim.build.is_broken(key), "first round breaks the pane")
	near(body.brain.hp, 1000.0, "the pane absorbs the first round")
	sim.guns.cooldown = 0.0
	sim.gear.gun()["loaded"] = 1
	shooter.fire()
	sim.step()
	check(body.brain.hp < 1000.0, "next shot passes through the broken opening")
	var before := body.brain.hp
	eye.position.y = 0.4
	eye.look_at(_bone(body, "UpperLeg_L"))
	sim.guns.cooldown = 0.0
	sim.gear.gun()["loaded"] = 1
	shooter.fire()
	sim.step()
	near(body.brain.hp, before, "the sill still stops the low round")
	await _stop()


func test_private_range_opens_armed_and_uses_the_same_shooter() -> void:
	var path := "res://scenes/flight_range.tscn"
	check(ResourceLoader.exists(path), "the playable range is available")
	if not ResourceLoader.exists(path):
		return
	var yard = load(path).instantiate()
	tree.root.add_child(yard)
	for i in 10:
		await tree.physics_frame
	check(yard.shooter is Shooter and yard.sim.guns.in_hand(), "the real firearm is drawn")
	yard.shooter.no_spread = true
	var was := InputSetup.assume_captured
	InputSetup.assume_captured = true
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		tree.root.push_input(click)
	InputSetup.assume_captured = was
	for i in 26:
		await tree.physics_frame
	check(yard.hits == 1, "the opening sightline lands on a scored plate")
	check(yard.shots == 1, "one trigger pull counted")
	check(yard._score.text.contains("1  hit ") and yard._score.text.ends_with("1  shot"),
			"the first score reads as one hit and one shot")
	var far_signs := 0
	for item: Node in yard.yard.get_children():
		if not item is StaticBody3D or item.get_meta("plate", -1) != 80:
			continue
		for panel: Node in item.get_children():
			if not panel is Label3D:
				continue
			far_signs += 1
			var eye_pos: Vector3 = yard.player.camera.global_position
			var right_edge: Vector3 = panel.to_global(Vector3(2.7, 0, 0))
			check(yard.shooter._trace_cover(eye_pos, right_edge).is_empty(),
					"the window wall must not hide the 80 m sign from the starting line")
	eq(far_signs, 1, "one long-range board")
	yard.select_gun(3)
	eq(yard.sim.guns.base_id(), "crossbow", "switch to a bolt")
	yard.sim.player_hit_piece("w:3:-5:n", 100.0, "bullet")
	check(yard.sim.build.is_broken("w:3:-5:n"), "window shattered")
	yard.sim.guns.gun()["condition"] = 0.12
	yard.reset_lane()
	eq(yard.shots, 0, "resets the counter")
	check(not yard.sim.build.is_broken("w:3:-5:n"), "new glass for the next attempt")
	near(yard.sim.guns.gun()["condition"], 1.0, "range reset restores a worn gun")
	yard.shooter.fire()
	check(yard.sim.flight.flying.size() == 1, "range bolt released")
	yard.reset_lane()
	check(yard.sim.flight.flying.is_empty(), "reset clears a live projectile")
	yard.set_night(true)
	check(yard.sim.clock.is_night(), "night practice")
	yard.select_gun(0)
	eq(yard.sim.guns.base_id(), "pistol", "go back to the sidearm")
	yard.select_gun(2)
	eq(yard.sim.guns.base_id(), "shotgun", "change primary to shotgun")
	yard.select_gun(1)
	check(yard.sim.guns.scoped(), "the rifle keeps its scope")
	var five := InputEventKey.new()
	five.physical_keycode = KEY_5
	five.pressed = true
	tree.root.push_input(five)
	five.pressed = false
	tree.root.push_input(five)
	eq(yard.sim.guns.base_id(), "sks", "key 5 selects the SKS")
	yard.reset_lane()
	InputSetup.assume_captured = true
	var trigger := InputEventMouseButton.new()
	trigger.button_index = MOUSE_BUTTON_LEFT
	trigger.pressed = true
	tree.root.push_input(trigger)
	for i in 32:
		await tree.physics_frame
	eq(yard.shots, 1, "holding the trigger past the SKS cooldown does not fire again")
	eq(yard.sim.guns.gun().loaded, 9, "exactly one round spent")
	trigger.pressed = false
	tree.root.push_input(trigger)
	trigger.pressed = true
	tree.root.push_input(trigger)
	trigger.pressed = false
	tree.root.push_input(trigger)
	InputSetup.assume_captured = was
	eq(yard.shots, 2, "a second press fires once")
	yard.select_gun(1)
	eq(yard.sim.guns.base_id(), "hunting_rifle", "the bolt action is still available")
	eq(yard.sim.guns.gun().loaded, 5, "each primary keeps its own magazine")
	yard.select_gun(4)
	eq(yard.sim.guns.gun().loaded, 8, "swapping back preserves the partially used SKS")
	yard.queue_free()
	await tree.process_frame


func test_crawler_and_overlapping_targets_choose_the_first_visible_bone() -> void:
	_start("hunting_rifle")
	var far := await _target("shambler", Vector3(0, 0, -8))
	var low := await _target("crawler", Vector3(0, 0, -5))
	eye.position.y = 0.35
	eye.look_at(_bone(low, "Head"))
	shooter.fire()
	sim.step()
	near(low.brain.hp, 810.0, "a low head counts as a head")
	near(far.brain.hp, 1000.0, "no hit beyond it")
	await _stop()


func test_shotgun_travels_as_one_shell_with_eight_independent_hits() -> void:
	_start("shotgun")
	var body := await _target("shambler", Vector3(0, 0, -20))
	eye.look_at(_bone(body, "Chest") + Vector3.UP * 0.025)
	shooter.fire()
	eq(sim.flight.flying.size(), 8, "eight pellets")
	eq(int(sim.gear.gun()["loaded"]), 0, "one shell spent")
	sim.step()
	near(body.brain.hp, 1000.0, "has not reached the target")
	sim.step()
	near(body.brain.hp, 906.4, "eight torso hits at 65 percent, within the depth of the chest", 2.0)
	eq(sim.flight.flying.size(), 0, "pellets retire at first contact")
	await _stop()


func test_level_shots_report_flight_time_and_drop_and_stop_at_max_range() -> void:
	for base: String in ["pistol", "hunting_rifle", "sks", "shotgun", "crossbow"]:
		_start(base)
		var events: Array = []
		sim.flight.landed.connect(func(e: Dictionary) -> void: events.append(e))
		shooter.fire()
		sim.step()
		var point: Vector3 = sim.flight.flying[0]["pos"]
		near(point.y, 1.63775, base + " first tick of gravity")
		for i in 85:
			sim.step()
		check(sim.flight.flying.is_empty(), base + " has a bounded lifetime")
		eq(events.size(), 8 if base == "shotgun" else 1, "one result per projectile")
		var end: Dictionary = events.front()
		near(-end["pos"].z, 35.0 if base == "shotgun" else (220.0 if base == "crossbow" else 150.0),
				"last segment is clipped", 0.01)
		check(end["drop"] > 0.0 and end["time"] > 0.0, "flight report")
		await _stop()


func test_host_uses_one_flight_for_linked_shots() -> void:
	_start("pistol")
	var body := await _target("shambler", Vector3(0, 0, -6))
	body._set_hitboxes(true)
	await tree.physics_frame
	eye.look_at(_bone(body, "Chest"))
	var net := NetSession.start(tree.root)
	net.role = "host"
	var met := shooter.fire()
	eq(met, -1, "the host also waits for impact")
	eq(sim.flight.flying.size(), 1, "one authoritative projectile")
	near(body.brain.hp, 1000.0, "no immediate damage")
	sim.step()
	check(body.brain.hp < 1000.0, "host gun hits through the live bone test")
	net.close()
	await _stop()


func test_bolt_pickup_tracks_the_link_and_stays_gone_after_collection() -> void:
	_start("crossbow")
	sim._drop_bolt_pickup(Vector3(1, 3, 1))
	var key: String = sim.projectile_pickups.keys()[0]
	var thrower := Thrower.new()
	rig.add_child(thrower)
	thrower.sim = sim
	thrower._sync_pickups()
	var body: StaticBody3D = thrower._pickups[key]
	var floor_pos := Vector3(1, 0.18, 1)
	sim.projectile_pickups[key] = floor_pos
	sim.loot.containers[key].pos = floor_pos
	thrower._sync_pickups()
	eq(body.position, floor_pos, "the visible bolt and its hitbox follow the pickup")
	sim.player_pos = floor_pos
	sim.take_all(key)
	thrower._sync_pickups()
	check(body.is_queued_for_deletion(), "pickup cleared after collecting the bolt")
	var children := thrower.get_child_count()
	thrower._sync_pickups()
	eq(thrower.get_child_count(), children, "no new body created for an empty pickup")
	thrower.set_process(false)
	thrower.set_physics_process(false)
	await _stop()


func test_level_bolt_lands_on_floor_and_is_recoverable() -> void:
	_start("crossbow")
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 0.1, 100)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position.y = -0.05
	rig.add_child(floor_body)
	await tree.physics_frame
	shooter.fire()
	sim.flight.flying[0]["stats"]["bolt_survival"] = 1.0
	for i in 14:
		sim.step()
	eq(sim.projectile_pickups.size(), 1, "exactly one recoverable bolt")
	for key: String in sim.projectile_pickups:
		var pos: Vector3 = sim.projectile_pickups[key]
		near(pos.z, -31.9, "the level bolt lands short of 32 m", 0.06)
		eq(sim.loot.inventory(key).count("bolt"), 1, "the pickup actually holds a bolt")
	await _stop()


func test_marks_have_a_budget_lifespan_and_do_not_float_after_salvage() -> void:
	_start("pistol")
	var cell := Vector2i(-2, -2)
	var key := sim.build.key_for("wall", cell)
	sim.build.restore(key, {"id": "wall", "cell": cell, "side": 0, "hp": 100})
	var impact := {"owner": 0, "group": -2, "base": "pistol", "fx": "spark",
			"pos": Vector3(0, 0, -5), "normal": Vector3.BACK, "zone": "", "zombie": -1,
			"mobile": false, "broke": false, "piece": key, "plate": -1}
	for i in 54:
		shooter._impact(impact)
	eq(shooter._scars.size(), ImpactFx.MAX_SCARS, "limited to the most recent marks")
	impact.piece = "right"
	shooter._impact(impact)
	eq(sim.build.remove(key, sim.inventory), "", "salvage the wall")
	eq(shooter._scars.size(), 1, "dismantling removes only its own marks")
	impact.mobile = true
	shooter._impact(impact)
	eq(shooter._scars.size(), 1, "no floating mark after a car moves")
	shooter._process(ImpactFx.SCAR_TIME - 0.5)
	if not shooter._scars.is_empty():
		check(shooter._scars.front().transparency > 0.5, "fades away")
	shooter._process(0.6)
	eq(shooter._scars.size(), 0, "old marks expire")
	await _stop()
