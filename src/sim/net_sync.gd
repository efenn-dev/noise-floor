class_name NetSync
extends RefCounted
## Co-op B (docs/COOP_PLAN.md: Kid walks into Dad's world): what goes over the house network between the host's
## SimWorld and a joiner's copy, as plain dictionaries (headless-tested; NetSession carries them). The host sends a
## joiner one `snapshot` (the save dictionary, exactly what a load uses) and then `refresh`es: the clock, every player,
## every zombie, belts and machines, the cars, the pieces that changed since the last refresh (added, removed, opened
## or closed, damaged), containers newly searched, and the supply lists when they change. `apply_refresh` lays one
## onto a joiner's sim, which never steps (`paused`): the drawing code reads the copy as if it were the real thing.
## The joiner's own position isn't overwritten: that machine owns it and sends it up (`player_state` ->
## `apply_player_state`; the host trusts it).
## Co-op C: a joiner's copy is a GuestWorld, which sends up what its player does; `run_action` does it again here as
## that player, and the refreshes carry what came of it: "acks" (the last action done for each joiner), "own" (each
## joiner's pockets, gear and skills), what's in crates, containers and bags, the slower shared things ("world"), what
## was said to a joiner and what there was to hear. Those go out when they change (`_mine`, `_boxes`, `_crates`, `_world`:
## what was last sent) and again once a joiner's action touched them, so a guess of theirs that came out otherwise is
## put right.

const HP_SWEEP := 1.0  # seconds between looks for pieces whose hp changed (damage has no signal)
const WORLD_SWEEP := 0.5  # seconds between looks at the shared things that change slowly
const NEAR := 12.0  # metres round a joiner in which containers and crates are looked at every refresh
## What an action can change that the host only sends when it changes: sent again after it.
const TOUCHES := {"hub_deliver": ["milestones"], "project_start": ["projects"], "project_deliver": ["projects"],
		"player_hit_tree": ["salvage"], "player_hit_wreck": ["salvage"], "player_hit_node": ["salvage"],
		"turret_interact": ["turrets"], "machine_interact": ["bins", "routers", "turrets"], "stove_interact": ["stoves"],
		"move_factory_stock": ["turrets", "bins"], "set_turret_part": ["turrets"],
		"load_generator": ["power"], "fit_muffler": ["power"], "set_sensor_action": ["automation"],
		"toggle_floodlight": ["automation"], "fire_noisemaker": ["automation"], "start_broadcast": ["rescue"],
		"seen_piece": ["learning"], "place_piece": ["learning"], "place_pieces": ["learning"], "reset_trap": ["sprung"], "make_cart_home": ["home"],
		"swap_rail": ["rails"], "connect_power": ["wires", "learning"], "disconnect_power": ["wires"],
		"take_down": ["wires"], "take_down_all": ["wires"], "player_hit_piece": ["wires"],
		"take_bag": ["bags"], "drop_items": ["bags"], "drop_gear": ["bags"], "place_item": ["bags"], "place_gear": ["bags"]}
const SNEAKING := 1  # what a joiner is doing, as bits (player_state)
const LIT := 2
const SPRINTING := 4
const BLOCKING := 8
const AIMING := 16

var sim: SimWorld
var _ops: Array = []  # piece changes since the last refresh: ["add"|"change", key, piece] or ["remove", key]
var _hp: Dictionary = {}  # piece key -> hp as the joiners last had it
var _hp_timer := 0.0
var _searched: Dictionary = {}  # container ids the joiners know are searched
var _supplies_sent := -1
var acks: Dictionary = {}  # slot -> the number of the last action done for that joiner
var _impacts: Array[Dictionary] = []
var _impact_id := 0
var _flybys: Array[Dictionary] = []
var _mine: Dictionary = {}  # slot -> {"bag", "skill"}: what that joiner was last sent of their own things
var _boxes: Dictionary = {}  # container id -> what was last sent of it
var _crates: Dictionary = {}  # storage piece key -> what was last sent of it
var _world: Dictionary = {}  # name -> what was last sent of a shared thing (_world_now)
var _world_timer := WORLD_SWEEP
var _found: Dictionary = {}  # slot -> containers they've just finished searching
var _met: Dictionary = {}  # containers a new game doesn't lay out (bodies, dropped bolts) the joiners know of


## Made on the host once the world is built (a load's restores aren't changes).
func _init(p_sim: SimWorld) -> void:
	sim = p_sim
	# The host can outlive this link. Neither side should retain the other after a reload.
	sim.build.piece_added.connect(_piece_added)
	sim.build.piece_removed.connect(_piece_removed)
	sim.build.piece_changed.connect(_piece_changed)
	for key: String in sim.build.pieces:
		_hp[key] = int(sim.build.pieces[key]["hp"])
	for id: String in sim.loot.containers:
		if sim.loot.containers[id]["searched"]:
			_searched[id] = true
			_boxes[id] = box_dict(sim, id)
	_supplies_sent = sim.supplies.changes
	sim.container_searched.connect(_container_searched)
	sim.flight.landed.connect(_impact)
	sim.flight.passed.connect(_flyby)


func _flyby(listener: int, at: Vector3, bolt: bool) -> void:
	if listener == sim.local:
		return
	_impact_id += 1
	_flybys.append({"serial": _impact_id, "ear": listener, "at": at, "bolt": bolt})
	if _flybys.size() > 32:
		_flybys.pop_front()


func _impact(event: Dictionary) -> void:
	if sim.players.size() < 2 or sim.players.all(func(s: PlayerSlot) -> bool: return s == sim.players[sim.local] or s.away):
		return
	_impact_id += 1
	var result := event.duplicate()
	result["serial"] = _impact_id
	_impacts.append(result)
	if _impacts.size() > 128:  # bound the queue across a disconnected link
		_impacts.pop_front()


func _piece_added(key: String) -> void:
	if sim.build.pieces.has(key):
		_ops.append(["add", key, sim.build.pieces[key].duplicate(true)])
		_hp[key] = int(sim.build.pieces[key]["hp"])


func _piece_removed(key: String, _piece: Dictionary) -> void:
	_ops.append(["remove", key])
	_hp.erase(key)


func _piece_changed(key: String) -> void:
	if sim.build.pieces.has(key):
		_ops.append(["change", key, sim.build.pieces[key].duplicate(true)])


func _container_searched(id: String) -> void:
	if sim.active != sim.local:
		_found[sim.active] = _found.get(sim.active, []) + [id]


## Someone new is loading the world: everything that's only sent when it changes goes out again.
func forget() -> void:
	_mine.clear()
	_boxes.clear()
	_crates.clear()
	_world.clear()
	_world_timer = WORLD_SWEEP


## The whole world for a joiner who's just arrived: the save, which main.gd loads as it loads any save.
static func snapshot(p_sim: SimWorld) -> Dictionary:
	return SaveGame.to_dict(p_sim)


## One refresh for the joiners, `dt` seconds after the last.
func refresh(dt: float) -> Dictionary:
	var d := {"clock": [sim.clock.time_of_day, sim.clock.day], "players": [], "zombies": [], "belts": [], "machines": [],
			"cars": [], "acks": acks.duplicate(), "heat": sim.director.heat}
	d["homeward"] = sim.homeward.panel()
	var was := sim.active
	for i in sim.players.size():
		var s: PlayerSlot = sim.players[i]
		var p := s.stats
		s.riding = sim.vehicles.car_of(i)
		sim.active = i  # the search and the hotwiring are kept per player (Loot.actor, Vehicles.actor)
		d["players"].append({"act": s.act, "acts": s.acts, "held": held_look(s), "search": [sim.loot.active, sim.loot.progress],
				"gather": [s.gathering, s.gather_progress], "hotwire": sim.vehicles.hotwire_left, "respawn": p.respawn_timer,
				"stumble": [p.stumble_left, p.stumble_factor], "knock": p.knockback if i != was else Vector3.ZERO,
				"name": s.name, "look": s.look, "riding": s.riding, "pos": s.pos, "facing": s.facing, "lit": s.lit, "sneaking": s.sneaking,
				"health": p.health, "food": p.food, "water": p.water, "energy": p.energy, "stamina": p.stamina,
				"bleeding": p.bleeding, "dead": p.dead, "asleep": p.asleep, "warmth": p.warmth,
				"hits": p.hits_taken, "away": s.away})
		if i != was:
			p.knockback = Vector3.ZERO  # that player's own PC throws them back
	sim.active = was
	for id: int in sim.horde.zombies:
		var z: ZombieBrain = sim.horde.zombies[id]
		var ze := [id, z.type, z.pos, z.facing, z.state, z.hp, z.screaming, z.dead_time, z.searched]
		if not z.mind.is_empty():
			ze.append_array([z.groaning, z.glow])  # horde brains: the groan and the eye glow the joiner's body shows
		d["zombies"].append(ze)
	for cell: Vector2i in sim.factory.belts:
		d["belts"].append([cell, sim.factory.belts[cell].items.duplicate(true), sim.factory.belts[cell].down])
	for cell: Vector2i in sim.factory.machines:
		var m: Factory.Machine = sim.factory.machines[cell]
		d["machines"].append([cell, m.progress, m.crafting, m.muffled, m.boxed, m.input.duplicate(), m.output.duplicate(),
				m.recipe_id, m.powered, m.frozen, m.chained])
	for id: String in sim.vehicles.cars:
		var c: Dictionary = sim.vehicles.cars[id]
		d["cars"].append([id, c["pos"], c["yaw"], c["speed"], c["running"], c.get("hp", 0),
				c["fuel"], c["hotwired"], c["lights"], c["key_in"], c["stale"], c["wreck"]])
	for flying: Array in [["projectiles", sim.projectiles], ["thrown", sim.thrown]]:
		d[flying[0]] = (flying[1] as Array).duplicate(true)
	# Guests extrapolate visible bolts between snapshots. Only the host applies contact.
	for shot: Dictionary in sim.flight.flying:
		if shot.base == "crossbow":
			d["projectiles"].append({"id": shot.id, "pos": shot.pos, "velocity": shot.velocity,
					"gravity": shot.stats.projectile_gravity})
	if not _flybys.is_empty():
		d["flybys"] = _flybys
		_flybys = []
	if not _impacts.is_empty():
		d["impacts"] = _impacts
		_impacts = []
	if not sim.carts.carts.is_empty():
		d["carts"] = sim.carts.carts.duplicate(true)
	if not sim.rails.carts.is_empty():
		d["rails"] = sim.rails.running()
	if not _ops.is_empty():
		d["pieces"] = _ops
		_ops = []
	_hp_timer += dt
	if _hp_timer >= HP_SWEEP:
		_hp_timer = 0.0
		var hp := []
		for key: String in sim.build.pieces:
			var now := int(sim.build.pieces[key]["hp"])
			if _hp.has(key) and int(_hp[key]) != now:
				hp.append([key, now])
			_hp[key] = now
		if not hp.is_empty():
			d["hp"] = hp
	var searched := []
	for id: String in sim.loot.containers:
		if sim.loot.containers[id]["searched"] and not _searched.has(id):
			_searched[id] = true
			searched.append(id)
	if not searched.is_empty():
		d["searched"] = searched
	if sim.supplies.changes != _supplies_sent:
		_supplies_sent = sim.supplies.changes
		d["supplies"] = sim.supplies.to_dict()
	_add_own(d)
	_world_timer += dt
	var sweep := _world_timer >= WORLD_SWEEP
	if sweep:
		_world_timer = 0.0
	_add_boxes(d, sweep)
	if sweep:
		_add_world(d)
	_add_news(d)
	return d


## Each joiner's own pockets, gear, keys and skills, when they've changed.
func _add_own(d: Dictionary) -> void:
	var own := {}
	for i in range(1, sim.players.size()):
		if sim.players[i].away:
			continue
		var now := {"bag": bag_dict(sim.players[i]), "skill": skill_dict(sim.players[i])}
		var sent: Dictionary = _mine.get(i, {})
		var news := {}
		for part: String in now:
			if not sent.has(part) or sent[part] != now[part]:
				news[part] = now[part]
		if not news.is_empty():
			own[i] = news
			_mine[i] = now
	if not own.is_empty():
		d["own"] = own


## Containers someone has searched, bodies, dropped bolts and crates: what's in them, when that has changed. Those near
## a joiner are looked at every time, the rest now and then (`all`).
func _add_boxes(d: Dictionary, all: bool) -> void:
	var spots := []
	for i in range(1, sim.players.size()):
		if not sim.players[i].away:
			spots.append(sim.players[i].pos)
	var boxes := {}
	for id: String in sim.loot.containers:
		var c: Dictionary = sim.loot.containers[id]
		var extra := id.begins_with(SimWorld.CORPSE) or sim.projectile_pickups.has(id)
		if extra:
			_met[id] = true
		if not (c["searched"] or extra) or not (all or not _boxes.has(id) or _near(c["pos"], spots)):
			continue
		var now := box_dict(sim, id)
		if not _boxes.has(id) or _boxes[id] != now:
			boxes[id] = now
			_boxes[id] = now
	if not boxes.is_empty():
		d["boxes"] = boxes
	var gone := []
	for id: String in _met.keys():
		if not sim.loot.containers.has(id):
			gone.append(id)
			_met.erase(id)
			_boxes.erase(id)
	if not gone.is_empty():
		d["gone"] = gone
	var crates := {}
	for key: String in sim.storages:
		if not sim.build.pieces.has(key) or not (all or not _crates.has(key) or _near(sim.build.piece_center(key), spots)):
			continue
		var now := [counts(sim.storages[key]), sim.storage_gear.get(key, []).duplicate(true)]
		if not _crates.has(key) or _crates[key] != now:
			crates[key] = now
			_crates[key] = now
	if not crates.is_empty():
		d["crates"] = crates


static func _near(at: Vector3, spots: Array) -> bool:
	for spot: Vector3 in spots:
		if Vector2(at.x - spot.x, at.z - spot.z).length_squared() < NEAR * NEAR:
			return true
	return false


func _add_world(d: Dictionary) -> void:
	var news := {}
	var now := _world_now()
	for what: String in now:
		if not _world.has(what) or _world[what] != now[what]:
			news[what] = now[what]
			_world[what] = now[what]
	if not news.is_empty():
		d["world"] = news


## The shared things that change slowly, each as its save keeps it (and what a save leaves out but a screen shows).
func _world_now() -> Dictionary:
	var turrets := []
	for cell: Vector2i in sim.factory.turrets:
		var t: Factory.Turret = sim.factory.turrets[cell]
		turrets.append([cell, t.ammo, t.shots, t.parts.duplicate(true), t.kills, t.fed])
	var bins := []
	for cell: Vector2i in sim.factory.bins:
		bins.append([cell, sim.factory.bins[cell].item, sim.factory.bins[cell].count])
	var routers := []
	for cell: Vector2i in sim.factory.routers:
		routers.append([cell, sim.factory.routers[cell].items.duplicate(), sim.factory.routers[cell].next_out])
	return {"milestones": sim.milestones.to_dict().duplicate(true), "learning": sim.learning.to_dict().duplicate(true),
			"projects": [sim.projects.to_dict().duplicate(true), sim.projects.done.duplicate(), sim.projects.noise_sources().duplicate(true)],
			"stoves": sim.climate.to_dict().duplicate(true),
			"power": [sim.power.generators.duplicate(true), sim.power.switched_off.duplicate(), sim.power.wants.duplicate()],
			"automation": sim.automation.to_dict().duplicate(true), "sprung": sim.defense.sprung.keys(), "turrets": turrets,
			"bins": bins, "routers": routers, "home": [sim.carts.home, sim.carts.delivered], "rails": sim.rails.lines(),
			"wires": sim.power.wire_list(),
			"made": [sim.factory.made.duplicate(), sim.made_mark.duplicate(), sim.made_yesterday.duplicate()],
			"guidance": sim.guidance.to_dict().duplicate(true),
			"salvage": [sim.salvage.to_dict(), sim.salvage._chop.duplicate(), sim.salvage._strip.duplicate(),
					sim.salvage._dig.duplicate(), sim.salvage.day],
			"rescue": [sim.rescue_state, sim.rescue_day, sim.broadcast_hours, sim.rescue_due],
			"base_log": sim.base_log.to_dict(), "tally": sim.tally.duplicate(), "pickups": sim.projectile_pickups.duplicate(),
			"bags": sim.bags.duplicate(true)}


## What happened since the last refresh: what was said to each joiner, what there was to hear and see, searches done.
func _add_news(d: Dictionary) -> void:
	var said := {}
	for i in range(1, sim.players.size()):
		var s: PlayerSlot = sim.players[i]
		if not s.messages.is_empty():
			said[i] = s.messages.map(func(m: Dictionary) -> Array: return [m["text"], m["time_left"]])
			s.messages = []
	if not said.is_empty():
		d["said"] = said
	if not _found.is_empty():
		d["found"] = _found
		_found = {}
	for news: Array in [["heard", sim.noise.recent], ["shots", sim.defense.recent_shots], ["booms", sim.projectile_events]]:
		var fresh := []
		for e: Dictionary in news[1]:
			if not e.has("sent"):
				fresh.append(e.duplicate())
				e["sent"] = true
		if not fresh.is_empty():
			d[news[0]] = fresh


static func counts(inv: Inventory) -> Dictionary:
	var out := {}
	for item: String in inv.items():
		out[item] = inv.count(item)
	return out


## Puts exactly `now` in `inv` (the same Inventory: others hold it).
static func set_counts(inv: Inventory, now: Dictionary) -> void:
	var was := counts(inv)
	if was == now:
		return
	inv.take_all(was)
	inv.give_all(now)


## What a player carries, wears and has on their keys.
static func bag_dict(s: PlayerSlot) -> Dictionary:
	return {"items": counts(s.inventory), "gear": s.gear.to_dict(), "gun_slot": s.gear.active_gun_slot,
			"keys": s.hotbar.to_dict().duplicate(true), "hands": s.guns.hands, "throw": s.ready_throw, "bed": s.spawn_point}


static func skill_dict(s: PlayerSlot) -> Dictionary:
	return {"xp": s.skills.xp.duplicate(), "perks": s.skills.perks.duplicate(), "points": s.skills.perk_points,
			"snooze": s.perk_snooze_until, "reset": s.perk_reset_day}


static func box_dict(p_sim: SimWorld, id: String) -> Array:
	var c: Dictionary = p_sim.loot.containers[id]
	return [c["table"], c["pos"], c["searched"], counts(c["items"]), c["gear"].duplicate(true)]


## What a player has in their hand, for the others to see: a weapon's base ("axe", "pistol"), or "".
static func held_look(s: PlayerSlot) -> String:
	var piece: Variant = s.gear.equipped.get("weapon") if s.guns.hands == "melee" else s.guns.gun()
	return str((piece as Dictionary).get("base", "")) if piece is Dictionary else ""


## Co-op C: does what joiner `i` did (GuestWorld._tell), as them, standing where they stood. Their PC has already shown
## them what it said and made its noise, so neither goes back, unless it came out differently here.
func run_action(i: int, d: Dictionary) -> void:
	if i <= 0 or i >= sim.players.size():
		return
	var what := str(d.get("do", ""))
	var args: Variant = d.get("args", [])
	if not GuestWorld.ACTIONS.has(what) or not args is Array or sim.get_method_argument_count(what) != (args as Array).size():
		return
	if what == "locator_pulse":
		if not args[0] is bool or int(d.get("n", 0)) <= int(acks.get(i, 0)):
			return
	elif what == "fire_round":
		if int(d.get("n", 0)) <= int(acks.get(i, 0)):
			return
		if not (args[0] is Vector3 and args[1] is Vector3 and args[2] is int and args[3] is bool and args[4] is int):
			return
	elif what == "player_hit_piece" and args[2] == "bullet":
		return  # a bullet can only break glass through a host contact
	var s: PlayerSlot = sim.players[i]
	var at: Variant = d.get("at")
	var face: Variant = d.get("face")
	if what != "locator_pulse" and at is Vector3 and face is Vector3 and not s.stats.dead:
		apply_player_state(sim, i, at, face, flags(s))
	_keep_pace(s, what)
	var before := s.messages
	s.messages = []
	sim.noise.told = -1 if what == "locator_pulse" else i
	var out: Variant = sim.as_player(i, sim.callv.bind(what, args))
	sim.noise.told = -1
	if d.has("said") and str(d["said"]) != str(out):
		before.append_array(s.messages)
		if str(out) != "":
			before.append({"text": str(out), "time_left": 3.0})
	s.messages = before
	if int(d.get("n", 0)) <= 0:
		return
	acks[i] = int(d["n"])
	for key: String in d.get("keys", []):
		_ops.append(["set", key, sim.build.pieces[key].duplicate(true)] if sim.build.pieces.has(key) else ["remove", key])
	_mine.erase(i)
	for arg: Variant in args:
		if arg is String:
			_boxes.erase(arg)
	for key: String in _crates.keys():
		if not sim.build.pieces.has(key) or _near(sim.build.piece_center(key), [s.pos]):
			_crates.erase(key)
	for part: String in TOUCHES.get(what, []):
		_world.erase(part)
	_world_timer = WORLD_SWEEP


## The guest and host can be one tick apart when the trigger is pressed.
static func _keep_pace(s: PlayerSlot, what: String) -> void:
	if what == "swing":
		s.stats.swing_cooldown = 0.0
	elif what == "fire_round":
		# Tolerate a single fixed tick of skew without skipping an entire cooldown or reload.
		if s.guns.cooldown <= SimWorld.TICK:
			s.guns.cooldown = 0.0
		if s.guns.raising <= SimWorld.TICK:
			s.guns.raising = 0.0
		if s.guns.reloading > 0.0 and s.guns.reloading <= SimWorld.TICK and s.guns.can_fire() != "":
			s.guns.tick(s.guns.reloading, s.inventory)


## The one-off changes of two refreshes, `a` the older, as one: everything else in a refresh is the state right now, so
## the newer one has it all.
static func merge_changes(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["pieces", "hp", "searched", "gone"]:
		if a.has(key) or b.has(key):
			out[key] = (a.get(key, []) as Array) + (b.get(key, []) as Array)
	for key: String in ["boxes", "crates", "world"]:
		if a.has(key) or b.has(key):
			out[key] = (a.get(key, {}) as Dictionary).merged(b.get(key, {}), true)
	if a.has("own") or b.has("own"):
		var own: Dictionary = (a.get("own", {}) as Dictionary).duplicate()
		for i: int in b.get("own", {}):
			own[i] = (own.get(i, {}) as Dictionary).merged(b["own"][i], true)
		out["own"] = own
	if a.has("supplies") or b.has("supplies"):
		out["supplies"] = b.get("supplies", a.get("supplies"))
	return out


## Lays a refresh onto a joiner's copy. `local` is the slot this machine owns (its position isn't touched).
static func apply_refresh(p_sim: SimWorld, d: Dictionary, local: int) -> void:
	var guest := p_sim as GuestWorld
	if guest != null:
		guest.applying = true
		guest.acked = maxi(guest.acked, int((d.get("acks", {}) as Dictionary).get(local, 0)))
	_lay(p_sim, d, local, guest)
	if guest == null:
		settle(p_sim, d, local)
	else:
		guest.held = merge_changes(guest.held, d)
		if guest.acked >= guest.seq:
			settle(p_sim, guest.held, local)
			guest.held = {}
		for id: String in (d.get("found", {}) as Dictionary).get(local, []):
			if guest.loot.containers.has(id):
				guest.container_searched.emit(id)  # my search is done: its loot screen opens
		guest.applying = false


static func _lay(p_sim: SimWorld, d: Dictionary, local: int, guest: GuestWorld) -> void:
	p_sim.director.heat = float(d.get("heat", p_sim.director.heat))
	var clock: Array = d.get("clock", [])
	if clock.size() == 2:
		p_sim.clock.time_of_day = float(clock[0])
		if p_sim.clock.day != int(clock[1]):
			p_sim.clock.day = int(clock[1])
		p_sim._day = p_sim.clock.day
	var roster: Array = d.get("players", [])
	for i in roster.size():
		var pd: Dictionary = roster[i]
		if i >= p_sim.players.size():
			p_sim.add_player(str(pd["name"]))
		var s: PlayerSlot = p_sim.players[i]
		s.name = str(pd["name"])
		s.away = bool(pd.get("away", false))
		s.look = str(pd.get("look", ""))
		s.riding = str(pd.get("riding", ""))
		if i != local:
			s.pos = pd["pos"]
			s.facing = pd["facing"]
			s.lit = bool(pd["lit"])
			s.sneaking = bool(pd["sneaking"])
		var p := s.stats
		p.health = float(pd["health"])
		p.hits_taken = int(pd.get("hits", p.hits_taken))
		s.act = str(pd.get("act", ""))
		s.acts = int(pd.get("acts", 0))
		s.held = str(pd.get("held", ""))
		p.respawn_timer = float(pd.get("respawn", 0.0))
		p.food = float(pd["food"])
		p.water = float(pd["water"])
		p.energy = float(pd["energy"])
		p.stamina = float(pd["stamina"])
		p.bleeding = pd["bleeding"]
		p.warmth = float(pd["warmth"])
		var died := bool(pd["dead"]) and not p.dead
		var back := p.dead and not bool(pd["dead"])
		p.dead = bool(pd["dead"])
		if guest == null or i != local or guest.acked >= guest.seq:
			p.asleep = bool(pd["asleep"])
		if guest == null or i != local:
			continue
		var knock: Vector3 = pd.get("knock", Vector3.ZERO)
		if knock != Vector3.ZERO:
			p.knockback = knock
		var stumble: Array = pd.get("stumble", [0.0, 1.0])
		p.stumble_left = float(stumble[0])
		p.stumble_factor = float(stumble[1])
		if guest.acked >= guest.seq:
			var search: Array = pd.get("search", ["", 0.0])
			p_sim.loot.active = str(search[0])
			p_sim.loot.progress = float(search[1])
			s.gathering = str(pd["gather"][0])
			s.gather_progress = float(pd["gather"][1])
			p_sim.vehicles.driving = s.riding
			p_sim.vehicles.hotwire_left = float(pd["hotwire"])
		if died:
			p.died.emit()
		elif back:
			p.respawned.emit()
	if d.has("zombies"):
		var seen := {}
		for e: Array in d["zombies"]:
			var id := int(e[0])
			seen[id] = true
			var z: ZombieBrain = p_sim.horde.zombies.get(id)
			if z == null:
				if not p_sim.data.zombies.has(str(e[1])):
					continue
				z = p_sim.horde.restore(id, str(e[1]), e[2])
			elif guest != null and guest.ahead_on(id):
				continue  # I've just hit it: this is from before
			z.pos = e[2]
			z.facing = e[3]
			z.state = int(e[4])
			z.hp = float(e[5])
			z.screaming = float(e[6])
			z.dead_time = float(e[7])
			z.searched = bool(e[8])
			if e.size() > 10:  # horde brains (on the host)
				z.groaning = float(e[9])
				z.glow = float(e[10])
		for id: int in p_sim.horde.zombies.keys():
			if not seen.has(id):
				p_sim.horde.zombies.erase(id)
	for b: Array in d.get("belts", []):
		var belt: Factory.Belt = p_sim.factory.belts.get(b[0])
		if belt != null:
			belt.items = b[1]
			belt.down = b[2]
	for m: Array in d.get("machines", []):
		var mach: Factory.Machine = p_sim.factory.machines.get(m[0])
		if mach == null:
			continue
		mach.progress = float(m[1])
		mach.crafting = bool(m[2])
		mach.muffled = bool(m[3])
		mach.boxed = bool(m[4])
		mach.input = m[5]
		mach.output = m[6]
		if str(m[7]) != mach.recipe_id and p_sim.data.recipes.has(str(m[7])):
			p_sim.factory.set_recipe(mach, str(m[7]))
		if m.size() > 8:
			mach.powered = bool(m[8])
			mach.frozen = bool(m[9])
			mach.chained = float(m[10])
	for c: Array in d.get("cars", []):
		var car: Dictionary = p_sim.vehicles.cars.get(str(c[0]), {})
		if car.is_empty():
			continue
		if guest == null or p_sim.vehicles.driving != str(c[0]):  # the car I drive is where my PC says it is
			car["pos"] = c[1]
			car["yaw"] = float(c[2])
			car["speed"] = float(c[3])
			car["lights"] = bool(c[8]) if c.size() > 8 else car["lights"]
			if p_sim.loot.containers.has(str(c[0])):
				p_sim.loot.containers[str(c[0])]["pos"] = p_sim.vehicles.trunk_pos(str(c[0]))
		car["running"] = bool(c[4])
		if car.has("hp"):
			car["hp"] = c[5]
		if c.size() > 8:
			car["fuel"] = float(c[6])
			car["hotwired"] = bool(c[7])
			car["key_in"] = str(c[9])
			car["stale"] = bool(c[10])
			car["wreck"] = str(c[11])
	if d.has("carts"):
		for key: String in d["carts"]:
			if p_sim.carts.carts.has(key):
				p_sim.carts.carts[key] = d["carts"][key]
	p_sim.rails.set_running(d.get("rails", {}))
	if d.has("homeward"):
		p_sim.homeward.set_panel(d["homeward"])
	if d.has("projectiles") and (guest == null or guest.acked >= guest.seq):  # else my own shot isn't in it yet
		p_sim.projectiles = d["projectiles"]
		p_sim.thrown = d["thrown"]
	for op: Array in d.get("pieces", []):
		var key := str(op[1])
		match str(op[0]):
			"add":
				if not p_sim.build.pieces.has(key):
					p_sim.build.restore(key, op[2])
			"change", "set":  # "set" (co-op C) is what's really there after a joiner built, hit or opened it
				if op[0] == "set" and p_sim.build.pieces.has(key) and p_sim.build.pieces[key]["id"] != op[2]["id"]:
					p_sim.build.destroy(key)
				if p_sim.build.pieces.has(key):
					var piece: Dictionary = p_sim.build.pieces[key]
					if piece == op[2]:
						continue
					for k: String in op[2]:
						piece[k] = op[2][k]
					p_sim.build.piece_changed.emit(key)
				elif op[0] == "set":
					p_sim.build.restore(key, op[2])
			"remove":
				if p_sim.build.pieces.has(key):
					p_sim.build.destroy(key)
	for h: Array in d.get("hp", []):
		var key := str(h[0])
		if p_sim.build.pieces.has(key):
			p_sim.build.pieces[key]["hp"] = int(h[1])
			p_sim.build.piece_changed.emit(key)
	for id: String in d.get("searched", []):
		if p_sim.loot.containers.has(id):
			p_sim.loot.containers[id]["searched"] = true
	if d.has("supplies"):
		p_sim.supplies.from_dict(d["supplies"])
		p_sim.register_supplies()
	for m: Array in (d.get("said", {}) as Dictionary).get(local, []):
		p_sim.players[local].messages.append({"text": str(m[0]), "time_left": float(m[1])})
	if guest == null:
		return
	for e: Dictionary in d.get("heard", []):
		if int(e.get("told", -1)) != local:
			e["age"] = 0.0
			p_sim.noise.recent.append(e)
	for e: Dictionary in d.get("shots", []):
		e["age"] = 0.0
		p_sim.defense.recent_shots.append(e)
	for e: Dictionary in d.get("booms", []):
		e["tick"] = p_sim.ticks
		p_sim.projectile_events.append(e)
	# These are transient effects on the reliable refresh, never damage commands.
	for flyby: Dictionary in d.get("flybys", []):
		if int(flyby.ear) == local and int(flyby.serial) > guest.last_flyby:
			guest.last_flyby = int(flyby.serial)
			p_sim.flight.passed.emit(local, flyby.at, flyby.bolt)
	for impact: Dictionary in d.get("impacts", []):
		if int(impact.serial) > guest.last_impact:
			guest.last_impact = int(impact.serial)
			p_sim.flight.landed.emit(impact)


## What a joiner's own actions change too, laid over their copy once the host has done them all: their pockets and
## skills, containers, crates, and the shared things in "world".
static func settle(p_sim: SimWorld, d: Dictionary, local: int) -> void:
	var news := false
	var own: Dictionary = (d.get("own", {}) as Dictionary).get(local, {})
	var me: PlayerSlot = p_sim.players[local] if local >= 0 and local < p_sim.players.size() else null
	if own.has("bag") and me != null and bag_dict(me) != own["bag"]:
		_set_bag(me, own["bag"])
		news = true
	if own.has("skill") and me != null and skill_dict(me) != own["skill"]:
		var sk: Dictionary = own["skill"]
		me.skills.xp = (sk["xp"] as Dictionary).duplicate()
		me.skills.perks = (sk["perks"] as Dictionary).duplicate()
		me.skills.perk_points = int(sk["points"])
		me.perk_snooze_until = float(sk["snooze"])
		me.perk_reset_day = int(sk["reset"])
	var boxes: Dictionary = d.get("boxes", {})
	for id: String in boxes:
		var b: Array = boxes[id]
		if not p_sim.loot.containers.has(id):
			p_sim.loot.add(id, str(b[0]), b[1])
		if box_dict(p_sim, id) == b:
			continue
		var c: Dictionary = p_sim.loot.containers[id]
		c["pos"] = b[1]
		c["searched"] = bool(b[2])
		set_counts(c["items"], b[3])
		c["gear"] = (b[4] as Array).duplicate(true)
		news = true
	for id: String in d.get("gone", []):
		if p_sim.loot.containers.has(id):
			p_sim.loot.remove(id)
			p_sim.projectile_pickups.erase(id)
	for key: String in d.get("crates", {}):
		var c: Array = d["crates"][key]
		if p_sim.storages.has(key) and [counts(p_sim.storages[key]), p_sim.storage_gear[key]] != c:
			set_counts(p_sim.storages[key], c[0])
			p_sim.storage_gear[key] = (c[1] as Array).duplicate(true)
			news = true
	if d.has("world"):
		_set_world(p_sim, d["world"])
		news = news or d["world"].has("milestones") or d["world"].has("learning")
	if news and p_sim is GuestWorld:
		(p_sim as GuestWorld).host_spoke.emit()


static func _set_bag(s: PlayerSlot, b: Dictionary) -> void:
	set_counts(s.inventory, b["items"])
	if s.gear.to_dict() != b["gear"]:
		s.gear.load_dict(b["gear"])
	s.gear.set_active_gun(str(b["gun_slot"]))
	if s.hotbar.to_dict() != b["keys"]:
		s.hotbar.load_saved(b["keys"])
	if s.guns.hands != str(b["hands"]):
		s.guns.hands = str(b["hands"])
		s.guns.reloading = 0.0
	s.ready_throw = str(b["throw"])
	s.spawn_point = b["bed"]


static func _set_world(p_sim: SimWorld, w: Dictionary) -> void:
	for what: String in w:
		var v: Variant = w[what]
		match what:
			"milestones":
				p_sim.milestones.load_dict(v)
			"learning":
				p_sim.learning.load_dict(v)
			"projects":
				p_sim.projects.load_dict(v[0], v[1])
				p_sim.projects._sources = v[2]
			"stoves":
				p_sim.climate.from_dict(v)
			"power":
				for key: String in v[0]:
					if p_sim.power.generators.has(key):
						p_sim.power.generators[key] = v[0][key]
				p_sim.power.switched_off = v[1]
				p_sim.power.wants = v[2]
			"automation":
				p_sim.automation.load_dict(v)
			"sprung":
				p_sim.defense.sprung = {}
				for key: String in v:
					p_sim.defense.sprung[key] = true
			"turrets":
				for e: Array in v:
					var t: Factory.Turret = p_sim.factory.turrets.get(e[0])
					if t != null:
						t.ammo = int(e[1])
						t.shots = int(e[2])
						t.parts = e[3]
						t.kills = int(e[4])
						t.fed = int(e[5])
			"bins":
				for e: Array in v:
					var bin: Factory.Bin = p_sim.factory.bins.get(e[0])
					if bin != null:
						bin.item = str(e[1])
						bin.count = int(e[2])
			"routers":
				for e: Array in v:
					var r: Factory.Router = p_sim.factory.routers.get(e[0])
					if r != null:
						r.items = e[1]
						r.next_out = int(e[2])
			"home":
				p_sim.carts.home = str(v[0])
				p_sim.carts.delivered = int(v[1])
			"rails":
				p_sim.rails.set_lines(v)
			"wires":
				p_sim.power.set_wires(v)
			"made":
				p_sim.factory.made = v[0]
				p_sim.made_mark = v[1]
				p_sim.made_yesterday = v[2]
			"guidance":
				p_sim.guidance.load_dict(v)
			"salvage":
				_set_salvage(p_sim.salvage, v)
			"rescue":
				p_sim.rescue_state = str(v[0])
				p_sim.rescue_day = int(v[1])
				p_sim.broadcast_hours = float(v[2])
				p_sim.rescue_due = float(v[3])
			"base_log":
				p_sim.base_log.load_list(v)
			"tally":
				p_sim.tally = v
			"pickups":
				p_sim.projectile_pickups = v
			"bags":
				if p_sim.bags != v:
					p_sim.bags = v


## Felled trees, stripped wrecks and half-done ones. One tree more than before has just been felled: it tips over here too.
static func _set_salvage(s: Salvage, v: Array) -> void:
	var fell := ""
	for id: String in v[0]["felled"]:
		if not s.felled.has(id):
			fell = id if fell == "" else "several"
	s.day = int(v[4])
	if s.felled != v[0]["felled"]:
		s.load_dict(v[0])
		s.last_felled = "" if fell == "several" else fell
	else:
		s.stripped = v[0]["stripped"]
	s._chop = v[1]
	s._strip = v[2]
	s._dig = v[3]


static func flags(s: PlayerSlot) -> int:
	return (SNEAKING if s.sneaking else 0) | (LIT if s.lit else 0) | (SPRINTING if s.stats.sprinting else 0) \
			| (BLOCKING if s.stats.blocking else 0) | (AIMING if s.guns.aiming else 0)


## What a joiner sends up about itself (STATE_HZ a second): where it stands, where it looks, and what it's doing (bits).
static func player_state(p_sim: SimWorld, i: int) -> Array:
	var s: PlayerSlot = p_sim.players[i]
	return [s.pos, s.facing, flags(s)]


## The host takes a joiner's word for where it is.
static func apply_player_state(p_sim: SimWorld, i: int, pos: Vector3, facing: Vector3, doing: int) -> void:
	if i <= 0 or i >= p_sim.players.size() or not pos.is_finite() or not facing.is_finite():
		return
	var s: PlayerSlot = p_sim.players[i]
	if s.stats.dead:
		return  # lying where they fell; they come back at their bed
	s.pos = pos
	s.facing = facing
	s.lit = doing & LIT != 0
	s.sneaking = doing & SNEAKING != 0
	s.stats.sprinting = doing & SPRINTING != 0
	s.stats.aiming = doing & AIMING != 0
	s.guns.aiming = s.stats.aiming
	if s.stats.blocking != (doing & BLOCKING != 0):
		s.stats.set_blocking(doing & BLOCKING != 0)
