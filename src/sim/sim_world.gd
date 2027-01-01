class_name SimWorld
extends RefCounted
## Owns all game-rule state and steps it on a fixed tick, separate from the frame rate.
## The world layer calls update(frame_delta) every frame; rules only ever see TICK-sized steps,
## so the same total time always gives the same result no matter how frames were sliced.

const TICK_RATE := 20
const TICK := 1.0 / TICK_RATE
## Cap per update so a long freeze (debugger, alt-tab) can't snowball into thousands of ticks.
const MAX_TICKS_PER_UPDATE := 10
const PARRY_WINDOW := 0.25  # V15: seconds after raising a guard that a frontal hit is fully stopped
const PARRY_STUN := 0.35
const PARRY_KNOCKBACK := 4.0
## What the HUD says the first time you sit in a car you have no key for.
const NO_KEY_MESSAGE := "No key. The glovebox is searched from the trunk, or try the nearest house"

signal container_searched(id: String)  # V18: the world opens this container's loot screen

var clock: GameClock
var data: GameData
var difficulty: Difficulty
## Co-op A (docs/COOP_PLAN.md): every player in the game (PlayerSlot: stats, pockets, gear, guns, hotbar, skills,
## position, messages...). The player, inventory, gear, guns, hotbar, skills and player_* properties below read and
## write players[active], so the rules written for one player act for whichever player is active: `as_player(i, what)`
## runs something as player i (the host will run a joined player's actions that way) and step() runs the per-player
## rules for each in turn (_tick_player). `local` is the player this machine draws and controls. Slot 0 is the host.
var players: Array = []
var local := 0
var active := 0:
	set(v):
		active = v
		if loot != null:
			loot.actor = v
		if vehicles != null:
			vehicles.actor = v
		if noise != null:
			noise.actor = v
var _to_all := false  # co-op C: what the world itself says (a horde is coming) goes to every player, not only the host
var player: PlayerStats:
	get: return players[active].stats
var inventory: Inventory:
	get: return players[active].inventory
var gear: Gear:
	get: return players[active].gear
var guns: Gunplay:
	get: return players[active].guns
var hotbar: Hotbar:
	get: return players[active].hotbar
var skills: Skills:
	get: return players[active].skills
## Written by the world each frame: where the player stands, looks, whether the flashlight is on, sneaking.
var player_pos: Vector3:
	get: return players[active].pos
	set(v): players[active].pos = v
var player_facing: Vector3:
	get: return players[active].facing
	set(v): players[active].facing = v
var player_lit: bool:
	get: return players[active].lit
	set(v): players[active].lit = v
var player_sneaking: bool:
	get: return players[active].sneaking
	set(v): players[active].sneaking = v
## V17: an active scripted window crossing. Rules and timing live here; Player only draws the curve.
## {key, from, to, elapsed, duration}. `vault_landing` hands the exact endpoint to the world for one frame.
var player_vault: Dictionary:
	get: return players[active].vault
	set(v): players[active].vault = v
var vault_landing: Vector3:
	get: return players[active].vault_landing
	set(v): players[active].vault_landing = v
## V17: timed E interaction on sharp remnants: {key, elapsed, duration}.
var clearing_glass: Dictionary:
	get: return players[active].clearing_glass
	set(v): players[active].clearing_glass = v
var spawn_point: Vector3:
	get: return players[active].spawn_point
	set(v): players[active].spawn_point = v
## Q6: seconds after a respawn during which zombies take no notice of you (data/survival.json "respawn_grace"),
## so dying near your bed doesn't mean dying again the moment you're back. Swinging, shooting or throwing ends it.
var respawn_grace: float:
	get: return players[active].respawn_grace
	set(v): players[active].respawn_grace = v
## Short notices for the HUD ("Moaning to the north..."): {text, time_left}, the active player's.
var messages: Array:
	get: return players[active].messages
	set(v): players[active].messages = v
## P5: gathering by hand at a resource node (E): the node being worked ("" = none) and seconds into this round.
var gathering: String:
	get: return players[active].gathering
	set(v): players[active].gathering = v
var gather_progress: float:
	get: return players[active].gather_progress
	set(v): players[active].gather_progress = v
var ready_throw: String:
	get: return players[active].ready_throw
	set(v): players[active].ready_throw = v
var perk_snooze_until: float:  # P12: no perk pick before this absolute game hour (clock_hours); Later and a zombie set it; saved
	get: return players[active].perk_snooze_until
	set(v): players[active].perk_snooze_until = v
var perk_reset_day: int:  # P13: the game day a tree's points were last taken back (once a day); saved
	get: return players[active].perk_reset_day
	set(v): players[active].perk_reset_day = v
var _combat_at: float:  # P12: clock_hours of your last swing, shot or hit taken: a pick waits for calm
	get: return players[active].combat_at
	set(v): players[active].combat_at = v
var build: BuildGrid
var factory: Factory
var horde: Horde
var homeward := Homeward.new()
## Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): the horde's tiny brains and what it learned.
## Always made (a save's brains are kept while the experiment is off), used only once enable_horde_brains(true).
var horde_mind: HordeMind
var _mind_dark := false  # horde brains: whether the last tick was night (to spot the dawn)
var noise: NoiseField
var power: PowerGrid
## M16: stoves, heaters and the warmth rate (data/seasons.json)
var climate: Climate
var defense: Defense
## M15: sensors and their actions, floodlights, noisemakers, locked doors.
var automation: Automation
## M17a: big projects (the water tower), their sites, phases and what's done
var projects: Projects
var carts: Carts  # F5: supply carts between cart stops
var rails: Railway  # track, stations and the carts that run between them
var supplies: Supplies  # R1b: supply trucks off the road, forage piles, the named dead at their posts
const GATHER_REACH := 4.0  # stay this close to the node (its spot or its pile) or the gathering stops
## F6: what machines made yesterday (item -> count), and Factory.made as it stood when today began.
var made_yesterday: Dictionary = {}
var made_mark: Dictionary = {}
var _carts_seen := 0  # carts.delivered already counted in this session's stats
var _rails_seen := 0  # and rails.delivered
var milestones: Milestones  # F2: the Hub
var learning: Learning  # P10: pieces you learn by building
var salvage: Salvage  # P11: felled trees and stripped wrecks
## F2: the rescue broadcast from the radio mast: "" (not yet), "broadcasting" (tonight), "rescued" (won).
var rescue_state := ""
var rescue_day := -1  # the day the broadcast started, then the day rescued
## F4: game hours of signal the mast has sent (it only sends while powered), and the absolute game hour
## (day * 24 + hour) the rescue arrives once that reaches broadcast_hours (-1 = not heard yet).
var broadcast_hours := 0.0
var rescue_due := -1.0
var _signal_on := true  # the mast had power last tick (to say when it drops and comes back)
var _heard_cache: Dictionary = {}  # F5: heard_preview results, cleared when the build grid changes
const PERK_OFFER_SAFE := 12.0  # no living zombie this close (metres) when the pick opens (P12: 25 never held in town)
const PERK_OFFER_CALM := 0.2  # P12: game hours since your last swing, shot or hit before a pick opens (12 s real)
const PERK_SNOOZE_LATER := 4.0  # P12: game hours "Later" puts the pick off
const PERK_SNOOZE_CLOSED := 1.0  # P12: game hours before a pick a zombie interrupted comes back
## M15: what happened at your base (the last 50 events with game time). L opens it.
var base_log: BaseLog
## M15: radio alerts sent to the HUD (far events while you carry a radio), newest last. For tests.
var radio_lines: Array = []
var _named_busy: Dictionary = {}  # R1b: the named zombies (Old Pete, the sheriff...) off their spots at the last check
## The town's cars: position, fuel (gas cans, siphoned with G), damage, wrecks, and the one you drive.
var vehicles: Vehicles
## V25: saved first-hour objectives and the most recent quick-equip suggestion.
var guidance := Guidance.new()
## V30 ballistics live in the fixed sim: crossbow bolts, thrown bottles/bombs and their presentation events.
var projectiles: Array = []
var thrown: Array = []
var projectile_events: Array = []
var projectile_pickups: Dictionary = {}  # container id -> world position for the world pickup view
var embedded_bolts: Dictionary = {}      # zombie id -> recoverable bolts added to its corpse
var _next_projectile := 1
## Handheld shots use one authoritative flight clock. Thrown items keep their original path.
var flight := preload("res://src/sim/shot_flight.gd").new()
var _ballistic_rng := RandomNumberGenerator.new()
## For the stats screen: zombies killed (by you, your turrets, traps or your car) and your deaths.
var tally := {"kills": 0, "deaths": 0}  # saved; `stats` below is the per-sitting session log
var _counted_dead: Dictionary = {}
var _day := 1
var director: Director
## Cars you've already been told have no key (see enter_car).
var _told_no_key := {}
var _told_glass := false  # W2: the first window you break tells you it was loud
var _cold_hour := -1  # M16: the game-hour "You're cold" / "You're freezing" was last said
var loot: Loot
## Storage crates: piece key -> Inventory.
var storages: Dictionary = {}
## Storage crates can hold rolled gear as well as stackable items.
var storage_gear: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## What happened this session (deaths, builds, loudest sounds...), for the playtest session log.
var stats := RunStats.new()
## P3: town cell -> house name (from know_houses), so the session log can say which houses you went into.
var house_cells: Dictionary = {}
## W3c: suburb houses that weren't laid because an older save already had something built where they'd stand
## (saved, so they stay away).
var suburbs_skipped: Array = []
## W3d: the same for the countryside's buildings (the farmhouses, barns and the hunting cabin).
var rural_skipped: Array = []
var far_skipped: Array = []  # the far land's buildings this game does without, likewise (place_far)
var scares: Scares  # S4: jumpscare stings (SoundView plays scares.fired)
var _told_corpse := false  # S4: "dead zombies can be searched", once
## Bags dropped where the player died: {id: int, pos: Vector3, items: {item: count}}.
var bags: Array = []
var _next_bag := 1
var ticks: int = 0
var seed_value: int = 1
var paused := false
var _accumulator := 0.0


func _init(start_hour: float = 8.0, p_data: GameData = null, p_seed: int = 1,
		p_difficulty: String = Difficulty.DEFAULT) -> void:
	seed_value = p_seed
	clock = GameClock.new(start_hour)
	data = p_data if p_data != null else GameData.load_default()
	difficulty = Difficulty.new(data.difficulty)
	apply_difficulty(p_difficulty)
	add_player("You")  # co-op A: slot 0, the host; its stats, pockets, gear, guns, hotbar and skills
	build = BuildGrid.new(data)
	_setup_resource_nodes()  # F1
	factory = Factory.new(data)
	power = PowerGrid.new(data, build, factory)
	climate = Climate.new(data, build, power)
	if not data.seasons.is_empty():
		clock.set_calendar(data.seasons)  # M16: four seasons; sunrise and sunset follow them
	defense = Defense.new(data, build, factory)
	horde = Horde.new(data, seed_value, difficulty)
	horde_mind = HordeMind.new(data, seed_value)
	horde.mind = horde_mind
	noise = NoiseField.new(data, build)
	director = Director.new(data, seed_value, difficulty)
	loot = Loot.new(data, seed_value, difficulty)
	vehicles = Vehicles.new(data)
	active = 0  # co-op A: points the loot searches and the cars at the host
	scares = Scares.new()
	base_log = BaseLog.new(data, build)
	automation = Automation.new(data, build, power, noise)
	automation.base_log = base_log
	defense.power = power
	defense.base_log = base_log
	projects = Projects.new(data)
	carts = Carts.new(data, build)  # F5
	carts.crates_near = cart_crates
	rails = Railway.new(data, build)
	rails.crates_near = cart_crates
	rails.people = people_about
	supplies = Supplies.new(data, seed_value)  # R1b
	build.projects = projects  # M17a: the water tap can't be built until the tower runs
	factory.storage_at = _storage_at_cell  # F3: belts can fill crates
	factory.sink_at = _sink_at_cell  # F4: and feed the Hub
	milestones = Milestones.new(data)
	# Tests' worlds start with every milestone but the rescue done (like power.free, but on by default), so the
	# many tests that build turrets or extractors don't need to; a real new game clears this (main.gd).
	milestones.grant_all_but_final()
	build.milestones = milestones  # F2: the Hub's milestones unlock the advanced pieces
	learning = Learning.new(data)  # P10: tests' worlds know every piece too; a real new game starts over (main.gd)
	build.learning = learning
	salvage = Salvage.new(data)  # P11
	salvage.day = clock.day  # R1a: felled trees grow back by the day
	director.watch(build)  # M15: the Director's wall counts are cached until the grid changes
	factory.skills = skills  # belt speed, craft speed, planter yield (the host's: the base is one)
	noise.skills = skills    # quieter machines (Dampened Gears)
	power.skills = skills    # quieter generators
	loot.skills = skills     # search time, Lucky Find
	defense.gear = gear  # M15: turret suppressors and scopes are gear pieces (the host's)
	_day = clock.day
	_rng.seed = hash([seed_value, "sim"])
	_ballistic_rng.seed = hash([seed_value, "v30_ballistics"])
	build.piece_added.connect(_on_piece_added)
	build.piece_removed.connect(_on_piece_removed)
	# Named callbacks keep the grid from retaining this entire world through a closure.
	build.piece_added.connect(factory.settle.unbind(1))
	build.piece_removed.connect(factory.settle.unbind(2))
	build.piece_added.connect(_clear_hearing)
	build.piece_removed.connect(_clear_hearing)
	build.piece_changed.connect(_clear_hearing)
	build.piece_built.connect(_on_piece_built)


func _clear_hearing(_key: String, _removed: Dictionary = {}) -> void:
	_heard_cache.clear()  # F5: walls change what's heard


## Horde brains (an experiment, OFF by default): switches the zombies' tiny brains and the horde's learning on or off
## (Settings "Zombies that learn", --horde-brains). Off, every zombie walks, listens and fights exactly as before.
func enable_horde_brains(on: bool) -> void:
	horde_mind.enabled = on
	noise.track_life = on
	if on:
		horde_mind.ensure_pool()
		horde_mind.wake(horde)
	else:
		horde_mind.calm(horde)
		noise.life.clear()


## Horde brains: dawn. The horde learns from the night (HordeMind.end_night) and the base log says what changed; a
## message says so too when it changed any brains.
func _horde_dawn() -> void:
	var said := horde_mind.end_night(horde)
	for line: String in said:
		base_log.add("The horde: " + line, player_pos, false)
	if int(horde_mind.last.get("replaced", 0)) > 0 and not said.is_empty():
		add_message("The horde learned in the night (L: base log). " + said[0], 10.0)


## Co-op A: a player joins the game: their own stats, pockets, gear (the starting pipe), guns, hotbar and skills,
## standing at the host's spawn point. Returns their index (0 is the host, made in _init). Their death and respawn
## run the one-player rules as them.
func add_player(p_name: String) -> int:
	var slot := PlayerSlot.new(data, difficulty, p_name)
	var i := players.size()
	if i > 0:
		slot.spawn_point = players[0].spawn_point
		slot.pos = slot.spawn_point
	players.append(slot)
	slot.stats.died.connect(_on_slot_died.bind(i))
	slot.stats.respawned.connect(_on_slot_respawned.bind(i))
	return i


## Co-op C: the active player's PC has gone: they let go of what they were in the middle of. Their things stay theirs.
func leave_game() -> void:
	exit_car()
	loot.active = ""
	gathering = ""
	ready_throw = ""
	player_vault = {}
	clearing_glass = {}
	player.set_blocking(false)
	player.sprinting = false
	player.wake()


## Co-op A: runs `what` as player `i`: every player_* rule reads and writes that player meanwhile. Returns what it
## returned. (The host runs a joined player's actions this way.)
func as_player(i: int, what: Callable) -> Variant:
	var was := active
	var was_to_all := _to_all
	active = i
	_to_all = false
	var out: Variant = what.call()
	active = was
	_to_all = was_to_all
	return out


func _on_slot_died(i: int) -> void:
	as_player(i, _on_player_died)


func _on_slot_respawned(i: int) -> void:
	as_player(i, _on_player_respawned)


## V29: the single sim entry point for selecting a tuning table. Call before spawning/restoring zombies;
## all participating rules hold this same Difficulty object and read through it.
func apply_difficulty(chosen: String) -> void:
	difficulty.set_id(chosen)


## Starting materials for testing builds (data/debug_kit.json).
func give_debug_kit() -> void:
	inventory.give_all(data.debug_kit)


## Feeds real frame time in; runs as many whole ticks as fit. Returns how many ran.
func update(real_delta: float) -> int:
	if paused:
		return 0
	_accumulator += real_delta
	var ran := 0
	while _accumulator >= TICK and ran < MAX_TICKS_PER_UPDATE:
		_accumulator -= TICK
		step()
		ran += 1
	if ran == MAX_TICKS_PER_UPDATE:
		_accumulator = minf(_accumulator, TICK)
	return ran


## One fixed tick of every rule. New systems (machines, noise, zombies) hook in here.
func step() -> void:
	ticks += 1
	_to_all = players.size() > 1
	clock.advance(TICK)
	base_log.now = when_text()
	stats.tick(TICK, clock.seconds_per_day)
	if ticks % 10 == 0 and not house_cells.is_empty():
		var house: String = house_cells.get(BuildGrid.world_to_cell(player_pos), "")
		if house != "":
			stats.note_house(house)
	var season := clock.season_cfg()
	var night_now := clock.is_night()
	factory.crop_speed = float(season.get("crop_speed", 1.0))  # M16: winter freezes planters
	factory.rain_speed = float(season.get("rain_speed", 1.0))
	noise.carry_bonus = float(season.get("hearing_night", 0.0)) if night_now else 0.0  # M16: cold, still nights
	power.tick(TICK, clock.daylight())
	climate.tick(TICK, clock.seconds_per_hour())
	_tick_projects()
	factory.tick(TICK)
	carts.tick(TICK)  # F5
	if carts.delivered != _carts_seen:
		stats.cart_items += maxi(0, carts.delivered - _carts_seen)
		_carts_seen = carts.delivered
	rails.tick(TICK)
	if rails.delivered != _rails_seen:
		stats.rail_items += maxi(0, rails.delivered - _rails_seen)
		_rails_seen = rails.delivered
	vehicles.tick(TICK)
	_tick_learning()  # P10
	noise.refresh(factory, TICK, power, vehicles)
	noise.continuous.append_array(climate.noise_sources())  # M16: lit stoves crackle
	noise.continuous.append_array(projects.noise_sources())  # M17a: hammering and the tower pump
	noise.continuous.append_array(carts.noise_sources())  # F5: supply carts on the road
	noise.continuous.append_array(rails.noise_sources())
	noise.continuous.append_array(supplies.noise_sources(clock_hours(), truck_searched))  # R1b: a crashed truck's stuck horn
	_tick_rescue()  # F2
	_note_noise()
	_tick_first_night()
	var was_active := active
	var was_to_all := _to_all
	_to_all = false
	for i in players.size():  # co-op A: the rules that are one-per-player, for each player in turn
		if players[i].away:
			continue
		active = i
		_tick_player(season, night_now)
	active = was_active
	_to_all = was_to_all
	_tick_ballistics(TICK)
	flight.advance(self, TICK)
	homeward.tick(self, TICK)
	var night := clock.is_night()
	var roster := []  # co-op A: every player; each zombie minds the nearest living one (Horde.nearest_player)
	for i in players.size():
		var s: PlayerSlot = players[i]
		roster.append({"index": i, "pos": s.pos, "dead": s.away or s.stats.dead or s.respawn_grace > 0.0,
				"lit": s.lit or automation.in_light(s.pos)})
	var ctx := {"player_pos": player_pos, "player_dead": player.dead or respawn_grace > 0.0, "night": night,
			"player_lit": player_lit or automation.in_light(player_pos), "pieces": build.pieces, "noise": noise,
			"players": roster}
	for e: Dictionary in horde.tick(TICK, ctx):
		var z: ZombieBrain = horde.zombies.get(e["zombie"])
		if z == null:
			continue
		if e["target"] == "scream":
			noise.emit(z.pos, float(z.stats["scream_loudness"]), "scream")  # pulls in everything nearby
		elif e["target"] == "player":
			as_player(int(e.get("player", local)), _zombie_reaches.bind(z))  # co-op A: whichever player it went for
		elif build.pieces.has(e["target"]):
			var at := z.pos  # the noise is where the zombie stands, not inside the wall it hits
			noise.emit_kind(at, "zombie_bash")  # banging on your walls draws more of them
			var target: String = e["target"]
			if build.player_placeable(build.pieces[target]["id"]):  # M15: your own walls, doors, machines
				base_log.add_once("hit:" + target, float(data.defense["log"]["attack_every"]), "%s under attack: %s" % [
						base_log.place_name(target), _zombies_near(build.piece_center(target))], build.piece_center(target))
			var was_window := build.kind_of(build.pieces[target]["id"]) == "window"
			var structure_damage := zombie_structure_damage(z, target)
			if structure_damage > 0 and build.damage(target, structure_damage):
				noise.emit_kind(build.piece_center(target) if was_window else at, "glass_break" if was_window else "wreck")
	var me: PlayerSlot = players[local]
	scares.tick(TICK, horde.zombies, me.pos, me.facing, me.stats.dead)  # S4: the stings are for this screen's player
	defense.stats = stats  # F4: the session's (main.gd may swap the stats object in after setup)
	defense.night = night  # F4: fences stay armed all night
	defense.tick(TICK, horde, noise)
	automation.tick(TICK, horde, night, defense.bells)
	base_log.tick(TICK)
	if ticks % TICK_RATE == 0:
		_watch_named()
	var wave := director.tick(TICK, noise, night, horde)
	if stats.is_peak_heat(director.heat):
		stats.note_heat(director.heat, when_text())
	if not director.newly_unlocked.is_empty():
		add_message(director.newly_unlocked["message"], 8.0)
	_count_kills()
	if clock.day != _day:
		var midnight := clock.day == _day + 1 and clock.time_of_day < 1.0  # R1b: the clock wrapped; a day set by hand (a test, --day) lands no truck
		_day = clock.day
		_new_day(midnight)
	if night != _mind_dark:  # horde brains: the horde learns at dawn
		_mind_dark = night
		if not night and horde_mind.enabled:
			_horde_dawn()
	if not wave.is_empty():
		stats.note_wave(wave["kind"], wave["edge"])
		var what: String = {"wanderers": "Something is stirring", "group": "Moaning", "horde": "A horde is coming"}[wave["kind"]]
		var loud_note := " Your base is loud: it's a big one." if float(wave.get("loud", 1.0)) >= 1.5 else ""  # F4
		var target := wave_target_words(wave)  # F5: where it's heading
		add_message("%s from the %s%s...%s" % [what, wave["edge"], (", heading for " + target) if target != "" else "", loud_note])
		var label: String = {"wanderers": "Wanderers", "group": "A group", "horde": "A horde"}[wave["kind"]]
		base_log.add("%s coming from the %s: %d zombies%s" % [label, wave["edge"], wave["size"],
				(", heading for " + target) if target != "" else ""], wave.get("start", player_pos))
	_radio()
	guidance.tick(TICK, clock, build, int(tally["deaths"]), player_pos)
	var dig_msg := guidance.tick_dig(clock, build, factory, milestones)  # R1a: "Dig in" (before the turret chapter)
	if dig_msg != "":
		add_message(dig_msg, 10.0)
	var defend_msg := guidance.tick_defend(clock, build, factory)  # F4: "Defend your base"
	if defend_msg != "":
		add_message(defend_msg, 10.0)
	var feed_msg := guidance.tick_feed(clock, factory)  # F6: "Live off your base"
	if feed_msg != "":
		add_message(feed_msg, 10.0)
	if ticks % TICK_RATE == 0:
		_note_goals()  # P12: once a second
	if not stats.turret_fed:
		for t: Factory.Turret in factory.turrets.values():
			if t.fed > 0:
				stats.turret_fed = true
				break
	_to_all = false
	for s: PlayerSlot in players:
		_age_messages(s, TICK)


static func _age_messages(s: PlayerSlot, dt: float) -> void:
	if s.messages.is_empty():
		return
	for m: Dictionary in s.messages:
		m["time_left"] -= dt
	s.messages = s.messages.filter(func(m: Dictionary) -> bool: return m["time_left"] > 0.0)


## M17a: the projects' work, their rewards (rain collectors, water taps) and what they say.
func _tick_projects() -> void:
	var can_work := not player.dead and not player.asleep and vehicles.driving == ""
	for e: Dictionary in projects.tick(TICK, player_pos, can_work, clock.seconds_per_hour(), power):
		var name: String = projects.cfg(e["id"]).get("name", e["id"])
		var site: Vector3 = projects.sites.get(e["id"], player_pos)
		var ph: Dictionary = projects.phases(e["id"])[e["phase"]]
		match e["kind"]:
			"started":
				add_message(e["text"], 8.0)
				base_log.add("%s: phase %d started (%s)" % [name, e["phase"] + 1, str(ph["name"]).to_lower()], site, false)
				stats.note("started %s on the %s" % [str(ph["name"]).to_lower(), name.to_lower()])
			"finished":
				add_message(e["text"], 8.0)
				base_log.add("%s: phase %d of %d done (%s)" % [name, e["phase"] + 1, projects.phases(e["id"]).size(),
						str(ph["name"]).to_lower()], site, false)
			"done":
				base_log.add("%s is running" % name, site, false)
				stats.note("got the %s running" % name.to_lower())
			"paused", "no_power":
				add_message(e["text"], 5.0)
	factory.rain_boost = projects.rain_mult()
	factory.tap_on = projects.is_done("water_tower")


## Delivers what project `id`'s current phase still needs, from your pockets and storage crates within its
## deliver_range of the site. Returns a message.
func project_deliver(id: String) -> String:
	if not projects.sites.has(id):
		return "Nothing here"
	if projects.is_done(id):
		return "Nothing more to deliver"
	if projects.missing(id).is_empty():
		return "It has everything this phase needs: start the work"
	var cfg := projects.cfg(id)
	var site: Vector3 = projects.sites[id]
	var crates := []
	for key: String in storages:
		if build.pieces.has(key) and _flat_dist(build.piece_center(key), site) <= float(cfg["deliver_range"]):
			crates.append(storages[key])
	var moved := projects.deliver(id, Stock.new(inventory, crates))
	if moved.is_empty():
		return "You have none of what it needs (pockets, or a crate within %d m)" % int(cfg["deliver_range"])
	var left := projects.missing(id)
	return "Delivered %s%s" % [_list(moved), (" · still needs " + _list(left)) if not left.is_empty() else " · ready: start the work"]


## Starts the work on project `id`'s current phase. Returns a message.
func project_start(id: String) -> String:
	var why := projects.start_work(id)
	if why != "":
		return why
	var r := float(projects.cfg(id)["work_radius"])
	if _flat_dist(projects.sites.get(id, player_pos), player_pos) > r:
		return "Work started: stand within %d m of it to keep it going" % int(r)
	return "Work started: stay within %d m. It's loud." % int(r)


## M16: "You're cold" / "You're freezing", at most once per game-hour while it lasts.
func _cold_messages() -> void:
	if player.dead or not player.is_cold():
		return
	var hour := clock.day * 24 + int(clock.time_of_day)
	if hour != _cold_hour:
		_cold_hour = hour
		add_message("You're freezing: get to a fire or a heater" if player.is_freezing() else "You're cold", 5.0)


## M16: under a roof: standing on a town floor (a house or the factory hall), as the zombies' "indoors" and
## the indoor fog go by. Upper floors: or under a ceiling you built.
func is_indoors(at: Vector3) -> bool:
	return ZombieBrain._indoors(build.pieces, at) or build.has_floor(BuildGrid.cell_at(at) + BuildGrid.UPSTAIRS)


## V29: the Director owns the one-shot dusk/night/morning state; the sim supplies shelter and player noise,
## then turns its events into presentation-neutral messages and a sting request.
func _tick_first_night() -> void:
	var sheltered := guidance.is_sheltered(build, player_pos)
	for event: Dictionary in director.first_night_events(clock, player_pos, sheltered, _player_made_noise(),
			int(tally["deaths"]), horde):
		match str(event["kind"]):
			"warning":
				add_message("It'll be dark at 21:00. Find shelter: a bed inside walls with a door", 10.0)
			"night":
				add_message("Night falls", 4.0)
				scares.fire("night", player_pos)
				var wave: Dictionary = event["wave"]
				stats.note_wave("first_night", "nearby")
				base_log.add("Night falls: %d zombies are closing in" % int(wave["size"]), player_pos)
			"morning":
				add_message("You made it to morning", 6.0)


func _player_made_noise() -> bool:
	for sound: Dictionary in noise.recent:
		if float(sound.get("age", 1.0)) > TICK or sound.get("kind", "") in ["zombie_bash", "scream"]:
			continue
		if _flat_dist(sound["pos"], player_pos) <= 4.0:
			return true
	return false


## M16: E on a stove: loads planks from your pockets and nearby crates. Returns a message.
func stove_interact(key: String) -> String:
	if not climate.stoves.has(key):
		return ""
	var n := climate.load_fuel(key, stock_at(build.piece_center(key)))
	_show_act("use")
	if n > 0:
		return "Loaded %d plank%s" % [n, "s" if n > 1 else ""]
	if climate.stoves[key]["planks"] >= int(data.seasons["stove"]["cap"]):
		return "The stove is full"
	return "No planks to burn"


## M15: the base log's new entries that happened more than radio "far" metres from you go to the HUD as
## "Radio: ..." lines, if you carry a radio.
func _radio() -> void:
	if base_log.fresh.is_empty():
		return
	var cfg: Dictionary = data.defense["radio"]
	var carried := carries_radio()
	for e: Dictionary in base_log.fresh:
		if _flat_dist(e["pos"], player_pos) > float(cfg["far"]):
			stats.note_away(e["text"], e["when"])  # P3: for the session log, radio or not
		if carried and e["radio"] and _flat_dist(e["pos"], player_pos) > float(cfg["far"]):
			radio_lines.append(e["text"])
			add_message("Radio: " + e["text"], float(cfg["seconds"]))
	base_log.fresh = []
	if radio_lines.size() > 20:
		radio_lines = radio_lines.slice(radio_lines.size() - 20)


func carries_radio() -> bool:
	return inventory.count(str(data.defense["radio"]["item"])) > 0


func _zombies_near(at: Vector3) -> String:
	var n := 0
	var r := float(data.defense["log"]["attack_radius"])
	for id: int in horde.zombies:
		if not horde.zombies[id].is_dead() and _flat_dist(horde.zombies[id].pos, at) <= r:
			n += 1
	return "1 zombie" if n == 1 else "%d zombies" % n


## M15/R1b: the base log notes a named zombie (Old Pete, the sheriff...) leaving its spot (chasing, investigating or
## breaking something): "Sheriff Dale is on the move".
func _watch_named() -> void:
	var busy := {}
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if bool(data.zombies[z.type].get("named", false)) and not z.is_dead() and z.state in [ZombieBrain.State.CHASE,
				ZombieBrain.State.INVESTIGATE, ZombieBrain.State.BREAK, ZombieBrain.State.CLIMB, ZombieBrain.State.ATTACK]:
			busy[z.type] = z.pos
	for type: String in busy:
		if not _named_busy.has(type):
			base_log.add_once("named:" + type, 120.0, "%s is on the move" % data.zombies[type]["name"], busy[type])
	_named_busy = busy


## P10: says what the last piece built taught you (Learning.news), once.
func _tick_learning() -> void:
	var news := learning.take_news()
	if news.is_empty():
		return
	var names := PackedStringArray()
	for id: String in news:
		names.append(String(data.buildables[id]["name"]))
	add_message("New to build: %s. Find it in the build menu (B)" % ", ".join(names), 8.0)


## P12: the session log's goals line: how far each Guidance chapter has got, and when it last moved (RunStats.note_goal).
func _note_goals() -> void:
	if guidance.active or guidance.completed:
		stats.note_goal("first night", Guidance.COMPLETE if guidance.completed else guidance.step(build, player_pos),
				Guidance.COMPLETE, when_text())
	if guidance.dig_active or guidance.dig_done:
		stats.note_goal("dig in", Guidance.DIG_STEPS if guidance.dig_done else guidance.dig_step(build, factory, milestones),
				Guidance.DIG_STEPS, when_text())
	if guidance.defend_active or guidance.defend_done:
		stats.note_goal("defend your base", Guidance.DEFEND_STEPS if guidance.defend_done else guidance.defend_step(build),
				Guidance.DEFEND_STEPS, when_text())
	if guidance.feed_active or guidance.feed_done:
		stats.note_goal("live off your base", Guidance.FEED_STEPS if guidance.feed_done else guidance.feed_step(),
				Guidance.FEED_STEPS, when_text())


## Co-op A: one tick of the rules that belong to one player (the active one): hotwiring, gathering, carry weight,
## warmth, window climbs, hunger and health, the gun in hand, sprint and sneak practice, the search in progress.
func _tick_player(season: Dictionary, night_now: bool) -> void:
	_tick_hotwire()
	_tick_gather()  # P5
	player.carry_ratio = carry_ratio()
	player.stamina_regen_mult = 1.0 + skills.bonus("stamina_regen")
	player.heal_mult = 1.0 + skills.bonus("heal_rate")
	var sprinted := player.sprinting and not player.asleep and player.can_sprint()
	player.warmth_rate = climate.warmth_rate(season, night_now, climate.heat_near(player_pos), is_indoors(player_pos),
			player.asleep, skills.bonus("warmth")) / clock.seconds_per_hour() if not data.seasons.is_empty() else 0.0
	_tick_window_actions()
	var was_bleeding := player.bleeding
	player.tick(TICK)
	if was_bleeding and not player.bleeding and not player.dead:
		add_message("The bleeding stopped", 3.0)  # Q5: on its own (a bandage clears it outside the tick)
	_cold_messages()
	guns.tick(TICK, inventory)
	if sprinted:
		_practice("fitness", "sprint_second", TICK)
	if player_sneaking and not player.dead and _unnoticed_zombie_near():
		_practice("sneaking", "sneak_second", TICK)
	var found := loot.tick(TICK, player_pos)
	if not found.is_empty():
		_finish_search(found)
	respawn_grace = maxf(0.0, respawn_grace - TICK)


## A zombie's attack lands on the active player: the car takes it while they're inside, otherwise they do.
func _zombie_reaches(z: ZombieBrain) -> void:
	if vehicles.driving != "":
		vehicles.damage(vehicles.driving, z.attack_damage())  # the car takes it while you're inside
		noise.emit_kind(z.pos, "zombie_bash")
	else:
		zombie_hit_player(z)


func add_message(text: String, seconds: float = 6.0) -> void:
	if _to_all:
		for s: PlayerSlot in players:
			if not s.away:
				s.messages.append({"text": text, "time_left": seconds})
		return
	messages.append({"text": text, "time_left": seconds})


## Co-op C: the active player did something the others should see their body do.
func _show_act(what: String) -> void:
	players[active].act = what
	players[active].acts += 1


## "day 2 21:40": game time, for the session log.
func when_text() -> String:
	return "day %d %s" % [clock.day, clock.clock_text()]


## The session log keeps the loudest one-off sound (new this tick) and the loudest machine or engine.
func _note_noise() -> void:
	for s: Dictionary in noise.recent:
		if s["age"] == 0.0 and stats.is_loudest_sound(s["loudness"]):
			stats.note_sound(s["kind"], s["loudness"], when_text())
	for s: Dictionary in noise.continuous:
		if stats.is_loudest_continuous(s["loudness"]):
			stats.note_continuous(s["kind"], s["loudness"], when_text())


## A one-off sound from the player ("footstep_walk", "footstep_sprint", ...; see data/noise.json).
## Footsteps get louder when you carry more than your limit, and quieter with Sneaking and Soft Step.
## Each step under a heavy load (over heavy_load of your limit) trains Strength.
func make_noise(pos: Vector3, kind: String) -> void:
	noise.emit(pos, noise_loudness(kind), kind)
	if kind.begins_with("footstep") and carry_ratio() > float(data.skills["heavy_load"]):
		_practice("strength", "heavy_step")


## How loud one of your sounds is right now (footsteps depend on load, Sneaking and Soft Step).
func noise_loudness(kind: String) -> float:
	var loudness := float(data.noise["sounds"][kind])
	if kind.begins_with("footstep") and carry_ratio() > 1.0:
		loudness += float(data.survival["carry_footstep_bonus"])
	if kind == "footstep_walk":
		loudness -= skills.bonus("walk_quiet")
	elif kind == "footstep_sprint":
		loudness -= skills.bonus("sprint_quiet")
	if kind.begins_with("footstep") or kind == "melee_hit":
		loudness -= skills.bonus("gear_quiet")  # M13: "N quieter" on gear: your footsteps and swings
	loudness -= skills.bonus("quiet_all")  # M13: the whole Night Shift set: every noise you make
	return maxf(0.0, loudness)


## Chance a zombie's hit makes you bleed: bleed_chance, less 2 points per First Aid level.
func bleed_chance() -> float:
	return maxf(0.0, float(data.survival["bleed_chance"]) - skills.bonus("bleed_cut"))


## V15: resolves one zombie hit against the held guard. Returns the outcome for headless tests and future
## presentation; the ordinary horde path uses the same method. Armour reduces the hit before the guard.
func zombie_hit_player(z: ZombieBrain) -> Dictionary:
	var damage := z.attack_damage() * maxf(0.0, 1.0 - skills.bonus("damage_cut"))
	var result: Dictionary = {"blocked": false, "parried": false, "damage": damage, "stumbled": false}
	var w: Dictionary = weapon_stats()
	if player.blocking and not guns.in_hand() and block_faces(player_facing, player_pos, z.pos) \
			and player.try_block(float(w["block_stamina"])):
		result["blocked"] = true
		result["parried"] = player.block_time <= PARRY_WINDOW
		noise.emit(player_pos, noise_loudness("block"), "block")
		_wear_block_weapon()
		if result["parried"]:
			damage = 0.0
			var parry_factor := float(z.stats.get("parry_stagger_factor", 1.0))
			z.take_hit(0.0, player_pos, PARRY_KNOCKBACK * parry_factor)
			z.stunned = maxf(z.stunned, PARRY_STUN * parry_factor)
			add_message("Parried", 0.8)
		else:
			var block_factor := float(z.stats.get("block_factor", 1.0))
			damage *= maxf(0.0, 1.0 - float(w["block_reduction"]) * block_factor)
	result["damage"] = damage
	player.damage(damage, z.type)
	note_combat()  # P12
	if damage > 0.0 and not player.dead:
		if z.stats.has("stumble_time"):
			player.stumble(float(z.stats["stumble_time"]), float(z.stats["stumble_slow"]))
			result["stumbled"] = true
		var shove := float(z.stats.get("player_knockback", 0.0))
		var away := Vector3(player_pos.x - z.pos.x, 0.0, player_pos.z - z.pos.z)
		if shove > 0.0 and away.length_squared() > 1e-6:
			player.knockback += away.normalized() * shove
	if damage > 0.0 and not player.dead and _rng.randf() < bleed_chance():
		if not player.bleeding:
			add_message("You're bleeding (H to bandage)", 4.0)
		player.start_bleeding()
	return result


## V28: brute structure strength and the crawler's refusal to attack doors are data-driven.
func zombie_structure_damage(z: ZombieBrain, key: String) -> int:
	if not build.pieces.has(key):
		return 0
	var kind := build.kind_of(build.pieces[key]["id"])
	var factor := float(z.stats.get("break_multiplier", 1.0))
	if kind == "door":
		factor = float(z.stats.get("door_break_multiplier", factor))
	return maxi(0, roundi(z.structure_damage() * factor))  # V29: scaled by the difficulty


## The attacker must be within 70 degrees of the player's flat look direction.
static func block_faces(facing: Vector3, player_at: Vector3, attacker_at: Vector3) -> bool:
	var look := Vector2(facing.x, facing.z)
	var to_attacker := Vector2(attacker_at.x - player_at.x, attacker_at.z - player_at.z)
	if look.length_squared() <= 1e-6 or to_attacker.length_squared() <= 1e-6:
		return false
	return look.normalized().dot(to_attacker.normalized()) >= cos(deg_to_rad(70.0))


## A block uses the same per-weapon wear and break path as a landed swing.
func _wear_block_weapon() -> void:
	var name := gear.weapon_name()
	match gear.wear_weapon(skills.bonus("wear_cut")):
		"worn":
			add_message("Your %s is worn out: its bonuses stop, and it'll break soon (repair kit from the Press)" % name, 6.0)
		"broke":
			add_message("Your %s broke while blocking! Find another weapon" % name, 7.0)
			noise.emit(player_pos, noise_loudness("weapon_break"), "weapon_break")
			stats.note("broke a " + name.to_lower())


func _unnoticed_zombie_near() -> bool:
	var reach := float(data.skills["sneak_range"])
	var calm := [ZombieBrain.State.IDLE, ZombieBrain.State.WANDER, ZombieBrain.State.INVESTIGATE]
	var at := player_pos
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if z.state in calm and _flat_dist(z.pos, at) <= reach:
			return true
	return false


# --- Window vaulting and glass -------------------------------------------------

## Fitness is the existing agility-like skill: 3% off per level, capped so the motion stays readable.
func vault_duration() -> float:
	return float(data.survival["vault_seconds"]) * maxf(0.65, 1.0 - skills.bonus("vault_speed"))


func vault_fraction() -> float:
	if player_vault.is_empty():
		return 0.0
	return clampf(float(player_vault["elapsed"]) / maxf(0.001, float(player_vault["duration"])), 0.0, 1.0)


## A prompt/action only counts when the player is beside the opening, not merely inside the 4 m look ray.
func window_in_reach(key: String) -> bool:
	return build.is_broken(key) and _flat_dist(player_pos, build.piece_center(key)) <= float(data.survival["vault_reach"])


## Why Space cannot begin this vault. Empty means it is legal.
func vault_reason(key: String) -> String:
	if not build.is_broken(key):
		return "Only a broken window can be climbed"
	if not window_in_reach(key):
		return "Move closer to the window"
	if not player_vault.is_empty():
		return "Already climbing"
	if player.dead or player.asleep:
		return "You can't climb now"
	if player.aiming or guns.aiming:
		return "Lower your aim before climbing"
	if guns.reloading > 0.0:
		return "Finish reloading before climbing"
	if player.swing_cooldown > 0.0:
		return "Finish the swing before climbing"
	if player.blocking:
		return "Lower your guard before climbing"
	if carry_ratio() > 1.0:
		return "Too over-encumbered to climb"
	if player.stamina < float(data.survival["vault_stamina"]):
		return "Too tired to climb"
	return ""


## Starts a deterministic crossing from the player's side of the frame to a safe point on the other side.
## Returns "" or the reason it did not start.
func start_vault(key: String) -> String:
	var why := vault_reason(key)
	if why != "":
		return why
	var piece: Dictionary = build.pieces[key]
	var center := build.piece_center(key)
	center.y = player_pos.y
	var yaw := build.yaw_for(piece["id"], piece["cell"], piece["side"])
	var normal := Basis(Vector3.UP, deg_to_rad(yaw)).z
	var side := 1.0 if (player_pos - center).dot(normal) >= 0.0 else -1.0
	var clearance := float(data.survival["vault_clearance"])
	var landing := center - normal * side * clearance
	if not player.try_vault(float(data.survival["vault_stamina"])):
		return "Too tired to climb"
	player.sprinting = false
	player.set_blocking(false)
	clearing_glass = {}
	vault_landing = Vector3.INF
	player_vault = {"key": key, "from": player_pos, "to": landing, "elapsed": 0.0, "duration": vault_duration()}
	noise.emit_kind(center, "vault")
	if build.has_shards(key):
		player.damage(float(data.survival["vault_cut_damage"]), "glass")
		if not player.dead:
			player.bleeding = true
			add_message("The glass cut you — you're bleeding (H to bandage)", 5.0)
	return ""


## Screenshot-only positioning uses the same state and curve without advancing the sim clock.
func set_vault_fraction(fraction: float) -> void:
	if not player_vault.is_empty():
		player_vault["elapsed"] = float(player_vault["duration"]) * clampf(fraction, 0.0, 1.0)
		player_pos = (player_vault["from"] as Vector3).lerp(player_vault["to"] as Vector3, vault_fraction())


## Starts clearing sharp glass. An equipped melee weapon (not bare fists or a gun in hand) is faster.
func start_clear_glass(key: String) -> String:
	if not build.is_broken(key):
		return "The window is not broken"
	if not window_in_reach(key):
		return "Move closer to the window"
	if player.dead or player.asleep:
		return "You can't clear glass now"
	if not player_vault.is_empty():
		return "Finish climbing first"
	if not build.has_shards(key):
		return "The glass is already cleared"
	if not clearing_glass.is_empty():
		return "Clearing the glass..." if clearing_glass.get("key", "") == key else "Already clearing another window"
	var duration := float(data.survival["clear_glass_seconds"])
	if guns.hands == "melee" and gear.equipped.get("weapon") is Dictionary:
		duration *= float(data.survival["clear_glass_weapon_mult"])
	clearing_glass = {"key": key, "elapsed": 0.0, "duration": duration}
	return "Clearing the glass..."


func clear_glass_fraction() -> float:
	if clearing_glass.is_empty():
		return 0.0
	return clampf(float(clearing_glass["elapsed"]) / maxf(0.001, float(clearing_glass["duration"])), 0.0, 1.0)


func _tick_window_actions() -> void:
	if not player_vault.is_empty():
		player_vault["elapsed"] = minf(float(player_vault["duration"]), float(player_vault["elapsed"]) + TICK)
		var k := smoothstep(0.0, 1.0, vault_fraction())
		player_pos = (player_vault["from"] as Vector3).lerp(player_vault["to"] as Vector3, k)
		if float(player_vault["elapsed"]) >= float(player_vault["duration"]):
			vault_landing = player_vault["to"] as Vector3
			player_pos = vault_landing
			player_vault = {}
	if clearing_glass.is_empty():
		return
	var key: String = clearing_glass["key"]
	if not build.has_shards(key) or not window_in_reach(key):
		clearing_glass = {}
		return
	clearing_glass["elapsed"] = float(clearing_glass["elapsed"]) + TICK
	if float(clearing_glass["elapsed"]) < float(clearing_glass["duration"]):
		return
	clearing_glass = {}
	if build.clear_shards(key):
		noise.emit_kind(build.piece_center(key), "glass_clear")
		add_message("Glass cleared — the frame is safe to climb", 3.0)


# --- Carrying ---------------------------------------------------------------

## Carry limit in kg: carry_base, plus 3 kg per Strength level (skills.json), plus the bag worn on back.
func carry_limit() -> float:
	var bag := str(gear.equipped.get("back", ""))
	return float(data.survival["carry_base"]) + skills.bonus("carry_kg") + data.item_value(bag, "bag")


func carry_ratio() -> float:
	return carried_kg() / carry_limit()


## What you carry in kg: your pockets' items plus the gear pieces in them (worn gear doesn't count).
func carried_kg() -> float:
	return inventory.weight(data) + gear.weight()


## V18: the right-hand inventory behind either a searched world container or a built storage crate.
func container_inventory(id: String) -> Inventory:
	if storages.has(id):
		return storages[id]
	if loot.containers.has(id) and loot.containers[id]["searched"]:
		return loot.inventory(id)
	return null


func container_gear(id: String) -> Array:
	if storage_gear.has(id):
		return storage_gear[id]
	if loot.containers.has(id) and loot.containers[id]["searched"]:
		return loot.containers[id]["gear"]
	return []


func container_exists(id: String) -> bool:
	return storages.has(id) or (loot.containers.has(id) and loot.containers[id]["searched"])


func container_in_reach(id: String) -> bool:
	if storages.has(id):
		return build.pieces.has(id) and _flat_dist(build.piece_center(id), player_pos) <= float(data.survival["crate_reach"])
	return loot.in_reach(id, player_pos)


func container_name(id: String) -> String:
	if storages.has(id):
		return "Crate"
	if id.begins_with(CORPSE):
		return "Corpse"
	if id.begins_with(TRUCK):
		return "Supply truck"  # R1b
	if loot.containers.has(id):
		var table := str(loot.containers[id]["table"])
		return "Trunk" if table == "car_trunk" else loot.display_name(id)
	return "Container"


## Moves a stack between a searched container and pockets. Taking stops at the carry limit.
## Returns {moved, left, why}; `left` is the requested amount that could not move.
func move_container_item(id: String, item: String, amount: int, to_pockets: bool) -> Dictionary:
	var box := container_inventory(id)
	if box == null:
		return {"moved": 0, "left": maxi(0, amount), "why": "Container closed"}
	if not container_in_reach(id):
		return {"moved": 0, "left": maxi(0, amount), "why": "Too far away"}
	var from := box if to_pockets else inventory
	var to := inventory if to_pockets else box
	var wanted := mini(maxi(0, amount), from.count(item))
	var allowed := wanted
	if to_pockets:
		var each := data.item_weight(item)
		if each > 0.0:
			allowed = mini(allowed, maxi(0, floori((carry_limit() - carried_kg() + 0.001) / each)))
	var moved := from.move_to(to, item, allowed)
	var left := wanted - moved
	return {"moved": moved, "left": left, "why": "Too heavy" if left > 0 and to_pockets else ""}


func can_take_container_item(id: String, item: String, amount: int) -> String:
	var box := container_inventory(id)
	if box == null:
		return "Container closed"
	if not container_in_reach(id):
		return "Too far away"
	var wanted := mini(maxi(0, amount), box.count(item))
	if wanted <= 0:
		return "Nothing to take"
	return "Too heavy" if carried_kg() + data.item_weight(item) * wanted > carry_limit() + 0.001 else ""


## Moves one rolled gear piece between a searched container and pockets.
func move_container_gear(id: String, uid: int, to_pockets: bool) -> Dictionary:
	if not container_exists(id):
		return {"moved": false, "why": "Container closed"}
	if not container_in_reach(id):
		return {"moved": false, "why": "Too far away"}
	var held := container_gear(id)
	if to_pockets:
		for i in held.size():
			var piece: Dictionary = held[i]
			if int(piece["uid"]) != uid:
				continue
			if carried_kg() + gear.piece_weight(piece) > carry_limit() + 0.001:
				return {"moved": false, "why": "Too heavy"}
			held.remove_at(i)
			gear.pieces.append(piece)
			_consider_better_gear(piece)
			return {"moved": true, "why": ""}
		return {"moved": false, "why": "Nothing to take"}
	var piece := gear.take(uid)
	if piece.is_empty():
		return {"moved": false, "why": "You don't have that"}
	held.append(piece)
	return {"moved": true, "why": ""}


## V27 (Emmitt: "we can't immediately equip items, it has to go to inventory before being equipped"): "" if
## the gear piece `uid` in the open container `id` can be worn straight into `slot` ("" = its own slot),
## otherwise why not. Worn gear doesn't count toward carry weight, so only an old piece coming off can be a
## weight problem, and that one just stays in the container instead.
func can_equip_from_container(id: String, uid: int, slot: String = "") -> String:
	if not container_exists(id):
		return "Container closed"
	if not container_in_reach(id):
		return "Too far away"
	for piece: Dictionary in container_gear(id):
		if int(piece["uid"]) != uid:
			continue
		var own := gear.slot_of(piece)
		if own == "part":
			return "Fit it on a gun"
		if slot != "" and slot != own:
			return "Doesn't fit that slot"
		return ""
	return "Nothing to take"


## V27: wears the gear piece `uid` straight out of the open container `id`. What you wore in that slot goes
## into your pockets, or back into the container if your pockets can't take it. Returns a message.
func equip_from_container(id: String, uid: int, slot: String = "") -> String:
	var why := can_equip_from_container(id, uid, slot)
	if why != "":
		return why
	var held := container_gear(id)
	var piece := {}
	for i in held.size():
		if int(held[i]["uid"]) == uid:
			piece = held[i]
			held.remove_at(i)
			break
	var own := gear.slot_of(piece)
	var old: Variant = gear.equipped.get(own)
	gear.pieces.append(piece)
	why = gear.equip(uid)
	if why != "":
		gear.take(uid)
		held.append(piece)
		return why
	if old is Dictionary and carried_kg() > carry_limit() + 0.001:
		var taken := gear.take(int((old as Dictionary)["uid"]))
		held.append(taken)
		return "Equipped %s (your %s stayed in the %s: too heavy to carry)" % [piece["name"], taken["name"],
				container_name(id).to_lower()] + _new_key(own)
	return "Equipped " + String(piece["name"]) + _new_key(own)


func can_take_container_gear(id: String, uid: int) -> String:
	if not container_exists(id):
		return "Container closed"
	if not container_in_reach(id):
		return "Too far away"
	for piece: Dictionary in container_gear(id):
		if int(piece["uid"]) == uid:
			return "Too heavy" if carried_kg() + gear.piece_weight(piece) > carry_limit() + 0.001 else ""
	return "Nothing to take"


## Takes every stack and gear piece that fits. What remains is reported for the HUD.
func take_all(id: String) -> Dictionary:
	var box := container_inventory(id)
	var out := {"items": {}, "gear": [], "not_fit": {}, "gear_not_fit": []}
	if box == null or not container_in_reach(id):
		return out
	for item: String in box.items():
		var before := box.count(item)
		var moved: Dictionary = move_container_item(id, item, before, true)
		if moved["moved"] > 0:
			out["items"][item] = moved["moved"]
		if moved["left"] > 0:
			out["not_fit"][item] = moved["left"]
	for piece: Dictionary in container_gear(id).duplicate():
		var moved := move_container_gear(id, int(piece["uid"]), true)
		if moved["moved"]:
			out["gear"].append(piece["name"])
		else:
			out["gear_not_fit"].append(piece["name"])
	return out


## Your pockets plus every storage crate within storage_range of `at`: what building and hand-feeding use.
func stock_at(at: Vector3) -> Stock:
	var crates := []
	var reach := float(data.survival["storage_range"])
	for key: String in storages:
		if build.pieces.has(key) and _flat_dist(build.piece_center(key), at) <= reach:
			crates.append(storages[key])
	return Stock.new(inventory, crates)


## Puts every building material you carry (not food, drink, bandages or bags) into a storage crate.
func deposit(key: String) -> Dictionary:
	if not storages.has(key):
		return {}
	stats.note_crate()
	var moved := {}
	for item: String in inventory.items():
		if _is_supply(item):
			continue
		moved[item] = inventory.count(item)
	if not moved.is_empty():
		inventory.take_all(moved)
		storages[key].give_all(moved)
	return moved


## Puts the debug kit in a new storage crate on a new foundation at `cell` (the start-of-game stash).
func place_start_stash(cell: Vector2i) -> String:
	var was_muted := stats.muted
	stats.muted = true  # the game set this up, not the player
	var learner := build.learning
	build.learning = null  # P10: nor did the player learn anything building it
	var key := _place_start_stash(cell)
	build.learning = learner
	stats.muted = was_muted
	return key


## Lays the town's houses (TownPlan.generate) into the build grid as if built: floors, walls, doors,
## windows and a bed per house, at full hp, free, and not counted as the player's builds.
## Containers aren't pieces: the world registers them (they need bodies). Returns pieces placed.
func place_town(plan: Dictionary) -> int:
	var was_muted := stats.muted
	stats.muted = true
	var n := 0
	for p: Dictionary in plan["pieces"]:
		build.restore(TownPlan.piece_key(p), {"id": p["id"], "cell": p["cell"], "side": p["side"],
				"hp": data.buildables[p["id"]]["hp"], "town": true})  # P3: town pieces salvage, they don't refund
		n += 1
	for b: Dictionary in plan["beds"]:
		build.restore(build.key_for("bed", b["cell"]), {"id": "bed", "cell": b["cell"], "side": b["side"],
				"hp": data.buildables["bed"]["hp"], "town": true})
		n += 1
	stats.muted = was_muted
	return n


## W1b: lays the factory hall (TownPlan.factory, in plan["factory"]) the same way: floor, walls, windows,
## and an open doorway on the road end. Returns pieces placed.
func place_factory(plan: Dictionary) -> int:
	var was_muted := stats.muted
	stats.muted = true
	var n := 0
	for p: Dictionary in plan["factory"]["pieces"]:
		build.restore(TownPlan.piece_key(p), {"id": p["id"], "cell": p["cell"], "side": p["side"],
				"hp": data.buildables[p["id"]]["hp"], "town": true})
		n += 1
	stats.muted = was_muted
	return n


## W1c: lays the town's furniture (plan["props"], and plan["factory"]["props"]) as pieces, like place_town.
## A spot is skipped if something already stands on that cell, its floor is gone, or a zombie stands in it:
## that only happens when furnishing a loaded pre-W1c save, where the player may have built in a house.
## Returns pieces placed.
func place_props(plan: Dictionary) -> int:
	var was_muted := stats.muted
	stats.muted = true
	var n := 0
	for p: Dictionary in plan["props"] + (plan.get("factory", {}) as Dictionary).get("props", []):  # W3c: suburbs have no hall
		var key := build.key_for(p["id"], p["cell"])
		if build.pieces.has(key) or not build.pieces.has("f:%d:%d" % [p["cell"].x, p["cell"].y]):
			continue
		var taken := false
		for z: ZombieBrain in horde.zombies.values():
			taken = taken or BuildGrid.world_to_cell(z.pos) == p["cell"]
		if taken:
			continue
		build.restore(key, {"id": p["id"], "cell": p["cell"], "side": p["side"], "hp": data.buildables[p["id"]]["hp"],
				"town": true})
		n += 1
	stats.muted = was_muted
	return n


## A1: the street's trash cans (StreetPlan "trash_can" items) are searchable "trash" containers, like the
## fridges. The rest of the street plan is scenery with no rule. Returns how many were registered.
func place_street(street: Dictionary) -> int:
	var n := 0
	for item: Dictionary in street["items"]:
		if item["kind"] == "trash_can":
			loot.add(item["id"], "trash", item["pos"] + Vector3(0, 0.5, 0))
			n += 1
	return n


## M17a: the industrial park (ParkPlan.generate). Lays the warehouses' pieces like place_factory unless
## `lay_pieces` is false (a save that already holds them), and always registers what isn't a piece: the
## warehouse crates (loot table "industrial"), the wrecked cars on the park road (searchable trunks, gas to
## siphon, never drivable) and the water tower's project site. Returns pieces laid.
func place_park(plan: Dictionary, lay_pieces: bool = true) -> int:
	var was_muted := stats.muted
	stats.muted = true
	var n := 0
	if lay_pieces:
		for p: Dictionary in plan["pieces"]:
			build.restore(TownPlan.piece_key(p), {"id": p["id"], "cell": p["cell"], "side": p["side"],
					"hp": data.buildables[p["id"]]["hp"], "town": true})
			n += 1
	for c: Dictionary in plan["crates"]:
		loot.add(c["id"], c["table"], park_crate_pos(c))
	for w: Dictionary in plan["wrecks"]:
		var size: Array = data.vehicles[w["type"]]["size"]
		var pos: Vector3 = w["pos"] + Vector3(0, float(size[1]) / 2.0, 0)
		loot.add(w["id"], "car_trunk", pos)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, w["id"], "fuel"])
		vehicles.add(w["id"], w["type"], pos, w["yaw"], rng.randi_range(0, 2), "Burned out: nothing left to drive", "lost")
		loot.containers[w["id"]]["pos"] = vehicles.trunk_pos(w["id"])
	projects.add_site("water_tower", plan["tower"]["pos"])
	stats.muted = was_muted
	return n


## Where a park crate stands: against its wall, like a town container (a 1.2 x 1.0 x 1.0 crate).
static func park_crate_pos(c: Dictionary) -> Vector3:
	return town_container_pos(c, 1.0, 1.0)


## M17a: the park's zombies (plan["zombies"]: shamblers and runners inside and between the warehouses).
## Only for a new game, or a save from before the park; a save brings its own back.
func spawn_park_zombies(plan: Dictionary) -> Array:
	var ids: Array = []
	var planned: Array = plan["zombies"]
	if planned.is_empty():
		return ids
	var count := difficulty.count("zombie_count", planned.size())
	for i in count:
		var pz: Dictionary = planned[i % planned.size()]
		var z := horde.spawn(pz["type"], pz["pos"])
		if i >= planned.size():
			z.pos += Vector3(float(i) / float(planned.size()) + 1.0, 0.0, 0.5)
			z.home = z.pos
			z.target_pos = z.pos
		z.facing = pz["facing"]
		ids.append(z.id)
	return ids


## W3b: downtown (DowntownPlan.generate). Lays the shops' pieces like place_park unless `lay_pieces` is false
## (a save that already holds them), and always registers what isn't a piece: every prop with a loot table as
## a container (shelves, counters, desks, gun lockers, pumps, dumpsters) and the wrecked cars on Market Street
## (searchable trunks, gas to siphon, never drivable). Returns pieces laid.
func place_downtown(plan: Dictionary, lay_pieces: bool = true) -> int:
	var was_muted := stats.muted
	stats.muted = true
	var n := 0
	if lay_pieces:
		for p: Dictionary in plan["pieces"]:
			build.restore(TownPlan.piece_key(p), {"id": p["id"], "cell": p["cell"], "side": p["side"],
					"hp": data.buildables[p["id"]]["hp"], "town": true})
			n += 1
	for pr: Dictionary in plan["props"]:
		if str(pr["table"]) != "":
			loot.add(pr["id"], pr["table"], downtown_prop_pos(pr))
	for w: Dictionary in plan["wrecks"]:
		var size: Array = data.vehicles[w["type"]]["size"]
		var pos: Vector3 = w["pos"] + Vector3(0, float(size[1]) / 2.0, 0)
		loot.add(w["id"], "car_trunk", pos)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, w["id"], "fuel"])
		vehicles.add(w["id"], w["type"], pos, w["yaw"], rng.randi_range(0, 2), "Burned out: nothing left to drive", "lost")
		loot.containers[w["id"]]["pos"] = vehicles.trunk_pos(w["id"])
	stats.muted = was_muted
	return n


## W3b: the middle of a downtown prop's box (where its container is).
static func downtown_prop_pos(pr: Dictionary) -> Vector3:
	return pr["pos"] + Vector3(0, (pr["size"] as Vector3).y / 2.0, 0)


## W3b: downtown's zombies (plan["zombies"]: two in each shop, a brute in the police station, more on the
## street). Only for a new game, or a save from before downtown; a save brings its own back.
func spawn_downtown_zombies(plan: Dictionary) -> Array:
	return spawn_park_zombies(plan)


## W3c: West and East Street's houses (SuburbPlan.generate). With `lay_pieces` (a new game, or a save from before
## them) it lays each house like place_town and place_props, but leaves a house out if any key it would take is
## in `taken` (an older save's own pieces, restored after this) or already built, and keeps the names of those in
## suburbs_skipped. Without (a save that holds them) nothing is laid. Either way it registers the trash cans
## behind the houses, and returns the plan less the skipped houses: what's there to draw and search.
func place_suburbs(plan: Dictionary, lay_pieces: bool, taken: Dictionary = {}) -> Dictionary:
	if lay_pieces:
		suburbs_skipped = []
		for h: Dictionary in plan["houses"]:
			for key: String in SuburbPlan.house_keys(plan, h["name"]):
				if taken.has(key) or build.pieces.has(key):
					suburbs_skipped.append(h["name"])
					break
	var part := SuburbPlan.without(plan, suburbs_skipped)
	if lay_pieces:
		place_town(part)
		place_props(part)
	place_street({"items": part["items"]})
	return part


## W3d: the farms and the hunting cabin (RuralPlan.generate), like place_suburbs: with `lay_pieces` it lays each
## building (house pieces, beds and furniture through place_town and place_props, the barns' walls with them),
## leaving out any that would land on `taken` keys or what's already built (rural_skipped); then it registers the
## fixtures that can be searched (barn crates, the tractors, the cabin's gun locker). Returns the plan less the
## skipped buildings.
func place_rural(plan: Dictionary, lay_pieces: bool, taken: Dictionary = {}) -> Dictionary:
	if lay_pieces:
		rural_skipped = []
		for b: String in RuralPlan.buildings(plan):
			for key: String in RuralPlan.building_keys(plan, b):
				if taken.has(key) or build.pieces.has(key):
					rural_skipped.append(b)
					break
	var part := RuralPlan.without(plan, rural_skipped)
	if lay_pieces:
		place_town(part)
		place_props(part)
	for f: Dictionary in part["fixtures"]:
		if str(f["table"]) != "":
			loot.add(f["id"], f["table"], downtown_prop_pos(f))
	return part


## The far land (FarPlan.places): its farm and huts laid like the farms, then the old railway's track wherever nothing of
## yours stands, unless `lay_pieces` is false (a save that already holds them); its wrecks and lockers either way.
## Returns the plan less what was left out.
func place_far(plan: Dictionary, lay_pieces: bool, taken: Dictionary = {}) -> Dictionary:
	if lay_pieces:
		far_skipped = []
		for b: String in RuralPlan.buildings(plan):
			for key: String in RuralPlan.building_keys(plan, b):
				if taken.has(key) or build.pieces.has(key):
					far_skipped.append(b)
					break
	var part := RuralPlan.without(plan, far_skipped)
	if lay_pieces:
		place_town(part)
		place_props(part)
		var was_muted := stats.muted
		stats.muted = true
		for r: Dictionary in part["rails"]:
			var c: Vector2i = r["cell"]
			var keys := ["o:%d:%d" % [c.x, c.y], "f:%d:%d" % [c.x, c.y]]
			if not keys.any(func(k: String) -> bool: return taken.has(k) or build.pieces.has(k)):
				build.restore(keys[0], {"id": "rail", "cell": c, "side": r["side"], "hp": data.buildables["rail"]["hp"], "town": true})
		stats.muted = was_muted
	for f: Dictionary in part["fixtures"]:
		if str(f["table"]) != "":
			loot.add(f["id"], f["table"], downtown_prop_pos(f))
	place_country(part)
	return part


## W3d: the countryside's wrecks (CountryPlan "wrecks", the same every game): each trunk can be searched.
func place_country(country: Dictionary) -> void:
	for w: Dictionary in country.get("wrecks", []):
		if w.has("id"):
			loot.add(w["id"], w["table"], w["pos"] + Vector3(0, 1.0, 0))
			salvage.wrecks[w["id"]] = str(w["type"])  # P11: and stripped for scrap


## W1b/V28: one starting zombie in each house the plan picked (plan["zombies"]), facing its front door;
## the data-driven indoor mix has more crawlers. Only a new game: a save brings its own zombies back.
func spawn_house_zombies(plan: Dictionary) -> Array:
	var ids: Array = []
	var planned: Array = plan["zombies"]
	if planned.is_empty():
		return ids
	var count := difficulty.count("zombie_count", planned.size())
	for i in count:
		var hz: Dictionary = planned[i % planned.size()]
		var z := horde.spawn_starting(hz["pos"], true)
		if i >= planned.size():
			z.pos += Vector3(0.45, 0.0, 0.45)
			z.home = z.pos
			z.target_pos = z.pos
		z.facing = hz["facing"]
		ids.append(z.id)
	return ids


## Where a town container stands: against its wall in its cell, on the floor (y = its middle).
static func town_container_pos(c: Dictionary, height: float = 1.6, depth: float = 0.7) -> Vector3:
	var g := BuildGrid.GRID
	var out := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][c["side"]] as Vector2
	var push := g / 2.0 - 0.1 - depth / 2.0 - 0.02  # to the wall's inner face
	return Vector3((c["cell"].x + 0.5) * g + out.x * push, 0.1 + height / 2.0, (c["cell"].y + 0.5) * g + out.y * push)


func _place_start_stash(cell: Vector2i) -> String:
	var kit := Inventory.new()
	kit.give_all(data.debug_kit)
	kit.give_all({"plank": 12, "nails": 8})  # pays for the foundation and crate themselves
	if build.place("foundation", cell, BuildGrid.Side.NORTH, kit) != "":
		return ""
	if build.place("storage", cell, BuildGrid.Side.WEST, kit) != "":
		return ""
	var key := build.key_for("storage", cell)
	storages[key].give_all(_counts_of(kit))
	storages[key].add(str(data.defense["radio"]["item"]), 1)  # M15: the handheld radio
	return key


## Storage crates within arm's reach (crate_reach) of `at`, nearest first: what the inventory screen shows.
func crates_near(at: Vector3) -> Array:
	var reach := float(data.survival["crate_reach"])
	var found := []
	for key: String in storages:
		if build.pieces.has(key):
			var d := _flat_dist(build.piece_center(key), at)
			if d <= reach:
				found.append([d, key])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found.map(func(e: Array) -> String: return e[1])


## V34 (Emmitt: "skins for the items dropped, also allow placing items"): a dropped or placed thing lies in the
## world as itself (kind "item": one item stack or one gear piece, drawn with its own model and turned to `yaw`),
## not in a bag. Death bags stay bags (kind "bag"). Both live in `bags`, are picked up with E (take_bag) and saved.
const ITEM := "item"
const BAG := "bag"
const DROP_AHEAD := 0.55   # how far in front of your feet a dropped thing lands
const STACK_REACH := 0.45  # a drop this close to the same item lying there joins its stack
const PLACE_REACH := 3.0   # how far from your feet (across the floor) you can place something
const PLACE_HEIGHT := 2.4  # and how high above them (a shelf, a counter, a table)


## Drops items from your pockets on the floor in front of you, as themselves; the same item dropped on the
## same spot again joins that stack. Pick it back up with E. Returns a message.
func drop_items(item: String, amount: int) -> String:
	var n := mini(amount, inventory.count(item))
	if n <= 0:
		return "Nothing to drop"
	inventory.remove(item, n)
	var at := _drop_spot()
	for lying: Dictionary in bags:
		if lying.get("kind", BAG) == ITEM and lying["gear"].is_empty() and lying["items"].has(item) \
				and at.distance_to(lying["pos"]) <= STACK_REACH:
			lying["items"][item] = int(lying["items"][item]) + n
			return "Dropped %d %s" % [n, data.item_name(item)]
	_lay(at, player_yaw(), {item: n}, [])
	return "Dropped %d %s" % [n, data.item_name(item)]


## M13: drops a gear piece from your pockets on the floor in front of you (V34: as itself). Returns a message.
func drop_gear(uid: int) -> String:
	var piece := gear.take(uid)
	if piece.is_empty():
		return "Nothing to drop"
	_lay(_drop_spot(), player_yaw(), {}, [piece])
	return "Dropped " + piece["name"]


## V34: puts one `item` from your pockets exactly at `at` (a surface the world found under your crosshair),
## turned to `yaw` radians. Returns "" or why not.
func place_item(item: String, at: Vector3, yaw: float) -> String:
	if inventory.count(item) <= 0:
		return "No %s left" % data.item_name(item).to_lower()
	var why := _why_not_place(at)
	if why != "":
		return why
	inventory.remove(item, 1)
	_lay(at, yaw, {item: 1}, [])
	return ""


## V34: puts a gear piece from your pockets exactly at `at`, turned to `yaw`. Returns "" or why not.
func place_gear(uid: int, at: Vector3, yaw: float) -> String:
	if gear.find(uid).is_empty():
		return "That's not in your pockets"
	var why := _why_not_place(at)
	if why != "":
		return why
	_lay(at, yaw, {}, [gear.take(uid)])
	return ""


func _why_not_place(at: Vector3) -> String:
	if not at.is_finite():
		return "Nowhere to put it"
	if not player_vault.is_empty() or vehicles.driving != "" or player.dead:
		return "Not now"
	if _flat_dist(at, player_pos) > PLACE_REACH or at.y - player_pos.y > PLACE_HEIGHT:
		return "Too far away"
	return ""


## V34: which way you face, as a yaw in radians (0 = north, -Z), for things you drop.
func player_yaw() -> float:
	return atan2(-player_facing.x, -player_facing.z)


func _drop_spot() -> Vector3:
	var ahead := Vector3(player_facing.x, 0.0, player_facing.z)
	ahead = ahead.normalized() * DROP_AHEAD if ahead.length_squared() > 1e-6 else Vector3.ZERO
	return player_pos + ahead


func _lay(at: Vector3, yaw: float, items: Dictionary, pieces: Array) -> void:
	bags.append({"id": _next_bag, "pos": at, "items": items, "gear": pieces, "kind": ITEM, "yaw": yaw})
	_next_bag += 1


## V34: what you see when you look at bag `id` lying on the ground: "Your bag", a gear piece's name, or
## "12 Nails". "" if there's no such bag.
func lying_name(id: int) -> String:
	for lying: Dictionary in bags:
		if lying["id"] != id:
			continue
		if lying.get("kind", BAG) != ITEM:
			return "Your bag"
		if not (lying["gear"] as Array).is_empty():
			return str(lying["gear"][0].get("name", "Gear"))
		var item := lying_look(lying)
		var n := int(lying["items"].get(item, 0))
		return data.item_name(item) if n == 1 else "%d %s" % [n, data.item_name(item)]
	return ""


## V34: what a thing lying on the ground is: its item id, or a gear piece's base, for its model and name.
static func lying_look(lying: Dictionary) -> String:
	if lying.get("kind", BAG) != ITEM:
		return BAG
	if not (lying["gear"] as Array).is_empty():
		return str(lying["gear"][0].get("base", ""))
	return str((lying["items"] as Dictionary).keys()[0]) if not (lying["items"] as Dictionary).is_empty() else ""


func equip_gear(uid: int) -> String:
	var piece := gear.find(uid)
	if piece.is_empty():
		return "You don't have that"
	if gear.slot_of(piece) == "part":
		return "Select a firearm, then fit this part in its modding panel"
	var why := can_equip_gear(uid, gear.slot_of(piece))
	if why != "":
		return why
	why = gear.equip(uid)
	if why != "":
		return why
	stats.note_gear_equipped("%s (%s)" % [piece["name"], piece["rarity"]])
	if guidance.better_gear_uid == uid:
		guidance.clear_better_gear()
	return "Equipped " + piece["name"] + _new_key(gear.slot_of(piece))


## A weapon you put on must be on a number key: if its slot is on none, it takes the first empty one. " (key 8)" or "".
func _new_key(slot: String) -> String:
	var i := hotbar.give_key(slot)
	return " (key %s)" % Hotbar.key_name(i) if i != -1 else ""


## Puts a weapon you wear, carry, or see in the open container `container_id` on hands key `i`: its slot goes on the
## key, and a weapon you weren't wearing is put on, so the key draws the one you picked. Returns the message.
func key_weapon(i: int, uid: int, container_id: String = "") -> String:
	var piece := gear.find(uid)
	var boxed := false
	if piece.is_empty():
		for held: Dictionary in container_gear(container_id):
			if int(held["uid"]) == uid:
				piece = held
				boxed = true
	var slot := gear.slot_of(piece) if not piece.is_empty() else ""
	if not Hotbar.WEAPON_SLOTS.has(slot):
		return "Only weapons, food, drink and bandages go on the hotbar"
	if not gear.is_equipped(uid):
		var why := can_equip_from_container(container_id, uid, slot) if boxed else can_equip_gear(uid, slot)
		if why != "":
			return why
	var why_key := hotbar.assign(i, Hotbar.slot_entry(slot))
	if why_key != "":
		return why_key
	if not gear.is_equipped(uid):
		if boxed:
			equip_from_container(container_id, uid, slot)
		else:
			equip_gear(uid)
	return "%s is on key %s" % [piece["name"], Hotbar.key_name(i)]


## Y: wear the last acquired piece that was an upgrade. It is compared again, so changing gear cannot
## accidentally replace a newer, better piece with an old suggestion.
func quick_equip_better() -> String:
	var uid := guidance.better_gear_uid
	var piece := gear.find(uid)
	if uid < 0 or piece.is_empty() or gear.is_equipped(uid):
		guidance.clear_better_gear()
		return "No better gear ready"
	var slot := gear.slot_of(piece)
	var value: Variant = gear.equipped.get(slot)
	var current: Dictionary = value if value is Dictionary else {}
	if not gear.is_better(piece, current):
		guidance.clear_better_gear()
		return "That piece is no longer better"
	return equip_gear(uid)


func _consider_better_gear(piece: Dictionary) -> void:
	var slot := gear.slot_of(piece)
	var value: Variant = gear.equipped.get(slot)
	var current: Dictionary = value if value is Dictionary else {}
	if gear.is_better(piece, current):
		guidance.note_better_gear(int(piece["uid"]))


## Checks a drag from pockets onto a character slot without changing either side.
func can_equip_gear(uid: int, slot: String) -> String:
	var piece := gear.find(uid)
	if piece.is_empty() or gear.is_equipped(uid):
		return "You don't have that"
	if gear.slot_of(piece) != slot or slot == "part":
		return "Doesn't fit that slot"
	var old: Variant = gear.equipped.get(slot)
	var final_kg := carried_kg() - gear.piece_weight(piece)
	if old is Dictionary:
		final_kg += gear.piece_weight(old)
	var had := gear.equipped.has(slot)
	gear.equipped[slot] = piece
	var limit := carry_limit()
	if had:
		gear.equipped[slot] = old
	else:
		gear.equipped.erase(slot)
	# only refuse when the swap makes you heavier: putting on what you carry always lightens your pockets
	return "Too heavy" if final_kg > limit + 0.001 and final_kg > carried_kg() + 0.001 else ""


func equip_gear_to_slot(uid: int, slot: String) -> String:
	var why := can_equip_gear(uid, slot)
	return why if why != "" else equip_gear(uid)


## Wears one stackable bag item on the back. The old bag goes to pockets.
func equip_bag(item: String) -> String:
	if data.item_value(item, "bag") <= 0.0:
		return "That isn't a bag"
	if inventory.count(item) <= 0:
		return "You don't have that"
	var old := str(gear.equipped.get("back", ""))
	var final_kg := carried_kg() - data.item_weight(item) + data.item_weight(old)
	var had := gear.equipped.has("back")
	gear.equipped["back"] = item
	var limit := carry_limit()
	if had:
		gear.equipped["back"] = old
	else:
		gear.equipped.erase("back")
	if final_kg > limit + 0.001:
		return "Too heavy"
	inventory.remove(item, 1)
	gear.equipped["back"] = item
	stats.note_gear_equipped(data.item_name(item))
	var suffix := _stow_bag(old)
	return "Equipped %s%s" % [data.item_name(item), suffix]


func can_equip_item(item: String, slot: String) -> String:
	if slot != "back" or data.item_value(item, "bag") <= 0.0:
		return "Doesn't fit that slot"
	if inventory.count(item) <= 0:
		return "You don't have that"
	var old := str(gear.equipped.get("back", ""))
	var final_kg := carried_kg() - data.item_weight(item) + data.item_weight(old)
	var had := gear.equipped.has("back")
	gear.equipped["back"] = item
	var limit := carry_limit()
	if had:
		gear.equipped["back"] = old
	else:
		gear.equipped.erase("back")
	return "Too heavy" if final_kg > limit + 0.001 else ""


func equip_item_to_slot(item: String, slot: String) -> String:
	var why := can_equip_item(item, slot)
	return why if why != "" else equip_bag(item)


func unequip_gear(slot: String) -> String:
	var why := can_unequip_gear(slot)
	if why != "":
		return why
	if slot == "back":
		return _unequip_bag()
	var piece: Dictionary = gear.equipped.get(slot, {})
	why = gear.unequip(slot)
	return why if why != "" else "Took off " + piece["name"]


func can_unequip_gear(slot: String) -> String:
	if not gear.equipped.has(slot):
		return "Nothing there"
	var value: Variant = gear.equipped[slot]
	if slot == "back":
		var bag := str(value)
		gear.equipped.erase(slot)
		var fits := carried_kg() + data.item_weight(bag) <= carry_limit() + 0.001
		gear.equipped[slot] = value
		return "" if fits else "Too heavy"
	if not value is Dictionary:
		return "Nothing there"
	gear.equipped.erase(slot)
	var fits := carried_kg() + gear.piece_weight(value) <= carry_limit() + 0.001
	gear.equipped[slot] = value
	return "" if fits else "Too heavy"


func _unequip_bag() -> String:
	var item := str(gear.equipped.get("back", ""))
	if item == "":
		return "Nothing there"
	gear.equipped.erase("back")
	var suffix := _stow_bag(item)
	return "Took off %s%s" % [data.item_name(item), suffix]


## Returns a message suffix. The capacity bonus is already whatever the currently worn bag supplies.
func _stow_bag(item: String) -> String:
	if item == "":
		return ""
	inventory.add(item, 1)
	return ""


## Screen-local number-key and hotbar-drop rule.
func assign_hotbar_item(i: int, item: String) -> String:
	if inventory.count(item) <= 0:
		return "Click an item in your pockets first"
	return hotbar.assign(i, Hotbar.item_entry(item))


## Repairs a piece (carried or worn) to mint with one repair kit from your pockets. Trains Mechanics
## and (V10) Maintenance.
func repair_gear(uid: int) -> String:
	var why := gear.repair(uid, inventory)
	if why != "":
		return why
	_practice("mechanics", "repair")
	_practice("maintenance", "repair")
	return "Repaired " + gear.find(uid)["name"]


# --- Eating, drinking, first aid, sleep -----------------------------------------

## True if `item` can be used from the inventory screen (food, drink, a bandage or, since F6, a med kit).
func can_use(item: String) -> bool:
	return (data.item_value(item, "food") > 0.0 or data.item_value(item, "water") > 0.0
			or data.item_value(item, "bandage") > 0.0 or data.item_value(item, "heal") > 0.0
			or str(data.items.get(item, {}).get("throwable", "")) != "")


## Uses one of a particular item from your pockets: eat or drink it, or put on a bandage.
func use_item(item: String) -> String:
	if inventory.count(item) <= 0:
		return "You don't have that"
	if data.item_value(item, "bandage") > 0.0:
		return use_bandage()
	if data.item_value(item, "heal") > 0.0:
		return use_medkit(item)
	if str(data.items[item].get("throwable", "")) != "":
		return ready_throwable(item)
	var food := data.item_value(item, "food")
	var water := data.item_value(item, "water")
	if food <= 0.0 and water <= 0.0:
		return "Can't use %s" % data.item_name(item)
	inventory.remove(item, 1)
	player.consume(food, water)
	guidance.note_consumed(food, water)
	return "%s %s" % ["Ate" if food >= water else "Drank", data.item_name(item)]



## Eats the most filling food you carry. Returns a message for the HUD.
func eat_best() -> String:
	return _consume_best("food", "Nothing to eat")


func drink_best() -> String:
	return _consume_best("water", "Nothing to drink")


func use_bandage() -> String:
	if not player.bleeding:
		if player.health < player.max_health - 0.5 and inventory.count("medkit") > 0:
			return use_medkit("medkit")  # F6: H when hurt but not bleeding uses a med kit
		return "Not bleeding"
	if not inventory.remove("bandage", 1):
		return "No bandages"
	player.bleeding = false
	var heal := skills.bonus("bandage_heal")
	player.health = minf(player.max_health, player.health + heal)
	_practice("first_aid", "bandage")
	return "Bandaged" + ((" (+%d health)" % roundi(heal)) if heal > 0.0 else "")


## F6: uses a med kit (an item with "heal"): that much health back and any bleeding stopped. Returns the message.
func use_medkit(item: String) -> String:
	if player.health >= player.max_health - 0.5 and not player.bleeding:
		return "You're not hurt"
	if not inventory.remove(item, 1):
		return "No med kits"
	var heal := data.item_value(item, "heal") + skills.bonus("bandage_heal")
	player.health = minf(player.max_health, player.health + heal)
	player.bleeding = false
	_practice("first_aid", "bandage")
	return "Used a %s (+%d health)" % [data.item_name(item).to_lower(), roundi(heal)]


## Sleep in the bed `key`: it becomes your respawn point. Returns "" or why not.
func sleep_in(key: String) -> String:
	if not build.pieces.has(key) or build.kind_of(build.pieces[key]["id"]) != "bed":
		return "No bed"
	guidance.note_bed()
	spawn_point = build.piece_center(key) + Vector3(1.2, 0, 0)
	spawn_point.y = BuildGrid.level_of(build.pieces[key]["cell"]) * BuildGrid.STOREY
	if spawn_point.y > 0.0:  # upstairs: on the floor, not beside it
		spawn_point = BuildGrid.cell_mid(build.pieces[key]["cell"], build.foundation_top() + 0.6)
	if player.energy >= float(data.survival["sleep_below_energy"]):
		return "Not tired. You'll wake up here if you die"
	if player.bleeding:
		return "You're bleeding. Bandage first (H)"  # Q5: bleeding would wake you the same tick
	player.sleep()
	for s: PlayerSlot in players:
		if not s.away and not s.stats.asleep:
			return "The night goes by fast once %s is in bed too" % (s.name if s.name != "" else "everyone")
	return ""


func _consume_best(key: String, none: String) -> String:
	var best := ""
	for item: String in inventory.items():
		if data.item_value(item, key) > (data.item_value(best, key) if best != "" else 0.0):
			best = item
	if best == "":
		return none
	inventory.remove(best, 1)
	var food := data.item_value(best, "food")
	var water := data.item_value(best, "water")
	player.consume(food, water)
	guidance.note_consumed(food, water)
	return "%s %s" % ["Ate" if key == "food" else "Drank", data.item_name(best)]


func _is_supply(item: String) -> bool:
	for key: String in ["food", "water", "bandage", "bag", "heal"]:
		if data.item_value(item, key) > 0.0:
			return true
	return false


# --- Doors and repair ---------------------------------------------------------

## Opens or closes a door (a little noise). Returns a message. S3: `from` is where the opener stands, so
## the door swings away from them (see BuildGrid.toggle_door).
func toggle_door(key: String, from: Vector3 = Vector3.INF) -> String:
	if not build.pieces.has(key) or build.kind_of(build.pieces[key]["id"]) != "door":
		return ""
	if automation.is_locked(key):
		return "Locked by a sensor until it clears"
	var open := build.toggle_door(key, from)
	_show_act("use")
	noise.emit_kind(build.piece_center(key), "door")
	return "Door opened" if open else "Door closed"


## Repairs a piece with materials from your pockets and nearby crates. Returns "" or why not.
func repair(key: String) -> String:
	if not build.pieces.has(key):
		return "Nothing to repair"
	var why := build.repair(key, stock_at(build.piece_center(key)), skills.bonus("repair_discount"))
	if why == "":
		_practice("mechanics", "repair")
		_practice("building", "repair")
	return why


## What repairing piece `key` costs you now (Building makes it cheaper).
func repair_cost(key: String) -> Dictionary:
	return build.repair_cost(key, skills.bonus("repair_discount"))


# --- Automated defense (M15) ------------------------------------------------------

## E on a turret: loads its ammo (pockets and nearby crates), then attaches a suppressor or scope from your
## pockets to an empty slot. Returns a message.
func turret_interact(cell: Vector2i, at: Vector3) -> String:
	var t: Factory.Turret = factory.turrets.get(cell)
	if t == null:
		return ""
	var said := PackedStringArray()
	var moved := factory.hand_interact(cell, stock_at(at))
	_show_act("use")
	if not moved["fed"].is_empty():
		said.append("Loaded " + _list(moved["fed"]))
	for slot: String in data.defense["turret_parts"]:
		if t.parts.has(slot):
			continue
		for p: Dictionary in gear.pieces:
			if gear.slot_of(p) == "part" and str(gear.part_def(p).get("slot", "")) == slot:
				t.parts[slot] = gear.take(int(p["uid"]))
				said.append("Fitted the " + String(p["name"]))
				break
	if said.is_empty():
		return "Nothing to load (needs %s)" % String(data.item_name(t.ammo_item)).to_lower()
	return " · ".join(said)


## Picks the action a sensor runs. "" or why not.
func set_sensor_action(key: String, action: String) -> String:
	return automation.set_action(key, action)


## E on a floodlight: only when a sensor says, or every night.
func toggle_floodlight(key: String) -> String:
	return automation.toggle_floodlight(key)


## E on a noisemaker: sets it off by hand (if it's charged and has power).
func fire_noisemaker(key: String) -> String:
	if not automation.noisemakers.has(key):
		return ""
	var n: Dictionary = automation.noisemakers[key]
	if n["blare"] > 0.0:
		return "It's already going"
	if n["recharge"] > 0.0:
		return "Recharging: %d s" % ceili(n["recharge"])
	return "Noisemaker going off" if automation.fire_noisemaker(key) else "No power for it"


## E on a sprung bear trap: sets it again.
func reset_trap(key: String) -> String:
	var why := defense.reset_trap(key)
	return "Bear trap set" if why == "" else why


## The screen keeps a local handle. Only plain values cross the link, and the host
## checks the installed piece, live stock, capacity and the acting player's pockets.
func move_factory_stock(key: String, id: String, slot: String, item: String, loading: bool, amount: int, nearby: bool) -> int:
	var target := FactoryAccess.new(self, key)
	if target.id != id or not target.valid():
		return 0
	return target.move(slot, item, loading, amount, nearby)


## An old Fit click must never take a part just fitted by someone else.
func set_turret_part(key: String, id: String, slot: String, uid: int, fit: bool) -> String:
	var target := FactoryAccess.new(self, key)
	var part := target.attachment(slot)
	if target.id != id or part.is_empty() or int(part.uid) != uid or factory.turrets[target.cell].parts.has(slot) == fit:
		return "Attachment changed. Check the slot and try again."
	return target.toggle_attachment(slot)


## E on a machine: take what it made and load it from your pockets and nearby crates (Factory.hand_interact).
## Taking a planter's vegetables trains Farming.
func machine_interact(cell: Vector2i, at: Vector3) -> Dictionary:
	var moved := factory.hand_interact(cell, stock_at(at))
	_show_act("use")
	var m: Factory.Machine = factory.machines.get(cell)
	if m != null and m.id == "planter" and not moved["took"].is_empty():
		_practice("farming", "harvest")
	return moved


# --- Fuel ---------------------------------------------------------------------

func clock_daylight() -> float:
	return clock.daylight()


## Registers a town car: its gas (fixed by the world seed and the car's id) and whether it's a wreck.
## car_0 always drives, so there's one to find near the start.
func add_car(id: String, type: String = "sedan", pos: Vector3 = Vector3.ZERO, yaw: float = 0.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_rng.seed, id, "fuel"])
	var fuel := rng.randi_range(int(data.survival["car_fuel_min"]), int(data.survival["car_fuel_max"]))
	var wreck := ""
	if id != "car_0" and rng.randf() < float(data.survival["car_wreck_chance"]):
		wreck = ["Flat tyres", "The engine won't turn over", "Smashed up too badly"][rng.randi_range(0, 2)]
	if pos == Vector3.ZERO and loot.containers.has(id):
		pos = loot.containers[id]["pos"]  # registered without a spot: where its trunk is
	# Its key (Zomboid style): in the ignition, the glovebox (search the car), the nearest house, or lost.
	# car_0's is always in its glovebox, so a new game teaches you to look.
	var r := rng.randf()
	var key_in := "glovebox" if id == "car_0" else ("ignition" if r < 0.25 else ("glovebox" if r < 0.6 else ("house" if r < 0.85 else "lost")))
	vehicles.add(id, type, pos, yaw, fuel, wreck, key_in)
	if loot.containers.has(id):
		loot.containers[id]["pos"] = vehicles.trunk_pos(id)
	var key := {Vehicles.key_item(id): 1}
	if key_in == "glovebox" and loot.containers.has(id):
		loot.add_extra(id, key)
	elif key_in == "house":
		var house := _nearest_house(pos)
		if house != "":
			loot.add_extra(house, key)
		else:
			vehicles.cars[id]["key_in"] = "lost"


func _nearest_house(pos: Vector3) -> String:
	var best := ""
	var best_d := INF
	for cid: String in loot.containers:
		if cid.begins_with("house_"):
			var d := _flat_dist(loot.containers[cid]["pos"], pos)
			if d < best_d:
				best_d = d
				best = cid
	return best


## Siphons every whole gas can's worth out of a car into your pockets (a sloshing noise). Returns a message.
func siphon(id: String) -> String:
	if not vehicles.cars.has(id):
		return "No fuel tank"
	if _flat_dist(vehicles.cars[id]["pos"], player_pos) > float(data.survival["search_range"]) + 2.5:
		return "Too far away"
	var cans := vehicles.siphon(id)
	if cans <= 0:
		return "The tank is dry"
	inventory.add("gas_can", cans)
	noise.emit(player_pos, float(data.survival["siphon_noise"]), "siphon")
	stats.note("siphoned gas from a " + str(vehicles.cars[id].get("type", "car")))
	return "Siphoned %d gas can%s" % [cans, "s" if cans > 1 else ""]


# --- Driving ------------------------------------------------------------------

## Gets into car `id`. Returns "" or why not.
func enter_car(id: String) -> String:
	if player.dead:
		return "You're dead"
	var why := vehicles.enter(id)
	if why == "":
		player_pos = vehicles.cars[id]["pos"]  # you're in the car now: zombies come for it
		var c: Dictionary = vehicles.cars[id]
		c["running"] = c["fuel"] > 0.0 and vehicles.can_start(id, inventory)  # no key, no engine
		if not vehicles.can_start(id, inventory) and not _told_no_key.has(id):
			_told_no_key[id] = true  # once per car, so it doesn't nag every time you sit in it
			add_message(NO_KEY_MESSAGE, 8.0)
		stats.note("got in a " + str(c.get("type", "car")))
	return why


## R while sitting in a car you have no key for: hotwire it. Needs Mechanics (data/skills.json
## hotwire_level); higher levels are quicker. Makes a little noise. Returns "" or why not.
func hotwire() -> String:
	var id := vehicles.driving
	if id == "":
		return "Not in a car"
	if vehicles.can_start(id, inventory):
		return "You don't need to: you can start this one"
	var need := int(data.skills["hotwire_level"])
	var lv := skills.level("mechanics")
	if lv < need:
		return "You don't know how to hotwire a car (needs Mechanics %d)" % need
	if vehicles.hotwire_left <= 0.0:
		vehicles.hotwire_left = maxf(float(data.skills["hotwire_min_seconds"]),
				float(data.skills["hotwire_seconds"]) - float(data.skills["hotwire_seconds_per_level"]) * (lv - need))
		noise.emit(vehicles.cars[id]["pos"], float(data.skills["hotwire_noise"]), "hotwire")
	return ""


func _tick_hotwire() -> void:
	if vehicles.hotwire_left <= 0.0 or vehicles.driving == "":
		return
	vehicles.hotwire_left -= TICK
	if vehicles.hotwire_left > 0.0:
		return
	vehicles.hotwire_left = 0.0
	var c: Dictionary = vehicles.cars[vehicles.driving]
	c["hotwired"] = true
	c["running"] = c["fuel"] > 0.0
	_practice("mechanics", "hotwire")
	add_message("Hotwired. The engine coughs into life" if c["running"] else "Hotwired, but the tank is empty", 4.0)


## Gets out; you end up beside the driver's door. Returns where you stand.
func exit_car() -> Vector3:
	var id := vehicles.exit()
	if id == "":
		return player_pos
	player_pos = vehicles.exit_pos(id)
	return player_pos


## The world reports the car you're driving each physics step: you're where the car is (so zombies come
## for the car), fuel burns, and the trunk moves with it.
func car_moved(pos: Vector3, yaw: float, speed: float) -> void:
	var id := vehicles.driving
	if id == "":
		return
	vehicles.moved(id, pos, yaw, speed)
	player_pos = pos
	if loot.containers.has(id):
		loot.containers[id]["pos"] = vehicles.trunk_pos(id)


## Co-op C: the things below used to be done by the drawing code straight on the build grid, the generators, the hotbar
## and so on. They're here so everything a player does goes through one SimWorld method, which a joiner's copy
## (GuestWorld) sends to the host.

## Builds piece `id`, paid from your pockets and the crates near `at`. Returns "" or why not.
func place_piece(id: String, cell: Vector2i, side: int, at: Vector3) -> String:
	return build.place(id, cell, side, stock_at(at))


## Builds `id` on each of `cells` that will take it (a row, a big foundation), nearest first. An upper floor may hang
## on one built in the same go, so what didn't hold is tried again. {"built": the cells, "why": why the first of the
## others wasn't built}.
func place_pieces(id: String, cells: Array, side: int, at: Vector3) -> Dictionary:
	var built := []
	var left := cells.duplicate()
	var why := ""
	while not left.is_empty():
		var again := []
		why = ""
		for cell: Vector2i in left:
			var no := build.place(id, cell, side, stock_at(at))
			if no == "":
				built.append(cell)
				continue
			again.append(cell)
			why = no if why == "" else why
		if again.size() == left.size():
			break
		left = again
	return {"built": built, "why": why}


## Takes down each of `keys` that can come down, the last built of a hanging floor first. {"taken": how many, "back":
## the materials, "to_crate", "why"}.
func take_down_all(keys: Array) -> Dictionary:
	var out := {"taken": 0, "back": {}, "to_crate": false, "why": ""}
	var left := keys.duplicate()
	while not left.is_empty():
		var again := []
		out["why"] = ""
		for key: String in left:
			var down := take_down(key)
			if down["why"] != "":
				again.append(key)
				out["why"] = down["why"] if out["why"] == "" else out["why"]
				continue
			out["taken"] += 1
			out["to_crate"] = out["to_crate"] or down["to_crate"]
			for item: String in down["back"]:
				out["back"][item] = int(out["back"].get(item, 0)) + int(down["back"][item])
		if again.size() == left.size():
			break
		left = again
	return out


## Takes piece `key` down; its materials go into the nearest crate, else your pockets. Returns {"why": "" or why not,
## "id", "back": the materials, "to_crate", "held": loose contents returned to pockets}.
func take_down(key: String) -> Dictionary:
	if not build.pieces.has(key):
		return {"why": "It's already gone", "id": "", "back": {}, "to_crate": false, "held": {}}
	var piece: Dictionary = build.pieces[key]
	var back := {} if build.is_broken(key) else build.refund_for(piece)
	var held := {}
	if build.kind_of(piece["id"]) in FactoryAccess.KINDS + ["belt"]:
		held = factory.contents_at(piece["cell"])
	var refund := stock_at(build.piece_center(key))
	refund.refund_to_storage = true  # refunds go back in the crate, not your back
	var lots := 0
	for id: String in power.wires_on(key):
		lots += int(power.wires[id][2])
	var why := build.remove(key, refund)
	if why == "":
		stats.note_removed(piece["id"])  # P12
		var wire := power.wire_cost(lots)  # its power lines went with it
		refund.give_all(wire)
		back = back.duplicate()
		for item: String in wire:
			back[item] = int(back.get(item, 0)) + int(wire[item])
	return {"why": why, "id": piece["id"], "back": back, "to_crate": not refund.crates.is_empty(),
			"held": held if why == "" else {}}


## Joins pieces `a` and `b` with a power line, paid for from your pockets and the crates near `at`. "" or why not.
func connect_power(a: String, b: String, at: Vector3) -> String:
	var why := power.wire_why(a, b)
	if why == "":
		why = wire_short(power.metres(a, b), at)
	if why != "":
		return why
	var lots := power.wire_lots(power.metres(a, b))
	stock_at(at).take_all(power.wire_cost(lots))
	power.lay_wire(a, b, lots)
	learning.note_built("power_line")
	_show_act("use")
	return ""


## What a power line `length` metres long needs that you haven't got ("" = nothing).
func wire_short(length: float, at: Vector3) -> String:
	var cost := power.wire_cost(power.wire_lots(length))
	if stock_at(at).has_all(cost):
		return ""
	var parts := PackedStringArray()
	for item: String in cost:
		parts.append("%d %s" % [cost[item], data.item_name(item).to_lower()])
	return "%d m of wire takes %s" % [ceili(length), " and ".join(parts)]


## Takes off the power line between `a` and `b`, or every line on `a` if `b` is "". What they took comes back to the
## nearest crate, else your pockets. Returns {"cut": how many, "back": the materials}.
func disconnect_power(a: String, b: String, at: Vector3) -> Dictionary:
	var cut := 0
	var lots := 0
	for id: String in power.wires_on(a).duplicate():
		if b == "" or power.far_end(id, a) == b:
			lots += power.cut_wire(id)
			cut += 1
	var back := power.wire_cost(lots)
	if not back.is_empty():
		var stock := stock_at(at)
		stock.refund_to_storage = true
		stock.give_all(back)
	if cut > 0:
		_show_act("use")
	return {"cut": cut, "back": back}


## Loads fuel into generator `key`; returns how many went in.
func load_generator(key: String) -> int:
	if not build.pieces.has(key):
		return 0
	_show_act("use")
	return power.load_fuel(key, stock_at(build.piece_center(key)))


## You looked at piece `id` in the build menu: its NEW badge goes.
func seen_piece(id: String) -> void:
	learning.seen(id)


## Puts piece `id` on number key `i` of the build bar.
func assign_build_piece(i: int, id: String) -> String:
	return hotbar.assign(i, Hotbar.build_entry(id))


func wake_up() -> void:
	player.wake()


## Time runs fast only once every player in the game is asleep (co-op C: one still up would live through it).
func all_asleep() -> bool:
	for s: PlayerSlot in players:
		if not s.away and not s.stats.asleep:
			return false
	return true


## The headlights of the car you're in.
func toggle_car_lights() -> void:
	if vehicles.driving != "":
		vehicles.cars[vehicles.driving]["lights"] = not vehicles.cars[vehicles.driving]["lights"]


func honk() -> void:
	if vehicles.driving != "":
		noise.emit_kind(vehicles.cars[vehicles.driving]["pos"], "horn")


func refuel_car(id: String) -> String:
	if not vehicles.cars.has(id):
		return "No fuel tank"
	return vehicles.refuel(id, inventory)


## Repairs a car with a metal plate and nails from your pockets and nearby crates. Returns "" or why not.
func repair_car(id: String) -> String:
	if not vehicles.cars.has(id):
		return "Nothing to repair"
	var why := vehicles.repair(id, stock_at(vehicles.cars[id]["pos"]))
	if why == "":
		_practice("mechanics", "repair_car")
	return why


## The car you're driving hit zombie `zombie_id` at `speed` m/s. Returns true if it died.
func car_hits_zombie(zombie_id: int, speed: float) -> bool:
	var z: ZombieBrain = horde.zombies.get(zombie_id)
	if z == null or z.is_dead() or vehicles.driving == "":
		return false
	var car: Dictionary = vehicles.cars[vehicles.driving]
	var damage := vehicles.ram(vehicles.driving, speed)
	noise.emit_kind(z.pos, "zombie_bash")
	var killed := z.take_hit(damage, car["pos"], speed * 0.6)
	if killed:
		stats.note_kill(z.type)
		stats.note("ran over a " + z.type)
	return killed


# --- Searching ----------------------------------------------------------------

## Starts searching a container (a little noise). Returns "" or why not.
func search(id: String) -> String:
	var reason := loot.start(id, player_pos)
	if reason == "" and loot.progress == 0.0:
		noise.emit(loot.containers[id]["pos"], float(data.survival["search_noise"]), "search")
		_show_act("use")
		stats.note("searched " + id.replace("_", " "))
	return reason


## Screenshot/test path: reveal the same seeded contents without spending search time or making noise.
func reveal_container(id: String) -> String:
	if not loot.containers.has(id):
		return "Nothing to search"
	if loot.containers[id]["searched"]:
		return ""
	var found := loot.reveal(id)
	if found.is_empty():
		return "Nothing to search"
	_finish_search(found)
	return ""


## A completed search leaves everything in the container; the screen decides what to take.
func _finish_search(found: Dictionary) -> void:
	_practice("scavenging", "search")
	var id := str(found["id"])
	if id.begins_with(TRUCK):
		stats.trucks_searched += 1  # R1b
	var items: Dictionary = _rot_old_food(found["items"])
	var armoury := _search_guns(found)
	for item: String in armoury["items"]:
		items[item] = int(items.get(item, 0)) + int(armoury["items"][item])
	loot.inventory(id).give_all(items)
	var rolled: Array = _search_gear(found) + armoury["pieces"]
	loot.add_gear(id, rolled)
	for piece: Dictionary in rolled:
		stats.note_gear(piece.get("rarity", "white"))
		_announce(piece, "You find")
	if id.begins_with(CORPSE):
		var zid := int(id.trim_prefix(CORPSE))
		if horde.zombies.has(zid):
			horde.zombies[zid].searched = true
	var names := PackedStringArray()
	if not items.is_empty():
		names.append(_list(items))
	for piece: Dictionary in loot.containers[id]["gear"]:
		names.append(piece["name"])
	add_message(("Found " + ", ".join(names) + " — choose what to take") if not names.is_empty() else "Nothing useful", 4.0)
	container_searched.emit(id)


## Fits a muffler to the machine or generator at `cell`: -15 loudness, 10% slower. F5: U again on a muffled one fits
## a sound box over it (sound_box in noise.json: -12 more, 5% slower again). Returns "" or why not.
func fit_muffler(cell: Vector2i) -> String:
	var gen_key := "o:%d:%d" % [cell.x, cell.y]
	if power.generators.has(gen_key):
		var g: Dictionary = power.generators[gen_key]
		if g["muffled"] and g.get("boxed", false):
			return "Already muffled and boxed in"
		var tier: Dictionary = data.noise["sound_box"] if g["muffled"] else data.noise["muffler"]
		if not inventory.take_all(tier["cost"]):
			return "Not enough materials"
		if g["muffled"]:
			g["boxed"] = true
		g["muffled"] = true
		_practice("mechanics", "muffler")
		stats.note_muffler()
		return ""
	var m: Factory.Machine = factory.machines.get(cell)
	if m == null:
		return "No machine there"
	if m.muffled and m.boxed:
		return "Already muffled and boxed in"
	var muffler: Dictionary = data.noise["sound_box"] if m.muffled else data.noise["muffler"]
	if not inventory.take_all(muffler["cost"]):
		return "Not enough materials"
	if m.muffled:
		m.boxed = true
	m.muffled = true
	m.time_scale += float(muffler["slowdown"])
	_practice("mechanics", "muffler")
	stats.note_muffler()
	return ""


## Starts a melee swing if the weapon is ready and there's stamina (PlayerStats.try_swing). Swinging
## trains Strength. Returns true if it swung.
func swing() -> bool:
	respawn_grace = 0.0
	if not player_vault.is_empty() or not player.try_swing(swing_cooldown()):
		return false
	note_combat()  # P12
	_show_act("swing")
	_practice("strength", "swing")
	return true


## W2 (Emmitt: "lets work on making things destructible like windows"): how much of a hit a piece takes, by
## what it's made of and what hit it. Glass goes in one hit; wood takes axes best and blades worst; stone
## and brick (town walls, floors) and everything you built yourself shrug it off (no wrecking your own base
## with a missed swing). `by` is a weapon class ("blunt", "blade", "axe", "fists") or "bullet".
const BREAK_FACTOR := {
	"glass": {"blunt": 999.0, "blade": 999.0, "axe": 999.0, "fists": 999.0, "bullet": 999.0},
	"wood": {"blunt": 1.0, "blade": 0.4, "axe": 2.2, "fists": 0.25, "bullet": 0.3},
}


## W2: what a piece is made of for the player's hits: "glass", "wood", or "" (you can't break it).
func piece_material(key: String) -> String:
	if not build.pieces.has(key) or build.is_broken(key):
		return ""
	var piece: Dictionary = build.pieces[key]
	var kind := build.kind_of(piece["id"])
	if kind == "window":
		return "glass"
	if piece.get("town", false) and kind in ["door", "fence"]:
		return "wood"
	return ""


## W2: the player hits a piece (`by` as in BREAK_FACTOR) for `damage`. Returns "" (no effect: you can't break
## that), "hit" (it took the hit) or "broke" (glass shattered or the piece gave way). Loud: glass breaking can
## be heard a long way off.
func player_hit_piece(key: String, damage: float, by: String) -> String:
	return damage_piece_at(key, damage, by, build.piece_center(key) if build.pieces.has(key) else Vector3.ZERO)


## A projectile hits the contact point. Its flight handles the tap on a surviving piece.
func damage_piece_at(key: String, damage: float, by: String, at: Vector3, flight_sound := false) -> String:
	var mat := piece_material(key)
	if mat == "":
		return ""
	var amount := maxi(1, roundi(damage * float(BREAK_FACTOR[mat].get(by, 1.0))))
	if by != "bullet" and gear.wear_weapon(skills.bonus("wear_cut")) == "broke":
		add_message("Your weapon broke! Find another weapon", 7.0)
		noise.emit(player_pos, noise_loudness("weapon_break"), "weapon_break")
	if not build.damage(key, amount):
		if not flight_sound:
			noise.emit_kind(at, "wood_hit")
		return "hit"
	noise.emit_kind(at, "glass_break" if mat == "glass" else "wood_break")
	stats.note("broke a window" if mat == "glass" else "broke down a door")
	if mat == "glass" and not _told_glass:
		_told_glass = true
		add_message("Breaking glass is loud: everything nearby heard that", 6.0)
	return "broke"


## P11: a melee hit on a tree (`id` from Salvage.tree_id, `kind` its plan's kind, `at` its foot). A few hits fell it
## (an axe is quickest, fists slowest) and its planks go in your pockets, the rest on the ground. Returns the HUD line.
func player_hit_tree(id: String, kind: String, at: Vector3) -> String:
	if salvage.felled.has(id):
		return ""
	var r := salvage.hit_tree(id, kind, melee_damage(), gear.weapon_class())
	_wear_melee()
	if not r["felled"]:
		noise.emit_kind(at, "chop")
		var tip := "" if gear.weapon_class() == "axe" else " (an axe is quicker)"
		return "Chopping: %d%%%s" % [roundi(float(r["done"]) * 100.0), tip]
	noise.emit_kind(at, "tree_fall")
	stats.gathered += int(r["planks"])
	stats.note("felled a tree")
	_practice("scavenging", "search")
	return "Timber! " + _give_or_lay("plank", int(r["planks"]), at)


## P11: the car type of a wreck you can strip, or "" (a car that still drives isn't one).
func wreck_type(id: String) -> String:
	if salvage.wrecks.has(id):
		return str(salvage.wrecks[id])
	if vehicles.cars.has(id) and str(vehicles.cars[id]["wreck"]) != "":
		return str(vehicles.cars[id]["type"])
	return ""


## P11: a melee hit on a car: a wreck gives scrap metal every few hits until it's stripped. Loud. Returns the HUD line.
func player_hit_wreck(id: String, at: Vector3) -> String:
	var type := wreck_type(id)
	if type == "":
		return "This car still runs: strip a broken one for scrap" if vehicles.cars.has(id) else ""
	if salvage.scrap_left(id, type) <= 0:
		return "Stripped: nothing left on it but the shell"
	var r := salvage.hit_wreck(id, type, melee_damage(), gear.weapon_class())
	_wear_melee()
	noise.emit_kind(at, "metal_strip")
	if int(r["scrap"]) <= 0:
		return "Prying it apart: %d scrap left in it" % int(r["left"])
	stats.gathered += int(r["scrap"])
	_practice("scavenging", "search")
	return "%s (%d left in it)" % [_give_or_lay("scrap_metal", int(r["scrap"]), at), int(r["left"])]


## A melee hit on a deposit or a forage pile (Emmitt: "a rust system where there are nodes to mine"): one of its
## material for every so much damage (resources.json kinds.<kind>.hit), at the deposit's purity. `sweet`: the swing met
## the glowing spot (NodeView.strike): it counts for more and doesn't wear the weapon. Loud. Returns the HUD line.
func player_hit_node(id: String, at: Vector3, sweet: bool = false) -> String:
	var n := resource_node(id)
	if n.is_empty():
		return ""
	var hand := hand_gather(n)
	var hit := node_hit(n)
	if hit.is_empty():
		return "Hitting it does nothing: press E to %s" % hand["verb"] if not hand.is_empty() else ""
	if carry_ratio() >= 1.0:
		return "Your pockets are full: put some in a crate"
	var r := salvage.hit_deposit(id, hit, melee_damage(), gear.weapon_class(), float(n["rate"]), sweet)
	if not sweet:
		_wear_melee(float(data.resources.get("hit", {}).get("wear", 1.0)))
	noise.emit_kind(at, "chop" if hit["material"] == "wood" else "metal_strip")
	var gave := int(r["gave"])
	if n.get("pile", false):
		gave = mini(gave, int(n["left"]))
	if gave <= 0:
		return "%s %d%%" % ["Glowing spot!" if sweet else String(n["name"]) + ":", roundi(float(r["done"]) * 100.0)]
	inventory.add(hand["item"], gave)
	stats.gathered += gave
	_practice("scavenging", "search")
	var text := "+%d %s" % [gave, data.item_name(hand["item"])]
	if n.get("pile", false):  # a forage pile runs out
		stats.pile_items += gave
		if supplies.take_from_pile(id, gave) <= 0:
			text += ": the pile's picked clean"
	return text


## What a swing knocks out of `node`: its kind's {"material", "per"}, or {} (a well, a tanker: by hand or machine only).
func node_hit(node: Dictionary) -> Dictionary:
	return (data.resources.get("kinds", {}).get(node.get("kind", ""), {}) as Dictionary).get("hit", {})


## P11: `n` of `item` into your pockets, as many as fit under your carry limit; the rest lies at `at`. Returns "+6 Plank".
func _give_or_lay(item: String, n: int, at: Vector3) -> String:
	var kg := maxf(0.001, float(data.items[item].get("weight", 1.0)))
	var fits := clampi(int(floor((carry_limit() - carried_kg()) / kg + 1e-6)), 0, n)
	if fits > 0:
		inventory.add(item, fits)
	var text := "+%d %s" % [n, data.item_name(item)]
	if fits < n:
		_lay(Vector3(at.x, player_pos.y, at.z).lerp(player_pos, 0.5), player_yaw(), {item: n - fits}, [])
		text += ": your pockets are full, %d on the ground" % (n - fits)
	return text


## P11: a hit on the world wears the weapon in hand like a hit on a door does.
## `part`: how much of a normal hit's wear.
func _wear_melee(part: float = 1.0) -> void:
	if gear.wear_weapon(skills.bonus("wear_cut"), part) == "broke":
		add_message("Your weapon broke! Find another weapon", 7.0)
		noise.emit(player_pos, noise_loudness("weapon_break"), "weapon_break")


## Melee damage of one body hit: the weapon's, plus Strength, Heavy Swing and (V10) the skill for this
## kind of weapon (Blunt, Blades or Axe).
func melee_damage() -> float:
	var cls := gear.weapon_class()
	return float(weapon_stats()["damage"]) * (1.0 + skills.bonus("melee_damage") + skills.bonus(cls + "_damage"))


## V10: seconds between swings: the weapon's, quicker with its skill (never below half).
func swing_cooldown() -> float:
	var cut := minf(0.5, skills.bonus(gear.weapon_class() + "_speed"))
	return float(weapon_stats()["cooldown"]) * (1.0 - cut)


## V10: the skill that a hit with the weapon in hand trains ("" bare-handed).
func weapon_skill() -> String:
	return String({"blunt": "blunt", "blade": "blades", "axe": "axe"}.get(gear.weapon_class(), ""))


## The player hits zombie `id` with their weapon (call after swing() succeeds and the swing
## connects). `head` doubles the damage. Returns true if it killed the zombie.
## V33 (Emmitt: "better hitboxes"): the zones a hit can land in. The world reads them off a zombie's bone hit
## zones; old callers pass true (the head) or false (the body).
const HIT_ZONES := ["head", "torso", "arm", "leg"]


static func hit_zone(zone: Variant) -> String:
	if zone is bool:
		return "head" if zone else "torso"
	return str(zone) if str(zone) in HIT_ZONES else "torso"


## V33: the damage multiplier for `zone`; the head uses the weapon's or gun's own head multiplier.
func zone_multiplier(zone: String, head_multiplier: float) -> float:
	if zone == "head":
		return head_multiplier
	return float(data.hit_zones.get("damage", {}).get(zone, 1.0))


## V33: the zone from where a hit landed on a zombie that has no bone zones (sim bolts): over its head line is
## the head, under the leg line the legs. A crawler (head_ahead) lies flat: its head is the front of its body.
func zone_at(z: ZombieBrain, at: Vector3) -> String:
	if z.stats.has("head_ahead"):
		var ahead := Vector2(at.x - z.pos.x, at.z - z.pos.z).dot(Vector2(z.facing.x, z.facing.z).normalized())
		return "head" if ahead >= float(z.stats["head_ahead"]) else "torso"
	return zone_at_height(z, at.y)


func zone_at_height(z: ZombieBrain, y: float) -> String:
	var above := y - z.pos.y
	if above >= float(z.stats.get("head_height", 1.45)):
		return "head"
	if above <= float(z.stats.get("leg_height", data.hit_zones.get("leg_height", 0.8))):
		return "leg"
	return "torso"


## V33: a leg hit makes it limp for a moment.
func _zone_effect(z: ZombieBrain, zone: String) -> void:
	if zone == "leg" and not z.is_dead():
		z.limp = float(data.hit_zones.get("limp_time", 0.0))
		z.limp_factor = float(data.hit_zones.get("limp_factor", 1.0))


func hit_zombie(id: int, zone: Variant = "torso") -> bool:
	respawn_grace = 0.0
	var z: ZombieBrain = horde.zombies.get(id)
	if z == null:
		return false
	var where := hit_zone(zone)
	var w := weapon_stats()
	var dmg := melee_damage() * zone_multiplier(where, float(w["head_multiplier"]))
	noise.emit(z.pos, noise_loudness("melee_hit"), "melee_hit")
	var skill := weapon_skill()  # before the wear: a weapon that breaks on this hit still trains its skill
	var name := gear.weapon_name()
	match gear.wear_weapon(skills.bonus("wear_cut")):
		"worn":
			add_message("Your %s is worn out: its bonuses stop, and it'll break soon (repair kit from the Press)" % name, 6.0)
		"broke":
			add_message("Your %s broke! Find another weapon" % name, 7.0)
			noise.emit(player_pos, noise_loudness("weapon_break"), "weapon_break")
			stats.note("broke a " + name.to_lower())
	var killed := z.take_hit(dmg, player_pos, float(w["knockback"]) * (1.0 + skills.bonus("knockback")))
	_zone_effect(z, where)
	stats.note("hit a zombie")
	if skill != "":
		_practice(skill, "hit")
	_practice("maintenance", "hit")
	if killed:
		if skill != "":
			_practice(skill, "kill")
		stats.note_kill(z.type)
		stats.note("killed a " + z.type)
	return killed


# --- Guns (M14) --------------------------------------------------------------------

## Q: cycles melee, primary and sidearm, skipping empty firearm slots. Returns a message.
func swap_hands() -> String:
	if not player_vault.is_empty():
		return "Finish climbing first"
	return guns.swap()


## V19: a hands-bar key puts that weapon slot in your hands. Returns a message.
func draw_weapon(slot: String) -> String:
	if not player_vault.is_empty():
		return "Finish climbing first"
	return guns.draw(slot)


## This is the only firearm action a guest can request. Capture damage, spread and owner
## at launch, then test the host's current cover and animated bodies at each tick.
func fire_round(origin: Vector3, direction: Vector3, uid: int, aimed: bool, ticket: int) -> String:
	if not origin.is_finite() or not direction.is_finite() or not direction.is_normalized():
		return "Invalid aim"
	if player.dead or player.asleep or players[active].away:
		return "Cannot fire now"
	if active != local:
		var offset := origin - player_pos
		# Eye height is 0.95 crouched and 1.65 standing. Leave room for a step,
		# but never let a camera below the feet bypass a floor.
		if offset.y < 0.25 or offset.y > 2.5 or Vector2(offset.x, offset.z).length_squared() > 0.64:
			return "Aim moved. Try again."
	if uid != int(guns.gun().get("uid", -1)):
		return "Weapon changed. Try again."
	guns.aiming = aimed
	var why := fire()
	if why == "":
		flight.launch(self, origin, direction, ticket)
	return why


## Fires the gun in your hands: uses a round, kicks up the spread, wears the gun and its suppressor, and
## makes the shot's noise where you stand (loud: it raises heat and infamy like any one-off sound).
## Trains Firearms. Returns "" if it fired, otherwise why not.
func fire() -> String:
	respawn_grace = 0.0
	note_combat()  # P12: even an empty click means you're in a fight
	if not player_vault.is_empty():
		return "Finish climbing first"
	var why := guns.can_fire()
	if why != "":
		return why
	var kind := guns.shot_kind()
	var loud := guns.shot_loudness()
	for piece: Dictionary in guns.fire():
		add_message("Your %s is worn out: its bonuses stop until you repair it" % piece["name"], 5.0)
	noise.emit(player_pos, maxf(0.0, loud - skills.bonus("quiet_all")), kind)
	_show_act("shoot")
	_practice("firearms", "shot")
	stats.note("fired a firearm")
	stats.note_shot(str(guns.gun().get("name", "firearm")))
	return ""


## A shot that the world's ray put on zombie `id`: it hits (P2: the ray in the spread cone is the only roll;
## distance, Firearms, the scope and recoil act through Gunplay.spread_deg), headshots double. Trains Firearms.
## Returns {"hit": bool, "killed": bool}.
func shoot_zombie(id: int, zone: Variant = "torso") -> Dictionary:
	var z: ZombieBrain = horde.zombies.get(id)
	if z == null or z.is_dead():
		return {"hit": false, "killed": false}
	var where := hit_zone(zone)
	var dmg := guns.damage() * zone_multiplier(where, float(data.guns["head_multiplier"]))
	var result := _damage_zombie(id, dmg, float(guns.stats()["knockback"]), player_pos,
			str(guns.gun().get("name", "firearm")), true)
	_zone_effect(z, where)
	result["zone"] = where
	return result


func _damage_zombie(id: int, damage: float, push: float, from: Vector3, weapon_name: String,
		practice_firearms: bool = false) -> Dictionary:
	var z: ZombieBrain = horde.zombies.get(id)
	if z == null or z.is_dead():
		return {"hit": false, "killed": false}
	var killed := z.take_hit(damage, from, push)
	stats.note("shot a zombie")
	stats.note_gun_hit(weapon_name, killed)
	if practice_firearms:
		_practice("firearms", "hit")
	if killed and practice_firearms:
		_practice("firearms", "kill")
	if killed:
		stats.note_kill(z.type)
		stats.note("killed a " + z.type)
	return {"hit": true, "killed": killed}


## V30 shotgun: every pellet direction and zombie intersection is a deterministic sim hit check. Returns one
## entry per pellet that met a zombie: {zombie, distance, damage, killed, position}.
func fire_shotgun_pellets(from: Vector3, forward: Vector3) -> Array:
	var hits: Array = []
	var max_range := float(guns.stats().get("range", 35.0))
	for direction: Vector3 in guns.shot_directions(forward, true):
		var best_id := -1
		var best_t := max_range + 1.0
		for id: int in horde.zombies:
			var z: ZombieBrain = horde.zombies[id]
			if z.is_dead():
				continue
			var t := _segment_sphere_t(from, direction, z.pos + Vector3.UP, 0.58, max_range)
			if t >= 0.0 and t < best_t:
				best_t = t
				best_id = id
		if best_id < 0:
			continue
		var damage := guns.damage(best_t)
		var result := _damage_zombie(best_id, damage, float(guns.stats()["knockback"]), from,
				str(guns.gun().get("name", "Pump shotgun")), true)
		hits.append({"zombie": best_id, "distance": best_t, "damage": damage, "killed": result["killed"],
				"position": from + direction * best_t})
	return hits


## The damage of pellets that met zombies, each [zombie id, distance]: a joiner's PC works out what its shot met
## (fire_shotgun_pellets there) and the host does the damage.
func pellets_hit(from: Vector3, met: Array) -> void:
	for pellet: Array in met:
		_damage_zombie(int(pellet[0]), guns.damage(float(pellet[1])), float(guns.stats()["knockback"]), from,
				str(guns.gun().get("name", "Pump shotgun")), true)


static func _segment_sphere_t(origin: Vector3, direction: Vector3, center: Vector3, radius: float,
		max_distance: float) -> float:
	var to_center := center - origin
	var along := to_center.dot(direction)
	if along < 0.0 or along > max_distance:
		return -1.0
	var closest := origin + direction * along
	if closest.distance_squared_to(center) > radius * radius:
		return -1.0
	return along


## Crossbow bolts keep position and velocity in the sim; ProjectileView only mirrors this list.
func launch_bolt(from: Vector3, forward: Vector3, from_fired_shot: bool = false) -> int:
	return launch_along(from, bolt_direction(forward, from_fired_shot))


## Which way a bolt really goes: your aim and the crossbow's spread.
func bolt_direction(forward: Vector3, from_fired_shot: bool) -> Vector3:
	var directions := guns.shot_directions(forward, from_fired_shot)
	return directions[0] if not directions.is_empty() else forward.normalized()


## A bolt off along `direction` exactly.
func launch_along(from: Vector3, direction: Vector3) -> int:
	var id := _next_projectile
	_next_projectile += 1
	projectiles.append({"id": id, "kind": "bolt", "by": active, "pos": from, "previous": from,
			"velocity": direction * float(guns.stats().get("projectile_speed", 55.0)), "age": 0.0,
			"damage": guns.damage(), "knockback": float(guns.stats().get("knockback", 2.0)),
			"gravity": float(guns.stats().get("projectile_gravity", 9.8)),
			"survival": float(guns.stats().get("bolt_survival", 0.70)),
			"weapon": str(guns.gun().get("name", "Crossbow"))})
	return id


static func bolt_survives(roll: float, chance: float = 0.70) -> bool:
	return roll < chance


func ready_throwable(item: String) -> String:
	if not data.items.has(item) or str(data.items[item].get("throwable", "")) == "":
		return "That cannot be thrown"
	if inventory.count(item) <= 0:
		return "No %s" % data.item_name(item).to_lower()
	ready_throw = item
	guns.aiming = false
	return "%s ready · hold LMB, release to throw · RMB cancel" % data.item_name(item)


func cancel_throwable() -> void:
	ready_throw = ""


## Charge 0..1 maps to a controlled toss through a full-strength throw. The small lift keeps a level-camera
## throw useful while still allowing the camera pitch to aim high or low.
static func throw_velocity(forward: Vector3, charge: float) -> Vector3:
	var speed := lerpf(9.0, 20.0, clampf(charge, 0.0, 1.0))
	return forward.normalized() * speed + Vector3.UP * lerpf(1.5, 3.0, clampf(charge, 0.0, 1.0))


## Uses the same fixed-step integration as a real throw, stopping at its first ground contact.
static func predict_throw_arc(origin: Vector3, velocity: Vector3, gravity: float = 9.8) -> PackedVector3Array:
	var points := PackedVector3Array([origin])
	var pos := origin
	var v := velocity
	for _step in 120:
		v.y -= gravity * TICK
		pos += v * TICK
		if pos.y <= 0.08:
			pos.y = 0.08
			points.append(pos)
			break
		points.append(pos)
	return points


func throw_ready_item(origin: Vector3, velocity: Vector3) -> String:
	respawn_grace = 0.0
	if ready_throw == "":
		return "Nothing readied"
	if inventory.count(ready_throw) <= 0:
		var missing := ready_throw
		ready_throw = ""
		return "No %s" % data.item_name(missing).to_lower()
	var item := ready_throw
	var kind := str(data.items[item]["throwable"])
	inventory.remove(item, 1)
	var id := _next_projectile
	_next_projectile += 1
	thrown.append({"id": id, "kind": kind, "item": item, "by": active, "pos": origin, "previous": origin,
			"velocity": velocity, "fuse": 3.0 if kind == "pipe_bomb" else -1.0, "bounces": 0})
	_show_act("throw")
	stats.note_throw(data.item_name(item))
	stats.note("threw a %s" % data.item_name(item).to_lower())
	ready_throw = ""
	return ""


func _tick_ballistics(dt: float) -> void:
	projectile_events = projectile_events.filter(func(e: Dictionary) -> bool:
		return ticks - int(e.get("tick", ticks)) <= TICK_RATE * 3)
	for bolt: Dictionary in projectiles.duplicate():
		as_player(int(bolt.get("by", active)), _tick_bolt.bind(bolt, dt))  # co-op C: the hit is its shooter's practice
	for throwable: Dictionary in thrown.duplicate():
		_tick_throwable(throwable, dt)


func _tick_bolt(bolt: Dictionary, dt: float) -> void:
	bolt["previous"] = bolt["pos"]
	var velocity: Vector3 = bolt["velocity"]
	velocity.y -= float(bolt["gravity"]) * dt
	bolt["velocity"] = velocity
	bolt["pos"] = (bolt["pos"] as Vector3) + velocity * dt
	bolt["age"] = float(bolt["age"]) + dt
	var segment: Vector3 = (bolt["pos"] as Vector3) - (bolt["previous"] as Vector3)
	var length := segment.length()
	if length > 0.0001:
		var direction := segment / length
		var best_id := -1
		var best_t := length + 1.0
		for id: int in horde.zombies:
			var z: ZombieBrain = horde.zombies[id]
			if z.is_dead():
				continue
			var t := _segment_sphere_t(bolt["previous"], direction, z.pos + Vector3.UP, 0.52, length)
			if t >= 0.0 and t < best_t:
				best_t = t
				best_id = id
		if best_id >= 0:
			bolt["pos"] = (bolt["previous"] as Vector3) + direction * best_t
			# V33: a bolt lands where it meets the body: over the head line is a headshot, low is the legs.
			var bz: ZombieBrain = horde.zombies[best_id]
			var where := zone_at(bz, bolt["pos"])
			var result := _damage_zombie(best_id, float(bolt["damage"]) * zone_multiplier(where, float(data.guns["head_multiplier"])),
					float(bolt["knockback"]), bolt["previous"], str(bolt["weapon"]), true)
			_zone_effect(bz, where)
			if bolt_survives(_ballistic_rng.randf(), float(bolt["survival"])):
				embedded_bolts[best_id] = int(embedded_bolts.get(best_id, 0)) + 1
			projectile_events.append({"type": "bolt_hit", "pos": bolt["pos"], "zombie": best_id, "zone": where,
					"killed": result["killed"], "tick": ticks})
			projectiles.erase(bolt)
			return
	var ground := floor_under(bolt["pos"], (bolt["previous"] as Vector3).y) + 0.08
	if (bolt["pos"] as Vector3).y <= ground or float(bolt["age"]) >= 4.0:
		var land: Vector3 = bolt["pos"]
		land.y = ground
		bolt["pos"] = land
		if bolt_survives(_ballistic_rng.randf(), float(bolt["survival"])):
			_drop_bolt_pickup(land)
		projectile_events.append({"type": "bolt_land", "pos": land, "tick": ticks})
		projectiles.erase(bolt)


func _drop_bolt_pickup(pos: Vector3) -> void:
	var cid := "bolt_pickup_%d" % _next_projectile
	_next_projectile += 1
	loot.add(cid, "ground_pickup", pos)
	loot.containers[cid]["searched"] = true
	loot.inventory(cid).add("bolt", 1)
	projectile_pickups[cid] = pos


func _tick_throwable(body: Dictionary, dt: float) -> void:
	body["previous"] = body["pos"]
	var velocity: Vector3 = body["velocity"]
	velocity.y -= 9.8 * dt
	body["velocity"] = velocity
	body["pos"] = (body["pos"] as Vector3) + velocity * dt
	if float(body["fuse"]) >= 0.0:
		body["fuse"] = float(body["fuse"]) - dt
		if float(body["fuse"]) <= 0.0:
			as_player(int(body.get("by", active)), _explode_pipe_bomb.bind(body["pos"]))  # co-op C: it hurts who threw it, no other player
			thrown.erase(body)
			return
	var ground := floor_under(body["pos"], (body["previous"] as Vector3).y) + 0.08
	if (body["pos"] as Vector3).y > ground:
		return
	var land: Vector3 = body["pos"]
	land.y = ground
	body["pos"] = land
	if body["kind"] == "bottle":
		noise.emit(land, noise_loudness("bottle_break"), "bottle_break")
		projectile_events.append({"type": "bottle_break", "pos": land, "tick": ticks})
		thrown.erase(body)
		return
	velocity = body["velocity"]
	if absf(velocity.y) > 1.2:
		velocity.y = absf(velocity.y) * 0.34
		velocity.x *= 0.68
		velocity.z *= 0.68
		body["bounces"] = int(body["bounces"]) + 1
		projectile_events.append({"type": "bounce", "pos": land, "tick": ticks})
	else:
		velocity = Vector3.ZERO
	body["velocity"] = velocity


func _explode_pipe_bomb(pos: Vector3) -> void:
	var center := pos
	center.y = maxf(center.y, 0.2)
	var radius := 5.0
	noise.emit(center, noise_loudness("pipe_bomb"), "pipe_bomb")
	projectile_events.append({"type": "explosion", "pos": center, "tick": ticks})
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if z.is_dead():
			continue
		var distance := z.pos.distance_to(center)
		if distance > radius:
			continue
		var falloff := 1.0 - distance / radius
		var result := _damage_zombie(id, lerpf(15.0, 110.0, falloff), lerpf(1.0, 8.0, falloff), center,
				"Pipe bomb", false)
		z.stunned = maxf(z.stunned, lerpf(0.4, 2.2, falloff))
		if result["killed"]:
			stats.note("blew up a " + z.type)
	var player_distance := player_pos.distance_to(center)
	if player_distance <= radius:
		player.damage(lerpf(8.0, 80.0, 1.0 - player_distance / radius), "pipe bomb")
	for key: String in build.pieces.keys():
		var distance := build.piece_center(key).distance_to(center)
		if distance <= radius:
			build.damage(key, roundi(lerpf(2.0, 20.0, 1.0 - distance / radius)))


## R with a gun in hand: starts a reload (or switches ammo type). A reload click carries a few metres.
func reload() -> String:
	if not player_vault.is_empty():
		return "Finish climbing first"
	var msg := guns.start_reload(inventory)
	if guns.reloading > 0.0:
		noise.emit(player_pos, noise_loudness("reload"), "reload")
	return msg


## Finds a firearm by uid in your pockets/equipment or in the open container named by `container_id`.
func gun_piece(uid: int, container_id: String = "") -> Dictionary:
	var held := gear.find(uid)
	if gear.is_gun(held):
		return held
	if container_id != "":
		for piece: Dictionary in container_gear(container_id):
			if int(piece["uid"]) == uid and gear.is_gun(piece):
				return piece
	return {}


## Read-only drag/drop check for fitting a pocket part to a specific gun and slot anywhere in the field.
func can_attach_part_to_gun(gun_uid: int, part_uid: int, slot: String = "", container_id: String = "") -> String:
	return gear.can_attach(gun_piece(gun_uid, container_id), part_uid, slot)


## Fits a pocket part to a specific firearm, including one carried in pockets or lying in the open container.
## Fitting is instant but makes the small handling noise from data/noise.json.
func attach_part_to_gun(gun_uid: int, part_uid: int, slot: String = "", container_id: String = "") -> String:
	var gun := gun_piece(gun_uid, container_id)
	var part := gear.find(part_uid)
	var why := gear.attach(gun, part_uid, slot)
	if why != "":
		return why
	make_noise(player_pos, "gun_mod")
	return "%s fitted: %s" % [part["name"], gear.part_fit_text(part)]


## Legacy/workbench convenience: fits to the firearm Q most recently selected.
func attach_part(uid: int) -> String:
	var gun := gear.gun()
	return attach_part_to_gun(int(gun.get("uid", -1)), uid)


## Takes a part off a specific firearm into your pockets (with rounds that no longer fit).
func detach_part_from_gun(gun_uid: int, slot: String, container_id: String = "") -> String:
	var gun := gun_piece(gun_uid, container_id)
	var part: Dictionary = gun.get("parts", {}).get(slot, {})
	var out := gear.detach(gun, slot)
	if out["why"] != "":
		return out["why"]
	if int(out["rounds"]) > 0:
		inventory.add(gun["ammo"], int(out["rounds"]))
	make_noise(player_pos, "gun_mod")
	return "%s removed%s" % [part["name"], " · %d rounds moved to pockets" % int(out["rounds"]) if int(out["rounds"]) > 0 else ""]


## Legacy/workbench convenience: removes from the firearm Q most recently selected.
func detach_part(slot: String) -> String:
	var gun := gear.gun()
	return detach_part_from_gun(int(gun.get("uid", -1)), slot)


## The workbench's recipes (recipes.json "station": "workbench"), in file order.
func bench_recipes() -> Array:
	return data.recipes.keys().filter(func(r: String) -> bool: return data.recipes[r]["station"] == "workbench")


## "" if you can make `recipe` at a workbench at `at` now, otherwise why not (Gunsmith, materials).
func can_bench_craft(recipe: String, at: Vector3) -> String:
	var r: Dictionary = data.recipes.get(recipe, {})
	if r.is_empty() or r["station"] != "workbench":
		return "Not a workbench recipe"
	if r["perk"] != "" and skills.rank(r["perk"]) < 1:
		return "Needs the %s perk (Fighter tree, K)" % skills.perk_name(r["perk"])
	if not stock_at(at).has_all(r["in"]):
		return "Needs " + _list(r["in"])
	return ""


## Makes `recipe` by hand at a workbench at `at`, from your pockets and crates in reach: ammo goes in
## your pockets, a part (white, civilian, mint) too. Returns a message.
func bench_craft(recipe: String, at: Vector3) -> String:
	var why := can_bench_craft(recipe, at)
	if why != "":
		return why
	var r: Dictionary = data.recipes[recipe]
	stock_at(at).take_all(r["in"])
	inventory.give_all(r["out"])
	if r["gear"] != "":
		var piece := gear.make(r["gear"], "civilian", "white")
		gear.pieces.append(piece)
		return "Made " + piece["name"]
	return "Made " + _list(r["out"])


## Guns, parts and ammo a finished search turns up (guns.json "finds" for its table, plus a small
## police_find chance anywhere of a Police-tier gun or part). Its own seeded stream.
func _search_guns(found: Dictionary) -> Dictionary:
	var out := {"pieces": [], "items": {}}
	var table: Dictionary = data.guns["finds"].get(found.get("table", ""), {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, found.get("id", ""), "guns"])
	for kind: String in ["gun", "part"]:
		if rng.randf() < difficulty.chance("loot_abundance", float(table.get(kind, 0.0))):
			out["pieces"].append(_found_gun(rng, kind, false, found.get("table", "")))
	if rng.randf() < difficulty.chance("loot_abundance", float(data.guns["police_find"])):
		out["pieces"].append(_found_gun(rng, "gun" if rng.randf() < 0.5 else "part", true))
	var gun_ammo := ""
	for piece: Dictionary in out["pieces"]:
		if gear.is_gun(piece):
			gun_ammo = str(piece["ammo"])
			break
	if gun_ammo != "" or rng.randf() < difficulty.chance("loot_abundance", float(table.get("ammo", 0.0))):
		var span: Array = data.guns["ammo_found"]
		var ammo := gun_ammo if gun_ammo != "" else "ammo_standard"
		out["items"][ammo] = rng.randi_range(int(span[0]), int(span[1]))
	return out


func _found_gun(rng: RandomNumberGenerator, kind: String, police: bool, source: String = "") -> Dictionary:
	var piece := gear.roll_gun_piece(rng, kind, police, source)
	if kind == "gun":
		var span: Array = data.guns["loaded_when_found"]
		piece["loaded"] = mini(rng.randi_range(int(span[0]), int(span[1])) * int(gear.gun_stats(piece)["magazine"]) / 2,
				int(gear.gun_stats(piece)["magazine"]))
	return piece


## The equipped weapon's stats (M13: from its gear base and tier; fists with nothing equipped).
func weapon_stats() -> Dictionary:
	return gear.weapon_stats()


func _list(items: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in items:
		parts.append("%d %s" % [items[item], data.item_name(item)])
	return ", ".join(parts)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _counts_of(inv: Inventory) -> Dictionary:
	var out := {}
	for item: String in inv.items():
		out[item] = inv.count(item)
	return out


## Picks up a death bag. Returns the items it held ({} if no such bag).
func take_bag(id: int) -> Dictionary:
	for i in bags.size():
		if bags[i]["id"] == id:
			var items: Dictionary = bags[i]["items"].duplicate()
			inventory.give_all(items)
			_show_act("use")
			for piece: Dictionary in bags[i].get("gear", []):
				gear.pieces.append(piece)
				_consider_better_gear(piece)
				items[piece["name"]] = 1  # so the "Took ..." message names it
			bags.remove_at(i)
			return items
	return {}


func _on_player_respawned() -> void:
	respawn_grace = float(data.survival.get("respawn_grace", 0.0))
	player_vault = {}
	clearing_glass = {}
	vault_landing = Vector3.INF
	player_pos = spawn_point


## Dying drops everything you carry in a bag where you fell, gear in your pockets too.
## What you're wearing stays on you (M13).
func _on_player_died() -> void:
	if not player_vault.is_empty():
		vault_landing = player_pos
	player_vault = {}
	clearing_glass = {}
	stats.note_death(player.last_cause, when_text())
	tally["deaths"] += 1
	if not difficulty.keeps_skills_on_death():
		skills.xp.clear()
		skills.perks.clear()
		skills.perk_points = 0
	var items := _counts_of(inventory)
	var pieces := gear.pieces.duplicate()
	if not items.is_empty() or not pieces.is_empty():
		inventory.take_all(items)
		gear.pieces.clear()
		drop_bag(player_pos, items, pieces)


## Upper floors: the height of the floor under `at` for something no higher than `y`: 0 for the ground.
func floor_under(at: Vector3, y: float) -> float:
	for level in range(BuildGrid.level_at(y), 0, -1):
		var top := level * BuildGrid.STOREY + build.foundation_top()
		if top <= y + 0.1 and build.has_floor(BuildGrid.on_level(BuildGrid.world_to_cell(at), level)):
			return top
	return 0.0


## A floor upstairs is gone: what lay on it is on the next one down.
func _drop_through(cell: Vector2i) -> void:
	var at := BuildGrid.cell_mid(cell)
	var landing := floor_under(at, at.y - 0.5)
	if landing == 0.0 and build.has_floor(BuildGrid.ground_cell(cell)):
		landing = build.foundation_top()
	for bag: Dictionary in bags:
		if BuildGrid.cell_at(bag["pos"]) == cell:
			bag["pos"].y = landing
	for id: String in projectile_pickups:
		var pos: Vector3 = projectile_pickups[id]
		if BuildGrid.cell_at(pos) == cell and loot.containers.has(id):
			pos.y = landing + 0.08
			projectile_pickups[id] = pos
			loot.containers[id]["pos"] = pos


func drop_bag(at: Vector3, items: Dictionary, pieces: Array = []) -> void:
	bags.append({"id": _next_bag, "pos": at, "items": items, "gear": pieces, "kind": BAG, "yaw": 0.0})
	_next_bag += 1


## How far into the next tick we are (0..1), for smoothing visuals between ticks.
func alpha() -> float:
	return clampf(_accumulator / TICK, 0.0, 1.0)


## Building a machine or belt adds it to the factory.
## F1 (Emmitt: building "more like Satisfactory"): the resource nodes on the map (data/resources.json): each
## {id, kind, name, purity, rate, cell, pos (its spot's centre), prop_pos, yaw, extractor}. Fixed, not saved.
var resource_nodes: Array = []


func _setup_resource_nodes() -> void:
	resource_nodes.clear()
	build.nodes.clear()
	var kinds: Dictionary = data.resources.get("kinds", {})
	for n: Dictionary in data.resources.get("nodes", []):
		var raw: Array = n["pos"]
		var cell := Vector2i(floori(float(raw[0]) / BuildGrid.GRID), floori(float(raw[1]) / BuildGrid.GRID))
		var centre := Vector3((cell.x + 0.5) * BuildGrid.GRID, 0, (cell.y + 0.5) * BuildGrid.GRID)
		var off: Array = n.get("prop", [0, 0])
		var kind: Dictionary = kinds[n["kind"]]
		resource_nodes.append({"id": n["id"], "kind": n["kind"], "name": kind["name"], "purity": n["purity"],
				"rate": float(data.resources["purity"][n["purity"]]), "cell": cell, "pos": centre,
				"prop_pos": centre + Vector3(float(off[0]), 0, float(off[1])), "yaw": deg_to_rad(float(n.get("yaw", 0))),
				"extractor": kind["extractor"], "model": kind.get("model", n["kind"]), "added": n.has("added")})
		build.nodes[cell] = n["kind"]


## Deposits added to the map after a save was made (data "added") that this game does without: ids, saved.
var nodes_off: Array = []


## Called once a save is laid over the world. `known`: the deposits the save already had; `off`: those it does without.
## A deposit new to the save stays out if you have something standing (or parked) there, and that is settled for good,
## so a co-op joiner loading the host's snapshot gets the same ones.
func settle_nodes(known: Array, off: Array) -> void:
	nodes_off = []
	for n: Dictionary in resource_nodes.duplicate():
		if not off.has(n["id"]) and (not n["added"] or known.has(n["id"]) or not _node_crowded(n)):
			continue
		nodes_off.append(n["id"])
		resource_nodes.erase(n)
		build.nodes.erase(n["cell"])


func _node_crowded(n: Dictionary) -> bool:
	for key: String in build.pieces:
		if not build.pieces[key].get("town", false):
			var at := build.piece_center(key)
			if _flat_dist(at, n["pos"]) < 3.5 or _flat_dist(at, n["prop_pos"]) < 4.5:
				return true
	for id: String in vehicles.cars:
		if _flat_dist(vehicles.cars[id]["pos"], n["prop_pos"]) < 6.0 or _flat_dist(vehicles.cars[id]["pos"], n["pos"]) < 4.0:
			return true
	for s: PlayerSlot in players:
		if _flat_dist(s.pos, n["prop_pos"]) < 3.5:
			return true  # you'd wake up inside it
	return false


## F1: the resource node whose spot is `cell` ({} if none).
func node_at(cell: Vector2i) -> Dictionary:
	for n: Dictionary in resource_nodes:
		if n["cell"] == cell:
			return n
	return {}


## F3: the storage crate standing on `cell` (an Inventory), or null.
func _storage_at_cell(cell: Vector2i) -> Variant:
	var key := "o:%d:%d" % [cell.x, cell.y]
	return storages.get(key, null)


## F2: the Hub's piece key ("" if you haven't built one).
func hub_key() -> String:
	return build.first_of_kind("hub")


## F2: what's in reach of the Hub to hand in: your pockets and any storage crate within deliver_range of it.
func hub_stock() -> Stock:
	var at := build.piece_center(hub_key()) if hub_key() != "" else player_pos
	var crates := []
	for key: String in storages:
		if build.pieces.has(key) and _flat_dist(build.piece_center(key), at) <= float(data.milestones.get("deliver_range", 8.0)):
			crates.append(storages[key])
	return Stock.new(inventory, crates)


## F2: hands in what's in reach for milestone `id`. Returns the message to show.
func hub_deliver(id: String) -> String:
	if hub_key() == "":
		return "Build a Hub first"
	if milestones.is_done(id):
		return "Already done"
	if not milestones.available(id):
		return "Finish the tier before first"
	var moved := milestones.deliver(id, hub_stock())
	if moved.is_empty():
		return "Nothing in reach that it needs"
	var finished := bool(moved.get("done", false))
	moved.erase("done")
	var parts := []
	for item: String in moved:
		parts.append("%d %s" % [moved[item], data.item_name(item)])
	if finished:
		return _milestone_finished(id)
	return "Handed in %s for %s" % [", ".join(parts), milestones.cfg(id)["name"]]


## F2/F4: notes a milestone just finished (by hand or by belt) in the session log and base log; returns the message.
func _milestone_finished(id: String) -> String:
	var ms_name: String = milestones.cfg(id)["name"]
	var unlocks: Array = milestones.cfg(id).get("unlocks", []).map(func(b: String) -> String: return data.buildables[b]["name"])
	stats.note("finished the %s milestone" % ms_name.to_lower())
	base_log.add("Hub milestone done: %s (unlocked %s)" % [ms_name, ", ".join(unlocks)], build.piece_center(hub_key()))
	return "%s done! Unlocked: %s" % [ms_name, ", ".join(unlocks)]


## F4: a belt ending at the Hub hands it one item for the first open milestone that still needs it (Milestones.take);
## anything no milestone wants stays on the belt. A milestone the belt finishes is announced as one handed in.
func _sink_at_cell(cell: Vector2i, item: String) -> bool:
	var key := "o:%d:%d" % [cell.x, cell.y]
	if power.generators.has(key):
		return power.feed(key, item)
	if not build.pieces.has(key) or build.kind_of(build.pieces[key]["id"]) != "hub":
		return false
	var id := milestones.take(item)
	if id == "":
		return false
	stats.hub_belt += 1
	if milestones.is_done(id):
		add_message(_milestone_finished(id), 8.0)
	return true


## P5: the resource node record with this id ({} if none).
func resource_node(id: String) -> Dictionary:
	for n: Dictionary in resource_nodes:
		if n["id"] == id:
			return n
	return supplies.pile_node(id)  # R1b: a forage pile is a node with no extractor ({} if it isn't one either)


## P5: what a node gives by hand (resources.json kinds.<kind>.hand: item, count, seconds, loudness, verb), {} if nothing.
func hand_gather(node: Dictionary) -> Dictionary:
	return (data.resources.get("kinds", {}).get(node.get("kind", ""), {}) as Dictionary).get("hand", {})


## P5: seconds one round of hand gathering takes at `node` (its purity speeds it up or slows it down).
func gather_seconds(node: Dictionary) -> float:
	return float(hand_gather(node).get("seconds", 5.0)) / maxf(float(node.get("rate", 1.0)), 0.1)


## P5: E on a resource node: start gathering there by hand (E again stops). It goes on round after round while you
## stay within GATHER_REACH. Returns the message.
func gather_start(id: String) -> String:
	if gathering == id:
		gathering = ""
		return "Stopped gathering"
	var n := resource_node(id)
	var hand := hand_gather(n)
	if n.is_empty() or hand.is_empty():
		return ""
	if _node_dist(n) > GATHER_REACH:
		return "Get closer to the %s" % String(n["name"]).to_lower()
	gathering = id
	_show_act("use")
	gather_progress = 0.0
	return "You %s by hand: %s every %.0f s while you stay here (E stops)" % [hand["verb"], data.item_name(hand["item"]).to_lower(),
			gather_seconds(n)]


func _node_dist(n: Dictionary) -> float:
	return minf(_flat_dist(player_pos, n["pos"]), _flat_dist(player_pos, n["prop_pos"]))


func _tick_gather() -> void:
	if gathering == "":
		return
	var n := resource_node(gathering)
	if n.is_empty() or player.dead or player.asleep or vehicles.driving != "" or _node_dist(n) > GATHER_REACH:
		gathering = ""
		add_message("Stopped gathering", 2.0)
		return
	gather_progress += TICK
	if gather_progress < gather_seconds(n):
		return
	gather_progress = 0.0
	var hand := hand_gather(n)
	if carry_ratio() >= 1.0:
		gathering = ""
		add_message("Your pockets are full: stopped gathering", 4.0)
		return
	inventory.add(hand["item"], int(hand["count"]))
	stats.gathered += int(hand["count"])
	noise.emit(n["prop_pos"], float(hand["loudness"]), "gather_" + String(n["kind"]))
	_practice("scavenging", "search")
	add_message("+%d %s" % [int(hand["count"]), data.item_name(hand["item"])], 1.5)
	if n.get("pile", false):  # R1b: a forage pile runs out
		stats.pile_items += int(hand["count"])
		if supplies.take_from_pile(gathering, int(hand["count"])) <= 0:
			gathering = ""
			add_message("That's the lot: the pile's picked clean", 3.0)


## P5: what you're short of to build `id` with `stock`, and where each comes from: "6 Scrap metal (search cars ...)".
func missing_words(id: String, stock: Variant) -> String:
	var parts := PackedStringArray()
	var cost: Dictionary = data.buildables[id]["cost"]
	for item: String in cost:
		var short := int(cost[item]) - int(stock.count(item))
		if short > 0:
			var where := str(data.items.get(item, {}).get("where", ""))
			parts.append("%d %s%s" % [short, data.item_name(item), (" (" + where + ")") if where != "" else ""])
	return "; ".join(parts)


## F5: the storage crates (their Inventories) within `reach` of `at`, nearest first: what a cart stop serves.
func cart_crates(at: Vector3, reach: float) -> Array:
	var found := []
	for key: String in storages:
		if build.pieces.has(key):
			var d := _flat_dist(build.piece_center(key), at)
			if d <= reach:
				found.append([d, key])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return found.map(func(e: Array) -> Inventory: return storages[e[1]])


## F5: E on a cart stop: make it the home stop.
func make_cart_home(key: String) -> String:
	return carts.make_home(key)


## E on a rail station: the one that loaded the cart unloads it from now on, and its partner the other way round.
func swap_rail(key: String) -> String:
	return rails.swap(key)


func locator_pulse(relay: bool) -> String:
	return homeward.pulse(self, relay)


## Where everyone alive stands (a railway cart waits for them).
func people_about() -> Array:
	var out := []
	for s: PlayerSlot in players:
		if not s.stats.dead and not s.away:
			out.append(s.pos)
	return out


## F6: what your machines have made since today began: item -> count.
func made_today() -> Dictionary:
	return _made_since(made_mark)


func _made_since(mark: Dictionary) -> Dictionary:
	var out := {}
	for item: String in factory.made:
		var n := int(factory.made[item]) - int(mark.get(item, 0))
		if n > 0:
			out[item] = n
	return out


## P4: what a belt at `cell` facing `facing` would hand its items to (Factory.link_from), with crates and the Hub
## filled in: {kind, cell, ok}. ok: true = it connects (a machine's IN, a crate, a turret, the Hub...), false = it points
## somewhere that won't take it (a machine's side, a belt coming back), null-ish = leads nowhere (kind "open")
## or just carries on along the line (kind "belt").
func belt_target(cell: Vector2i, facing: int = -1) -> Dictionary:
	var link := factory.belt_link(cell) if facing < 0 else factory.link_from(cell, facing)
	if link["kind"] == "open":
		var key := "o:%d:%d" % [link["cell"].x, link["cell"].y]
		if storages.has(key):
			link["kind"] = "crate"
		elif build.pieces.has(key) and build.kind_of(build.pieces[key]["id"]) == "hub":
			link["kind"] = "hub"
		elif power.generators.has(key):
			link["kind"] = "generator"
	link["ok"] = link["kind"] in ["machine", "router", "turret", "bin", "crate", "hub", "generator"]
	link["bad"] = link["kind"] in ["machine_side", "belt_backwards", "belt_side", "router_side"]
	return link


## P4: a belt's end in words: "feeds the Smelter's IN", "points at the Smelter's side: ...", "leads nowhere yet".
func belt_link_words(link: Dictionary) -> String:
	var to: Vector2i = link["cell"]
	var what := ""
	if factory.machines.has(to):
		what = data.buildables[factory.machines[to].id]["name"]
	elif build.pieces.has("o:%d:%d" % [to.x, to.y]):
		what = data.buildables[build.pieces["o:%d:%d" % [to.x, to.y]]["id"]]["name"]
	match link["kind"]:
		"machine":
			return "feeds the %s's IN" % what
		"machine_side":
			return "points at the %s's side: machines only take items in at the back (blue IN)" % what
		"belt":
			return "carries on to the next belt"
		"belt_backwards":
			return "runs into a belt coming the other way: turn one round (R)"
		"belt_side":
			return "points at the side of the sloped belt: it only takes items at its two ends"
		"router":
			return "feeds the %s" % what.to_lower()
		"router_side":
			return "points at a side of the %s that doesn't take items" % what.to_lower()
		"turret":
			return "loads the %s" % what.to_lower()
		"bin":
			return "fills the %s" % what.to_lower()
		"crate":
			return "fills the storage crate"
		"hub":
			return "hands parts to the Hub"
		"generator":
			return "feeds the %s: it burns %s" % [what, data.item_name(data.buildables[build.pieces["o:%d:%d" % [to.x, to.y]]["id"]]["fuel"]).to_lower()]
	return "leads nowhere yet"


## P4: a machine's two ports in words for its look-at line: what feeds its IN (behind it) and what takes from its
## OUT (in front): "IN (back, blue): fed by a belt   OUT (front, orange): onto a belt".
func machine_port_words(cell: Vector2i) -> String:
	var m: Factory.Machine = factory.machines.get(cell)
	if m == null:
		return ""
	var at_in := Factory.input_cell(m)
	var at_out := Factory.output_cell(m)
	var fed := "nothing feeds it yet (E loads it by hand)"
	if factory.belt_on(at_in) != null and factory.hands_to(at_in, cell):
		fed = "fed by a belt"
	elif factory.machines.has(at_in) and Factory.output_cell(factory.machines[at_in]) == cell:
		fed = "fed straight from the %s" % data.buildables[factory.machines[at_in].id]["name"]
	elif factory.routers.has(at_in):
		fed = "next to a %s" % data.buildables[build.pieces.get("o:%d:%d" % [at_in.x, at_in.y], {"id": "splitter"})["id"]]["name"].to_lower()
	var goes := "nothing takes it: it waits inside (E takes it)"
	if factory.belt_on(at_out) != null:
		goes = "onto a belt" if factory.belt_on(at_out).takes_from(at_out, cell) \
				else "BLOCKED: the belt there runs back into it (turn it round, R)"
	elif factory.machines.has(at_out):
		var next: Factory.Machine = factory.machines[at_out]
		goes = ("straight into the %s" % data.buildables[next.id]["name"]) if Factory.input_cell(next) == cell \
				else "into the side of the %s, which won't take it" % data.buildables[next.id]["name"]
	elif storages.has("o:%d:%d" % [at_out.x, at_out.y]):
		goes = "into a storage crate"
	elif factory.turrets.has(at_out) or factory.bins.has(at_out) or factory.routers.has(at_out):
		goes = "into the %s" % data.buildables[build.pieces["o:%d:%d" % [at_out.x, at_out.y]]["id"]]["name"].to_lower()
	return "IN (back, blue): %s   OUT (front, orange): %s" % [fed, goes]


## F6: the base log screen's supplies lines: what your machines made today and yesterday (the most first, up to
## eight things), what you eat and drink in a day, and (part 2) how many days of food and water yesterday's
## making comes to, so you can see whether the base keeps you.
func supplies_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("Your machines made today: " + _made_words(made_today()))
	out.append("Yesterday: " + _made_words(made_yesterday))
	var need := needs_per_day()
	out.append("You eat about %.1f cans of food and drink about %.1f clean waters a day." % [need["cans"], need["waters"]])
	var days := days_made(made_yesterday)
	out.append("Yesterday's making comes to %s and %s." % [_days_words(days["food"], "food"), _days_words(days["water"], "water")])
	return out


## F6: how many days of eating and drinking `made` comes to: {food: days, water: days} (what it holds counted at
## each item's food and water value against needs_per_day()).
func days_made(made: Dictionary) -> Dictionary:
	var food := 0.0
	var water := 0.0
	for item: String in made:
		food += data.item_value(item, "food") * int(made[item])
		water += data.item_value(item, "water") * int(made[item])
	var need := needs_per_day()
	return {"food": food / maxf(float(need["food"]), 0.001), "water": water / maxf(float(need["water"]), 0.001)}


## "about 3 days of food", "less than a day of water", "no food".
static func _days_words(days: float, what: String) -> String:
	if days <= 0.0:
		return "no " + what
	if days < 0.95:
		return "less than a day of " + what
	return "about %d day%s of %s" % [roundi(days), "" if roundi(days) == 1 else "s", what]


## F6: every machine you built, as {key, name, place, status, trouble}: its status in words ("working 40%", "needs
## Rainwater", "no power", "output full", ...), trouble = it's stuck. Stuck ones first, then by place.
func machine_report() -> Array:
	var out := []
	for cell: Vector2i in factory.machines:
		var key := "o:%d:%d" % [cell.x, cell.y]
		if not build.pieces.has(key) or build.pieces[key].get("town", false):
			continue
		var m: Factory.Machine = factory.machines[cell]
		var status := m.status()
		if status == "needs input":
			var missing := PackedStringArray()
			for item: String in m.recipe["in"]:
				if int(m.input.get(item, 0)) < int(m.recipe["in"][item]):
					missing.append(data.item_name(item))
			status = "needs " + ", ".join(missing) if not missing.is_empty() else status
		out.append({"key": key, "name": data.buildables[m.id]["name"], "place": base_log.direction(build.piece_center(key)),
				"status": status, "trouble": not status.begins_with("working")})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["trouble"] and not b["trouble"] if a["trouble"] != b["trouble"] else (a["place"] + a["name"] < b["place"] + b["name"]))
	return out


## F6: the machine report in lines for the base log screen ("Smelter (north): needs Scrap metal").
func machine_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for r: Dictionary in machine_report():
		out.append("%s%s: %s" % [r["name"], (" (%s)" % r["place"]) if r["place"] != "middle" else "", r["status"]])
	return out


func _made_words(made: Dictionary) -> String:
	if made.is_empty():
		return "nothing yet"
	var items := made.keys()
	items.sort_custom(func(a: String, b: String) -> bool: return made[a] > made[b] or (made[a] == made[b] and a < b))
	var parts := PackedStringArray()
	for item: String in items.slice(0, 8):
		parts.append("%s %d" % [data.item_name(item), made[item]])
	return ", ".join(parts) + (" and more" if items.size() > 8 else "")


## F6: what you eat and drink in a game day: food and water points, and that in cans of food and clean waters.
func needs_per_day() -> Dictionary:
	var day := clock.seconds_per_day
	var food := player._drain("food_drain") * day
	var water := player._drain("water_drain") * day
	return {"food": food, "water": water, "cans": food / maxf(data.item_value("canned_food", "food"), 1.0),
			"waters": water / maxf(data.item_value("clean_water", "water"), 1.0)}


## F5: what a wave is heading for, in words: "your salvager (Junkyard)" ("" if it isn't one of your pieces).
func wave_target_words(wave: Dictionary) -> String:
	var key := str(wave.get("key", ""))
	if key == "" or not build.pieces.has(key):
		return ""
	var noun := String(data.buildables[build.pieces[key]["id"]]["name"]).to_lower()
	var area := WorldMap.area_at(build.piece_center(key))
	var place := str((data.areas.get(area, {}) as Dictionary).get("name", "")) if area != "" else ""
	return "your %s%s" % [noun, (" (%s)" % place) if place != "" else ""]


## F5: the hearing threshold of an ordinary zombie (a shambler) at night or by day, with the difficulty: what the
## build ghost's rings and the look-at line measure against.
func hearing_threshold(night: bool) -> float:
	var z: Dictionary = data.zombies["shambler"]
	return difficulty.hearing(z, night) if difficulty != null else float(z["hearing_night"] if night else z["hearing_day"])


## F5: how loud a piece is as built: a machine or generator less its muffler, sound box and Dampened Gears; anything
## else (a turret's shot, a noisemaker, a tripwire's bell) its data loudness. `key` "" = a new one of `id`.
func loudness_of(id: String, key: String = "") -> float:
	var kind := build.kind_of(id)
	var base := float(data.buildables[id]["loudness"])
	if kind == "machine" or kind == "generator":
		var muffled := false
		var boxed := false
		if key != "" and build.pieces.has(key):
			var m: Factory.Machine = factory.machines.get(build.pieces[key]["cell"])
			if m != null:
				return noise.machine_loudness(m)
			if power.generators.has(key):
				muffled = bool(power.generators[key]["muffled"])
				boxed = bool(power.generators[key].get("boxed", false))
		return maxf(0.0, base - noise.muffle_cut(muffled, boxed) - noise.machine_quiet())
	return base


## F5: how far zombies hear a piece of `loudness` standing at `pos`, each way round (NoiseField.heard_radii):
## {"night": radii (with the season's cold-night carry), "day": radii, "loudness": loudness}. Cached until the
## build grid changes (the ghost asks again every frame while it stands on one cell).
func heard_preview(pos: Vector3, loudness: float) -> Dictionary:
	var bonus := float(clock.season_cfg().get("hearing_night", 0.0))
	var cache_key := "%d:%d:%d:%.1f:%.1f" % [floori(pos.x * 4.0), BuildGrid.level_at(pos.y), floori(pos.z * 4.0), loudness, bonus]
	if _heard_cache.has(cache_key):
		return _heard_cache[cache_key]
	if _heard_cache.size() > 64:
		_heard_cache.clear()
	var out := {"loudness": loudness, "night": noise.heard_radii(pos, loudness, hearing_threshold(true), bonus),
			"day": noise.heard_radii(pos, loudness, hearing_threshold(false))}
	_heard_cache[cache_key] = out
	return out


## F5: the furthest a preview's radii reach (its leakiest side), for the words on screen.
static func heard_far(radii: PackedFloat32Array) -> float:
	var far := 0.0
	for r: float in radii:
		far = maxf(far, r)
	return far


## F4: whether to offer the perk pick now (PerkPickScreen): unspent points, daytime, not offered yet today, and safe
## P12 (every log, both players: 7-14 perk points a sitting, none spent): a pick opens at any quiet moment, not once
## at dawn: points to spend, past the snooze (Later: PERK_SNOOZE_LATER; a zombie closed it: PERK_SNOOZE_CLOSED),
## alive, awake, on foot, PERK_OFFER_CALM since you last swung, fired or were hit, no living zombie within
## PERK_OFFER_SAFE, and daylight or a shelter round you. main.gd opens it (note_perk_offered).
func perk_offer_ready() -> bool:
	if skills.perk_points <= 0 or clock_hours() < perk_snooze_until:
		return false
	if player.dead or player.asleep or vehicles.driving != "" or clock_hours() - _combat_at < PERK_OFFER_CALM:
		return false
	if clock.is_night() and not guidance.is_sheltered(build, player_pos):
		return false
	return not zombie_within(PERK_OFFER_SAFE)


## P12: game hours since day 1 00:00 (the clock's day and time of day in one number).
func clock_hours() -> float:
	return (clock.day - 1) * 24.0 + clock.time_of_day


## P12: the perk pick opened: counted for the session log.
func note_perk_offered() -> void:
	stats.perk_picks_offered += 1


## P12: no perk pick for `hours` of game time: "Later" (or Esc), or a zombie came close ("zombie").
func perk_snooze(hours: float, why: String = "later") -> void:
	perk_snooze_until = clock_hours() + hours
	if why == "zombie":
		stats.perk_picks_closed += 1
	else:
		stats.perk_picks_later += 1


## P12: a swing, a shot or a hit taken: the perk pick waits PERK_OFFER_CALM after it.
func note_combat() -> void:
	_combat_at = clock_hours()


## F4: is a living zombie within `r` m of you (flat distance)?
func zombie_within(r: float) -> bool:
	var at := player_pos
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if not z.is_dead() and _flat_dist(z.pos, at) < r:
			return true
	return false


## F2: E on the radio mast: start the rescue broadcast (after broadcast_from). F4: the mast needs power to send,
## so it won't start on a network that can't carry it. Returns a message.
func start_broadcast(key: String) -> String:
	if not build.pieces.has(key) or build.kind_of(build.pieces[key]["id"]) != "radio_mast":
		return ""
	if rescue_state == "rescued":
		return "You were rescued. The radio is quiet."
	if rescue_state == "broadcasting":
		return broadcast_status()
	var from := float(data.milestones.get("broadcast_from", 18.0))
	if clock.time_of_day < from:
		return "Start the broadcast at dusk (after %d:00)" % int(from)
	if not mast_can_power(key):
		return "The mast needs %d W of power: run a power line to it from a generator with gas" % int(data.buildables[build.pieces[key]["id"]]["watts"])
	rescue_state = "broadcasting"
	rescue_day = clock.day
	broadcast_hours = 0.0
	rescue_due = -1.0
	_signal_on = true
	director.heat = float(data.noise["director"]["max_heat"])  # every zombie for miles hears it
	stats.note("started the rescue broadcast")
	base_log.add("Rescue broadcast started. Keep the mast powered and standing.", build.piece_center(key))
	return "Broadcasting! Keep the mast powered and standing for %d hours of signal." % int(_hours_needed())


## F4: whether the mast's network has room for its watts now (always, with power.free).
func mast_can_power(key: String) -> bool:
	if power.free:
		return true
	var net := power.network_of(key)
	if net.is_empty():
		return false
	var w := float(data.buildables[build.pieces[key]["id"]]["watts"])
	var own := w if power.wants.get(key, true) and power.is_powered(key) else 0.0  # already counted in demand
	return float(net["supply"]) - float(net["demand"]) + own + 1e-6 >= w


func _hours_needed() -> float:
	return float(data.milestones.get("broadcast_hours", 8.0))


## F4: the broadcast in a few words, for the mast's look-at line and E: signal so far, no power, or help coming.
func broadcast_status() -> String:
	if rescue_state != "broadcasting":
		return ""
	if rescue_due >= 0.0:
		return "They heard you! Rescue comes at %d:00: keep the mast standing" % int(data.milestones.get("rescue_hour", 6.0))
	var text := "Signal %.1f of %d hours" % [broadcast_hours, int(_hours_needed())]
	return text + (": NO POWER, signal down" if not _signal_on else ": keep it powered and standing")


## F2: the radio mast's piece key ("" if none stands).
func mast_key() -> String:
	return build.first_of_kind("radio_mast")


func _tick_rescue() -> void:
	var mast := mast_key()
	if rescue_state != "broadcasting":
		if mast != "":
			power.wants[mast] = false  # F4: an idle mast draws nothing
		return
	if mast == "":
		rescue_state = ""
		rescue_day = -1
		broadcast_hours = 0.0
		rescue_due = -1.0
		add_message("The radio mast fell. The broadcast is lost: rebuild it and try again.", 8.0)
		base_log.add("The radio mast fell: the rescue broadcast was lost", player_pos)
		return
	power.wants[mast] = true  # F4: it draws its watts (from the next power tick) while it broadcasts
	var on := power.is_powered(mast)
	if on != _signal_on:
		_signal_on = on
		var said := "The radio mast has power again: broadcasting." if on \
				else "The radio mast lost power: the signal is down. Get the generator running."
		if rescue_due < 0.0:
			add_message(said, 6.0)
			base_log.add(said, build.piece_center(mast))
	var now := clock.day * GameClock.HOURS_PER_DAY + clock.time_of_day
	if on:  # no power, no signal: silent, and the hours wait
		noise.continuous.append({"pos": BuildGrid.cell_mid(build.pieces[mast]["cell"], 1.0), "kind": "radio_mast", "key": mast,
				"loudness": float(data.milestones.get("broadcast_loudness", 100.0))})
	if on and rescue_due < 0.0:
		broadcast_hours += TICK / clock.seconds_per_hour()
		if broadcast_hours + 1e-6 >= _hours_needed():
			broadcast_hours = _hours_needed()
			var hour := float(data.milestones.get("rescue_hour", 6.0))
			rescue_due = floorf(now / GameClock.HOURS_PER_DAY) * GameClock.HOURS_PER_DAY + hour
			if rescue_due <= now:
				rescue_due += GameClock.HOURS_PER_DAY
			add_message("They heard you! Rescue comes at %d:00. Keep the mast standing." % int(hour), 8.0)
			base_log.add("The rescuers answered: they come at %d:00" % int(hour), build.piece_center(mast))
	if rescue_due >= 0.0 and now + 1e-6 >= rescue_due:
		rescue_state = "rescued"
		rescue_day = clock.day
		stats.note("was rescued")
		base_log.add("RESCUED on day %d" % clock.day, build.piece_center(mast))
		add_message("Rotors in the dawn: rescue is here. You made it.", 12.0)


func _on_piece_added(key: String) -> void:
	var piece: Dictionary = build.pieces[key]
	stats.note_built(piece["id"])
	match build.kind_of(piece["id"]):
		"storage":
			storages[key] = Inventory.new()
			storage_gear[key] = []
		"turret":
			factory.add_turret(piece["id"], piece["cell"])
		"machine":
			var m := factory.add_machine(piece["id"], piece["cell"], piece["side"])
			if str(data.buildables[piece["id"]].get("needs_node", "")) != "":  # F1: an extractor works at its node's purity
				m.node_rate = float(node_at(piece["cell"]).get("rate", 1.0))
		"belt":
			factory.add_belt(piece["cell"], piece["side"], piece["id"])
		"splitter", "merger":  # F3
			factory.add_router(build.kind_of(piece["id"]), piece["cell"], piece["side"])
		"hopper", "repair_station":
			factory.add_bin(piece["id"], piece["cell"], piece["side"])


## Removing one hands back whatever it was holding, on top of the build refund.
## If zombies wrecked it, the contents are lost.
func _on_piece_removed(key: String, piece: Dictionary) -> void:
	if build.kind_of(piece["id"]) == "cart_stop":  # F5: what its cart carried comes back to you
		var cargo := carts.removed(key)
		if not piece.get("destroyed", false):
			inventory.give_all(cargo)
	if build.kind_of(piece["id"]) == "rail_station":  # its cart goes with it; wrecked, the load lies where the cart stood
		var lost := rails.removed(key)
		if not lost.is_empty() and not lost["cargo"].is_empty():
			if piece.get("destroyed", false):
				drop_bag(lost["at"], lost["cargo"])
			else:
				inventory.give_all(lost["cargo"])
	var cans := power.take_refund(key) + climate.take_refund(key)  # M16: and a stove's waiting planks
	if cans > 0 and not piece.get("destroyed", false):
		inventory.add(data.buildables[piece["id"]]["fuel"], cans)  # unburnt fuel comes back
	if storages.has(key):
		var held := _counts_of(storages[key])
		var held_gear: Array = storage_gear.get(key, []).duplicate()
		storages.erase(key)
		storage_gear.erase(key)
		if not held.is_empty() or not held_gear.is_empty():
			var spot := build.center_for(piece["id"], piece["cell"], piece["side"])
			spot.y = floor_under(spot, spot.y)
			drop_bag(spot, held, held_gear)
	if build.kind_of(piece["id"]) == "foundation" and BuildGrid.level_of(piece["cell"]) > 0:
		_drop_through(piece["cell"])
		if piece.get("destroyed", false):
			base_log.add_once("floor fell", 20.0, "Part of the upper floor came down: what held it up is gone",
					build.center_for(piece["id"], piece["cell"], piece["side"]))
	if piece.get("destroyed", false) and build.player_placeable(piece["id"]) and build.kind_of(piece["id"]) != "foundation":
		var at := build.center_for(piece["id"], piece["cell"], piece["side"])
		var dir := base_log.direction(at)
		var what: String = String(data.buildables[piece["id"]]["name"]).to_lower()
		base_log.add("%s destroyed" % ((dir.substr(0, 1).to_upper() + dir.substr(1) + " " + what) if dir != "middle"
				else String(data.buildables[piece["id"]]["name"])), at)
	if build.is_object(piece["id"]) and build.kind_of(piece["id"]) == "turret" and factory.turrets.has(piece["cell"]):
		var parts: Dictionary = factory.turrets[piece["cell"]].parts
		if not piece.get("destroyed", false):
			for slot: String in parts:
				FactoryAccess.return_part(gear, parts[slot])
	if build.is_object(piece["id"]) and build.kind_of(piece["id"]) in ["machine", "belt", "turret", "hopper", "repair_station",
			"splitter", "merger"]:  # F3
		var m: Factory.Machine = factory.machines.get(piece["cell"])
		var muffled := m != null and m.muffled
		var boxed := m != null and m.boxed
		var held := factory.remove_at(piece["cell"])
		if not piece.get("destroyed", false):
			inventory.give_all(held)
			if muffled:
				inventory.give_all(data.noise["muffler"]["cost"])
			if boxed:
				inventory.give_all(data.noise["sound_box"]["cost"])  # F5


## Practising a skill (`times` over, e.g. seconds of sprinting); says so when it levels up ("Strength 2")
## and when a perk point is earned. (A signal from Skills back to here would make a reference cycle and
## leak every SimWorld.)
func _practice(skill: String, action: String, times: float = 1.0) -> void:
	var before := skills.level(skill)
	var points := skills.perk_points
	if skills.practice(skill, action, times) > before:
		add_message("%s %d" % [skills.skill_name(skill), skills.level(skill)], 5.0)
		stats.note_level(skill, skills.level(skill))
	if skills.perk_points > points:
		add_message("Perk point! Press K to spend it", 6.0)
		stats.note_perk_points(skills.perk_points - points)


## P3: spends a perk point on `perk` (the skills screen's buttons). Returns "" or why not.
func spend_perk(perk: String) -> String:
	var why := skills.spend(perk)
	if why == "":
		stats.note_perk(perk)
	return why


## P13: whether a tree's points can be taken back now (once a game day).
func can_reset_perks() -> bool:
	return perk_reset_day != clock.day


## P13: takes every point out of `tree` and hands them back, once a game day. Returns "" or why not.
func reset_perks(tree: String) -> String:
	if not data.skills["trees"].has(tree):
		return "No such tree"
	if skills.tree_points(tree) <= 0:
		return "No points in %s to take back" % skills.tree_name(tree)
	if not can_reset_perks():
		return "You took points back today already: tomorrow"
	var n := skills.reset_tree(tree)
	perk_reset_day = clock.day
	stats.perk_resets += 1
	add_message("%d point%s back from %s" % [n, "" if n == 1 else "s", skills.tree_name(tree)], 3.0)
	return ""


## P3: learns which town cells belong to which house (TownPlan.generate's "houses"), for the session log.
func know_houses(plan: Dictionary) -> void:
	house_cells.clear()
	for h: Dictionary in plan.get("houses", []):
		var parts: PackedStringArray = str(h["name"]).split("_")  # house_3_e; W3c west_3_e (a West Street house)
		var label := "house %s (%s side)" % [parts[1], "east" if parts[2] == "e" else "west"] if parts.size() == 3 else str(h["name"])
		if parts.size() == 3 and parts[0] != "house":
			label = "%s Street house %s (%s side)" % [parts[0].capitalize(), parts[1], "east" if parts[2] == "e" else "west"]
		if parts.size() < 3 or not parts[2] in ["e", "w"]:
			label = str(h["name"]).replace("_", " ")  # W3d: "farmhouse west", "hunting cabin"
		for c: Vector2i in h["cells"]:
			house_cells[c] = label


## Placing a piece yourself trains Building (not the town, a save or a demo base being laid).
func _on_piece_built(key: String) -> void:
	if not stats.muted:
		_practice("building", "place")
	# S4 (Playtest #1: "not able to figure out the building and machines"): a machine placed with no power
	# says so at once, instead of standing there silent.
	if build.pieces.has(key) and not power.free:
		var b: Dictionary = data.buildables[build.pieces[key]["id"]]
		if float(b.get("watts", 0.0)) > 0.0 and not power.fed(key):
			var say := "%s placed. It needs power: run a Power line to it (B, Power)" % b["name"]
			if not messages.any(func(m: Dictionary) -> bool: return m["text"] == say):  # once for a row of fences
				add_message(say, 8.0)


# --- The world gets worse (M11) -------------------------------------------------

## Each new day: fresh food rots, and about three weeks in the town's gas goes stale.
func _new_day(midnight: bool = true) -> void:
	salvage.new_day(clock.day)  # R1a: stumps become saplings, saplings trees again
	if midnight:
		_supply_day()  # R1b: a truck off the road every few days, a forage pile a day
	made_yesterday = _made_since(made_mark)  # F6
	made_mark = factory.made.duplicate()
	for piece: Dictionary in gear.wear_day():
		add_message("Your %s is worn out: its bonuses stop until you repair it" % piece["name"], 5.0)
	var rotted := _spoil(inventory)
	for key: String in storages:
		_spoil(storages[key])
	for id: String in loot.containers:
		if loot.containers[id]["searched"]:
			_spoil(loot.inventory(id))
	if rotted > 0:
		add_message("%d of your vegetables rotted" % rotted, 5.0)
	if clock.day >= int(data.survival["gas_stale_day"]) and vehicles.go_stale() > 0:
		add_message("The gas left in the town's cars has gone stale", 6.0)


## Fresh food (items.json "spoil_days" = how long it keeps, on average) rots into rotten food.
## Returns how many rotted.
func _spoil(inv: Inventory) -> int:
	var rotted := 0
	for item: String in inv.items():
		var days := data.item_value(item, "spoil_days")
		if days <= 0.0:
			continue
		var debt: float = float(inv.spoil_debt.get(item, 0.0)) + inv.count(item) / days
		var n := mini(floori(debt), inv.count(item))
		inv.spoil_debt[item] = debt - n
		if n > 0:
			inv.remove(item, n)
			inv.add("rotten_food", n)
			rotted += n
	return rotted


## Fresh food you find in the town has been sitting there since the outbreak: after a week it's rotten.
func _rot_old_food(items: Dictionary) -> Dictionary:
	if clock.day < int(data.survival["found_food_rots_day"]):
		return items
	var out := {}
	for item: String in items:
		var key := "rotten_food" if data.item_value(item, "spoil_days") > 0.0 else item
		out[key] = int(out.get(key, 0)) + int(items[item])
	return out


const CORPSE := "corpse_"  # S4: loot container id prefix for a dead zombie
const TRUCK := "truck_"  # R1b: loot container id prefix for a crashed supply truck's back
const GUARDIAN_POSTS := ["police", "pharmacy", "barn_west", "tower"]  # R1b: where a named guardian can stand (guardian_posts)


func _count_kills() -> void:
	for id: int in horde.zombies:
		if horde.zombies[id].is_dead() and not _counted_dead.has(id):
			_counted_dead[id] = true
			tally["kills"] += 1
			_add_corpse(horde.zombies[id])
	for cid: String in loot.containers.keys():  # a cleared corpse takes its container with it
		if cid.begins_with(CORPSE) and not horde.zombies.has(int(cid.trim_prefix(CORPSE))):
			loot.remove(cid)


## S4: a dead zombie becomes a searchable container where it fell (Zomboid-style): the "zombie" loot table,
## plus whatever it carried (_zombie_drop).
func _add_corpse(z: ZombieBrain) -> void:
	var cid := CORPSE + str(z.id)
	loot.add(cid, z.loot_table, z.pos)  # R1a: a wave zombie's pockets are fuller
	if int(embedded_bolts.get(z.id, 0)) > 0:
		loot.add_extra(cid, {"bolt": int(embedded_bolts[z.id])})
		embedded_bolts.erase(z.id)
	_zombie_drop(z, cid)
	if not _told_corpse:
		_told_corpse = true
		add_message("Dead zombies can be searched (E on the body)", 5.0)


# --- Loot (M13) --------------------------------------------------------------------

## Gear a finished search turns up: the container's chance (gear.json "containers"), rolled again on
## a Lucky Find. Its own seeded stream, so the same seed finds the same gear.
func _search_gear(found: Dictionary) -> Array:
	var chance := difficulty.chance("loot_abundance",
			float(data.gear["containers"].get(found.get("table", ""), 0.0)))
	var out := []
	if chance <= 0.0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, found["id"], "gear"])
	for i in (2 if found.get("lucky", false) else 1):
		if rng.randf() < chance:
			out.append(gear.roll_piece(rng, found["table"]))
	return out


## A dead zombie may carry a piece (S4: in its corpse, searched with E; it used to drop a bag): zombie_drop
## chance by type (runners more), and a named zombie always carries its unique (Old Pete: Pete's Fire Axe).
func _zombie_drop(z: ZombieBrain, cid: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "drop", z.id])
	var piece := {}
	var unique: String = data.gear["zombie_uniques"].get(z.type, "")
	if unique != "":
		piece = gear.roll_unique(rng, unique)
	elif rng.randf() < difficulty.chance("loot_abundance",
			float(data.gear["zombie_drop"].get(z.type, data.gear["zombie_drop"]["default"]))):
		piece = gear.roll_piece(rng, "zombie")
	if piece.is_empty():
		return
	stats.note_gear(piece.get("rarity", "white"))
	var extra: Dictionary = data.guns["zombie_extra_uniques"].get(z.type, {})
	var pieces := [piece]
	if extra.has("unique"):  # M14: Old Pete also carries his deer rifle
		pieces.append(gear.roll_unique(rng, extra["unique"]))
	if not (extra.get("ammo", {}) as Dictionary).is_empty():  # and some rounds (R1b: the named dead's pockets: shells, med kits, nails)
		loot.add_extra(cid, extra["ammo"].duplicate())
	loot.add_gear(cid, pieces)
	if unique != "" or piece["rarity"] in ["gold", "set"]:
		add_message("%s is carrying something %s: search the body" % [data.zombies[z.type]["name"] if unique != "" else "That one",
				Gear.rarity_word(piece["rarity"])], 6.0)


## A message when you find a unique or set piece in a search.
func _announce(piece: Dictionary, who: String) -> void:
	if piece["rarity"] in ["gold", "set"]:
		add_message("%s something %s: %s" % [who, Gear.rarity_word(piece["rarity"]), piece["name"]], 6.0)


## M13: Old Pete, the named zombie, standing in the factory hall (TownPlan.factory()["pete"]).
func spawn_old_pete() -> ZombieBrain:
	var at: Dictionary = TownPlan.factory()["pete"]
	var z := horde.spawn("old_pete", at["pos"])
	z.facing = at["facing"]
	z.set_guard(at["guard"], at["pos"])  # Q4: he never leaves the hall
	return z


# --- Supplies (R1b) ----------------------------------------------------------------

## R1b: at each new day the supply schedule runs (Supplies.new_day): a truck off the road every few days and a forage
## pile on a clear spot round town.
func _supply_day() -> void:
	var came := supplies.new_day(clock.day, clock_hours(), _pile_spot_taken)
	for t: Dictionary in came["trucks"]:
		place_truck(t)


## R1b: no forage pile here: off the map, on a road, on a cell something stands on (a floor, a foundation, a crate, a
## town prop), in a house, on a resource node or by its model, by a truck, or under a player's start.
func _pile_spot_taken(at: Vector3) -> bool:
	var flat := Vector2(at.x, at.z)
	if not WorldMap.EXTENT.has_point(flat) or WorldMap.on_road(flat, 3.0):
		return true
	var cell := BuildGrid.world_to_cell(at)
	if house_cells.has(cell) or build.nodes.has(cell) or build.pieces.has("f:%d:%d" % [cell.x, cell.y]) \
			or build.pieces.has("o:%d:%d" % [cell.x, cell.y]):
		return true
	for n: Dictionary in resource_nodes:
		if _flat_dist(at, n["prop_pos"]) < 5.0 or _flat_dist(at, n["pos"]) < 4.0:
			return true
	for t: Dictionary in supplies.trucks:
		if _flat_dist(at, t["pos"]) < 8.0:
			return true
	for s: PlayerSlot in players:
		if _flat_dist(at, s.spawn_point) < 6.0:
			return true
	return false


## R1b: a truck `t` (Supplies.add_truck) goes into the world: its back a container to search (the truck's loot table)
## and a wreck to strip for scrap, its horn a noise until it's searched (Supplies.noise_sources), `zombies` shamblers
## already shuffling toward it, a base log line (the radio relays it) naming the spot, and a message with the direction
## for anyone awake. `quiet`: just the container and the wreck (a load, a flag).
func place_truck(t: Dictionary, quiet: bool = false) -> void:
	var id := str(t["id"])
	if not loot.containers.has(id):
		loot.add(id, str(supplies.truck_cfg().get("table", "supply_truck")), t["pos"])
	salvage.wrecks[id] = str(t["model"])
	if quiet:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, id, "crowd"])
	for i in int(supplies.truck_cfg().get("zombies", 3)):
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(7.0, 11.0)
		var z := horde.spawn("shambler", t["pos"] + Vector3(cos(a) * r, 0, sin(a) * r))
		z.facing = (t["pos"] - z.pos).normalized()
		z.hear(t["pos"], "truck:" + id, 600.0)
	base_log.add("A supply truck went off the road on %s: its horn's stuck on" % t["where"], t["pos"])
	add_message("A horn starts blaring somewhere to the %s" % base_log.direction(t["pos"]), 8.0)


## R1b: whether a truck's back has been searched (its horn stops then).
func truck_searched(id: String) -> bool:
	return loot.containers.has(id) and bool(loot.containers[id]["searched"])


## R1b: after a load: the saved trucks' containers and wrecks again (their searched state and contents come after, with
## every other container's, in SaveGame.apply).
func register_supplies() -> void:
	for t: Dictionary in supplies.trucks:
		place_truck(t, true)


## R1b (Emmitt: "more places like where we got Pete's old rifle"): the named dead at their posts, each with a gold piece
## of their own (gear.json zombie_uniques) and their pockets (guns.json zombie_extra_uniques): the sheriff in the police
## station's armory, the pharmacist behind her counter, the farmer in the west barn, the lineman at the water tower.
## Old Pete's pattern (spawn_old_pete): a guardian who never leaves the place. Each is put out once a game
## (Supplies.guardians); a living one comes back through the horde's save. Returns the zombies put out.
func spawn_guardians() -> Array:
	var out := []
	var posts := guardian_posts()
	for type: String in data.supplies.get("guardians", {}):
		if supplies.guardians.has(type) or not data.zombies.has(type):
			continue
		var post := str(data.supplies["guardians"][type].get("post", ""))
		if not posts.has(post):
			continue
		var at: Dictionary = posts[post]
		var z := horde.spawn(type, at["pos"])
		z.facing = at["facing"]
		z.set_guard(at["guard"], at["pos"])
		supplies.guardians.append(type)
		out.append(z)
	return out


## R1b: where each guardian stands, from the seeded plans (so the same in every copy of this game): "police" (the
## armory behind the inside wall, facing its doorway), "pharmacy" (by the back wall, facing the door), "barn_west"
## (inside the big doorway), "tower" (the south side of the water tower). Each: {pos, facing, guard: Rect2}.
func guardian_posts() -> Dictionary:
	var out := {}
	var downtown := DowntownPlan.generate(seed_value)
	var police := DowntownPlan.shop(downtown, "police")
	if not police.is_empty():
		var r: Rect2 = police["rect"]
		var wall_row := int(police["door_cell"].y) + int(police["inside_wall"])
		var cell := _free_shop_cell(downtown, police, Vector2(r.get_center().x, r.end.y - 3.0),
				func(c: Vector2i) -> bool: return c.y >= wall_row)
		if cell.x > -9999:
			var doorway := Vector2i(int(r.position.x / BuildGrid.GRID) + int(police["inside_doorway"]), wall_row)
			out["police"] = {"pos": _cell_mid(cell), "facing": _toward(cell, doorway), "guard": r}
	var pharmacy := DowntownPlan.shop(downtown, "pharmacy")
	if not pharmacy.is_empty():
		var r: Rect2 = pharmacy["rect"]
		var cell := _free_shop_cell(downtown, pharmacy, Vector2(r.get_center().x, r.position.y + 1.0),
				func(_c: Vector2i) -> bool: return true)
		if cell.x > -9999:
			out["pharmacy"] = {"pos": _cell_mid(cell), "facing": _toward(cell, pharmacy["door_cell"]), "guard": r}
	for barn: Dictionary in RuralPlan.generate(seed_value)["barns"]:
		if barn["farm"] == "west":
			var r: Rect2 = barn["rect"]
			out["barn_west"] = {"pos": Vector3(r.position.x + 3.0, 0.1, r.position.y + 9.0), "facing": Vector3(-1, 0, 0), "guard": r}
	out["tower"] = {"pos": ParkPlan.TOWER_POS + Vector3(0, 0.1, 4.5), "facing": Vector3(0, 0, 1),
			"guard": ParkPlan.tower_rect().grow(7.0)}
	return out


## The shop cell nearest `target` that `keep` allows, isn't a door and is clear of the shop's props; (-9999, -9999) if none.
func _free_shop_cell(plan: Dictionary, shop: Dictionary, target: Vector2, keep: Callable) -> Vector2i:
	var best := Vector2i(-9999, -9999)
	var best_d := INF
	for c: Vector2i in shop["cells"]:
		if c == shop["door_cell"] or c == shop["back_door_cell"] or not bool(keep.call(c)):
			continue
		var mid := Vector2((c.x + 0.5) * BuildGrid.GRID, (c.y + 0.5) * BuildGrid.GRID)
		if not DowntownPlan.is_clear(plan, mid, 0.7):
			continue
		var d := mid.distance_to(target)
		if d < best_d:
			best_d = d
			best = c
	return best


static func _cell_mid(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * BuildGrid.GRID, 0.1, (c.y + 0.5) * BuildGrid.GRID)


static func _toward(a: Vector2i, b: Vector2i) -> Vector3:
	var v := Vector3(b.x - a.x, 0, b.y - a.y)
	return v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD


## R1b: the named dead still standing, for the map: [{type, name, pos}].
func named_alive() -> Array:
	var out := []
	for id: int in horde.zombies:
		var z: ZombieBrain = horde.zombies[id]
		if bool(data.zombies[z.type].get("named", false)) and not z.is_dead():
			out.append({"type": z.type, "name": str(data.zombies[z.type]["name"]), "pos": z.pos})
	return out


## R on a machine that can make more than one thing (the Press: nails or repair kits): switches to the
## next recipe. What's waiting in its input, and a craft in progress, go back in your pockets.
## Returns a message ("" if the machine has only one recipe).
func cycle_recipe(cell: Vector2i) -> String:
	var m: Factory.Machine = factory.machines.get(cell)
	if m == null:
		return ""
	var ids: Array = data.buildables[m.id].get("recipes", [])
	if ids.size() < 2:
		return ""
	var back := m.input.duplicate()
	if m.crafting:
		for item: String in m.recipe["in"]:
			back[item] = int(back.get(item, 0)) + int(m.recipe["in"][item])
	inventory.give_all(back)
	m.input = {}
	m.crafting = false
	m.progress = 0.0
	factory.set_recipe(m, ids[(ids.find(m.recipe_id) + 1) % ids.size()])
	return "%s now makes %s" % [data.buildables[m.id]["name"], m.recipe["name"]]


## Days survived, deaths, kills and noise made (infamy), for the pause menu.
func stats_text() -> String:
	return "Day %d    Deaths %d    Zombies killed %d    Noise made %d" % [clock.day, tally["deaths"], tally["kills"],
			roundi(director.infamy)]
