extends "res://test/base_test.gd"
## Co-op: the survivors the other players are drawn as (SurvivorBody, PeerView), who gets which, and that the choice
## reaches the other PC and the save.


func test_models_have_every_clip_and_known_materials() -> void:
	for look: String in SurvivorBody.MODELS:
		var body := SurvivorBody.new()
		tree.root.add_child(body)
		body.setup(look)
		for clip: String in SurvivorBody.LOOPED + ["Swing", "Interact", "HitReact", "Death"]:
			check(body._anim.has_animation(clip), "%s has %s" % [look, clip])
		var top := 0.0
		var low := INF
		for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			top = maxf(top, mesh.get_aabb().end.y)
			low = minf(low, mesh.get_aabb().position.y)
			for i in mesh.mesh.get_surface_count():
				var mat := mesh.mesh.surface_get_material(i).resource_name
				check(SurvivorBody.LOOK_DATA["materials"].has(mat) or mat in SurvivorBody.LOOK_DATA["untextured"],
						"%s material '%s' is textured or explicitly untextured" % [look, mat])
		near(low, 0.0, "%s stands on the ground" % look, 0.03)
		near(top, float(SurvivorBody.HEIGHTS[look]), "%s is as tall as HEIGHTS says" % look, 0.08)
		check(ResourceLoader.exists(SurvivorBody.PORTRAITS[look]), "%s has a picture for the menu" % look)
		body.free()


func test_the_gait_follows_the_speed() -> void:
	eq(SurvivorBody.clip_for(0.0, false)[0], "Idle", "standing")
	eq(SurvivorBody.clip_for(1.2, false)[0], "Walk", "strolling")
	eq(SurvivorBody.clip_for(Player.WALK_SPEED, false)[0], "Run", "the game's walk is a jog")
	eq(SurvivorBody.clip_for(Player.SPRINT_SPEED, false)[0], "Sprint", "sprinting")
	eq(SurvivorBody.clip_for(Player.CROUCH_SPEED, true)[0], "CrouchWalk", "sneaking")
	check(float(SurvivorBody.clip_for(30.0, false)[1]) <= SurvivorBody.MAX_RATE, "the legs never whirr")


func test_who_gets_which_body() -> void:
	eq(SurvivorBody.look_for(0, ""), "big", "the host is the grown-up")
	eq(SurvivorBody.look_for(1, ""), "small", "who joins is the kid")
	eq(SurvivorBody.look_for(0, "small"), "small", "unless they picked")
	eq(SurvivorBody.look_for(1, "nonsense"), "small", "an unknown pick falls back")


func test_the_other_player_walks_and_flinches() -> void:
	var sim := SimWorld.new()
	sim.add_player("Kid")
	var view := PeerView.new(sim)
	tree.root.add_child(view)
	view._process(0.016)
	var body: SurvivorBody = view.bodies[1]
	eq(body.playing(), "Idle", "standing still")
	for i in 60:
		sim.players[1].pos += Vector3(4.0 / 60.0, 0, 0)
		view._process(1.0 / 60.0)
	eq(body.playing(), "Run", "it runs while the player walks at the game's pace")
	sim.players[1].stats.hits_taken += 1
	view._process(0.016)
	eq(body.playing(), "HitReact", "a blow makes it flinch")
	sim.players[1].look = "big"
	view._process(0.016)
	eq(view.bodies[1].look, "big", "a new pick changes the body")
	sim.players[1].riding = "car_1"
	view._process(0.016)
	check(not view.bodies[1].get_node("Model").visible, "in a car only the name shows")
	view.free()


func test_the_pick_reaches_the_other_pc_and_the_save() -> void:
	var host := SimWorld.new()
	host.add_player("Kid")
	host.players[1].look = "big"
	var copy := SimWorld.new()
	copy.add_player("Kid")
	NetSync.apply_refresh(copy, NetSync.new(host).refresh(0.1), 1)
	eq(copy.players[1].look, "big", "the refresh carries it")
	eq(SaveGame._slot_dict(host, 1)["look"], "big", "and so does the save")


func test_the_picker_keeps_the_choice() -> void:
	var was := Settings.survivor
	Settings.survivor = ""
	var row := Menus.survivor_picker("small")
	check(row.get_node("Survivor_small").button_pressed, "the joiner's default shows as picked")
	Settings.survivor = "big"
	var again := Menus.survivor_picker("small")
	check(again.get_node("Survivor_big").button_pressed, "a kept choice wins")
	Settings.survivor = was
	row.free()
	again.free()
