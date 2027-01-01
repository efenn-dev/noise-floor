extends "res://test/base_test.gd"


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.pressed = pressed
		tree.root.push_input(ev)


func test_equipment_in_normal_play() -> void:
	InputSetup.assume_captured = true
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	var station := main.get_node_or_null("Gate04") as HomewardGate
	check(station != null, "Gate 04 is in the real world")
	var unit := main.get("locator") as Wayline
	check(unit != null, "scanner available on a normal new day")
	if unit != null and station != null:
		check(not unit.visible, "stowed on a regular start")
		_key(KEY_P)
		eq(main.sim.homeward.remaining(0), 0.0, "stowed scanner cannot make a noise")
		_key(KEY_J)
		await tree.process_frame
		check(unit.visible, "J takes out the locator")
		var old_size := main.get_window().size
		for resolution: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1024, 640)]:
			main.get_window().size = resolution
			for i in 3:
				await tree.process_frame
			var panel := unit.get_global_rect()
			check(panel.position.y > main._heat_label.get_global_rect().end.y, "clear of the heat display at %s" % resolution)
			var bar: Rect2 = main.hotbar_view.get_global_rect()
			check(panel.end.y <= bar.position.y - 8, "clear of all ten hotbar slots at %s" % resolution)
			check(panel.position.x > unit.get_viewport_rect().size.x * .55, "clear of the sights at %s" % resolution)
			var key: String = main.sim.build.key_for("storage", main.STASH_CELL)
			main.interactor.target_key = key
			main.interactor.target_cell = main.STASH_CELL
			main._update_hud(0.0)
			var prompt: Rect2 = main._interact_label.get_global_rect()
			check(prompt.position.x >= 0 and prompt.end.x < panel.position.x, "full crate prompt clears locator at %s" % resolution)
			check(prompt.end.y < main.hotbar_view.get_global_rect().position.y, "crate prompt above hotbar at %s" % resolution)
			check(prompt.position.y >= unit.get_viewport_rect().size.y * .5 + 60, "leave space for the label at %s" % resolution)
			main.interactor.target_key = ""
		main.get_window().size = old_size
		_key(KEY_P)
		check(main.sim.homeward.remaining(0) > 0, "P sends a pulse")
		_key(KEY_F3)
		eq(unit.band, 1, "tune another resource")
		main.builder.set_active(true)
		await tree.process_frame
		_key(KEY_F2)
		check(not unit.visible and main.sim.homeward.pa_left == 0, "building blocks radio controls")
		main.builder.set_active(false)
		_key(KEY_F2)
		check(main.sim.homeward.pa_left > 0, "PA works on foot")
		var z: ZombieBrain = main.sim.horde.spawn("shambler", station.position + Vector3.LEFT * 5)
		main.sim.step()
		z.pos = station.position
		main.sim.step()
		await tree.process_frame
		check("01" in station.ticket.text, "the cabinet printed the actual count")
		_key(KEY_J)
		await tree.process_frame
		check(not unit.visible, "J puts it away")
	main.queue_free()
	InputSetup.assume_captured = false
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame
