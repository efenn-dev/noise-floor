extends "res://test/base_test.gd"
## Q2: the heat warning has its own line under the materials block (tour tile 06 showed "The noise is being
## noticed" on the carry-weight line). With text in all three, the heat warning, the materials block and
## the top messages never overlap, at the default window size and at 1280x720.

const MAIN := "res://scenes/main.tscn"


func _rect(l: Control) -> Rect2:
	return l.get_global_rect()


func test_heat_warning_materials_and_messages_do_not_overlap() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load(MAIN).instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	var sim: SimWorld = main.sim
	var was_size: Vector2i = main.get_window().size
	for item: String in ["scrap_metal", "iron_ingot", "iron_plate", "nails", "bandage", "canned_food"]:
		if sim.data.items.has(item):
			sim.inventory.add(item, 5)
	sim.add_message("The smelter needs fuel", 30.0)
	sim.add_message("Found Scrap Metal x3, Nails x10", 30.0)
	# Q5: the longest real message (tour tile 06 ran it under the clock and the pockets)
	sim.add_message("Smelter placed. It needs power: a generator (gas or coal) or a solar panel, and a power pole within 12 m", 30.0)
	for level in ["wanderers_at", "group_at", "horde_at"]:
		sim.director.heat = float(sim.director.cfg[level]) + 5.0
		for size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:  # the default window, and a small one
			main.get_window().size = size
			for i in 3:
				await tree.process_frame
			var heat: Label = main._heat_label
			var mats: Label = main._materials_hud
			var msgs: Label = main._message_label
			check(heat.text != "" and mats.text != "" and msgs.text != "", "%s: all three have text" % level)
			var h := _rect(heat)
			var m := _rect(mats)
			var n := _rect(msgs)
			var where := "%s at %s: heat %s, materials %s, messages %s" % [level, main.get_viewport().get_visible_rect().size, h, m, n]
			check(not h.intersects(m), "heat warning clear of the materials block (%s)" % where)
			check(not h.intersects(n), "heat warning clear of the messages (%s)" % where)
			check(not m.intersects(n), "materials block clear of the messages (%s)" % where)
			check(h.position.y >= m.end.y, "heat warning on its own line under the materials (%s)" % where)
			for corner: Label in [main._hud, main._build_label]:
				check(not _rect(corner).intersects(n), "Q5: messages clear of the top-left text %s (%s)" % [_rect(corner), where])
			check(n.position.x >= 0.0 and n.end.x <= main.get_viewport().get_visible_rect().size.x, "Q5: messages on screen (%s)" % where)
			# S3: the hotbar along the bottom keeps clear of the health line, the key hints and the look-at text.
			var bar: Rect2 = main.hotbar_view.get_global_rect()
			var health := _rect(main._vitals)
			var keys := _rect(main._prompts)
			check(health.size.x >= 800 and health.size.y >= 50, "all five instruments are visible")
			check(health.end.y <= keys.position.y, "gauges clear the controls")
			check(keys.end.y <= main.get_viewport().get_visible_rect().size.y, "controls fit on screen")
			var look := _rect(main._interact_label)
			check(bar.size.x > 600.0 and bar.size.y > 50.0, "the hotbar is drawn (%s)" % bar)
			check(not bar.intersects(health), "hotbar clear of the health line (%s vs %s at %s)" % [bar, health, size])
			check(not bar.intersects(keys), "hotbar clear of the key hints (%s vs %s at %s)" % [bar, keys, size])
			check(not bar.intersects(look), "hotbar clear of the look-at text (%s vs %s at %s)" % [bar, look, size])
			check(bar.end.y <= main.get_viewport().get_visible_rect().size.y, "hotbar on screen at %s" % size)
	main.get_window().size = was_size
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame


## The bigger map's review picture: in a small window the column between the corner blocks was one word wide, and a long
## message ran off the bottom. It gets a readable width at every size, and stays clear of the corners and the hotbar.
func test_a_long_message_reads_at_every_window_size() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load(MAIN).instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	var sim: SimWorld = main.sim
	var was_size: Vector2i = main.get_window().size
	sim.messages.clear()
	sim.add_message("Coal drill placed. It needs power: a generator (gas or coal) or a solar panel, and a power pole within 12 m", 60.0)
	for size: Vector2i in [Vector2i(960, 540), Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		main.get_window().size = size
		for i in 4:
			await tree.process_frame
		var label: Label = main._message_label
		var n := _rect(label)
		check(label.get_line_count() <= 2, "%s: two lines at most (%d, %s)" % [size, label.get_line_count(), n])
		check(n.end.y < main.hotbar_view.get_global_rect().position.y, "%s: all of it above the hotbar (%s)" % [size, n])
		check(n.position.x >= 0.0 and n.end.x <= main.get_viewport().get_visible_rect().size.x, "%s: on screen (%s)" % [size, n])
		for corner: Label in [main._hud, main._build_label, main._materials_hud, main._heat_label]:
			check(corner.text == "" or not _rect(corner).intersects(n), "%s: clear of the corner blocks (%s, %s)" % [size, _rect(corner), n])
		eq(main._gear_toast_label.offset_left, label.offset_left, "%s: the better-gear line has the same room" % size)
	main.get_window().size = was_size
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame


## Power lines' first picture: what the build tool says ran under the pockets' column and off a small window.
func test_the_build_lines_fit_every_window() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load(MAIN).instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	var sim: SimWorld = main.sim
	sim.learning.knows_all = true
	sim.inventory.give_all({"scrap_metal": 90, "plank": 90, "nails": 90, "metal_plate": 90, "gas_can": 3, "chips": 4})
	var was_size: Vector2i = main.get_window().size
	var at := BuildGrid.world_to_cell(main.player.global_position)
	sim.build.place("power_pole", at + Vector2i(0, 4), 0, sim.inventory)
	main.builder.set_active(true)
	for what: String in ["smelter", "power_line"]:
		main.builder.select_id(what)
		if what == "power_line":
			eq(main.builder.start_wire(sim.build.key_for("power_pole", at + Vector2i(0, 4), 0)), "", "a line in hand")
		for size: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
			sim.messages.clear()
			sim.add_message("Smelter placed. It needs power: run a Power line to it (B, Power)", 60.0)
			main.get_window().size = size
			for i in 4:
				await tree.process_frame
			var says := _rect(main._build_label)
			var note := "%s, %s" % [what, size]
			check(says.size.y > 20.0 and says.end.x <= size.x, "%s: on screen (%s)" % [note, says])
			check(not says.intersects(_rect(main._materials_hud)), "%s: clear of the pockets (%s, %s)" % [note, says, _rect(main._materials_hud)])
			check(not says.intersects(_rect(main._message_label)), "%s: clear of the messages (%s, %s)" % [note, says, _rect(main._message_label)])
			check(_rect(main._message_label).end.y < main.hotbar_view.get_global_rect().position.y, "%s: and those above the hotbar" % note)
	check(main.key_hint_text().contains("R pole or tower"), "the keys are on the bottom line (%s)" % main.key_hint_text())
	main.get_window().size = was_size
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame


## S3: a new game's first hints sit above the hotbar, not on it.
func test_first_game_hints_sit_above_the_hotbar() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = false
	var main: Node3D = load(MAIN).instantiate()
	tree.root.add_child(main)
	for i in 3:
		await tree.process_frame
	check(main.hints != null and main.hints.visible, "a new game shows its hints")
	var hints: Rect2 = main.hints.get_global_rect()
	var bar: Rect2 = main.hotbar_view.get_global_rect()
	check(not hints.intersects(bar), "hints clear of the hotbar (%s vs %s)" % [hints, bar])
	check(hints.end.y <= bar.position.y, "hints above the hotbar (%s vs %s)" % [hints, bar])
	var old_size := main.get_window().size
	var captured := InputSetup.assume_captured
	InputSetup.assume_captured = true
	main.locator.drawn = true
	main.hints.step = 3
	main._give_gun("pistol", false)
	main.sim.director.heat = float(main.sim.director.cfg["group_at"]) + 5
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 640), Vector2i(960, 540)]:
		main.get_window().size = size
		for frame in 4:
			await tree.process_frame
		var tip := _rect(main.hints)
		var panel := _rect(main.locator)
		check(panel.size.y > 200 and panel.end.y < _rect(main.hotbar_view).position.y, "scanner fits beside gun details at %s" % size)
		check(main._heat_label.visible and _rect(main._heat_label).end.y < panel.position.y, "noise warning clear at %s" % size)
		check(main.locator.visible and main.hints.visible, "both devices visible at %s" % size)
		check(tip.position.x >= 0 and tip.end.x < panel.position.x, "tip clear of scanner at %s (%s and %s)" % [size, tip, panel])
		check(tip.end.y <= _rect(main.hotbar_view).position.y, "wrapped tip above slots at %s" % size)
		check(not _rect(main._vitals).intersects(panel), "scanner clear of gauges at %s" % size)
	main.get_window().size = old_size
	InputSetup.assume_captured = captured
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame
