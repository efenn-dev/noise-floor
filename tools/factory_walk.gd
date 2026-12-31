extends SceneTree
## Local free walk. Use --demo-floors --gun=rifle --zombies=0. This starts outside
## the two-storey factory, with a single practice pane facing the balcony.

func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	current_scene = main
	main.session_log.enabled = false
	var sim: SimWorld = main.sim
	var upper := BuildGrid.on_level(Vector2i(0, -1), 1)
	var cell := Vector2i(0, 4)
	var pane := sim.build.key_for("window", cell)
	if not sim.build.has_floor(upper) or sim.guns.base_id() != "hunting_rifle" or sim.build.pieces.has(pane):
		push_error("Factory demo needs the upstairs landing, a rifle and an open yard")
		quit(1)
		return
	var sight := sim.gear.make("scope", "civilian", "white")
	sim.gear.pieces.append(sight)
	sim.attach_part(sight.uid)
	for piece: String in ["foundation", "window"]:
		var key := sim.build.key_for(piece, cell)
		if not sim.build.pieces.has(key):
			sim.build.restore(key, {"id": piece, "cell": cell, "side": BuildGrid.Side.NORTH,
					"hp": sim.data.buildables[piece].hp})
	sim.add_message("Walk up the ramp on the right. Turn around and aim at the glass in the yard.", 10.0)
	if not "--check-walk" in OS.get_cmdline_user_args():
		return
	# Exercise the actual sight line and shooter without moving a real player's camera.
	for frame in 8:
		await physics_frame
	var balcony := BuildGrid.cell_mid(upper, sim.build.foundation_top())
	main.player.global_position = balcony
	main.player.velocity = Vector3.ZERO
	for frame in 5:
		await physics_frame
	var point := sim.build.piece_center(pane) + Vector3.UP * 0.15
	main.player.camera.look_at(point)
	main.shooter.hold_aim = true
	main.shooter.no_spread = true
	var ready: bool = sim.gear.gun().parts.has("sight") and BuildGrid.cell_at(main.player.global_position) == upper
	var fired: int = main.shooter.fire()
	for frame in 12:
		await physics_frame
	var ok := ready and fired == -1 and sim.build.is_broken(pane)
	print("Upstairs rifle and yard window: ", ok)
	main.queue_free()
	await process_frame
	quit(0 if ok else 1)
