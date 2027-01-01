extends "res://test/base_test.gd"


func _ready_rifle(base: String) -> SimWorld:
	var s := SimWorld.new(12.0)
	var gun := s.gear.make(base, "civilian", "white")
	s.gear.pieces.append(gun)
	s.gear.equip(gun.uid)
	s.draw_weapon("primary")
	s.guns.raising = 0
	gun.loaded = int(s.guns.stats().magazine)
	return s


func test_sks_can_follow_up_while_the_hunter_is_cycling() -> void:
	var sks := _ready_rifle("sks")
	var hunter := _ready_rifle("hunting_rifle")
	eq(int(sks.guns.gun().loaded), 10, "fixed SKS magazine")
	eq(int(hunter.guns.gun().loaded), 5, "old five-round rifle")
	check(sks.guns.damage() < hunter.guns.damage(), "bolt action still hits harder")
	for s: SimWorld in [sks, hunter]:
		eq(s.fire(), "", "first shot")
		check(s.fire() != "", "no double shot")
		s.guns.tick(0.35, s.inventory)
	eq(sks.fire(), "", "second SKS press")
	check(hunter.fire() != "", "still working the bolt")
	eq(sks.guns.gun().loaded, 8, "two rounds spent")
	eq(hunter.guns.gun().loaded, 4, "one round spent")
	hunter.guns.tick(0.7, hunter.inventory)
	eq(hunter.fire(), "", "bolt ready again")
	sks.inventory.add("ammo_standard", 5)
	sks.reload()
	sks.guns.tick(3.0, sks.inventory)
	eq(sks.guns.gun().loaded, 10, "top up the fixed magazine")
	eq(sks.inventory.count("ammo_standard"), 3, "only two rounds taken")


func test_rifles_are_distinct_through_save_and_load() -> void:
	var s := _ready_rifle("sks")
	var sks := s.guns.gun()
	for part: String in ["scope", "padded_stock", "machined_suppressor", "extended_mag"]:
		var p := s.gear.make(part, "civilian", "white")
		s.gear.pieces.append(p)
		eq(s.gear.attach(sks, p.uid) == "", part != "extended_mag", "SKS fit for " + part)
	sks.loaded = 7
	var pete := s.gear.roll_unique(RandomNumberGenerator.new(), "petes_deer_rifle")
	pete.loaded = 3
	s.gear.pieces.append(pete)
	var restored := SimWorld.new()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.to_dict(s)))
	eq(SaveGame.apply(restored, saved), "", "save with both rifles")
	var primary := restored.guns.gun()
	eq(primary.base, "sks", "SKS is still equipped")
	eq(primary.loaded, 7, "its own rounds")
	eq(primary.parts.size(), 3, "its own attachments")
	restored.gear.equip(pete.uid)
	eq(restored.gear.gun().base, "hunting_rifle", "Pete's remains a hunting rifle")
	eq(restored.gear.gun().loaded, 3, "the bolt action keeps its rounds")
	eq(restored.gear.gun().name, "Old Pete's Deer Rifle", "unique identity preserved")


func test_sks_can_be_found() -> void:
	var s := SimWorld.new()
	for source: String in ["police", "hunter", "hunting_cabin", "gun_locker"]:
		var weights: Dictionary = s.data.guns.gun_weights_by_source[source]
		check(weights.get("sks", 0) > 0 and weights.get("hunting_rifle", 0) > 0, source + " can roll either")
	s.data.guns.gun_weights_by_source.hunting_cabin = {"sks": 1}
	s.data.guns.finds.hunting_cabin.gun = 1.0
	var found := s._search_guns({"id": "trial_cabin", "table": "hunting_cabin"})
	eq(found.pieces[0].base, "sks", "SKS comes through normal loot code")
	eq(found.pieces[0].ammo, "ammo_standard", "uses existing rounds")


func test_grip_slopes_back_toward_the_player() -> void:
	var gun := (load(Shooter.MODELS.pistol) as PackedScene).instantiate() as Node3D
	var body := gun.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var heel := AABB()
	var first := true
	for i in body.mesh.get_surface_count():
		if body.mesh.surface_get_material(i).resource_name != "Gun Rubber":
			continue
		for p: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if p.y < -0.062:
				heel = AABB(p, Vector3.ZERO) if first else heel.expand(p)
				first = false
	check(not first and heel.get_center().z > Hands.GUNS.pistol.right[0].z + 0.006,
			"the base sits behind the grip centre along +Z")
	gun.free()
