extends "res://test/base_test.gd"
## Check the same main scene as a real save, including graphics changes at runtime.


func test_dressing_survives_seasons_and_releases_broken_panes() -> void:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var look: FirstLight = main._first_light
	check(look != null, "appearance installed")
	check(look.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision or navigation proxies")
	var roofs: Array = look.houses._roofs
	eq(roofs.size(), main.town.houses.size() + main.suburbs.houses.size() + main.rural.houses.size(), "one pitch mesh per actual house")
	var count: int = main.sim.build.pieces.size()
	main.apply_season("winter")
	eq(roofs.front().material_override, SeasonLook.roof_material("winter"), "a snowy pitch over the slab")
	main.apply_season("summer")
	check(roofs.front().material_override != SeasonLook.roof_material("winter"), "snow recedes")
	look.quality(main._env, main._sun, "low")
	check(main._env.sky.sky_material is ProceduralSkyMaterial, "low uses cheap sky")
	check(main._main_road.material_override is StandardMaterial3D, "low uses dry road")
	check(not look.street._grass[0].visible and not look.hall._spill[0].visible, "low skips grass and local lights")
	look.quality(main._env, main._sun, "high")
	check(main._env.sky.sky_material is ShaderMaterial, "high uses the weather sky")
	check(main._main_road.material_override is ShaderMaterial, "high uses the wet surface")
	check(look.street._grass[0].visible and look.hall._spill[0].visible, "can raise quality again")
	eq(main.sim.build.pieces.size(), count, "season and settings never build items")
	var windows := {}
	var first := ""
	for key: String in main.sim.build.pieces:
		if main.sim.build.pieces[key].id == "window":
			var piece: Node3D = main.build_view.body_for(key)
			var dividers := piece.get_node("Glass/Dividers") as MeshInstance3D
			windows[dividers.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()] = true
			if first == "":
				first = key
	check(windows.size() >= 3, "different grille patterns")
	var frame: Node3D = main.build_view.body_for(first)
	check(main.sim.build.damage(first, 9999), "break a real pane")
	check(not frame.get_node("Glass/Dividers").is_visible_in_tree(), "bars leave with the glass")
	check(frame.get_node("Casing").is_visible_in_tree(), "outer frame stays")
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame
