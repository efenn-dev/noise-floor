class_name GuestWorld
extends SimWorld
## Co-op C (docs/COOP_PLAN.md: the kid can play): the copy of the host's world on a joiner's PC. It never runs the
## shared rules (`paused`; the host does, and NetSync's refreshes lay the result over this copy). What the joiner does
## happens here at once, so the hands, the message and the sound don't wait for the network, and is told to the host
## (`send`), which does it again as that player (NetSync.run_action) and has the last word: every ACTION below is a
## SimWorld method that runs as it always did and then sends its name and arguments. An action another one calls isn't
## sent, the host's run calls it too.
## The host answers with the number of the last action it did (`acked`). Until it has done the newest one, news of
## pockets, crates, containers and the like is from before it, and waits in `held` (else things would flicker back).
## A new SimWorld action the drawing code calls must be added here (test_guest_world.gd checks).

signal host_spoke  # the host's word changed something an open screen may be showing

const ACTIONS := [
		"locator_pulse",
		"use_item", "use_bandage", "eat_best", "drink_best", "equip_gear", "equip_gear_to_slot",
		"equip_item_to_slot", "equip_bag", "unequip_gear", "quick_equip_better", "key_weapon",
		"assign_hotbar_item", "assign_build_piece", "attach_part", "attach_part_to_gun", "detach_part",
		"detach_part_from_gun", "repair_gear", "drop_items", "drop_gear", "place_item", "place_gear", "take_bag",
		"bench_craft", "search", "move_container_item", "move_container_gear", "take_all", "equip_from_container",
		"swap_hands", "draw_weapon", "reload", "player_hit_piece", "player_hit_tree", "player_hit_wreck",
		"player_hit_node", "ready_throwable", "cancel_throwable", "throw_ready_item", "place_piece", "take_down",
		"place_pieces", "take_down_all",
		"seen_piece", "repair", "fit_muffler", "machine_interact", "cycle_recipe", "turret_interact",
		"move_factory_stock", "set_turret_part",
		"stove_interact", "load_generator", "make_cart_home", "swap_rail", "connect_power",
		"disconnect_power", "reset_trap", "toggle_floodlight", "fire_noisemaker",
		"set_sensor_action", "hub_deliver", "project_start", "project_deliver", "start_broadcast", "toggle_door",
		"start_vault", "start_clear_glass", "gather_start", "sleep_in", "wake_up", "make_noise", "spend_perk",
		"reset_perks", "perk_snooze", "note_perk_offered", "enter_car", "hotwire", "honk", "siphon", "refuel_car",
		"repair_car", "toggle_car_lights", "swing", "fire_round", "hit_zombie", "car_hits_zombie",
		"car_moved", "exit_car"]
## Sent often and changing little: no number, so nothing waits for them.
const LIGHT := ["make_noise", "car_moved"]

var send := Callable()  # (Dictionary) -> void: to the host; unset, this copy just plays by itself (tests)
var seq := 0  # the number of my newest action
var last_impact := 0  # ordered, reliable host results
var last_flyby := 0
var acked := 0  # the newest one the host has done
var applying := false  # a refresh is being laid over this copy: what changes isn't my doing
var held: Dictionary = {}  # news waiting for the host to catch up with me (NetSync.settle)
var _depth := 0
var _from: Array = []  # where I stood and looked when the running action began
var _touched: Dictionary = {}  # piece keys the running action changed: the host says what's really there
var _hurt: Array = []  # zombies the running action hurt
var _ahead: Dictionary = {}  # zombie id -> the action that hurt it: older news of it is stale
var _car_told := -1  # the tick my car's place was last sent


func _init(start_hour: float = 8.0, p_data: GameData = null, p_seed: int = 1,
		p_difficulty: String = Difficulty.DEFAULT) -> void:
	super(start_hour, p_data, p_seed, p_difficulty)
	build.piece_added.connect(_touch)
	build.piece_changed.connect(_touch)
	build.piece_removed.connect(_touch)


func _touch(key: String, _removed: Dictionary = {}) -> void:
	if _depth > 0 and not applying:
		_touched[key] = true


func _begin() -> void:
	_depth += 1
	if _depth == 1:
		_touched = {}
		_hurt = []
		_from = [player_pos, player_facing]


func _end(what: String, args: Array, out: Variant = null) -> void:
	_depth -= 1
	if _depth == 0 and not applying:
		_tell(what, args, out)


func _tell(what: String, args: Array, out: Variant = null) -> void:
	if not send.is_valid() or active != local:
		return
	var d := {"do": what, "args": args, "at": _from[0], "face": _from[1], "n": 0}
	if not what in LIGHT:
		seq += 1
		d["n"] = seq
	if not _touched.is_empty():
		d["keys"] = _touched.keys()
	if out is String:
		d["said"] = out
	for id: int in _hurt:
		_ahead[id] = seq
	send.call(d)


## True while what I did to this zombie is newer than what the host last said of it.
func ahead_on(zombie: int) -> bool:
	if not _ahead.has(zombie):
		return false
	if int(_ahead[zombie]) > acked:
		return true
	_ahead.erase(zombie)
	return false


## Each frame, though this copy is `paused`: only what can't wait for the network runs here, on the same ticks as the
## host's: my swing and gun timers, a climb through a window, messages, things in flight, what I can hear.
func update(real_delta: float) -> int:
	_accumulator += real_delta
	var ran := 0
	while _accumulator >= TICK and ran < MAX_TICKS_PER_UPDATE:
		_accumulator -= TICK
		_guest_tick()
		ran += 1
	if ran == MAX_TICKS_PER_UPDATE:
		_accumulator = minf(_accumulator, TICK)
	return ran


func _guest_tick() -> void:
	ticks += 1
	clock.advance(TICK)  # the host's clock comes ten times a second; this only fills in between
	_depth += 1  # nothing here is an action of mine
	player.carry_ratio = carry_ratio()
	player.heal_mult = 1.0 + skills.bonus("heal_rate")
	_tick_window_actions()
	player.swing_cooldown = maxf(0.0, player.swing_cooldown - TICK)
	player.stumble_left = maxf(0.0, player.stumble_left - TICK)
	if player.stumble_left <= 0.0:
		player.stumble_factor = 1.0
	if player.blocking:
		player.block_time += TICK
	guns.tick(TICK, inventory)
	if ticks % TICK_RATE == 1:
		power.tick(0.0, clock.daylight())  # who is on which network and what it makes; burns nothing
	noise.refresh(factory, TICK, power, vehicles)
	noise.continuous.append_array(climate.noise_sources())
	noise.continuous.append_array(projects.noise_sources())
	noise.continuous.append_array(carts.noise_sources())
	noise.continuous.append_array(rails.noise_sources())
	noise.continuous.append_array(supplies.noise_sources(clock_hours(), truck_searched))
	for flying: Dictionary in projectiles + thrown:
		var velocity: Vector3 = flying["velocity"]
		velocity.y -= float(flying.get("gravity", 9.8)) * TICK
		flying["velocity"] = velocity
		flying["pos"] = (flying["pos"] as Vector3) + velocity * TICK
	projectile_events = projectile_events.filter(func(e: Dictionary) -> bool: return ticks - int(e["tick"]) <= TICK_RATE * 3)
	defense.recent_shots = defense.recent_shots.filter(func(s: Dictionary) -> bool:
		s["age"] += TICK
		return s["age"] < Defense.SHOT_DRAW_TIME)
	scares.tick(TICK, horde.zombies, player_pos, player_facing, player.dead)
	_age_messages(players[local], TICK)
	_depth -= 1


## The host says a piece is there or gone. The rules' side of it (refunds, a bag, the base log) is the host's: this
## copy only keeps the lists behind the pieces in step.
func _on_piece_added(key: String) -> void:
	var was := stats.muted
	stats.muted = was or applying
	super(key)
	stats.muted = was


func _on_piece_removed(key: String, piece: Dictionary) -> void:
	if not applying:
		super(key, piece)
		return
	if build.kind_of(piece["id"]) == "cart_stop":
		carts.removed(key)
	if build.kind_of(piece["id"]) == "rail_station":
		rails.removed(key)
	power.take_refund(key)
	climate.take_refund(key)
	storages.erase(key)
	storage_gear.erase(key)
	if build.is_object(piece["id"]):
		factory.remove_at(piece["cell"])


## The host has said I'm dead: my bag is there, not here.
func _on_player_died() -> void:
	player_vault = {}
	clearing_glass = {}
	loot.active = ""
	gathering = ""
	ready_throw = ""


# --- What I do that needs more than "do it here, then tell the host" -----------

func swing() -> bool:
	_begin()
	var out := super()
	if out:
		_end("swing", [])
	else:
		_depth -= 1
	return out


## Predict the trigger, ammo and sound, never a victim, pellet or pickup.
func fire_round(origin: Vector3, direction: Vector3, uid: int, aimed: bool, ticket: int) -> String:
	_begin()
	guns.aiming = aimed
	var out := super.fire()
	if out == "":
		_end("fire_round", [origin, direction, uid, aimed, ticket], out)
	else:
		_depth -= 1
	return out


func hit_zombie(id: int, zone: Variant = "torso") -> bool:
	_begin()
	var out := super(id, zone)
	_hurt.append(id)
	_end("hit_zombie", [id, zone])
	return out


func car_hits_zombie(zombie_id: int, speed: float) -> bool:
	_begin()
	var out := super(zombie_id, speed)
	_hurt.append(zombie_id)
	_end("car_hits_zombie", [zombie_id, speed])
	return out


## The car I drive runs on this PC's physics; the host hears where it is once a tick.
func car_moved(pos: Vector3, yaw: float, speed: float) -> void:
	_begin()
	super(pos, yaw, speed)
	if ticks != _car_told:
		_car_told = ticks
		_end("car_moved", [pos, yaw, speed])
	else:
		_depth -= 1


func exit_car() -> Vector3:
	var id := vehicles.driving
	if id != "":
		_car_told = -1
		car_moved(vehicles.cars[id]["pos"], float(vehicles.cars[id]["yaw"]), 0.0)  # it stands exactly here
	_begin()
	var out := super()
	_end("exit_car", [])
	return out


# --- Your things -----------------------------------------------------------


func use_item(item: String) -> String:
	_begin()
	var out := super(item)
	_end("use_item", [item], out)
	return out


func use_bandage() -> String:
	_begin()
	var out := super()
	_end("use_bandage", [], out)
	return out


func eat_best() -> String:
	_begin()
	var out := super()
	_end("eat_best", [], out)
	return out


func drink_best() -> String:
	_begin()
	var out := super()
	_end("drink_best", [], out)
	return out


func equip_gear(uid: int) -> String:
	_begin()
	var out := super(uid)
	_end("equip_gear", [uid], out)
	return out


func equip_gear_to_slot(uid: int, slot: String) -> String:
	_begin()
	var out := super(uid, slot)
	_end("equip_gear_to_slot", [uid, slot], out)
	return out


func equip_item_to_slot(item: String, slot: String) -> String:
	_begin()
	var out := super(item, slot)
	_end("equip_item_to_slot", [item, slot], out)
	return out


func equip_bag(item: String) -> String:
	_begin()
	var out := super(item)
	_end("equip_bag", [item], out)
	return out


func unequip_gear(slot: String) -> String:
	_begin()
	var out := super(slot)
	_end("unequip_gear", [slot], out)
	return out


func quick_equip_better() -> String:
	_begin()
	var out := super()
	_end("quick_equip_better", [], out)
	return out


func key_weapon(i: int, uid: int, container_id: String = "") -> String:
	_begin()
	var out := super(i, uid, container_id)
	_end("key_weapon", [i, uid, container_id], out)
	return out


func assign_hotbar_item(i: int, item: String) -> String:
	_begin()
	var out := super(i, item)
	_end("assign_hotbar_item", [i, item], out)
	return out


func assign_build_piece(i: int, id: String) -> String:
	_begin()
	var out := super(i, id)
	_end("assign_build_piece", [i, id], out)
	return out


func attach_part(uid: int) -> String:
	_begin()
	var out := super(uid)
	_end("attach_part", [uid], out)
	return out


func attach_part_to_gun(gun_uid: int, part_uid: int, slot: String = "", container_id: String = "") -> String:
	_begin()
	var out := super(gun_uid, part_uid, slot, container_id)
	_end("attach_part_to_gun", [gun_uid, part_uid, slot, container_id], out)
	return out


func detach_part(slot: String) -> String:
	_begin()
	var out := super(slot)
	_end("detach_part", [slot], out)
	return out


func detach_part_from_gun(gun_uid: int, slot: String, container_id: String = "") -> String:
	_begin()
	var out := super(gun_uid, slot, container_id)
	_end("detach_part_from_gun", [gun_uid, slot, container_id], out)
	return out


func repair_gear(uid: int) -> String:
	_begin()
	var out := super(uid)
	_end("repair_gear", [uid], out)
	return out


func drop_items(item: String, amount: int) -> String:
	_begin()
	var out := super(item, amount)
	_end("drop_items", [item, amount], out)
	return out


func drop_gear(uid: int) -> String:
	_begin()
	var out := super(uid)
	_end("drop_gear", [uid], out)
	return out


func place_item(item: String, at: Vector3, yaw: float) -> String:
	_begin()
	var out := super(item, at, yaw)
	_end("place_item", [item, at, yaw], out)
	return out


func place_gear(uid: int, at: Vector3, yaw: float) -> String:
	_begin()
	var out := super(uid, at, yaw)
	_end("place_gear", [uid, at, yaw], out)
	return out


func take_bag(id: int) -> Dictionary:
	_begin()
	var out := super(id)
	_end("take_bag", [id], out)
	return out


func bench_craft(recipe: String, at: Vector3) -> String:
	_begin()
	var out := super(recipe, at)
	_end("bench_craft", [recipe, at], out)
	return out


# --- Containers and crates -------------------------------------------------


func search(id: String) -> String:
	_begin()
	var out := super(id)
	_end("search", [id], out)
	return out


func move_container_item(id: String, item: String, amount: int, to_pockets: bool) -> Dictionary:
	_begin()
	var out := super(id, item, amount, to_pockets)
	_end("move_container_item", [id, item, amount, to_pockets], out)
	return out


func move_container_gear(id: String, uid: int, to_pockets: bool) -> Dictionary:
	_begin()
	var out := super(id, uid, to_pockets)
	_end("move_container_gear", [id, uid, to_pockets], out)
	return out


func take_all(id: String) -> Dictionary:
	_begin()
	var out := super(id)
	_end("take_all", [id], out)
	return out


func equip_from_container(id: String, uid: int, slot: String = "") -> String:
	_begin()
	var out := super(id, uid, slot)
	_end("equip_from_container", [id, uid, slot], out)
	return out


# --- Hands, hits and shots -------------------------------------------------


func swap_hands() -> String:
	_begin()
	var out := super()
	_end("swap_hands", [], out)
	return out


func draw_weapon(slot: String) -> String:
	_begin()
	var out := super(slot)
	_end("draw_weapon", [slot], out)
	return out


func reload() -> String:
	_begin()
	var out := super()
	_end("reload", [], out)
	return out


func player_hit_piece(key: String, damage: float, by: String) -> String:
	_begin()
	var out := super(key, damage, by)
	_end("player_hit_piece", [key, damage, by], out)
	return out


func player_hit_tree(id: String, kind: String, at: Vector3) -> String:
	_begin()
	var out := super(id, kind, at)
	_end("player_hit_tree", [id, kind, at], out)
	return out


func player_hit_wreck(id: String, at: Vector3) -> String:
	_begin()
	var out := super(id, at)
	_end("player_hit_wreck", [id, at], out)
	return out


func player_hit_node(id: String, at: Vector3, sweet: bool = false) -> String:
	_begin()
	var out := super(id, at, sweet)
	_end("player_hit_node", [id, at, sweet], out)
	return out


func ready_throwable(item: String) -> String:
	_begin()
	var out := super(item)
	_end("ready_throwable", [item], out)
	return out


func cancel_throwable() -> void:
	_begin()
	super()
	_end("cancel_throwable", [])


func throw_ready_item(origin: Vector3, velocity: Vector3) -> String:
	_begin()
	var out := super(origin, velocity)
	_end("throw_ready_item", [origin, velocity], out)
	return out


# --- Building and machines -------------------------------------------------


func place_piece(id: String, cell: Vector2i, side: int, at: Vector3) -> String:
	_begin()
	var out := super(id, cell, side, at)
	_end("place_piece", [id, cell, side, at], out)
	return out


func place_pieces(id: String, cells: Array, side: int, at: Vector3) -> Dictionary:
	_begin()
	var out := super(id, cells, side, at)
	_end("place_pieces", [id, cells, side, at], out)
	return out


func take_down_all(keys: Array) -> Dictionary:
	_begin()
	var out := super(keys)
	_end("take_down_all", [keys], out)
	return out


func take_down(key: String) -> Dictionary:
	_begin()
	var out := super(key)
	_end("take_down", [key], out)
	return out


func seen_piece(id: String) -> void:
	_begin()
	super(id)
	_end("seen_piece", [id])


func repair(key: String) -> String:
	_begin()
	var out := super(key)
	_end("repair", [key], out)
	return out


func fit_muffler(cell: Vector2i) -> String:
	_begin()
	var out := super(cell)
	_end("fit_muffler", [cell], out)
	return out


func machine_interact(cell: Vector2i, at: Vector3) -> Dictionary:
	_begin()
	var out := super(cell, at)
	_end("machine_interact", [cell, at], out)
	return out


func cycle_recipe(cell: Vector2i) -> String:
	_begin()
	var out := super(cell)
	_end("cycle_recipe", [cell], out)
	return out


func move_factory_stock(key: String, id: String, slot: String, item: String, loading: bool, amount: int, nearby: bool) -> int:
	_begin()
	var out := super(key, id, slot, item, loading, amount, nearby)
	_end("move_factory_stock", [key, id, slot, item, loading, amount, nearby], out)
	return out


func set_turret_part(key: String, id: String, slot: String, uid: int, fit: bool) -> String:
	_begin()
	var out := super(key, id, slot, uid, fit)
	_end("set_turret_part", [key, id, slot, uid, fit], out)
	return out


func turret_interact(cell: Vector2i, at: Vector3) -> String:
	_begin()
	var out := super(cell, at)
	_end("turret_interact", [cell, at], out)
	return out


func stove_interact(key: String) -> String:
	_begin()
	var out := super(key)
	_end("stove_interact", [key], out)
	return out


func load_generator(key: String) -> int:
	_begin()
	var out := super(key)
	_end("load_generator", [key], out)
	return out


func make_cart_home(key: String) -> String:
	_begin()
	var out := super(key)
	_end("make_cart_home", [key], out)
	return out


func swap_rail(key: String) -> String:
	_begin()
	var out := super(key)
	_end("swap_rail", [key], out)
	return out


func connect_power(a: String, b: String, at: Vector3) -> String:
	_begin()
	var out := super(a, b, at)
	_end("connect_power", [a, b, at], out)
	return out


func disconnect_power(a: String, b: String, at: Vector3) -> Dictionary:
	_begin()
	var out := super(a, b, at)
	_end("disconnect_power", [a, b, at], out)
	return out


## The gate is shared. Wait for the host's response before lighting the
## panel or playing a sound, in case another operator got there first.
func locator_pulse(relay: bool) -> String:
	var reason := homeward.blocked(self, relay)
	if reason == "":
		_begin()
		_end("locator_pulse", [relay], "")
	return reason


func reset_trap(key: String) -> String:
	_begin()
	var out := super(key)
	_end("reset_trap", [key], out)
	return out


func toggle_floodlight(key: String) -> String:
	_begin()
	var out := super(key)
	_end("toggle_floodlight", [key], out)
	return out


func fire_noisemaker(key: String) -> String:
	_begin()
	var out := super(key)
	_end("fire_noisemaker", [key], out)
	return out


func set_sensor_action(key: String, action: String) -> String:
	_begin()
	var out := super(key, action)
	_end("set_sensor_action", [key, action], out)
	return out


func hub_deliver(id: String) -> String:
	_begin()
	var out := super(id)
	_end("hub_deliver", [id], out)
	return out


func project_start(id: String) -> String:
	_begin()
	var out := super(id)
	_end("project_start", [id], out)
	return out


func project_deliver(id: String) -> String:
	_begin()
	var out := super(id)
	_end("project_deliver", [id], out)
	return out


func start_broadcast(key: String) -> String:
	_begin()
	var out := super(key)
	_end("start_broadcast", [key], out)
	return out


# --- The world -------------------------------------------------------------


func toggle_door(key: String, from: Vector3 = Vector3.INF) -> String:
	_begin()
	var out := super(key, from)
	_end("toggle_door", [key, from], out)
	return out


func start_vault(key: String) -> String:
	_begin()
	var out := super(key)
	_end("start_vault", [key], out)
	return out


func start_clear_glass(key: String) -> String:
	_begin()
	var out := super(key)
	_end("start_clear_glass", [key], out)
	return out


func gather_start(id: String) -> String:
	_begin()
	var out := super(id)
	_end("gather_start", [id], out)
	return out


func sleep_in(key: String) -> String:
	_begin()
	var out := super(key)
	_end("sleep_in", [key], out)
	return out


func wake_up() -> void:
	_begin()
	super()
	_end("wake_up", [])


func make_noise(pos: Vector3, kind: String) -> void:
	_begin()
	super(pos, kind)
	_end("make_noise", [pos, kind])


# --- Skills ----------------------------------------------------------------


func spend_perk(perk: String) -> String:
	_begin()
	var out := super(perk)
	_end("spend_perk", [perk], out)
	return out


func reset_perks(tree: String) -> String:
	_begin()
	var out := super(tree)
	_end("reset_perks", [tree], out)
	return out


func perk_snooze(hours: float, why: String = "later") -> void:
	_begin()
	super(hours, why)
	_end("perk_snooze", [hours, why])


func note_perk_offered() -> void:
	_begin()
	super()
	_end("note_perk_offered", [])


# --- Cars ------------------------------------------------------------------


func enter_car(id: String) -> String:
	_begin()
	var out := super(id)
	_end("enter_car", [id], out)
	return out


func hotwire() -> String:
	_begin()
	var out := super()
	_end("hotwire", [], out)
	return out


func honk() -> void:
	_begin()
	super()
	_end("honk", [])


func siphon(id: String) -> String:
	_begin()
	var out := super(id)
	_end("siphon", [id], out)
	return out


func refuel_car(id: String) -> String:
	_begin()
	var out := super(id)
	_end("refuel_car", [id], out)
	return out


func repair_car(id: String) -> String:
	_begin()
	var out := super(id)
	_end("repair_car", [id], out)
	return out


func toggle_car_lights() -> void:
	_begin()
	super()
	_end("toggle_car_lights", [])
