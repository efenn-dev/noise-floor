extends "res://test/base_test.gd"
## The navmesh tiles (NavBaker): where they lie.


## A region tells the navigation server where it is a physics frame late, and not at all while the game is paused. Meanwhile
## the flat tiles all lay on one spot, and a path asked for then came back wrong.
func test_flat_tiles_lie_in_their_places_at_once() -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(300, 1, 300)
	shape.position = Vector3(128, -0.5, 128)
	ground.add_child(shape)
	scene.add_child(ground)
	await tree.process_frame
	var nav := NavBaker.new()
	scene.add_child(nav)
	var taken := {Vector2i(0, 0): true}
	var map := scene.get_world_3d().navigation_map
	var off := func() -> int:
		NavigationServer3D.map_force_update(map)  # the server takes in what it has been told so far, now
		return nav._tiles.keys().filter(func(t: Vector2i) -> bool:
			var want := Vector3(t.x * NavBaker.TILE, 0, t.y * NavBaker.TILE) if nav.is_plain(t) else Vector3.ZERO
			return NavigationServer3D.region_get_transform(nav._tiles[t].get_rid()).origin.distance_to(want) > 0.01).size()
	tree.paused = true  # as in a menu
	nav.setup(scene, AABB(Vector3(0, -1, 0), Vector3(256, 6, 256)), null, func() -> Dictionary: return taken)
	nav.bake_now()
	eq(nav._plain.size(), 15, "fifteen of the sixteen tiles are flat")
	eq(off.call(), 0, "every tile lies in its place at once")
	taken[Vector2i(2, 1)] = true  # somebody builds there
	nav.bake_now()
	check(not nav.is_plain(Vector2i(2, 1)), "a flat tile you build in is baked")
	eq(off.call(), 0, "and lies in its place too")
	tree.paused = false
	scene.queue_free()
	await tree.process_frame
