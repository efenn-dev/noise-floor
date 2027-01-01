extends "res://test/base_test.gd"


func test_workbench_makes_kits_repairs_and_preserves_the_weapon() -> void:
	var s := SimWorld.new(12.0)
	var rifle := s.gear.make("hunting_rifle", "police", "blue", {"accuracy": 0.08}, 0.0, "Sparrow")
	var uid := int(rifle["uid"])
	rifle["loaded"] = 2
	rifle["parts"]["muzzle"] = s.gear.make("oil_filter_suppressor", "civilian", "white")
	s.gear.pieces.append(rifle)
	s.gear.equip(uid)
	var held := s.gear.gun()
	var axe := s.gear.make("axe", "civilian", "white", {}, 0.34)
	s.gear.pieces.append(axe)
	var bench := WorkbenchScreen.new()
	tree.root.add_child(bench)
	bench.setup(s)
	bench.open("")
	var button_id := "Repair_%d" % uid
	check(bench.button(button_id).disabled, "no kit, but the repair action remains visible")
	check(bench.button("Make_bench_repair_kit").disabled, "can't make a kit for free")
	s.inventory.give_all({"scrap_metal": 3, "nails": 6})
	bench.refresh()
	bench.button("Make_bench_repair_kit").pressed.emit()
	eq(s.inventory.count("scrap_metal"), 0, "handmade kit costs three scrap")
	eq(s.inventory.count("nails"), 0, "and six nails")
	eq(s.inventory.count("repair_kit"), 1, "one kit delivered")
	check(not bench.button(button_id).disabled, "can service a broken weapon")
	var expected := held.duplicate(true)
	expected["condition"] = 1.0
	bench.button(button_id).pressed.emit()
	eq(s.gear.gun(), expected, "equipped weapon keeps its roll, ammo and parts")
	eq(s.inventory.count("repair_kit"), 0, "one kit consumed")
	check(bench.button(button_id).disabled, "mint weapon disabled")
	s.inventory.add("repair_kit", 1)
	bench.repair(uid)
	bench.repair(-1)
	eq(s.inventory.count("repair_kit"), 1, "stale and mint actions cannot waste kits")
	bench.button("Repair_%d" % axe["uid"]).pressed.emit()
	near(axe["condition"], 1.0, "carried melee weapon repaired")
	bench.close()
	bench.queue_free()
	await tree.process_frame


func test_paid_once_at_placed_bench_with_nearby_crate() -> void:
	var s := SimWorld.new(12.0)
	var build := Inventory.new()
	build.give_all({"plank": 100, "nails": 100})
	for cell: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT]:
		eq(s.build.place("foundation", cell, 0, build), "", "floor")
	eq(s.build.place("workbench", Vector2i.ZERO, 0, build), "", "placed bench")
	eq(s.build.place("storage", Vector2i.RIGHT, 0, build), "", "placed crate")
	var crate: Inventory = s.storages[s.build.key_for("storage", Vector2i.RIGHT)]
	crate.give_all({"scrap_metal": 2, "nails": 6})
	s.inventory.add("scrap_metal", 1)
	var bench := WorkbenchScreen.new()
	tree.root.add_child(bench)
	bench.setup(s)
	bench.open(s.build.key_for("workbench", Vector2i.ZERO))
	var b := bench.button("Make_bench_repair_kit")
	check(not b.disabled, "crate completes the cost")
	b.pressed.emit()
	bench.craft("bench_repair_kit")
	eq(s.inventory.count("repair_kit"), 1, "repeated click can't make a free kit")
	eq(s.inventory.count("scrap_metal"), 0, "one from pocket")
	eq(crate.count("scrap_metal"), 0, "rest from crate")
	eq(crate.count("nails"), 0, "nails from crate")
	bench.close()
	bench.queue_free()
	await tree.process_frame


func test_pocket_repair_hint() -> void:
	var s := SimWorld.new(12.0)
	var piece := s.gear.make("pistol", "civilian", "white", {}, 0.4)
	s.gear.pieces.append(piece)
	var bag := InventoryScreen.new()
	tree.root.add_child(bag)
	bag.setup(s)
	bag.open()
	bag.select_gear(int(piece["uid"]), InventoryScreen.POCKETS)
	check(bag._details.text.contains("workbench or Press"), "repair is discoverable without a kit")
	s.inventory.add("repair_kit", 1)
	bag.refresh()
	check(not bag._details.text.contains("workbench or Press"), "hint yields to real action")
	bag.repair_selected()
	near(piece["condition"], 1.0, "pocket repair still works")
	bag.close()
	bag.queue_free()
	await tree.process_frame


func test_workshop_weapons() -> void:
	var s := SimWorld.new(12.0)
	s.inventory.give_all({"scrap_metal": 80, "plank": 80, "metal_plate": 80, "nails": 80})
	var bench := WorkbenchScreen.new()
	tree.root.add_child(bench)
	bench.setup(s)
	bench.open("")
	for base: String in ["hunting_rifle", "sks", "shotgun"]:
		check(bench.button("Make_bench_" + base).disabled, base + " needs Gunsmith")
		bench.craft("bench_" + base)
	eq(s.inventory.count("metal_plate"), 80, "gated craft doesn't spend materials")
	for base: String in ["pipe", "machete", "bat", "knife", "axe", "pistol", "crossbow", "hunting_rifle", "sks", "shotgun"]:
		if base == "hunting_rifle":
			s.skills.perks["gunsmith"] = 1
			bench.refresh()
		var b := bench.button("Make_bench_" + base)
		check(b != null and not b.disabled and b.is_visible_in_tree(), "visible recipe for " + base)
		var count := s.gear.pieces.size()
		b.pressed.emit()
		eq(s.gear.pieces.size(), count + 1, "one new weapon")
		var p: Dictionary = s.gear.pieces.back()
		eq(p["base"], base, "correct model")
		near(p["condition"], 1.0, "mint")
		eq(p["rarity"], "white", "ordinary")
		if s.gear.is_gun(p):
			eq(p["loaded"], 0, "no free ammo")
	bench.button("Tab_Supplies").pressed.emit()
	check(bench.button("Make_bench_standard").is_visible_in_tree(), "can still craft ammo")
	check(not bench.button("Make_bench_pistol").is_visible_in_tree(), "recipe pages are exclusive")
	bench.close()
	bench.queue_free()
	await tree.process_frame


func test_costume_follows_the_rig_without_affecting_hit_zones() -> void:
	var data := GameData.load_default()
	for i in ZombieBody.MODELS.size():
		var body := ZombieBody.new()
		var id := i + 600
		ZombieBody.forced_bodies[id] = ZombieBody.BODIES[i]
		body.setup(ZombieBrain.new(id, "shambler", data.zombies["shambler"], Vector3.ZERO, 1), null)
		ZombieBody.forced_bodies.erase(id)
		tree.root.add_child(body)
		var rig := body._model.find_child("Skeleton3D", true, false) as Skeleton3D
		var bare := ZombieBody.MODELS[i].instantiate() as Node3D
		var raw := ZombieHitboxes.fit(bare, "undressed_" + body.body_variant)
		eq(ZombieHitboxes.fit(body._model, "dressed_" + body.body_variant), raw, "same bone fit with clothes")
		bare.free()
		for label: String in ["Portrait", "Workwear"]:
			var pin := rig.get_node(label) as BoneAttachment3D
			var item := pin.get_node("Details") as MeshInstance3D
			check(item.skin == null and item.visibility_range_end > 0, "cosmetic, limited to near range")
			check((rig.get_bone_global_rest(pin.bone_idx) * item.transform).is_equal_approx(Transform3D.IDENTITY),
					"sewn in bind space")
			check(pin.find_children("*", "CollisionObject3D", true, false).is_empty(), "no targets")
		var skin := body._model.find_children("*", "MeshInstance3D", true, false).filter(
				func(mi: MeshInstance3D) -> bool: return mi.skin != null)[0] as MeshInstance3D
		for surface: String in ["Zombie Skin", "Shirt", "Jeans", "Boots"]:
			check(_check_wear(skin, surface), "textured " + surface)
		if body.body_variant == "heavy":
			for j in skin.mesh.get_surface_count():
				if skin.mesh.surface_get_material(j).resource_name == "Hard Hat":
					var low := INF
					for v: Vector3 in skin.mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]:
						low = minf(low, v.y)
					check(low > ResidentDetails.EYES["heavy"].y + 0.018, "hat clears the eyes and nose")
		body.free()
	await tree.process_frame


func test_held_and_ground_weapons() -> void:
	# A part can be seen as a loot drop before the corresponding gun is drawn.
	# A shared unpainted override must never suppress a painted weapon surface.
	for path: String in Shooter.PART_MODELS.values():
		var part := (load(path) as PackedScene).instantiate() as Node3D
		Shooter.apply_textured_materials(part)
		part.free()
	for id: String in Shooter.MODELS:
		var held := (load(Shooter.MODELS[id]) as PackedScene).instantiate() as Node3D
		Hands.attach(held, id, Hands.GUNS)
		Shooter.apply_textured_materials(held)
		var all_meshes := held.find_children("*", "MeshInstance3D", true, false)
		var model := BagView.make_model(id)
		if id == "pistol":
			_check_classic_pistol(held)
			_check_classic_pistol(model)
			model.free()
			held.free()
			continue
		for surface: String in ["Gun Metal", "Gun Wood"]:
			check(all_meshes.any(func(mi: MeshInstance3D) -> bool: return _check_wear(mi, surface)),
					id + " has painted " + surface)
		var detail := held.get_node("Fittings") as MeshInstance3D
		check(detail.mesh.get_surface_count() == 1, "single new material")
		check(detail.material_override == null, "fittings permit sight fade")
		var ground := model.find_child("Fittings", true, false) as MeshInstance3D
		check(ground != null, "ground weapon keeps its finish")
		if id in ["hunting_rifle", "sks"]:
			check(detail.get_aabb().position.y < -0.21, "sling hangs below the stock")
			check(ground.get_aabb().size.x < 0.065, "strap lies flat on the ground")
			var vertices: PackedVector3Array = detail.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for swivel: Vector3 in [Vector3(-0.0181, -0.038, -0.26475), Vector3(-0.0181, -0.094, 0.41525)]:
				var nearest := INF
				for v: Vector3 in vertices:
					nearest = minf(nearest, v.distance_to(swivel))
				check(nearest < 0.011, "webbing reaches the swivel")
			_check_rifle_finish(held, model)
			_check_webbing(detail)
			_check_webbing(ground)
		model.free()
		held.free()


func test_single_guards_and_visible_triggers() -> void:
	# Probe the bare props, before adding hands or folding the dropped sling.
	# The old paired rails left the entire middle of each guard open.
	for id: String in ["pistol", "hunting_rifle", "sks"]:
		var model := (load(Shooter.MODELS[id]) as PackedScene).instantiate() as Node3D
		var body := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mesh := TriangleMesh.new()
		# Use millimetres so tiny bevels stay above the triangle intersection tolerance.
		var faces := body.mesh.get_faces()
		for i in faces.size():
			faces[i] *= 1000.0
		mesh.create_from_faces(faces)
		var rifle := id != "pistol"
		var centre := Vector3(-18.1, -67.0, 124.0) if rifle else Vector3(0, -16.0, 18.0)
		for x: float in [-4.0, 0.0, 4.0]:
			for z: float in [-11.0, 0.0, 11.0]:
				var p := centre + Vector3(x, 0.0, z)
				check(not mesh.intersect_segment(p + Vector3.DOWN * 6.0, p + Vector3.UP * 6.0).is_empty(),
						id + " has a single solid guard across the centre")
		# Check the curved blade reaches well below the frame, leaving a clear
		# space between its tip and the guard.
		var blade := centre + Vector3.UP * (15.0 if rifle else 14.0)
		check(not mesh.intersect_segment(blade + Vector3.FORWARD * 10.0,
				blade + Vector3.BACK * 10.0).is_empty(), id + " has a visible trigger")
		var gap := centre + Vector3.UP * 5.0
		check(mesh.intersect_segment(gap + Vector3.FORWARD * 10.0,
				gap + Vector3.BACK * 10.0).is_empty(), id + " trigger clears the guard")
		if not rifle:
			# Both ends and the trigger used to stop short of the frame.
			for z: float in [-11.0, 17.0, 50.0]:
				var joint := Vector3(0, 10.0, z)
				check(not mesh.intersect_segment(joint + Vector3.FORWARD * 5.0,
						joint + Vector3.BACK * 5.0).is_empty(), "pistol joint at %s" % z)
		model.free()


func _check_classic_pistol(model: Node3D) -> void:
	check(model.find_child("Fittings", true, false) == null, "no workshop trim on pistol")
	var found := {}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			if not source or source.resource_name not in ["Gun Metal", "Gun Polymer"]:
				continue
			var active := mi.get_surface_override_material(i) as StandardMaterial3D
			check(active != null and active.albedo_texture != null and active.normal_enabled,
					"original pistol textures are active")
			check(not active.vertex_color_use_as_albedo, "no workshop tint on pistol")
			found[source.resource_name] = true
	check(found.has("Gun Metal") and found.has("Gun Polymer"), "pistol keeps slide and grip")


func _wood(node: Node3D) -> StandardMaterial3D:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			if source and source.resource_name == "Gun Wood":
				return mi.get_surface_override_material(i) as StandardMaterial3D
	return null


func _check_rifle_finish(held: Node3D, model: Node3D) -> void:
	# Follow the same order as Shooter. The stock must keep its animated
	# material while the dropped model must leave the shared cache alone.
	var fades := Shooter._fading_gun_materials(held)
	var shared := _wood(model)
	var before := shared.albedo_color
	tree.root.add_child(held)
	tree.root.add_child(model)
	var stock := _wood(held)
	var pickup := _wood(model)
	check(fades.has(stock), "stock still fades with the iron sights")
	check(pickup != shared and pickup != stock, "floor finish is isolated")
	eq(shared.albedo_color, before, "rifle leaves the shared wood tint intact")
	eq(stock.albedo_color, pickup.albedo_color, "match amber finishes")
	check(stock.albedo_color.r > before.r, "warm stock")
	check(stock.albedo_texture != null and stock.vertex_color_use_as_albedo, "keep grain and wear")
	near(stock.roughness, 0.43, "satin finish")
	check(shared.uv1_triplanar, "ordinary gun wood still uses the shared projection")
	for mat: StandardMaterial3D in [stock, pickup]:
		check(not mat.uv1_triplanar and mat.uv1_scale == Vector3.ONE, "follow the unwrapped grain")
		check(mat.normal_enabled and mat.normal_scale < 0.5, "restrained surface relief")
	for mi: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.get_active_material(i) != stock:
				continue
			var arrays := mi.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			eq(uv.size(), points.size(), "each point has grain coordinates")
			var crown := -INF
			for v: Vector3 in points:
				if v.z < -0.1:
					crown = maxf(crown, v.y)
			check(crown > 0.030 and crown < 0.040, "upper wood leaves the barrel visible")
			_check_rifle_geometry(arrays)
			_check_stock_fade(arrays)
			return
	check(false, "no stock surface found")


func _check_stock_fade(arrays: Array) -> void:
	# Sample the band just below the sights where the near-camera fade
	# used to reveal metal inside the stock. Only count fully opaque wood.
	var eye: Vector3 = -Shooter.ADS_POSES["hunting_rifle"][0]
	var faces := PackedVector3Array()
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		faces.append(arrays[Mesh.ARRAY_VERTEX][i])
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	for down: float in [0.14, 0.16, 0.18, 0.20]:
		for across: float in [-0.023, 0.0, 0.023]:
			var ray := Vector3(across, -down, -1.0).normalized()
			var start := eye + ray * float(Shooter.ADS_NEAR["hunting_rifle"])
			var hit := mesh.intersect_segment(start, eye + ray * 0.46)
			check(not hit.is_empty(), "solid wood below the sights at %s" % ray)


func _check_rifle_geometry(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var area := INF
	var eye: Vector3 = -Shooter.ADS_POSES["hunting_rifle"][0]
	var front: Vector3 = Shooter.SIGHT_POINTS["hunting_rifle"]["front"]
	var obstructed := false
	for i in range(0, indices.size(), 3):
		var v := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		area = minf(area, (b - v).cross(c - v).length_squared())
		if Geometry3D.segment_intersects_triangle(eye, front, v, b, c) != null:
			obstructed = true
	check(not obstructed, "rifle art clears the sight line")
	check(area > 1e-19, "no collapsed triangles")


func _check_webbing(detail: MeshInstance3D) -> void:
	var arrays := detail.mesh.surface_get_arrays(0)
	_check_rifle_geometry(arrays)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for paint: Color in [WeaponFinish.WEBBING, WeaponFinish.BINDING, WeaponFinish.HARDWARE] + WeaponFinish.WOODLAND:
		var found := false
		var target := paint.srgb_to_linear()
		for i in colors.size():
			if vertices[i].y > -0.1:
				continue
			var diff := colors[i] - target
			if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) <= 0.004:
				found = true
				break
		check(found, "sling palette includes " + paint.to_html())


func _check_wear(mi: MeshInstance3D, name: String) -> bool:
	for i in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or mat.resource_name != name:
			continue
		var colors: Variant = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
		var active := mi.get_surface_override_material(i) as StandardMaterial3D
		check(mat.vertex_color_use_as_albedo, name + " paint enabled on source")
		check(colors != null and not colors.is_empty(), name + " imported vertex colours")
		check(active.vertex_color_use_as_albedo, "%s %s multiplies its texture by paint" % [mi.name, name])
		return true
	return false
