extends "res://test/base_test.gd"


func _world() -> SimWorld:
	var sim := SimWorld.new(10.0)
	sim.give_debug_kit()
	sim.inventory.give_all({"plank": 300, "nails": 400, "metal_plate": 180, "bolt": 80, "ammo_standard": 100})
	return sim


func _place(sim: SimWorld, id: String, cell := Vector2i.ZERO) -> String:
	if not sim.build.pieces.has(sim.build.key_for("foundation", cell)):
		eq(sim.build.place("foundation", cell, 0, sim.inventory), "", "floor")
	eq(sim.build.place(id, cell, 0, sim.inventory), "", "placed " + id)
	return sim.build.key_for(id, cell)


func test_opening_is_safe_and_taking_ammo_uses_the_current_magazine() -> void:
	var sim := _world()
	var key := _place(sim, "nail_turret")
	var t: Factory.Turret = sim.factory.turrets[Vector2i.ZERO]
	var panel := FactoryScreen.new()
	tree.root.add_child(panel)
	await tree.process_frame  # run first, this comes before the tree's first frame: the panel isn't ready yet
	var start := sim.inventory.count("nails")
	panel.open(sim, key)
	var load_five := panel.find_child("Ammo_nails_Load_5", true, false) as Button
	var take_all := panel.find_child("Ammo_nails_Take_all", true, false) as Button
	check(panel.is_open() and take_all.disabled and not load_five.disabled, "open, no rounds to take yet")
	eq(sim.inventory.count("nails"), start, "E alone cannot take a nail")
	load_five.pressed.emit()
	eq(t.ammo, 5, "player chose five")
	eq(sim.inventory.count("nails"), start - 5, "five nails left pockets")
	t.ammo -= 1  # a shot between the last refresh and the click
	take_all.pressed.emit()
	eq(t.ammo, 0, "unloaded")
	eq(sim.inventory.count("nails"), start - 1, "the fired nail wasn't duplicated")
	check(take_all.disabled, "take disabled at zero")
	sim.build.destroy(key)
	await tree.process_frame
	await tree.process_frame
	check(not panel.is_open(), "panel closes when its object disappears")
	panel.free()


func test_dismantle_refunds_materials_to_crate_and_unspent_nails_to_pockets_once() -> void:
	var sim := _world()
	var crate := _place(sim, "storage", Vector2i(1, 0))
	var key := _place(sim, "nail_turret")
	var bin: Inventory = sim.storages[crate]
	var ctrl := FactoryAccess.new(sim, key)
	var scope := sim.gear.make("scope", "civilian", "white")
	sim.gear.pieces.append(scope)
	check(ctrl.toggle_attachment("sight") != "", "fit the scope separately")
	var start := sim.inventory.count("nails")
	eq(ctrl.move("Ammo", "nails", true, 27), 27, "load 27")
	eq(ctrl.move("Ammo", "nails", false, 5), 5, "take five back")
	var held := sim.factory.contents_at(Vector2i.ZERO)
	eq(held, {"nails": 22}, "unused ammo for the receipt")
	var refund := sim.stock_at(sim.build.piece_center(key))
	refund.refund_to_storage = true
	var nails := bin.count("nails")
	var material: int = sim.build.refund_for(sim.build.pieces[key]).get("nails", 0)
	eq(sim.build.remove(key, refund), "", "take down turret")
	eq(sim.inventory.count("nails"), start, "unused ammo returned to pockets")
	eq(bin.count("nails"), nails + material, "only building nails in crate")
	check(sim.gear.pieces.has(scope), "the attachment comes back too")
	var builder := BuildController.new()
	builder.sim = sim
	var receipt := builder.removed_words("Nail turret", {"nails": material}, true, held)
	check("in the crate" in receipt and "pockets" in receipt and "22 Nails" in receipt, "both receipts " + receipt)
	builder.free()
	_place(sim, "nail_turret")
	eq(ctrl.move("Ammo", "nails", true, 1), 0, "an old panel cannot act on the new turret")
	eq(FactoryAccess.new(sim, key).move("Ammo", "nails", true, 1), 1, "replacement is independent")
	var left := sim.inventory.count("nails")
	sim.build.destroy(key)
	eq(sim.inventory.count("nails"), left, "enemy destruction grants no dismantle refund")


func test_load_limit_crates_opt_in_and_save_round_trip() -> void:
	var sim := _world()
	var crate := _place(sim, "storage", Vector2i(1, 0))
	var key := _place(sim, "nail_turret")
	var bin: Inventory = sim.storages[crate]
	var ctrl := FactoryAccess.new(sim, key)
	sim.inventory.remove("nails", sim.inventory.count("nails"))
	bin.add("nails", 212)
	eq(ctrl.move("Ammo", "nails", true, -2), 0, "no arbitrary negative requests")
	eq(ctrl.move("Ammo", "bolt", true, 5), 0, "wrong ammo")
	eq(ctrl.move("Ammo", "nails", true, 5), 0, "nearby crate off by default")
	eq(ctrl.move("Ammo", "nails", true, FactoryAccess.ALL, true), 200, "limited by capacity")
	eq(bin.count("nails"), 12, "crate didn't lose the excess")
	var loaded := SimWorld.new(10.0)
	eq(SaveGame.apply(loaded, SaveGame.to_dict(sim)), "", "save with loaded turret")
	var resumed := FactoryAccess.new(loaded, key)
	eq(resumed.move("Ammo", "nails", false, FactoryAccess.ALL, true), 200, "still recoverable")
	eq(loaded.inventory.count("nails"), 200, "take always puts nails in pockets")


func test_hopper_and_machine_are_not_bottomless() -> void:
	var sim := _world()
	var key := _place(sim, "hopper")
	var bin := FactoryAccess.new(sim, key)
	eq(bin.move("Stock", "nails", true, 1), 1, "one nail in")
	eq(bin.move("Stock", "bolt", true, 5), 0, "no mixing")
	eq(bin.move("Stock", "nails", false, 5), 1, "take the last nail")
	eq(bin.move("Stock", "bolt", true, 5), 5, "can change ammo once empty")
	var cell := Vector2i(1, 0)
	var access := FactoryAccess.new(sim, _place(sim, "smelter", cell))
	var m: Factory.Machine = sim.factory.machines[cell]
	eq(access.move("Input", "scrap_metal", true, 5), 5, "load a small batch")
	m.tick(0.01)
	check(m.crafting, "one craft started")
	var idle: int = m.input.get("scrap_metal", 0)
	eq(access.move("Input", "scrap_metal", false, FactoryAccess.ALL), idle, "never refund a running craft")
	eq(access.move("Output", "metal_plate", true, 1), 0, "no loading outputs")
	m.tick(m.craft_time())
	var plates: int = m.output.get("metal_plate", 0)
	check(plates > 0, "plates ready")
	eq(access.move("Output", "metal_plate", false, FactoryAccess.ALL), plates, "take output separately")
	eq(access.move("Output", "metal_plate", false, FactoryAccess.ALL), 0, "cannot claim twice")
