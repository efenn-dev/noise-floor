class_name Interactor
extends Node3D
## E inspects machines, turrets and bins without moving stock. Belts still have quick pickup.
## Cars: E at the back searches the trunk, E anywhere else gets in (main does the switch when
## entered_car fires), G siphons, R pours in gas cans, T repairs.

signal entered_car(id: String)
signal opened_factory(key: String)
signal opened_workbench(key: String)  # M14: E on a workbench (main opens the screen)
signal opened_hub(key: String)  # F2: E on the Hub (main opens the milestones screen)
signal opened_project(id: String)  # M17a: E on the water tower (main opens the project screen)
signal opened_sensor(key: String)  # M15: E on a motion or noise sensor (main opens the sensor screen)
signal opened_container(id: String)  # V18: searched world loot opens in the inventory screen
signal started_wire(key: String)  # E on a power pole: a power line from it (main picks the tool)
signal opened_storage(key: String)  # V18: a built crate opens without a search

const REACH := 4.0

var sim: SimWorld
var camera: Camera3D
var builder: BuildController
var exclude: Array[RID] = []

var target_cell := Vector2i.ZERO
var has_target := false
var target_node := ""  # F1: the resource node being looked at ("" if none)
var target_bag := -1  # id of the death bag being looked at, -1 if none
var target_container := ""  # id of the loot container being looked at, "" if none
var target_key := ""  # piece key of the machine/belt/bed/crate being looked at
var target_car := ""  # id of the car being looked at, "" if none
var target_project := ""  # M17a: id of the project (the water tower) being looked at, "" if none
var target_tree: Array = []  # P11: the tree you look at: [id, kind, foot]
var target_trunk := false  # looking at the car's back (or it's a wreck): E searches instead of getting in
var last_message := ""


func setup(p_sim: SimWorld, p_camera: Camera3D, p_builder: BuildController, p_exclude: Array[RID]) -> void:
	sim = p_sim
	camera = p_camera
	builder = p_builder
	exclude = p_exclude


func _physics_process(_delta: float) -> void:
	update_target()


func _unhandled_input(event: InputEvent) -> void:
	if not InputSetup.captured() or not sim.player_vault.is_empty():
		return
	if event.is_action_pressed("interact"):
		var was_driving := sim.vehicles.driving
		var was_asleep := sim.player.asleep
		interact()
		if (was_driving == "" and sim.vehicles.driving != "") or (not was_asleep and sim.player.asleep):
			# S3: this same E press would reach main.gd next (parents get _unhandled_input after their
			# children), where "E while driving" means get out: you got in and straight back out again.
			# V24: and "any key while asleep" means wake up: E on a bed slept and woke you in one press.
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("upgrade"):
		upgrade()
	elif event.is_action_pressed("siphon"):
		siphon()
	elif event.is_action_pressed("repair"):
		repair()
	elif event.is_action_pressed("refuel"):
		refuel()


## T on anything you built: repair it (pays part of its cost from pockets and nearby crates).
func repair() -> String:
	update_target()
	if target_car != "":
		var car_why := sim.repair_car(target_car)
		last_message = car_why if car_why != "" else "Repaired"
		return last_message
	if target_key == "":
		return ""
	var why := sim.repair(target_key)
	last_message = why if why != "" else "Repaired"
	return last_message


## G on a car: siphon its gas.
func siphon() -> String:
	update_target()
	if target_car == "":
		return ""
	last_message = sim.siphon(target_car)
	return last_message


## R on a car: pour the gas cans you carry into its tank. R on a Press: switch nails / repair kits /
## casings (M13). Otherwise, with a gun in your hands: reload (M14).
func refuel() -> String:
	update_target()
	if target_car == "" and has_target and sim.factory.machines.has(target_cell):
		last_message = sim.cycle_recipe(target_cell)
		return last_message
	if target_car == "":
		if sim.guns.in_hand():
			last_message = sim.reload()
			return last_message
		return ""
	last_message = sim.refuel_car(target_car)
	return last_message


## U on a machine: fit a muffler.
func upgrade() -> String:
	update_target()
	if not has_target or not (sim.factory.machines.has(target_cell) or sim.power.generators.has(target_key)):
		return ""
	var reason := sim.fit_muffler(target_cell)
	last_message = "Muffler fitted: 15 quieter, 10% slower" if reason == "" else reason
	return last_message


func update_target() -> void:
	var was := target_cell
	var was_bag := target_bag
	var was_container := target_container
	var was_key := target_key
	var was_car := target_car
	has_target = false
	target_bag = -1
	target_node = ""
	target_container = ""
	target_key = ""
	target_car = ""
	target_trunk = false
	target_tree = []
	target_project = ""
	if builder.active:
		return
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * REACH,
			Layers.WORLD | Layers.BUILT | Layers.BAG | Layers.TRAP, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] != null and hit["collider"].has_meta("bag_id"):
		target_bag = hit["collider"].get_meta("bag_id")
		if target_bag != was_bag:
			last_message = ""
		return
	if not hit.is_empty() and hit["collider"] is CarBody:
		var car := hit["collider"] as CarBody
		target_car = car.id
		var local: Vector3 = car.to_local(hit["position"])  # the body's front is +Z, so the trunk is -Z
		target_trunk = local.z < -car.size.z * 0.2 or sim.vehicles.why_not(car.id) != ""
		if target_trunk:
			target_container = car.id
		if target_car != was_car:
			last_message = ""
		return
	if not hit.is_empty() and hit["collider"] != null and hit["collider"].has_meta("resource_node"):  # F1
		target_node = str(hit["collider"].get_meta("resource_node"))
		return
	if not hit.is_empty() and hit["collider"] != null and hit["collider"].has_meta("project_id"):
		target_project = hit["collider"].get_meta("project_id")
		return
	if not hit.is_empty() and hit["collider"] != null and hit["collider"].has_meta("container_id"):
		target_container = hit["collider"].get_meta("container_id")
		if target_container != was_container:
			last_message = ""
		return
	if not hit.is_empty() and not CountryView.tree_at(hit["collider"], int(hit.get("shape", 0))).is_empty():
		target_tree = CountryView.tree_at(hit["collider"], int(hit.get("shape", 0)))  # P11
		return
	if hit.is_empty() or hit["collider"] == null or not hit["collider"].has_meta("piece_key"):
		return
	var key: String = hit["collider"].get_meta("piece_key")
	if not sim.build.pieces.has(key):
		return
	target_key = key  # any piece: walls, doors and floors can be repaired
	if key != was_key:
		last_message = ""
	if not key.begins_with("o:") or sim.build.kind_of(sim.build.pieces[key]["id"]) == "prop":
		return  # walls, doors, floors and furniture: hp, repair and remove only
	target_cell = sim.build.pieces[key]["cell"]
	has_target = true
	if target_cell != was:
		last_message = ""


func interact() -> String:
	update_target()
	if target_bag != -1:
		var items := sim.take_bag(target_bag)
		last_message = "Took " + _list(items) if not items.is_empty() else ""
		return last_message
	if target_node != "":  # P5: gather by hand
		last_message = sim.gather_start(target_node)
		return last_message
	if target_car != "" and not target_trunk:
		var car_why := sim.enter_car(target_car)
		last_message = car_why
		if car_why == "":
			entered_car.emit(target_car)
		return car_why
	if target_project != "":
		opened_project.emit(target_project)
		return ""
	if target_container != "":
		var why := sim.search(target_container)
		if why == "Already searched":
			opened_container.emit(target_container)
			last_message = ""
			return ""
		last_message = why
		return why
	if target_key != "" and sim.build.is_broken(target_key):
		if sim.build.has_shards(target_key):
			last_message = sim.start_clear_glass(target_key)
			return last_message
		return ""
	if target_key != "" and sim.build.kind_of(sim.build.pieces[target_key]["id"]) == "door":
		if door_blocked(target_key):
			last_message = "Something's in the way of the door"
			return last_message
		last_message = sim.toggle_door(target_key, camera.global_position)  # S3: it swings away from you
		return last_message
	if not has_target:
		return ""
	match sim.build.kind_of(sim.build.pieces[target_key]["id"]):
		"storage":
			sim.stats.note_crate()
			opened_storage.emit(target_key)
			last_message = ""
			return ""
		"bed":
			var why := sim.sleep_in(target_key)
			last_message = why if why != "" else "Sleeping... (any key wakes you)"
			return last_message
		"generator":
			var n := sim.load_generator(target_key)
			var fuel := str(sim.data.buildables[sim.build.pieces[target_key]["id"]]["fuel"])
			if n > 0:
				last_message = "Loaded %d %s" % [n, "gas can%s" % ("s" if n > 1 else "") if fuel == "gas_can" else sim.data.item_name(fuel).to_lower()]
			elif int(sim.power.generators[target_key]["cans"]) >= sim.power.room_for(target_key):
				last_message = "It's full"
			else:
				last_message = "No gas cans (G on a car siphons some)" if fuel == "gas_can" else "No %s: %s" % [
						sim.data.item_name(fuel).to_lower(), sim.data.items[fuel].get("where", "")]
			return last_message
		"stove":
			last_message = sim.stove_interact(target_key)  # M16
			return last_message
		"pole":
			started_wire.emit(target_key)
			return ""
		"solar", "heater":
			return ""
		"workbench":
			opened_workbench.emit(target_key)
			return ""
		"hub":  # F2
			opened_hub.emit(target_key)
			return ""
		"radio_mast":  # F2: the rescue broadcast
			last_message = sim.start_broadcast(target_key)
			return last_message
		# M15: automated defense
		"turret", "machine", "hopper", "repair_station":
			last_message = ""
			opened_factory.emit(target_key)
			return ""
		"sensor":
			opened_sensor.emit(target_key)
			return ""
		"floodlight":
			last_message = sim.toggle_floodlight(target_key)
			return last_message
		"noisemaker":
			last_message = sim.fire_noisemaker(target_key)
			return last_message
		"cart_stop":  # F5
			last_message = sim.make_cart_home(target_key)
			return last_message
		"rail_station":
			last_message = sim.swap_rail(target_key)
			return last_message
		"bear_trap":
			last_message = sim.reset_trap(target_key)
			return last_message
	# Loose belt cargo still goes directly into the player's pockets.
	var moved: Dictionary = sim.machine_interact(target_cell, sim.build.piece_center(target_key))
	var parts := PackedStringArray()
	if not moved["took"].is_empty():
		parts.append("Took " + _list(moved["took"]))
	if not moved["fed"].is_empty():
		parts.append("Loaded " + _list(moved["fed"]))
	last_message = " · ".join(parts) if not parts.is_empty() else "Nothing to take or load"
	return last_message


## S3: true if the door at `key`, moved to where E would put it (shut, or swung open away from you), would
## land on you or a zombie. A door shut on someone standing in the doorway would wedge them in the panel.
func door_blocked(key: String) -> bool:
	var piece: Dictionary = sim.build.pieces[key]
	var was_open: bool = piece.get("open", false)
	var was_swing: int = piece.get("swing", 1)
	piece["open"] = not was_open
	if piece["open"]:
		piece["swing"] = sim.build.swing_away_from(key, camera.global_position)
	var pose := sim.build.door_pose(key)
	piece["open"] = was_open
	piece["swing"] = was_swing
	var box := BoxShape3D.new()
	box.size = Vector3(sim.data.buildables[piece["id"]]["size"]) - Vector3(0.1, 0.1, 0.0)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = box
	params.transform = pose
	params.collision_mask = Layers.WORLD | Layers.ZOMBIE  # the player stands on WORLD, and is not excluded
	return not get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


## F1: what a resource node says when you look at it.
func node_status(id: String) -> String:
	var n := sim.resource_node(id)
	if n.is_empty():
		return ""
	var hand := sim.hand_gather(n)  # P5: gather here by hand, or how far along you are
	var hand_line := ""
	if sim.gathering == id:
		hand_line = "Gathering %s... %d%%   [E] stop" % [sim.data.item_name(hand["item"]).to_lower(),
				roundi(100.0 * sim.gather_progress / sim.gather_seconds(n))]
	elif not hand.is_empty():
		hand_line = "[E] %s by hand: a %s every %.0f s (loud)" % [hand["verb"], sim.data.item_name(hand["item"]).to_lower(),
				sim.gather_seconds(n)]
		if not sim.node_hit(n).is_empty():  # swing at it too: quicker, if you're good
			hand_line = "Hit it for %s%s  ·  [E] by hand" % [sim.data.item_name(hand["item"]).to_lower(),
					"" if n.get("pile", false) else ": the glowing spot counts double"]
	if n.get("pile", false):  # R1b: a forage pile: by hand only, until it's gone
		return "%s (%d left)%s" % [n["name"], int(n["left"]), ("\n" + hand_line) if hand_line != "" else ""]
	var extractor: String = sim.data.buildables[n["extractor"]]["name"]
	var built := sim.factory.machines.get(n["cell"]) as Factory.Machine
	var machine_line := "%s: %s" % [extractor, built.status()] if built != null \
			else "Or build a %s on the painted spot (B, Extractors)" % extractor
	return "%s (%s)\n%s%s" % [n["name"], n["purity"], (hand_line + "\n") if hand_line != "" else "", machine_line]


func status_text() -> String:
	if target_node != "":
		return node_status(target_node)
	if target_bag != -1:
		return "%s\n[E] pick it up" % sim.lying_name(target_bag)  # V34: a dropped thing says what it is
	if target_car != "":
		return _car_status()
	if target_project != "":
		return project_status(target_project)
	if not target_tree.is_empty():
		return tree_status()
	if target_container != "":
		var c: Dictionary = sim.loot.containers.get(target_container, {})
		var name := sim.loot.display_name(target_container)
		if sim.wreck_type(target_container) != "":  # P11: a highway or junkyard wreck
			name += "
" + strip_words(target_container)
		if c.get("searched", false):
			return "%s · searched\n[E] open%s" % [name, ("\n" + last_message) if last_message != "" else ""]
		if sim.loot.active == target_container:
			return "%s · searching %d%%" % [name, roundi(100.0 * sim.loot.progress / sim.loot.search_time())]
		return "%s\n[E] search (stay close; it makes a little noise)%s" % [name, ("\n" + last_message) if last_message != "" else ""]
	if target_key == "" or not sim.build.pieces.has(target_key):
		return ""
	var f := sim.factory
	var lines := PackedStringArray()
	if not has_target:  # a wall, door, barricade or foundation
		var piece: Dictionary = sim.build.pieces[target_key]
		var b: Dictionary = sim.data.buildables[piece["id"]]
		if sim.build.is_broken(target_key):
			lines.append("Broken window · frame blocks walking")
			if sim.window_in_reach(target_key):
				lines.append("Space: climb through")
				if sim.build.has_shards(target_key):
					if not sim.clearing_glass.is_empty() and sim.clearing_glass.get("key", "") == target_key:
						lines.append("Clearing glass %d%%" % roundi(100.0 * sim.clear_glass_fraction()))
					else:
						lines.append("E: clear the glass")
			if last_message != "":
				lines.append(last_message)
			return "\n".join(lines)
		var line := "%s · %d/%d hp" % [b["name"], piece["hp"], b["hp"]]
		if b["kind"] == "door":
			line += " · %s   [E] %s" % ["open" if piece.get("open", false) else "closed", "close" if piece.get("open", false) else "open"]
			if sim.automation.is_locked(target_key):
				line += " · LOCKED by a sensor"
		elif b["kind"] == "fence":
			line += " · %s · stuns zombies that touch it (%d W)" % ["live" if sim.power.is_powered(target_key) else "OFF: no power",
					roundi(b["watts"])]
		elif b["kind"] == "tripwire":
			line += " · rings when a zombie crosses it and sets off sensors within %d m" % int(sim.data.defense["tripwire"]["trigger_radius"])
		lines.append(line)
		_append_repair(lines, piece, b)
		if last_message != "":
			lines.append(last_message)
		return "\n".join(lines)
	var kind := sim.build.kind_of(sim.build.pieces[target_key]["id"]) if sim.build.pieces.has(target_key) else ""
	if kind == "storage":
		var crate: Inventory = sim.storages.get(target_key, Inventory.new())
		var held := {}
		for item: String in crate.items():
			held[item] = crate.count(item)
		lines.append("Storage crate · %s" % _list(held, "empty"))
		lines.append("[E] open · building and machines use crates within %dm" % int(sim.data.survival["storage_range"]))
	elif kind == "turret":
		var t: Factory.Turret = f.turrets[target_cell]
		var tb: Dictionary = sim.data.buildables[t.id]
		var st := sim.defense.turret_stats(t)
		var ammo_name := String(sim.data.item_name(t.ammo_item)).to_lower()
		var unpowered: bool = tb["watts"] > 0.0 and not sim.power.is_powered(target_key)
		lines.append("%s · %d/%d %s · %s · range %d m · loudness %d" % [tb["name"], t.ammo, t.cap, ammo_name,
				"NO POWER (%d W)" % roundi(tb["watts"]) if unpowered else ("shooting" if t.target != -1 and t.ammo > 0
				else ("out of " + ammo_name if t.ammo == 0 else "watching")), roundi(st["range"]), roundi(st["loudness"])])
		var parts := PackedStringArray()
		for slot: String in t.parts:
			parts.append("%s (%d%%)" % [t.parts[slot]["name"], roundi(100.0 * float(t.parts[slot]["condition"]))])
		if not parts.is_empty():
			lines.append("fitted: " + ", ".join(parts))
		lines.append("[E] manage ammo · load or take %s and change attachments" % ammo_name)
	elif kind == "hopper":
		var bin: Factory.Bin = f.bins[target_cell]
		lines.append("Ammo hopper · %s · feeds the turret in front of it" % ("empty" if bin.count == 0
				else "%d/%d %s" % [bin.count, bin.cap, String(sim.data.item_name(bin.item)).to_lower()]))
		lines.append("[E] manage ammo · load or take rounds")
	elif kind == "repair_station":
		var rs: Factory.Bin = f.bins[target_cell]
		var rb: Dictionary = sim.data.buildables["repair_station"]
		lines.append("Repair station · %d/%d wall panels · every %d s fixes the most damaged wall within %d m · %s" % [
				rs.count, rs.cap, int(rb["interval"]), int(rb["range"]),
				"powered" if sim.power.is_powered(target_key) else "NO POWER (%d W)" % roundi(rb["watts"])])
		lines.append("[E] manage panels · load or take wall panels")
	elif kind == "sensor":
		var sen: Dictionary = sim.automation.sensors[target_key]
		var sb: Dictionary = sim.data.buildables[sim.build.pieces[target_key]["id"]]
		lines.append("%s · %d m · action: %s · %s" % [sb["name"], int(sb["range"]), sim.automation.action_name(sen["action"]),
				"TRIGGERED" if sen["on"] else "watching"])
		lines.append("[E] pick its action")
	elif kind == "floodlight":
		var fl: Dictionary = sim.automation.floodlights[target_key]
		lines.append("Floodlight · %s · %s" % ["lit" if fl["lit"] else "dark",
				"on every night" if fl["night"] else "on when a sensor's floodlights action says"])
		lines.append("[E] %s" % ("only when a sensor says" if fl["night"] else "light it every night"))
	elif kind == "noisemaker":
		var nm: Dictionary = sim.automation.noisemakers[target_key]
		lines.append("Noisemaker · loudness %d · %s" % [int(sim.data.buildables["noisemaker"]["loudness"]),
				"BLARING %d s" % ceili(nm["blare"]) if nm["blare"] > 0.0 else ("recharging %d s" % ceili(nm["recharge"])
				if nm["recharge"] > 0.0 else "ready")])
		lines.append("[E] set it off now · a sensor's decoy action sets off every one within %d m" % int(sim.data.defense["actions"]["decoy"]["radius"]))
		var wear := int(sim.data.defense["noisemaker"].get("wear", 0))
		if wear > 0:  # F5: decoys cost something
			var left := ceili(float(sim.build.pieces[target_key]["hp"]) / float(wear))
			lines.append("Each blare shakes it apart a little: %d blare%s left (R repairs it)" % [left, "" if left == 1 else "s"])
	elif kind == "cart_stop":  # F5
		lines.append("Cart stop · " + sim.carts.status(target_key))
		lines.append("[E] make this the home stop" if target_key != sim.carts.home else "Pickups: a cart stop by an outpost's crates")
	elif kind == "rail_station":
		lines.append("Rail station · " + sim.rails.status(target_key))
		lines.append("[E] make it %s instead" % ("unload" if sim.rails.stations.get(target_key, {}).get("load", true) else "load"))
	elif kind == "rail":
		lines.append("Track · " + sim.rails.track_words(target_cell))
	elif kind == "bear_trap":
		var sprung := sim.defense.sprung.has(target_key)
		lines.append("Bear trap · %s" % ("SPRUNG" if sprung else "set: pins the first zombie that steps in"))
		if sprung:
			lines.append("[E] reset it")
	elif kind == "trap":
		lines.append("Spike strip · slows and hurts zombies that cross it · wears out")
	elif kind == "generator":
		var g: Dictionary = sim.power.generators[target_key]
		var net := sim.power.network_of(target_key)
		var gid: String = sim.build.pieces[target_key]["id"]
		var gas: bool = str(sim.data.buildables[gid]["fuel"]) == "gas_can"
		var loud := sim.loudness_of(gid, target_key)
		var boxed := bool(g.get("boxed", false))
		lines.append("%s · %s · %d %s + %ds %s · loudness %d%s" % [sim.data.buildables[gid]["name"],
				"running at %d%%" % roundi(g["load"] * 100.0) if g["running"] else "idle", g["cans"],
				"gas cans" if gas else sim.data.item_name(sim.data.buildables[gid]["fuel"]).to_lower(),
				roundi(g["fuel"]), "in the tank" if gas else "in the fire",
				roundi(loud), _muffle_tag(g["muffled"], boxed)])
		lines.append(_network_line(net) + "   " + _heard_line(target_key, loud))
		lines.append("[E] load %s (or run a belt into it)" % ("gas cans" if gas else sim.data.item_name(sim.data.buildables[gid]["fuel"]).to_lower())
				+ _muffle_hint(g["muffled"], boxed))
	elif kind == "stove":  # M16
		var st: Dictionary = sim.climate.stoves[target_key]
		lines.append("Stove · %s · %d plank%s waiting · heats %d m · loudness %d" % [
				"burning, %.1f h left" % sim.climate.hours_left(target_key) if st["lit"] else "cold",
				st["planks"], "" if st["planks"] == 1 else "s", int(sim.data.seasons["stove"]["radius"]),
				int(sim.data.buildables["stove"]["loudness"])])
		lines.append("[E] load planks (one burns %d game-hours)" % int(sim.data.seasons["stove"]["hours_per_fuel"]))
	elif kind == "heater":  # M16
		var hb: Dictionary = sim.data.buildables["electric_heater"]
		lines.append("Electric heater · %s · heats %d m · silent" % ["on" if sim.climate.heater_on(target_key)
				else "NO POWER (%d W)" % roundi(hb["watts"]), int(sim.data.seasons["heater"]["radius"])])
		lines.append(_network_line(sim.power.network_of(target_key)))
	elif kind == "solar":
		lines.append("Solar panel · silent · %d W now (sunlight only)" % roundi(sim.data.buildables["solar_panel"]["watts_out"] * sim.clock_daylight()))
		lines.append(_network_line(sim.power.network_of(target_key)))
	elif kind == "pole":
		lines.append("%s · %d of %d wires" % [sim.data.buildables[sim.build.pieces[target_key]["id"]]["name"],
				sim.power.wires_on(target_key).size(), sim.power.holds(target_key)])
		lines.append(_network_line(sim.power.network_of(target_key)))
		if sim.power.room_on(target_key):
			lines.append("[E] run a power line from here")
	elif kind == "workbench":
		lines.append("Workbench · repair gear, fit parts and craft weapons or ammo")
		lines.append("[E] use it")
	elif kind == "hub":  # F2
		lines.append("Hub · %d of %d milestones done" % [sim.milestones.done.size(), sim.milestones.all().size()])
		lines.append("[E] milestones: hand in parts to unlock machines (a belt into it hands them in too)")
	elif kind == "radio_mast":  # F2
		var state := {"": "[E] start the rescue broadcast (at dusk; it needs power)", "rescued": "Rescued. The radio is quiet."}
		lines.append("Radio mast")
		lines.append("BROADCASTING · " + sim.broadcast_status() if sim.rescue_state == "broadcasting" else state.get(sim.rescue_state, ""))
	elif kind == "bed":
		lines.append("Bed · energy %d" % roundi(sim.player.energy))
		lines.append("[E] sleep here (you'll respawn here)")
	elif f.machines.has(target_cell):
		var m: Factory.Machine = f.machines[target_cell]
		var m_loud := sim.noise.machine_loudness(m)
		lines.append("%s · makes %s · %s · loudness %d%s" % [sim.data.buildables[m.id]["name"], m.recipe["name"],
				m.status(), roundi(m_loud), _muffle_tag(m.muffled, m.boxed)])
		lines.append("in: %s   out: %s   %s" % [_list(m.input, "empty"), _list(m.output, "empty"), _heard_line(target_key, m_loud)])
		lines.append(sim.machine_port_words(target_cell))  # P4: what feeds its IN and takes from its OUT
		if m.chained > 0.0:  # F6: fed straight from the machine behind it
			lines.append("Fed straight from the machine behind it: %d%% faster" % roundi(Factory.CHAIN_BONUS * 100.0))
		if m.watts > 0.0:
			lines.append("needs %d W · %s" % [roundi(m.watts), _network_line(sim.power.network_of(target_key))])
		var hint := "[E] manage stock · take output or move inputs"
		if sim.data.buildables[m.id]["recipes"].size() > 1:
			hint += "   [R] make something else"
		hint += _muffle_hint(m.muffled, m.boxed)
		lines.append(hint)
	elif f.belts.has(target_cell):
		var link := sim.belt_target(target_cell)  # P4: where its end goes
		lines.append("Belt · %d items · %s%s" % [f.belts[target_cell].items.size(),
				"✓ " if link["ok"] else ("X " if link["bad"] else ""), sim.belt_link_words(link)])
		lines.append("[E] pick up the items")
	var piece2: Dictionary = sim.build.pieces[target_key]
	var b2: Dictionary = sim.data.buildables[piece2["id"]]
	if piece2["hp"] < b2["hp"]:
		lines.append("%d/%d hp" % [piece2["hp"], b2["hp"]])
		_append_repair(lines, piece2, b2)
	if last_message != "":
		lines.append(last_message)
	return "\n".join(lines)


## P3: the keys status_text() offers, short, for the key hint line: "[E] search (stay close...)" -> "E search",
## "[U] fit muffler (...)" -> "U fit muffler", "[E] pick it up" -> "E pick".
const _FILLER := ["it", "the", "a", "an", "here", "now", "from", "your", "something", "building", "every", "when"]
var _keys_re := RegEx.create_from_string("\\[([A-Z]+)\\] ([a-z]+)(?: ([a-z]+))?")


## M17a: the look-at line for a project (the water tower): its phase and what it's waiting for.
func project_status(id: String) -> String:
	var p := sim.projects
	var cfg := p.cfg(id)
	if p.is_done(id):
		return "%s · running\n[E] look" % cfg.get("name", id)
	var ph := p.current(id)
	var line := "%s · phase %d of %d: %s" % [cfg.get("name", id), p.phase(id) + 1, p.phases(id).size(), ph.get("name", "")]
	if p.is_running(id):
		line += " · working %d%%" % floori(100.0 * float(p.state[id]["progress"]))
	elif p.is_working(id):
		line += " · paused %d%%" % floori(100.0 * float(p.state[id]["progress"]))
	elif not p.missing(id).is_empty():
		line += " · needs " + _list(p.missing(id))
	return line + "\n[E] open the project"


func keys() -> PackedStringArray:
	var out := PackedStringArray()
	if target_key != "" and sim.build.is_broken(target_key) and sim.window_in_reach(target_key):
		out.append("Space climb")
		if sim.build.has_shards(target_key):
			out.append("E clear glass")
	for m: RegExMatch in _keys_re.search_all(status_text()):
		var words := m.get_string(2)
		if m.get_string(3) != "" and not m.get_string(3) in _FILLER:
			words += " " + m.get_string(3)
		out.append(m.get_string(1) + " " + words)
	return out


func _append_repair(lines: PackedStringArray, piece: Dictionary, b: Dictionary) -> void:
	if piece["hp"] < b["hp"]:
		lines.append("[T] repair (%s)" % _list(sim.repair_cost(target_key)))


## F5: " (muffled)" / " (muffled, boxed in)" after a loudness.
func _muffle_tag(muffled: bool, boxed: bool) -> String:
	return " (muffled, boxed in)" if boxed else (" (muffled)" if muffled else "")


## F5: what U does next on a machine or generator: fit a muffler, then a sound box over it.
func _muffle_hint(muffled: bool, boxed: bool) -> String:
	if boxed:
		return ""
	var tier: Dictionary = sim.data.noise["sound_box"] if muffled else sim.data.noise["muffler"]
	return "   [U] fit %s (%s)" % ["sound box" if muffled else "muffler", _list(tier["cost"])]


## F5: "heard 120 m at night, 60 m by day": how far zombies hear it through its leakiest side, walls included.
func _heard_line(key: String, loudness: float) -> String:
	var pv := sim.heard_preview(sim.build.piece_center(key), loudness)
	return heard_words(SimWorld.heard_far(pv["night"]), SimWorld.heard_far(pv["day"]))


## F5: the words for a pair of heard distances (shared with the build ghost's line).
static func heard_words(night: float, day: float) -> String:
	if night >= NoiseField.HEARD_MAX - 1.0 and day >= NoiseField.HEARD_MAX - 1.0:
		return "zombies hear it across the map, day and night"
	if night >= NoiseField.HEARD_MAX - 1.0:
		return "zombies hear it across the map at night, %d m by day" % roundi(day)
	return "zombies hear it %d m off at night, %d m by day" % [roundi(night), roundi(day)]


func _network_line(net: Dictionary) -> String:
	if net.is_empty():
		return "not connected to any power"
	if int(net["sources"]) == 0:
		return "NO POWER: run a power line from a generator or a solar panel"
	return "network: %d W made / %d W wanted%s" % [roundi(net["supply"]), roundi(net["demand"]),
			"  BROWNOUT: everything stopped" if net["brownout"] else ""]


func _list(counts: Dictionary, empty: String = "nothing") -> String:
	var parts := PackedStringArray()
	for item: String in counts:
		parts.append("%d %s" % [counts[item], sim.data.item_name(item)])
	return ", ".join(parts) if not parts.is_empty() else empty


## P11: what looking at a tree says.
func tree_status() -> String:
	var tip := "an axe is quickest" if sim.gear.weapon_class() != "axe" else "your axe will make short work of it"
	var lines := PackedStringArray(["Tree", "[LMB] swing at it to chop it down for planks (%s; it's loud)" % tip])
	if last_message != "":
		lines.append(last_message)
	return "
".join(lines)


## P11: what a wreck you look at gives when you swing at it.
func strip_words(id: String) -> String:
	var left := sim.salvage.scrap_left(id, sim.wreck_type(id))
	if left <= 0:
		return "Stripped: nothing left on it"
	return "[LMB] swing at it to strip scrap metal (%d left; loud)" % left


## What looking at a car shows: what it is, its gas and damage, and what the keys do here.
func _car_status() -> String:
	var c: Dictionary = sim.vehicles.cars[target_car]
	var s := sim.vehicles.stats(target_car)
	var head := "%s · gas %.1f / %d cans · damage %d%%" % [s["name"], c["fuel"], int(s["tank"]),
			roundi(100.0 * (1.0 - float(c["hp"]) / float(s["hp"])))]
	if c["wreck"] != "":
		head += " · wreck: " + String(c["wreck"]).to_lower()
	var keys := PackedStringArray()
	var why := sim.vehicles.why_not(target_car)
	if why != "":
		keys.append(why + ".")  # a wreck: say what's wrong, then what you can still do with it
	if target_trunk:
		var trunk: Dictionary = sim.loot.containers.get(target_car, {})
		if sim.loot.active == target_car:
			keys.append("searching the trunk %d%%" % roundi(100.0 * sim.loot.progress / sim.loot.search_time()))
		elif trunk.get("searched", false):
			keys.append("[E] open the trunk")
		else:
			keys.append("[E] search the trunk")
	else:
		keys.append("[E] get in")
		var hint := sim.vehicles.start_hint(target_car, sim.inventory)
		if hint != "":
			keys.append(hint)  # no key: where to look for one
	if float(c["fuel"]) >= 1.0:
		keys.append("[G] siphon gas")
	if sim.inventory.count("gas_can") > 0 and float(c["fuel"]) <= float(s["tank"]) - 1.0:
		keys.append("[R] pour in gas cans")
	if c["wreck"] == "" and float(c["hp"]) < float(s["hp"]):
		keys.append("[T] repair (metal plate + 4 nails)")
	if sim.wreck_type(target_car) != "":
		keys.append(strip_words(target_car))  # P11
	var lines := PackedStringArray([head, "   ".join(keys)])
	if last_message != "":
		lines.append(last_message)
	return "\n".join(lines)
