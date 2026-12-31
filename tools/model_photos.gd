extends SceneTree
## Local art review using the real game, including the live parts and repair UI.
## The interactive workbench demo uses only _stock_bench. All camera changes
## and time freezes belong to the separate, non-interactive tour.

const OUT := "res://.shots/first-light-ii/"
var main: Node3D
var dry := false


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.session_log.enabled = false
	if "--bench-demo" in OS.get_cmdline_user_args():
		_stock_bench()
		return
	dry = DisplayServer.get_name() == "headless"
	if dry:
		root.content_scale_size = Vector2i(1600, 900)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	main.sim.paused = true
	main.player.use_device_input = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for layer: CanvasLayer in main.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	main.player.position = Vector3(0, 0, 2.6)
	main.player.set_look(0, -14)
	var cast := []
	for i in 5:
		var pos := Vector3((i - 2) * 0.97, 0, 0.25 if i % 2 == 0 else -0.05)
		var brain: ZombieBrain = main.sim.horde.spawn("shambler", pos)
		brain.facing = Vector3.BACK
		ZombieBody.forced_bodies[brain.id] = ZombieBody.BODIES[i]
		cast.append(brain)
	main.zombie_view.sync()
	await _frame("residents")
	for z: ZombieBrain in cast:
		var body: ZombieBody = main.zombie_view.body_for(z.id)
		main.player.position = body.position + Vector3(0, 0, 0.91)
		main.player.set_look(0, -13 if body.body_variant in ["short", "woman"] else -7)
		await _frame("resident-" + body.body_variant)
	main.player.position = Vector3(0, 0, 2.6)
	main.player.set_look(0, -10)
	main.sim.clock.time_of_day = 22.0
	main.player.flashlight.visible = true
	main._apply_time()
	await _frame("residents-night")
	main.sim.clock.time_of_day = 8.0
	main.player.flashlight.visible = false
	main._apply_time()
	main.player.position = Vector3(0, 0, -3)
	main.player.set_look(0, -6)
	for gun: String in ["pistol", "shotgun", "crossbow", "rifle"]:
		main._give_gun(gun, false)
		main.sim.draw_weapon("sidearm" if gun == "pistol" else "primary")
		main.sim.guns.raising = 0.0
		main.shooter.hold_inspect_at = -1.0
		await _frame(gun + "-hip")
		var model := "hunting_rifle" if gun == "rifle" else gun
		if not main.shooter._models[model].visible or main.sim.guns.gun().get("base") != model:
			push_error("Wrong gun in hand " + model)
		main.shooter.hold_inspect_at = 0.38 if gun == "pistol" else 0.22
		await _frame(gun)
		if gun == "rifle":
			main.shooter.hold_inspect_at = 0.50
			await _frame("rifle-turn")
	main.shooter.hold_inspect_at = -1.0
	main.shooter.hold_aim = true
	main.player.set_look(0, 0)
	await _frame("rifle-irons")
	var scope: Dictionary = main.sim.gear.make("scope", "civilian", "white")
	main.sim.gear.pieces.append(scope)
	main.sim.attach_part(scope["uid"])
	main.scope_overlay.get_parent().show()
	await _frame("rifle-scope")
	main.shooter.hold_aim = false
	main.scope_overlay.get_parent().hide()
	await _ground()
	# Clean the demo pockets of the four camera guns before using the real starter kit.
	main.sim.draw_weapon("weapon")
	for slot: String in ["primary", "sidearm"]:
		main.sim.gear.equipped.erase(slot)
	main.sim.gear.pieces.clear()
	main._give_gun("rifle", true)
	main.scope_overlay.get_parent().show()
	main.workbench_screen.show()
	_stock_bench()
	await _frame("workbench")
	var bench: WorkbenchScreen = main.workbench_screen
	_check_layout(bench)
	bench.button("Make_bench_repair_kit").pressed.emit()
	await _frame("workbench-kit")
	if main.sim.gear.gun().is_empty():
		push_error("Missing demo rifle")
		quit(1)
		return
	bench.button("Repair_%d" % main.sim.gear.gun()["uid"]).pressed.emit()
	bench.button("Make_bench_pistol").pressed.emit()
	bench.button("Tab_Supplies").button_pressed = true
	bench.button("Tab_Supplies").pressed.emit()
	await _frame("workbench-done")
	if dry:
		root.content_scale_size = Vector2i(1280, 720)
	else:
		root.size = Vector2i(1280, 720)
	await _frame("workbench-small")
	_check_layout(bench)
	if main.sim.gear.gun()["condition"] != 1.0 or main.sim.inventory.count("repair_kit") != 0:
		push_error("The live repair did not complete")
	if not main.sim.gear.pieces.any(func(p: Dictionary) -> bool: return p["base"] == "pistol"):
		push_error("The live craft did not complete")
	main.queue_free()
	await process_frame
	print("Workshop tour complete")
	quit()


func _check_layout(bench: WorkbenchScreen) -> void:
	var frame := root.get_visible_rect()
	var panels := bench._root.find_children("Bench*", "PanelContainer", true, false)
	for panel: PanelContainer in panels:
		if not frame.encloses(panel.get_global_rect()):
			push_error("Bench panel outside window " + str(panel.get_global_rect()))
	print("Workbench panels ", panels.map(func(panel: PanelContainer) -> Rect2: return panel.get_global_rect()))


func _stock_bench() -> void:
	main.sim.gear.gun()["condition"] = 0.28
	main.sim.gear.pieces.append(main.sim.gear.make("axe", "civilian", "white", {}, 0.53))
	main.sim.inventory.give_all({"metal_plate": 12, "scrap_metal": 6})
	main.workbench_screen.refresh()


func _ground() -> void:
	# The dropped meshes as found on the street, viewed from directly above.
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.position = Vector3(0, 1.7, -6)
	camera.look_at(Vector3(0, 0, -6), Vector3.FORWARD)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.52
	camera.make_current()
	var pile := Node3D.new()
	main.add_child(pile)
	for row: Array in [["hunting_rifle", -0.28, -0.40], ["shotgun", -0.28, 0.16],
			["crossbow", 0.68, 0.0], ["pistol", -0.73, 0.46]]:
		var prop := BagView.make_model(row[0])
		pile.add_child(prop)
		prop.position = Vector3(row[1], 0.025, -6 + row[2])
		if row[0] != "crossbow":
			prop.rotation.y = PI * (0.5 if row[0] == "shotgun" else -0.5)
	await _frame("ground")
	main.player.camera.make_current()
	pile.queue_free()
	camera.queue_free()


func _frame(label: String) -> void:
	for i in (4 if dry else 16):
		await process_frame
	if dry:
		print("Checked ", label)
		return
	await RenderingServer.frame_post_draw
	var photo := root.get_texture().get_image()
	if photo.save_png(ProjectSettings.globalize_path(OUT + label + ".png")) != OK:
		push_error("Could not write " + label)
	print("Saved ", label, "  ", photo.get_size())
