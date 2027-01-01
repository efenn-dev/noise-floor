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
	_check_street(main, look)
	var plants := look.detail._fine.filter(func(m: MeshInstance3D) -> bool: return m.material_override == look.detail.leaves)
	check(plants.size() > main.town.houses.size(), "garden and roadside plants registered")
	main.apply_season("winter")
	look.quality(main._env, main._sun, "high")
	check(plants.all(func(m: MeshInstance3D) -> bool: return not m.visible), "winter removes flowers even on high")
	check(look.street._grass[0].visible, "dry grass remains above snow")
	check(look.canopy._crowns.all(func(m: MeshInstance3D) -> bool: return not m.visible), "winter branches are bare")
	eq(roofs.front().material_override, SeasonLook.roof_material("winter"), "a snowy pitch over the slab")
	main.apply_season("summer")
	check(plants.all(func(m: MeshInstance3D) -> bool: return m.visible), "summer flowers return")
	check(look.canopy._crowns.all(func(m: MeshInstance3D) -> bool: return m.visible), "summer crowns return")
	check(roofs.front().material_override != SeasonLook.roof_material("winter"), "snow recedes")
	look.quality(main._env, main._sun, "low")
	check(main._env.sky.sky_material is ProceduralSkyMaterial, "low uses cheap sky")
	check(main._main_road.material_override is StandardMaterial3D, "low uses dry road")
	check(not look.street._grass[0].visible and not look.hall._spill[0].visible, "low skips grass and local lights")
	check(look.detail._fine.all(func(m: MeshInstance3D) -> bool: return not m.visible), "low drops the fine layer")
	check(look.get_node("Shop_grocery/Front").visible and look.get_node("SteamBridge").visible, "low keeps landmarks")
	look.quality(main._env, main._sun, "medium")
	check(look.detail._fine.all(func(m: MeshInstance3D) -> bool: return m.visible and m.visibility_range_end == 24), "medium close detail")
	look.quality(main._env, main._sun, "high")
	check(main._env.sky.sky_material is ShaderMaterial, "high uses the weather sky")
	check(main._main_road.material_override is ShaderMaterial, "high uses the wet surface")
	check(look.street._grass[0].visible and look.hall._spill[0].visible, "can raise quality again")
	check(look.detail._fine.all(func(m: MeshInstance3D) -> bool: return m.visible and m.visibility_range_end == 46), "high close detail")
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
	await _restore_front(main, look)
	main.queue_free()
	GameSession.skip_menu = false
	GameSession.skip_hints = false
	await tree.process_frame


func _check_street(main: Node3D, look: FirstLight) -> void:
	for shop: Dictionary in main.downtown.shops:
		var front := look.get_node("Shop_" + shop.name) as Node3D
		var model := front.get_node("Front") as MeshInstance3D
		check(model.get_aabb().position.y > 2.5, shop.name + " clears the door and glass")
		near(front.position.z, shop.front_z, "follows shop front")
		near(front.basis.z.z, 1.0 if shop.north else -1.0, "sign faces the street")
		if shop.name == "police":
			var label: Label3D = main.downtown_view.signs[main.downtown.shops.find(shop)]
			var bottom := front.to_local(label.global_position) - Vector3.UP * 0.25
			var clear := true
			# Lower edge of the sign as seen from a 1.6 m eye on the near kerb.
			var points: PackedVector3Array = model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for p in points:
				if p.z > 0.5 and absf(p.x - bottom.x) < 2.5 and p.y < 3.0:
					var height := lerpf(bottom.y, 1.6, (p.z - bottom.z) / (3.0 - bottom.z))
					if p.y >= height:
						clear = false
			check(clear, "police lintel clears the bottom of the lettering from the kerb")
	for i in main.park.warehouses.size():
		var wh: Dictionary = main.park.warehouses[i]
		var bay := look.get_node("Dispatch_" + str(i + 1)) as Node3D
		var model := bay.get_node("Dock") as MeshInstance3D
		check(model.get_aabb().position.y >= TownView.WALL_TOP, "bay clears the opening")
		near(bay.position.z, (wh.door_cells[0].y + 1) * BuildGrid.GRID, "bay follows the seeded doorway")
		near(bay.basis.z.x, -1.0 if wh.east else 1.0, "bay faces the road")
	var unique := {}
	for crown in look.canopy._crowns:
		unique[crown.mesh] = true
		check(crown.get_parent().has_meta("stood_scale"), "crown follows a fellable model")
	check(unique.size() in [1, 2, 3] and look.canopy._crowns.size() > 3, "shared crown meshes")
	check(look.detail._fine.size() > 12, "near details registered")
	var facades := 0
	for key: String in main.sim.build.pieces:
		var body: StaticBody3D = main.build_view.body_for(key)
		var front := body.get_node_or_null("StreetSide") as Node3D
		if not front:
			continue
		facades += 1
		var id: String = main.sim.build.pieces[key].id
		check(id in ["town_wall", "window"], "no door blocked")
		check(front.find_children("*", "CollisionObject3D", true, false).is_empty(), "no new house collision")
		var street_x := roundf(body.position.x / 60.0) * 60.0
		if absf(street_x - body.position.x) == StreetPlan.FRONT_X:
			check((street_x - body.position.x) * front.global_basis.z.x > 0, "house detail faces the street")
		if id == "window":
			var shutters := front.get_node("Shutters") as MeshInstance3D
			var points: PackedVector3Array = shutters.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var clear := true
			for p in points:
				if p.y > 1.0 and p.y < 2.3 and absf(p.x) < 0.70:
					clear = false
			check(clear, "shutters leave the vault gap")
	check(facades >= main.town.houses.size() * 3, "front walls and windows dressed")


func _restore_front(main: Node3D, look: FirstLight) -> void:
	var grid: BuildGrid = main.sim.build
	for key: String in grid.pieces.keys():
		var body: StaticBody3D = main.build_view.body_for(key)
		if not body.has_node("StreetSide/LeftBehind"):
			continue
		var before := look.detail._fine.size()
		var old: Dictionary = grid.pieces[key].duplicate(true)
		check(grid.damage(key, 9999), "destroy a decorated wall")
		await tree.process_frame
		check(not is_instance_valid(body), "decoration leaves with its wall")
		eq(look.detail._fine.size(), before - 2, "no stale vegetation in the preset list")
		look.quality(main._env, main._sun, "low")
		grid.restore(key, old)
		var restored: MeshInstance3D = main.build_view.body_for(key).get_node("StreetSide/LeftBehind")
		check(not restored.visible, "restored wall observes low graphics")
		look.quality(main._env, main._sun, "high")
		check(restored.visible, "restored wall observes high graphics")
		eq(look.detail._fine.size(), before, "no duplicate dressing")
		return
	check(false, "no decorated wall found")
