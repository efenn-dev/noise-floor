extends "res://test/base_test.gd"
## Co-op C (docs/COOP_PLAN.md): what a joiner does happens at once in its copy of the world (GuestWorld), then in the
## host's (NetSync.run_action), and the refreshes make the two agree again, the host's word last.

const N := BuildGrid.Side.NORTH
const S := BuildGrid.Side.SOUTH

var host: SimWorld
var guest: GuestWorld
var sync: NetSync
var kid := 1
var _wire: Array = []  # what the guest has sent and the host hasn't had yet

## The SimWorld methods the drawing code calls that change nothing (or nothing the host needs to hear of).
const READS := ["add_message", "alpha", "all_asleep", "as_player", "belt_link_words", "belt_target", "bench_recipes",
		"broadcast_status", "can_attach_part_to_gun", "can_bench_craft", "can_equip_from_container", "can_equip_gear",
		"can_equip_item", "can_reset_perks", "can_take_container_gear", "can_take_container_item", "can_unequip_gear",
		"can_use", "carried_kg", "carries_radio", "carry_limit", "clear_glass_fraction", "clock_daylight", "clock_hours",
		"container_exists", "container_gear", "container_in_reach", "container_inventory", "container_name", "crates_near",
		"gather_seconds", "gun_piece", "hand_gather", "heard_preview", "hub_key", "hub_stock", "loudness_of", "lying_name",
		"machine_lines", "machine_port_words", "mast_key", "melee_damage", "missing_words", "named_alive", "node_hit",
		"perk_offer_ready", "piece_material", "repair_cost", "resource_node", "stats_text", "stock_at", "supplies_lines",
		"swing_cooldown", "vault_fraction", "weapon_stats", "when_text", "window_in_reach", "wire_short", "wreck_type",
		"zombie_within"]
## Setting the world up, or a picture of it (command-line flags): a joiner's copy does these before it has a host.
const SETUP := ["add_car", "add_player", "enable_horde_brains", "give_debug_kit", "know_houses", "place_country",
		"place_downtown", "place_factory", "place_far", "place_park", "place_props", "place_rural", "place_start_stash", "place_street",
		"place_suburbs", "place_town", "place_truck", "reveal_container", "set_vault_fraction", "spawn_downtown_zombies",
		"spawn_guardians", "spawn_house_zombies", "spawn_old_pete", "spawn_park_zombies", "step", "update"]


func _start() -> void:
	host = SimWorld.new(12.0, null, 3, "normal")
	host.power.free = true
	host.director.first_night_warning_sent = true
	host.director.first_night_wave_sent = true
	host.director.first_morning_sent = true
	for w: SimWorld in [host]:
		_lay(w)
	kid = host.add_player("Kid")
	host.players[kid].pos = Vector3(4, 0, 4)
	host.players[0].pos = Vector3(-30, 0, -30)
	guest = GuestWorld.new(12.0, null, 3, "normal")
	guest.power.free = true
	_lay(guest)
	eq(SaveGame.apply(guest, JSON.parse_string(JSON.stringify(NetSync.snapshot(host)))), "", "the joiner's copy loads")
	guest.local = kid
	guest.active = kid
	guest.paused = true
	sync = NetSync.new(host)
	sync.forget()
	_wire = []
	guest.send = _send
	_pass()


func _send(d: Dictionary) -> void:
	_wire.append(bytes_to_var(var_to_bytes(d)))


func _lay(w: SimWorld) -> void:
	w.loot.add("fridge_test", "fridge", Vector3(4, 0, 5))
	w.add_car("car_0", "sedan", Vector3(10, 0, 4), 0.0)
	w.vehicles.cars["car_0"]["wreck"] = ""
	w.vehicles.cars["car_0"]["key_in"] = "ignition"
	w.vehicles.cars["car_0"]["fuel"] = 5.0


## The host does what it has been sent, runs `ticks`, and its refresh reaches the guest.
func _pass(ticks: int = 2) -> void:
	for d: Dictionary in _wire:
		sync.run_action(kid, d)
	_wire = []
	for i in ticks:
		host.step()
		guest.update(SimWorld.TICK)
	_refresh(ticks * SimWorld.TICK)


func _refresh(dt: float = 0.1) -> void:
	NetSync.apply_refresh(guest, NetSession.unpack(NetSession.pack(sync.refresh(dt))), kid)


func _give(items: Dictionary) -> void:
	host.players[kid].inventory.give_all(items)
	_pass()


func _same_bag(what: String) -> void:
	eq(NetSync.bag_dict(guest.players[kid]), NetSync.bag_dict(host.players[kid]), what)


func test_every_action_the_screen_code_asks_for_goes_to_the_host() -> void:
	var methods := {}
	for m: Dictionary in (load("res://src/sim/sim_world.gd") as GDScript).get_script_method_list():
		methods[m["name"]] = true
	var guest_code := FileAccess.get_file_as_string("res://src/sim/guest_world.gd")
	var re := RegEx.create_from_string("\\bsim\\.([a-z_]+)\\(")
	for file: String in DirAccess.get_files_at("res://src/world"):
		if not file.ends_with(".gd"):
			continue
		for m: RegExMatch in re.search_all(FileAccess.get_file_as_string("res://src/world/" + file)):
			var what := m.get_string(1)
			if methods.has(what) and not (guest_code.contains("\nfunc %s(" % what) or what in READS or what in SETUP):
				check(false, "%s calls sim.%s(): add it to GuestWorld (it changes the world) or to READS here" % [file, what])
	var raw := RegEx.create_from_string("\\bsim\\.(build\\.(place|remove)|power\\.load_fuel|climate\\.load_fuel|factory\\.hand_interact|hotbar\\.assign|learning\\.seen|player\\.wake)\\(")
	for file: String in DirAccess.get_files_at("res://src/world"):
		if file.ends_with(".gd") and file != "main.gd":  # main.gd's are the demo flags
			check(raw.search(FileAccess.get_file_as_string("res://src/world/" + file)) == null,
					"%s changes the world only through SimWorld's own methods" % file)
	for what: String in GuestWorld.ACTIONS:
		check(methods.has(what), "%s is a SimWorld method" % what)
		check(guest_code.contains("_end(\"%s\"" % what), "GuestWorld tells the host of %s" % what)


func test_a_joiner_searches_and_takes() -> void:
	_start()
	var opened := []
	guest.container_searched.connect(func(id: String) -> void: opened.append(id))
	eq(guest.search("fridge_test"), "", "E on the fridge starts a search")
	eq(guest.loot.active, "fridge_test", "at once on their own screen")
	_pass()
	eq(host.as_player(kid, func() -> String: return host.loot.active), "fridge_test", "and the host's rules search as them")
	eq(host.loot.active, "", "not as the host")
	for i in 60:
		_pass()
		if not opened.is_empty():
			break
	eq(opened, ["fridge_test"], "the search done, the fridge opens on the joiner's screen")
	var inside := NetSync.counts(host.loot.inventory("fridge_test"))
	check(not inside.is_empty(), "there was something in it")
	eq(NetSync.counts(guest.loot.inventory("fridge_test")), inside, "and they see what's really in it")
	check(guest.players[kid].messages.any(func(m: Dictionary) -> bool: return str(m["text"]).begins_with("Found")),
			"the host's words about it come back to them")
	guest.take_all("fridge_test")
	check(guest.loot.inventory("fridge_test").items().is_empty(), "take all empties it at once")
	_refresh()
	check(guest.loot.inventory("fridge_test").items().is_empty(), "older news doesn't put it back")
	_pass()
	for item: String in inside:
		eq(host.players[kid].inventory.count(item), inside[item], "the host has %s in the joiner's pockets" % item)
		eq(host.players[0].inventory.count(item), 0, "and none in the host's")
	_same_bag("both agree on the pockets")


func test_the_host_has_the_last_word() -> void:
	_start()
	host.loot.reveal("fridge_test")
	host.loot.inventory("fridge_test").give_all({"soda": 2})
	_pass()
	eq(guest.loot.inventory("fridge_test").count("soda"), 2, "the joiner sees two cans")
	host.loot.inventory("fridge_test").take_all({"soda": 2})  # the host was quicker
	guest.move_container_item("fridge_test", "soda", 2, true)
	eq(guest.inventory.count("soda"), 2, "they seem to get them")
	_pass()
	eq(guest.inventory.count("soda"), 0, "but the host had taken them already")
	eq(guest.loot.inventory("fridge_test").count("soda"), 0, "and the fridge is empty")
	_same_bag("both agree again")


func test_eating_wearing_and_keys() -> void:
	_start()
	host.players[kid].stats.food = 40.0
	_give({"canned_food": 2, "bandage": 1})
	eq(guest.inventory.count("canned_food"), 2, "what the host's rules give them turns up in their pockets")
	guest.eat_best()
	eq(guest.inventory.count("canned_food"), 1, "a tin goes at once")
	_pass()
	eq(host.players[kid].inventory.count("canned_food"), 1, "and on the host")
	check(host.players[kid].stats.food > 40.0 and guest.player.food > 40.0, "and it fed them")
	var axe: Dictionary = host.players[kid].gear.make("axe", "civilian", "white")
	host.players[kid].gear.pieces.append(axe)
	_pass()
	check(not guest.gear.find(axe["uid"]).is_empty(), "an axe in their pockets")
	guest.equip_gear(axe["uid"])
	_pass()
	eq(host.players[kid].gear.equipped["weapon"]["base"], "axe", "is in their hands on the host too")
	guest.assign_hotbar_item(4, "bandage")
	guest.assign_build_piece(2, "wall")
	_pass()
	_same_bag("number keys and all")
	eq(guest.players[0].held, "pipe", "and they see the host hold a pipe")


func test_building_and_taking_down() -> void:
	_start()
	_give({"plank": 60, "nails": 60, "scrap_metal": 60, "metal_plate": 30})
	var cell := Vector2i(1, 1)
	eq(guest.place_piece("foundation", cell, N, Vector3(4, 0, 4)), "", "a foundation")
	eq(guest.place_piece("wall", cell, N, Vector3(4, 0, 4)), "", "and a wall on it")
	var wall := guest.build.key_for("wall", cell, N)
	check(guest.build.pieces.has(wall), "stand at once in the joiner's copy")
	check(not host.build.pieces.has(wall), "and not yet on the host")
	_pass()
	check(host.build.pieces.has(wall), "then there too")
	_same_bag("paid from the joiner's pockets")
	guest.take_down(wall)
	_pass()
	check(not host.build.pieces.has(wall) and not guest.build.pieces.has(wall), "taken down in both")
	_same_bag("the materials are back")
	# the host built there first
	host.players[0].inventory.give_all({"plank": 60, "nails": 60, "scrap_metal": 60})
	eq(host.place_piece("door", cell, N, Vector3(4, 0, 4)), "", "the host puts a door in the same place")
	eq(guest.place_piece("wall", cell, N, Vector3(4, 0, 4)), "", "just before the joiner's wall")
	_pass()
	eq(host.build.pieces[wall]["id"], "door", "the host keeps the door")
	eq(guest.build.pieces[wall]["id"], "door", "and the joiner sees the door, not a wall that isn't there")
	_same_bag("and has their planks back")
	guest.toggle_door(wall, Vector3(4, 0, 4))
	check(guest.build.pieces[wall].get("open", false), "a door opens at once")
	_pass()
	check(host.build.pieces[wall].get("open", false), "for both")


func test_a_whole_upper_floor_goes_up_and_comes_down_for_both() -> void:
	_start()
	_give({"plank": 200, "nails": 200, "metal_plate": 30})
	var up := BuildGrid.UPSTAIRS
	var at := Vector3(4, 0, 4)
	guest.place_piece("foundation", Vector2i(1, 1), N, at)
	guest.place_piece("wall", Vector2i(1, 1), N, at)
	var cells := [Vector2i(1, 2) + up, Vector2i(1, 1) + up]  # the far one first: it hangs on the other
	eq(guest.place_pieces("foundation", cells, 0, at)["built"].size(), 2, "both squares go up at once here")
	eq(guest.place_piece("ramp", Vector2i(3, 6), N, at), "", "and a ramp")
	_pass()
	check(host.build.has_floor(cells[0]) and host.build.has_floor(cells[1]), "then on the host")
	eq(host.build.can_place("bed", Vector2i(3, 5), N, _rich_bag()), "The ramp is in the way", "the ramp too, both squares")
	_same_bag("paid once")
	guest.place_piece("foundation", Vector2i(2, 1), N, at)
	guest.place_piece("belt_lift", Vector2i(2, 1), N, at)
	_pass()
	host.factory.belts[Vector2i(2, 1)].down = true
	host.factory.belts[Vector2i(2, 1)].accept("nails")
	_refresh()
	check(guest.factory.belts[Vector2i(2, 1)].down, "a lift going down there goes down here")
	eq(guest.place_piece("belt_slope", Vector2i(5, 1), N, at), "", "a sloped belt")
	check(guest.factory.belts[Vector2i(5, 1)].slope, "is one here at once")
	_pass()
	var slope: Factory.Belt = host.factory.belts[Vector2i(5, 1)]
	eq(slope.top, Vector2i(5, 0) + up, "and on the host")
	slope.down = true
	slope.accept("nails")
	_refresh()
	check(guest.factory.belts[Vector2i(5, 1)].down and guest.factory.belts[Vector2i(5, 1)].items.size() == 1, "what rides it down there rides it down here")
	var keys := cells.map(func(c: Vector2i) -> String: return "f:%d:%d" % [c.x, c.y])
	eq(guest.take_down_all(keys)["taken"], 2, "both down at once here")
	_pass()
	check(not host.build.has_floor(cells[0]) and not host.build.has_floor(cells[1]), "and there")
	_same_bag("the planks are back")
	# the wall under a floor goes on the host: the floor falls on both
	guest.place_pieces("foundation", cells, 0, at)
	_pass()
	host.build.destroy(host.build.key_for("wall", Vector2i(1, 1), N))
	_pass()
	check(not guest.build.has_floor(cells[0]) and not guest.build.has_floor(cells[1]), "a floor that falls there falls here")


func _rich_bag() -> Inventory:
	var inv := Inventory.new()
	inv.give_all({"plank": 999, "nails": 999, "metal_plate": 999})
	return inv


func test_a_wall_that_could_not_be_built_goes_again() -> void:
	_start()
	_give({"plank": 10, "nails": 10, "scrap_metal": 10})
	host.players[kid].inventory.take_all({"plank": 10})  # gone on the host before the joiner's PC hears of it
	eq(guest.place_piece("foundation", Vector2i(2, 2), N, Vector3(4, 0, 4)), "", "it goes up here")
	_pass()
	check(not guest.build.pieces.has(guest.build.key_for("foundation", Vector2i(2, 2), N)), "and comes down: the host couldn't")
	check(guest.players[kid].messages.any(func(m: Dictionary) -> bool: return "aterial" in str(m["text"])), "and says why")
	_same_bag("both agree")


func test_fighting() -> void:
	_start()
	var z: ZombieBrain = host.horde.spawn("shambler", Vector3(4, 0, 2))
	_pass()
	check(guest.horde.zombies.has(z.id), "a zombie in front of them")
	var hp := z.hp
	check(guest.swing(), "a swing")
	guest.hit_zombie(z.id, "torso")
	check(guest.horde.zombies[z.id].hp < hp, "hurts it at once")
	var mine: float = guest.horde.zombies[z.id].hp
	_refresh()
	near(guest.horde.zombies[z.id].hp, mine, "older news of it doesn't heal it", 0.01)
	_pass()
	near(z.hp, mine, "and on the host as much", 0.01)
	eq(guest.players[0].acts, 0, "the host has done nothing to see")
	eq(host.players[kid].act, "swing", "but the joiner's swing shows")
	for i in 30:
		if z.is_dead():
			break
		guest.player.swing_cooldown = 0.0
		guest.player.stamina = 100.0
		host.players[kid].stats.stamina = 100.0
		guest.swing()
		guest.hit_zombie(z.id, "head")
		_pass(1)
	check(z.is_dead(), "it dies on the host")
	_pass(4)
	check(guest.horde.zombies[z.id].is_dead(), "and stays down here")
	check(guest.loot.containers.has(SimWorld.CORPSE + str(z.id)), "with pockets to search")
	_same_bag("the weapon has worn as much in both")


## This sim-only suite has no ZombieView. Use a target plane at the test zombie.
func _body_at(a: Vector3, b: Vector3, id: int, depth: float) -> Dictionary:
	if a.z <= depth or b.z > depth:
		return {}
	return {"zombie": id, "zone": "torso", "pos": a.lerp(b, (depth - a.z) / (b.z - a.z))}


func test_shooting_and_reloading() -> void:
	_start()
	var s: PlayerSlot = host.players[kid]
	var gun: Dictionary = s.gear.make("pistol", "civilian", "white")
	s.gear.pieces.append(gun)
	s.gear.equip(gun["uid"])
	s.inventory.give_all({"ammo_standard": 30})
	_pass()
	guest.draw_weapon("sidearm")
	check(guest.guns.in_hand(), "a pistol in hand")
	guest.reload()
	for i in 80:
		_pass(1)
	check(int(guest.guns.gun()["loaded"]) > 0, "it loads on the joiner's own clock")
	_same_bag("and on the host's")
	var z: ZombieBrain = host.horde.spawn("shambler", Vector3(4, 0, -8))
	host.flight.actors = _body_at.bind(z.id, z.pos.z)
	_pass()
	var loaded := int(guest.guns.gun()["loaded"])
	for i in 3:
		eq(guest.fire_round(guest.player_pos + Vector3.UP * 1.5, Vector3.FORWARD, gun.uid, true, i), "", "shot %d" % (i + 1))
		_pass(10)
	eq(int(s.guns.gun()["loaded"]), loaded - 3, "three rounds gone on the host")
	_same_bag("and here")
	check(z.hp < float(z.stats["hp"]), "and it hurt")
	eq(guest.noise.recent.filter(func(e: Dictionary) -> bool: return str(e["kind"]).begins_with("gunshot")).size(), 3,
			"the joiner hears each shot once")


func test_joiner_sks_uses_one_host_round_per_press() -> void:
	_start()
	var s: PlayerSlot = host.players[kid]
	var gun := s.gear.make("sks", "civilian", "white")
	s.gear.pieces.append(gun)
	s.gear.equip(gun.uid)
	gun.loaded = 10
	_pass()
	guest.draw_weapon("primary")
	_pass(16)
	var origin := guest.player_pos + Vector3.UP * 1.5
	eq(guest.fire_round(origin, Vector3.FORWARD, gun.uid, false, 1), "", "first press")
	check(guest.fire_round(origin, Vector3.FORWARD, gun.uid, false, 2) != "", "too early")
	_pass(8)
	eq(guest.fire_round(origin, Vector3.FORWARD, gun.uid, false, 3), "", "next press")
	_pass(8)
	eq(s.guns.gun().base, "sks", "host recognises the joiner's SKS")
	eq(s.guns.gun().loaded, 8, "two host rounds used")
	_same_bag("SKS and remaining rounds agree")


func test_a_bolt_is_credited_to_who_shot_it() -> void:
	_start()
	var s: PlayerSlot = host.players[kid]
	var bow: Dictionary = s.gear.make("crossbow", "civilian", "white")
	bow.loaded = 1
	s.gear.pieces.append(bow)
	s.gear.equip(bow["uid"])
	s.guns.hands = "primary"
	var z: ZombieBrain = host.horde.spawn("shambler", Vector3(4, 0, -4))
	host.flight.actors = _body_at.bind(z.id, z.pos.z)
	_pass()
	var mine: Dictionary = host.players[0].skills.xp.duplicate()
	var theirs := float(s.skills.xp.get("firearms", 0.0))
	eq(guest.fire_round(guest.player_pos + Vector3.UP * 1.5, Vector3.FORWARD, bow.uid, false, 1), "", "bolt fired")
	_pass(1)
	eq(host.active, 0, "the host's rules are the host's own again")
	for i in 20:
		_pass(1)
	check(host.flight.flying.is_empty(), "the bolt has landed")
	check(z.hp < float(z.stats["hp"]), "in the zombie")
	check(float(s.skills.xp.get("firearms", 0.0)) > theirs, "the joiner gets the practice")
	eq(host.players[0].skills.xp, mine, "the host doesn't")


func test_hurt_dead_and_back() -> void:
	_start()
	_give({"plank": 5})
	var z: ZombieBrain = host.horde.spawn("brute", Vector3(4, 0, 3))
	host.as_player(kid, host.zombie_hit_player.bind(z))
	_pass()
	check(guest.player.health < 100.0, "a zombie on the host hurts the joiner")
	near(host.players[0].stats.health, 100.0, "not the host", 0.01)
	check(guest.player.knockback != Vector3.ZERO, "and throws them back on their own screen")
	eq(host.players[kid].stats.knockback, Vector3.ZERO, "once")
	host.horde.zombies.clear()
	var back := []
	guest.player.respawned.connect(func() -> void: back.append(guest.player_pos))
	host.players[kid].spawn_point = Vector3(20, 0, 20)
	host.players[kid].stats.damage(999.0, "shambler")
	_pass(12)
	check(guest.player.dead, "they die on both")
	eq(guest.inventory.count("plank"), 0, "their pockets are empty")
	eq(guest.bags.size(), 1, "one bag where they fell")
	eq(guest.bags.size(), host.bags.size(), "the same one the host has")
	for i in 80:
		_pass(1)
	check(not guest.player.dead and not host.players[kid].stats.dead, "and come back")
	eq(back, [Vector3(20, 0, 20)], "at their own bed")
	eq(guest.take_bag(int(guest.bags[0]["id"])).get("plank", 0), 5, "the bag gives the planks back")
	_pass()
	eq(host.bags.size(), 0, "and is gone")
	_same_bag("both agree")


func _press_stock(panel: FactoryScreen, control: String) -> void:
	var button := panel.find_child(control, true, false) as Button
	check(button != null and not button.disabled, "the joiner can press " + control)
	if button != null and not button.disabled:
		button.pressed.emit()


func test_guest_uses_the_factory_panel() -> void:
	await tree.process_frame
	_start()
	var supply := {"plank": 200, "nails": 200, "scrap_metal": 200, "metal_plate": 100, "wire": 40, "bolt": 30}
	var scope: Dictionary = host.players[kid].gear.make("scope", "civilian", "white")
	host.players[kid].gear.pieces.append(scope)
	_give(supply)
	var gun := Vector2i(1, 1)
	var mill := Vector2i(2, 1)
	var bin := Vector2i(1, 2)
	var fixtures := {gun: "nail_turret", mill: "smelter", bin: "hopper"}
	for cell: Vector2i in fixtures:
		eq(guest.place_piece("foundation", cell, N, guest.player_pos), "", "factory floor")
		eq(guest.place_piece(fixtures[cell], cell, N, guest.player_pos), "", "placed " + str(fixtures[cell]))
	_pass(0)
	var panel := FactoryScreen.new()
	tree.root.add_child(panel)
	var net := NetSession.start(tree.root)
	net.role = "joiner"
	var key := guest.build.key_for("nail_turret", gun)
	var start := guest.inventory.count("nails")
	panel.open(guest, key)
	check(panel.is_open(), "E on a turret opens the joiner's panel")
	if panel.is_open():
		_press_stock(panel, "Ammo_nails_Load_5")
		_pass(0)
		eq(host.factory.turrets[gun].ammo, 5, "the host confirms the actual button press")
		eq(host.players[kid].inventory.count("nails"), start - 5, "paid by the joiner")
		_press_stock(panel, "Ammo_nails_Take_1")
		_pass(0)
		eq(host.factory.turrets[gun].ammo, 4, "one comes back")
		_press_stock(panel, "Slot_sight")
		_pass(0)
		eq(host.factory.turrets[gun].parts.get("sight", {}).get("uid"), scope.uid, "the exact part")
		_press_stock(panel, "Slot_sight")
		_pass(0)
		check(host.factory.turrets[gun].parts.is_empty(), "removed on both machines")
		_same_bag("after detaching")
		# The host fits a part while the joiner still sees Fit. Do not interpret that click as Remove.
		var other := host.gear.make("scope", "civilian", "white", {}, 0.65)
		host.gear.pieces.append(other)
		_press_stock(panel, "Slot_sight")
		FactoryAccess.new(host, key).toggle_attachment("sight")
		_pass(0)
		eq(host.factory.turrets[gun].parts.get("sight", {}), other, "host's fitted sight stays in place")
		_same_bag("stale Fit did not steal a part")
		check(not guest.gear.find(scope.uid).is_empty(), "the original scope stays in the guest's pockets")
		panel.refresh()
		_press_stock(panel, "Slot_sight")
		_pass(0)
		_same_bag("intentional removal of a shared attachment")
		var sights := {}
		for piece: Dictionary in guest.gear.pieces:
			if piece.base == "scope":
				sights[piece.uid] = true
		eq(sights.size(), 2, "the two scopes are individually selectable even when their original IDs collided")
		panel.close()
		panel.open(guest, guest.build.key_for("smelter", mill))
		_press_stock(panel, "Input_scrap_metal_Load_5")
		_pass(0)
		eq(host.factory.machines[mill].input.get("scrap_metal"), 5, "loaded the idle machine")
		_press_stock(panel, "Input_scrap_metal_Take_1")
		_pass(0)
		eq(host.factory.machines[mill].input.get("scrap_metal"), 4, "recovered one input")
		host.factory.machines[mill].output["metal_plate"] = 1
		_refresh()
		panel.refresh()
		_press_stock(panel, "Output_metal_plate_Take_1")
		_pass(0)
		check(host.factory.machines[mill].output.is_empty(), "retrieved the product")
		panel.close()
		panel.open(guest, guest.build.key_for("hopper", bin))
		_press_stock(panel, "Stock_bolt_Load_5")
		_pass(0)
		eq(host.factory.bins[bin].count, 5, "the host received hopper stock")
		_press_stock(panel, "Stock_bolt_Take_1")
		_pass(0)
		eq(host.factory.bins[bin].count, 4, "recovered one bolt")
		panel.close()
		_same_bag("after operating three panels")
		var down := guest.take_down(key)
		_pass(0)
		eq(down.get("held"), {"nails": 4}, "receipt reports loose ammunition separately")
		check(not host.factory.turrets.has(gun), "removed exactly once on host")
		_same_bag("including the refunded contents")
	panel.close()
	panel.free()
	net.close()
	await tree.process_frame


func test_only_one_player_can_take_the_last_nail() -> void:
	await tree.process_frame
	_start()
	_give({"plank": 200, "nails": 200, "scrap_metal": 200, "metal_plate": 100, "wire": 40})
	var cell := Vector2i(1, 1)
	var key := guest.build.key_for("nail_turret", cell)
	guest.place_piece("foundation", cell, N, guest.player_pos)
	eq(guest.place_piece("nail_turret", cell, N, guest.player_pos), "", "placed turret")
	_pass(0)
	host.factory.turrets[cell].ammo = 1
	_refresh(2.0)
	var panel := FactoryScreen.new()
	tree.root.add_child(panel)
	panel.open(guest, key)
	var mine := guest.inventory.count("nails")
	var theirs := host.inventory.count("nails")
	_press_stock(panel, "Ammo_nails_Take_1")
	eq(guest.inventory.count("nails"), mine + 1, "instant feedback before confirmation")
	eq(FactoryAccess.new(host, key).move("Ammo", "nails", false, 1), 1, "host got there first")
	_pass(0)
	eq(guest.inventory.count("nails"), mine, "host corrected the guest prediction")
	eq(host.inventory.count("nails"), theirs + 1, "exactly one additional nail")
	eq(guest.factory.turrets[cell].ammo, 0, "empty on both screens")
	panel.refresh()
	check(not panel._feedback.text.contains("Returned"), "the panel must not promise a nail that the host denied")
	_same_bag("after a lost race")
	panel.close()
	panel.free()


func test_workbench_repairs_and_crafts_once_as_the_joiner() -> void:
	await tree.process_frame
	_start()
	var scout: PlayerSlot = host.players[kid]
	var rifle := scout.gear.make("hunting_rifle", "civilian", "white", {}, 0.32)
	rifle.loaded = 2
	rifle.parts.sight = scout.gear.make("scope", "civilian", "white")
	scout.gear.pieces.append(rifle)
	scout.gear.equip(rifle.uid)
	scout.guns.hands = "primary"
	_give({"plank": 40, "nails": 100, "scrap_metal": 100, "metal_plate": 60})
	var cell := Vector2i(2, 2)
	eq(guest.place_piece("foundation", cell, N, guest.player_pos), "", "laid bench floor")
	eq(guest.place_piece("workbench", cell, N, guest.player_pos), "", "placed guest bench")
	_pass()
	var mine := NetSync.bag_dict(host.players[0]).duplicate(true)
	var scrap := scout.inventory.count("scrap_metal")
	var nails := scout.inventory.count("nails")
	var plates := scout.inventory.count("metal_plate")
	var bench := WorkbenchScreen.new()
	tree.root.add_child(bench)
	bench.setup(guest)
	bench.open(guest.build.key_for("workbench", cell))
	bench.button("Make_bench_repair_kit").pressed.emit()
	eq(_wire.size(), 1, "one craft request")
	_pass()
	eq(scout.inventory.count("scrap_metal"), scrap - 3, "kit scrap charged once")
	eq(scout.inventory.count("nails"), nails - 6, "kit nails charged once")
	eq(scout.inventory.count("repair_kit"), 1, "one new kit on host")
	bench.button("Repair_%d" % rifle.uid).pressed.emit()
	_pass()
	eq(scout.inventory.count("repair_kit"), 0, "kit consumed once")
	near(scout.gear.gun().condition, 1.0, "repair reached the host")
	eq(guest.gear.gun().uid, rifle.uid, "equipped rifle kept its identity")
	eq(guest.gear.gun().loaded, 2, "magazine unchanged")
	eq(guest.gear.gun().parts.sight.uid, rifle.parts.sight.uid, "same fitted scope")
	eq(guest.guns.hands, "primary", "same active slot")
	check(bench.button("Make_bench_hunting_rifle").disabled, "perk-gated on guest")
	bench.craft("bench_hunting_rifle")
	_pass()
	eq(scout.inventory.count("metal_plate"), plates, "host also enforces Gunsmith")
	bench.button("Make_bench_pistol").pressed.emit()
	_pass()
	eq(scout.inventory.count("metal_plate"), plates - 6, "sidearm plates charged once")
	eq(scout.inventory.count("scrap_metal"), scrap - 7, "sidearm and kit scrap")
	eq(scout.gear.pieces.filter(func(p: Dictionary) -> bool: return p.base == "pistol").size(), 1, "one new pistol")
	_same_bag("both copies agree after crafting and repairing")
	eq(NetSync.bag_dict(host.players[0]), mine, "no cost to other player")
	bench.close()
	bench.free()


func test_guest_can_remove_only_the_turret_upstairs() -> void:
	_start()
	_give({"plank": 300, "nails": 400, "scrap_metal": 200, "metal_plate": 130})
	var low := Vector2i(1, 1)
	var high := BuildGrid.on_level(low, 1)
	for cell: Vector2i in [low, high]:
		eq(guest.place_piece("foundation", cell, N, guest.player_pos), "", "floor")
		if cell == low:
			eq(guest.place_piece("wall", low, N, guest.player_pos), "", "support")
		eq(guest.place_piece("nail_turret", cell, N, guest.player_pos), "", "stacked turret")
	_pass(0)
	for cell: Vector2i in [low, high]:
		var key := guest.build.key_for("nail_turret", cell)
		guest.player_pos = BuildGrid.cell_mid(cell)
		var n := 5 if cell == low else 11
		eq(guest.move_factory_stock(key, "nail_turret", "Ammo", "nails", true, n, false), n, "loaded at this height")
		_pass(0)
	var top := guest.build.key_for("nail_turret", high)
	var down := guest.take_down(top)
	_pass(0)
	eq(down.held, {"nails": 11}, "only upstairs ammunition came back")
	for sim: SimWorld in [host, guest]:
		check(not sim.factory.turrets.has(high), "upper turret removed")
		eq(sim.factory.turrets[low].ammo, 5, "lower turret unaffected")
	_same_bag("loose stock and construction refund reach both peers")


func test_machines_fuel_and_the_hub() -> void:
	_start()
	_give({"plank": 200, "nails": 200, "scrap_metal": 200, "metal_plate": 100, "gas_can": 3, "wire": 40})
	var at := Vector3(4, 0, 4)
	guest.place_piece("foundation", Vector2i(1, 1), N, at)
	eq(guest.place_piece("smelter", Vector2i(1, 1), N, at), "", "a smelter")
	guest.place_piece("foundation", Vector2i(2, 1), N, at)
	eq(guest.place_piece("generator", Vector2i(2, 1), N, at), "", "a generator")
	guest.machine_interact(Vector2i(1, 1), at)
	eq(guest.load_generator(guest.build.key_for("generator", Vector2i(2, 1))), 3, "three cans in it")
	_pass()
	check(int(host.factory.machines[Vector2i(1, 1)].input.get("scrap_metal", 0)) > 0, "the host's smelter is fed")
	check(int(host.power.generators["o:2:1"]["cans"]) >= 2, "and its generator fuelled (it lit the first can)")
	_same_bag("from the joiner's pockets")
	for i in 200:
		host.step()
	_refresh(10.0)
	check(int(guest.factory.machines[Vector2i(1, 1)].output.get("metal_plate", 0)) > 0, "plates come out for the joiner to see")
	guest.machine_interact(Vector2i(1, 1), at)
	_pass()
	_same_bag("and to take")
	host.milestones.done.clear()
	_pass(12)
	guest.place_piece("foundation", Vector2i(1, 3), N, at)
	eq(guest.place_piece("hub", Vector2i(1, 3), N, at), "", "a Hub")
	var id: String = host.milestones.all()[0]
	guest.hub_deliver(id)
	_pass()
	eq(guest.milestones.to_dict(), host.milestones.to_dict(), "what they hand in counts for both")


func test_a_joiner_drives() -> void:
	_start()
	host.players[kid].pos = Vector3(8, 0, 4)
	eq(guest.enter_car("car_0"), "", "into the car")
	_pass()
	eq(host.vehicles.driver_of("car_0"), kid, "the host has them at the wheel")
	eq(guest.vehicles.driving, "car_0", "and so have they")
	guest.car_moved(Vector3(10, 0, -6), 0.4, 9.0)
	_pass()
	eq(host.vehicles.cars["car_0"]["pos"], Vector3(10, 0, -6), "the car goes where they drive it")
	eq(guest.vehicles.cars["car_0"]["pos"], Vector3(10, 0, -6), "and the host's news of it doesn't pull it back")
	eq(host.enter_car("car_0"), "Someone's already in it", "the host can't take it from under them")
	guest.exit_car()
	_pass()
	eq(host.vehicles.driver_of("car_0"), -1, "and out again")
	guest.enter_car("car_0")
	_pass()
	host.as_player(kid, host.leave_game)
	eq(host.vehicles.driver_of("car_0"), -1, "a joiner whose PC goes leaves the car")


func test_words_and_sounds_reach_the_right_ears_once() -> void:
	_start()
	guest.players[kid].messages.clear()
	host.players[0].messages.clear()
	host._to_all = true
	host.add_message("A horde is coming", 5.0)
	host._to_all = false
	host.add_message("Only for the host", 5.0)
	_pass()
	eq(guest.players[kid].messages.map(func(m: Dictionary) -> String: return m["text"]), ["A horde is coming"],
			"what the world says goes to everyone, what's said to the host doesn't")
	eq(host.players[0].messages.size(), 2, "the host has both")
	guest.make_noise(guest.player_pos, "footstep_sprint")
	eq(guest.seq, 0, "a footstep needs no answer")
	_pass()
	_pass()
	var steps := func(w: SimWorld) -> int:
		return w.noise.recent.filter(func(e: Dictionary) -> bool: return e["kind"] == "footstep_sprint").size()
	eq(steps.call(host), 1, "the host's zombies hear a joiner's step")
	eq(steps.call(guest), 1, "and the joiner hears it once")
	host.make_noise(host.player_pos, "footstep_sprint")
	_pass()
	eq(steps.call(guest), 2, "and the host's as well")


func test_gathering_by_hand() -> void:
	_start()
	var node: Dictionary = host.resource_nodes[0]
	var at: Vector3 = node["prop_pos"]
	host.players[kid].pos = Vector3(at.x + 1.0, 0, at.z)
	guest.player_pos = host.players[kid].pos
	var said := guest.gather_start(node["id"])
	check(said.contains("by hand") or said.contains("every"), "E starts gathering: %s" % said)
	_pass()
	eq(host.players[kid].gathering, node["id"], "the host's rules gather as the joiner")
	var item: String = host.hand_gather(node)["item"]
	var had := guest.inventory.count(item)
	for i in int(host.gather_seconds(node) * 20.0) + 10:
		_pass(1)
	check(guest.inventory.count(item) > had, "and the joiner's pockets fill")


func test_a_climb_and_a_night_in_bed() -> void:
	_start()
	var window := host.build.key_for("window", Vector2i(1, 1), N)
	host.build.restore(window, {"id": "window", "cell": Vector2i(1, 1), "side": N, "hp": 40, "town": true})
	_pass()
	check(guest.build.pieces.has(window), "a town window")
	host.build.damage(window, 9999)
	_pass()
	check(guest.build.is_broken(window), "glass broken on the host is broken here")
	var center := guest.build.piece_center(window)
	guest.player_pos = Vector3(center.x, 0, center.z + 0.9)
	guest.player_facing = Vector3(0, 0, -1)
	eq(guest.start_vault(window), "", "the joiner climbs through")
	check(not guest.player_vault.is_empty(), "at once on their own screen")
	_pass(1)
	check(not host.players[kid].vault.is_empty(), "and on the host")
	for i in 60:
		_pass(1)
	check(guest.player_vault.is_empty() and host.players[kid].vault.is_empty(), "and lands on both")
	check(host.players[kid].stats.bleeding and guest.player.bleeding, "cut by the glass")
	guest.player.bleeding = false
	host.players[kid].stats.bleeding = false
	host.players[kid].stats.energy = 10.0
	host.players[kid].stats.asleep = true
	_pass()
	check(guest.player.asleep, "asleep on the host is asleep here")
	check(not host.all_asleep(), "time doesn't fly while the other is up")
	guest.wake_up()
	_pass()
	check(not host.players[kid].stats.asleep and not guest.player.asleep, "any key wakes them on both")


func test_a_pipe_bomb_hurts_its_thrower_only() -> void:
	_start()
	host.players[0].pos = Vector3(5, 0, 4)
	_give({"pipe_bomb": 1})
	guest.ready_throwable("pipe_bomb")
	eq(guest.ready_throw, "pipe_bomb", "a pipe bomb in hand")
	guest.throw_ready_item(Vector3(4, 1.4, 4), Vector3(0, 0.5, -1))
	eq(guest.inventory.count("pipe_bomb"), 0, "thrown")
	_pass()
	eq(host.thrown.size(), 1, "it flies on the host")
	for i in 120:
		_pass(1)
		if host.thrown.is_empty():
			break
	check(host.players[kid].stats.health < 100.0, "too close: it hurt who threw it")
	near(host.players[0].stats.health, 100.0, "and not the other player", 0.01)
	check(guest.projectile_events.any(func(e: Dictionary) -> bool: return e["type"] == "explosion"), "the joiner sees it go off")


func test_the_railway() -> void:
	_start()
	var E := BuildGrid.Side.EAST
	var stock := Inventory.new()
	stock.give_all({"plank": 200, "scrap_metal": 200, "nails": 200, "metal_plate": 200})
	host.build.place("rail_station", Vector2i(10, 10), E, stock)
	for x in range(11, 15):
		host.build.place("rail", Vector2i(x, 10), E, stock)
	for c: Vector2i in [Vector2i(10, 11), Vector2i(17, 10)]:
		host.build.place("foundation", c, 0, stock)
		host.build.place("storage", c, 0, stock)
	host.storages["o:10:11"].add("scrap_metal", 40)
	_give({"plank": 40, "scrap_metal": 40, "nails": 40, "metal_plate": 40})
	_pass(12)
	eq(guest.place_piece("rail", Vector2i(15, 10), E, Vector3(28, 0, 21)), "", "the joiner lays the last of the track")
	eq(guest.place_piece("rail_station", Vector2i(16, 10), E, Vector3(28, 0, 21)), "", "and the second station")
	_pass(4)
	eq(host.rails.carts.keys(), ["o:10:10"], "the host's world pairs them")
	for i in 8:
		_pass(4)
	eq(guest.rails.carts.keys(), ["o:10:10"], "and the joiner's copy has the cart too")
	eq(guest.rails.stations, host.rails.stations, "and which one loads")
	eq(guest.rails.carts["o:10:10"]["cells"], host.rails.carts["o:10:10"]["cells"], "on the same track")
	var ran := false
	for i in 30:
		_pass(4)
		var there: Dictionary = host.rails.cart_at("o:10:10")
		var here: Dictionary = guest.rails.cart_at("o:10:10")
		near(here["pos"].distance_to(there["pos"]), 0.0, "the cart is in the same place", 0.01)
		ran = ran or (there["moving"] and here["moving"] and guest.rails.noise_sources().size() == 1)
	check(ran, "it ran, and the joiner hears it")
	var line: Dictionary = host.rails.carts["o:10:10"]
	while line["cargo"].is_empty() or line["d"] < 3.0:
		host.rails.tick(SimWorld.TICK)
		if host.storages["o:10:11"].count("scrap_metal") == 0 and line["cargo"].is_empty():
			host.storages["o:10:11"].add("scrap_metal", 40)
	_refresh()
	check(guest.rails.status("o:16:10").contains("on its way with 40 items"), "it reads the same: " + guest.rails.status("o:16:10"))
	eq(guest.swap_rail("o:16:10"), "This station now LOADS the cart", "the joiner turns the line round")
	eq(guest.rails.stations["o:10:10"]["load"], false, "at once in its own copy")
	_pass()
	eq(host.rails.stations["o:16:10"]["load"], true, "and in the host's")
	eq(guest.rails.stations, host.rails.stations, "they agree")
	var had: int = host.players[kid].inventory.count("scrap_metal")
	eq(guest.take_down("o:16:10")["why"], "", "the joiner takes a station down")
	_pass(4)
	_pass(4)
	eq(host.rails.carts.size(), 0, "the cart goes with it")
	eq(host.players[kid].inventory.count("scrap_metal") - had, 40, "and its load is in the joiner's pockets")
	eq(guest.inventory.count("scrap_metal"), host.players[kid].inventory.count("scrap_metal"), "both say so")
	eq(guest.rails.carts.size(), 0, "no cart in the copy either")


func test_power_lines() -> void:
	_start()
	_give({"plank": 60, "scrap_metal": 60, "nails": 60, "metal_plate": 60})
	_pass()
	var at := Vector3(21, 0, 21)
	guest.place_pieces("foundation", [Vector2i(10, 10), Vector2i(14, 10)], N, at)
	eq(guest.place_piece("generator", Vector2i(10, 10), N, at), "", "the joiner builds a generator")
	eq(guest.place_piece("smelter", Vector2i(14, 10), N, at), "", "and a smelter")
	var gen := "o:10:10"
	var smelter := "o:14:10"
	var scrap := guest.inventory.count("scrap_metal")
	eq(guest.connect_power(gen, smelter, at), "", "and joins them")
	check(guest.power.wired(gen, smelter), "at once on their own screen")
	eq(guest.inventory.count("scrap_metal"), scrap - 1, "for a scrap")
	_pass(4)
	_pass(20)
	check(host.power.wired(gen, smelter), "and in the host's world")
	eq(guest.power.wire_list(), host.power.wire_list(), "they agree")
	eq(guest.inventory.count("scrap_metal"), host.players[kid].inventory.count("scrap_metal"), "on what it cost too")
	eq(host.connect_power(gen, smelter, at), "Already joined", "the host can't lay it twice")
	eq(host.place_piece("power_pole", Vector2i(12, 12), N, at), "Not enough materials" if not host.inventory.has_all({"plank": 2, "nails": 2}) else "", "the host's own pole")
	eq(int(guest.disconnect_power(smelter, "", at)["cut"]), 1, "the joiner takes it off again")
	_pass(4)
	_pass(20)
	eq([guest.power.wires.size(), host.power.wires.size()], [0, 0], "gone from both")
	eq(host.players[kid].inventory.count("scrap_metal"), scrap, "the scrap is back")
	guest.connect_power(gen, smelter, at)
	_pass(4)
	_pass(20)
	host.build.destroy(smelter)
	_pass(4)
	_pass(20)
	eq([guest.power.wires.size(), host.power.wires.size()], [0, 0], "a wrecked machine's line goes on both")


func test_a_bad_word_from_the_wire_does_nothing() -> void:
	_start()
	var before := NetSync.snapshot(host)
	sync.run_action(kid, {"do": "queue_free", "args": [], "n": 1})
	sync.run_action(kid, {"do": "give_debug_kit", "args": [], "n": 2})
	sync.run_action(kid, {"do": "use_item", "args": [], "n": 3})
	sync.run_action(0, {"do": "eat_best", "args": [], "n": 4})
	sync.run_action(9, {"do": "eat_best", "args": [], "n": 5})
	eq(NetSync.snapshot(host), before, "only a joiner's own real actions run")
