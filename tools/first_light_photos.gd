extends SceneTree
## One local capture pass. Use tools/first_light_ii.py photos on the guarded
## PC only with a fresh GPU approval. No separate test scene or staging art.

const OUT := "res://.shots/first-light-ii/"
# File, X, Z, yaw, pitch, hour, day. First frame includes the real play HUD.
const FRAMES := [
	["spawn", 0, 6, 0, 0, 6.45, 1],
	["main", 1.4, -2, 4, 3, 6.45, 1],
	["porch", -2.8, -4.5, 49, 2, 9.5, 1],
	["garden", 2.3, -5.6, -54, 2, 18.6, 1],
	["market", 10, 60, -57, 5, 16.5, 1],
	["pharmacy", 31, 60, -47, 6, 16.5, 1],
	["precinct", 11, 60, -132, 6, 7.8, 1],
	["hardware", 65, 60, -49, 6, 15, 1],
	["gas", 61, 59.7, -138, 6, 8.4, 1],
	["park", 0, -143, 0, 8, 7.8, 1],
	["autumn", -1, -20, -18, 4, 8, 10],
	["winter", 0, 3, 0, 3, 9, 16],
	["night", 1, -6, 0, 2, 22, 1],
	["lantern", 0, -2, 0, 2, 22, 1],
	["low", 0, 6, 0, 0, 7, 1],
]


func _initialize() -> void:
	_tour.call_deferred()


func _tour() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.sim.paused = true
	main.session_log.enabled = false
	main.player.use_device_input = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for row: Array in FRAMES:
		if row[0] == "main":
			for layer: CanvasLayer in main.find_children("*", "CanvasLayer", true, false):
				layer.hide()
		if row[0] == "low":
			Settings.graphics = "low"
			main._apply_settings()
		main.player.position = Vector3(row[1], 0, row[2])
		main.player.set_look(row[3], row[4])
		main.player.flashlight.visible = row[0] == "night"
		main.sim.clock.day = row[6]
		main.sim.clock.time_of_day = float(row[5])
		main._apply_time()
		# Let the sky's incremental cubemap, fog and contact shadows settle.
		for i in 16:
			await process_frame
		await RenderingServer.frame_post_draw
		var photo := root.get_texture().get_image()
		var path: String = OUT + row[0] + ".png"
		if photo.save_png(ProjectSettings.globalize_path(path)) != OK:
			push_error("Could not write " + path)
			quit(1)
			return
		print("Saved ", row[0], "  ", photo.get_size())
	main.queue_free()
	await process_frame
	quit()
