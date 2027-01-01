extends "res://test/base_test.gd"
## The far land in the running game: it's drawn round you as you go and dropped behind you, trunks turn solid where
## somebody is, zombies can walk to it, an older save gets it once, and what's far away costs next to nothing.


func _open(path: String, load_from: String = "") -> Node3D:
	GameSession.skip_menu = true
	GameSession.skip_hints = true
	GameSession.save_path = path
	GameSession.pending_load = load_from
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	return main


func _close(main: Node) -> void:
	main.queue_free()
	await tree.process_frame
	await tree.process_frame
	GameSession.pending_load = ""


func _go_to(main: Node3D, at: Vector3) -> void:
	main.player.position = at
	main.sim.player_pos = at
	await tree.physics_frame
	await tree.process_frame
	main.far_view.catch_up(at)


func test_a_new_game_grows_round_you() -> void:
	var main := await _open("user://test_far_new.json")
	var sim: SimWorld = main.sim
	var far: FarView = main.far_view
	check(far.big.size() == FarPlan.landmarks().size(), "the headframe, the heaps, the derrick and the tanks stand")
	check(far.big.all(func(b: Node) -> bool: return b.has_meta("shot_surface")), "and a shot knows what it hit on them")
	check(NodeView.PROP_BOXES.keys().all(func(k: String) -> bool: return NodeView.PROP_SURFACES.has(k)), "and on every kind of deposit")
	check(sim.horde.zombies.size() > 80, "the far places have their dead (%d in all)" % sim.horde.zombies.size())
	check(sim.build.pieces.values().any(func(p: Dictionary) -> bool: return p["id"] == "rail"), "the old railway is down")
	var start := far.regions.size()
	check(start < 60, "only the nearest far squares are drawn from town (%d)" % start)
	check(far.regions.values().all(func(v: CountryView) -> bool: return not v.solid), "none of them solid: nobody's there")
	await _go_to(main, Vector3(-560, 0.1, -800))
	check(far.regions.has(FarPlan.region_of(Vector2(-560, -800))), "at the coal hills their square is drawn")
	check(not far.regions.keys().any(func(r: Vector2i) -> bool: return FarView.gap_to(r, Vector2(-560, -800)) > FarView.DROP + 1.0), "what's far behind is gone")
	var solid := far.regions.values().filter(func(v: CountryView) -> bool: return v.solid).size()
	for i in 12:
		await tree.process_frame
	solid = far.regions.values().filter(func(v: CountryView) -> bool: return v.solid).size()
	check(solid >= 1 and solid <= 9, "and only what's round you is solid (%d)" % solid)
	# a trunk out there: the axe finds it, it falls, and it's still down when you come back
	await _go_to(main, Vector3(-780, 0.1, -300))
	for i in 12:
		await tree.process_frame
	var view: CountryView = far.regions[FarPlan.region_of(Vector2(-780, -300))]
	var body := view.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.has_meta("trees"))[0] as StaticBody3D
	var hit := CountryView.tree_at(body, 0)
	eq(hit.size(), 3, "a swing knows which tree it struck")
	for i in 40:
		if sim.salvage.felled.has(hit[0]):
			break
		sim.player_hit_tree(hit[0], hit[1], hit[2])
	check(sim.salvage.felled.has(hit[0]), "it comes down")
	for i in 3:
		await tree.physics_frame
	check((view._tree_at[hit[0]][2] as CollisionShape3D).disabled, "and is out of the way")
	await _go_to(main, Vector3(0, 0.1, 0))
	await tree.process_frame
	check(not far.regions.has(FarPlan.region_of(Vector2(-780, -300))), "gone from the picture when you leave")
	await _go_to(main, Vector3(-780, 0.1, -300))
	for i in 12:
		await tree.process_frame
	view = far.regions[FarPlan.region_of(Vector2(-780, -300))]
	check(view._gone.has(hit[0]) and (view._tree_at[hit[0]][2] as CollisionShape3D).disabled, "still down when you come back")
	# zombies can walk between the old map and the new
	while main.nav.busy():  # the town's tiles, in the background
		await tree.process_frame
	await main.nav.wait_synced()
	var map: RID = main.nav.get_world_3d().navigation_map
	for want: Array in [[Vector3(-200, 0, -440), Vector3(-560, 0, -790)], [Vector3(200, 0, 60), Vector3(760, 0, -230)], [Vector3(-880, 0, 200), Vector3(-10, 0, 150)]]:
		var path := NavigationServer3D.map_get_path(map, want[0], want[1], true)
		check(path.size() > 1 and Vector2(path[-1].x - want[1].x, path[-1].z - want[1].z).length() < 3.0, "a way from %s to %s (%d points)" % [want[0], want[1], path.size()])
	var plain: int = main.nav._plain.size()
	check(plain > 700, "most of the far land is never baked (%d tiles)" % plain)
	var there := NavBaker.tile_of(Vector3(-900, 0, 300))
	check(main.nav.is_plain(there), "open country is one flat square")
	main.nav.request_rebake(Vector3(-900, 0, 300))
	check(not main.nav.is_plain(there), "until you build on it")
	await _close(main)


func test_an_older_save_gets_it_once() -> void:
	var main := await _open("user://test_far_old.json", "res://test/fixtures/save_v27.json")
	var sim: SimWorld = main.sim
	var rails := sim.build.pieces.values().filter(func(p: Dictionary) -> bool: return p["id"] == "rail").size()
	check(rails > 800, "the old railway is laid in it (%d)" % rails)
	var beyond := sim.horde.zombies.values().filter(func(z: ZombieBrain) -> bool: return not WorldMap.HEART.has_point(Vector2(z.pos.x, z.pos.z))).size()
	check(beyond > 15, "and its dead are out there (%d)" % beyond)
	var pieces := sim.build.pieces.size()
	var zombies := sim.horde.zombies.size()
	eq(SaveGame.write(sim, "user://test_far_old.json"), "", "saved")
	await _close(main)
	main = await _open("user://test_far_old.json", "user://test_far_old.json")
	eq(main.sim.build.pieces.size(), pieces, "loaded again: every piece once")
	eq(main.sim.horde.zombies.size(), zombies, "and no second crowd")
	await _close(main)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_far_old.json"))
