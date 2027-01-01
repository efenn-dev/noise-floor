extends "res://test/base_test.gd"
## The two copies intentionally disagree about cover. Only the host has a target query.
var host: SimWorld
var guest: GuestWorld
var link: NetSync
var net: NetSession
var wire: Array[Dictionary] = []
var arrivals: Array[Dictionary] = []
var rig: Node3D
var shooter: Shooter
var target: ZombieBrain
var barrier := false


func _begin(base: String) -> void:
	await tree.process_frame
	host = SimWorld.new(10.0)
	host.add_player("Scout")
	var s: PlayerSlot = host.players[1]
	s.pos = Vector3.ZERO
	var gun := s.gear.make(base, "civilian", "white")
	s.gear.pieces.append(gun)
	s.gear.equip(gun.uid)
	gun.loaded = 1
	s.guns.hands = s.gear.slot_of(gun)
	target = host.horde.spawn("shambler", Vector3(0, 0, -25))
	target.hp = 1000.0
	guest = GuestWorld.new(10.0)
	eq(SaveGame.apply(guest, JSON.parse_string(JSON.stringify(NetSync.snapshot(host)))), "", "loaded")
	guest.local = 1
	guest.active = 1
	guest.send = _send
	link = NetSync.new(host)
	link.forget()
	_refresh()
	guest.guns.raising = 0.0
	host.flight.cover = _cover
	host.flight.actors = _actors
	guest.flight.landed.connect(_arrived)
	net = NetSession.start(tree.root)
	net.role = "joiner"
	rig = Node3D.new()
	tree.root.add_child(rig)
	var eye := Camera3D.new()
	rig.add_child(eye)
	eye.position.y = 1.65
	var builder := BuildController.new()
	rig.add_child(builder)
	builder.setup(guest, eye, [])
	shooter = Shooter.new()
	rig.add_child(shooter)
	shooter.setup(guest, eye, builder, [])
	arrivals.clear()
	wire.clear()
	barrier = false


func _end() -> void:
	rig.queue_free()
	net.close()
	await tree.process_frame


func _send(packet: Dictionary) -> void:
	wire.append(bytes_to_var(var_to_bytes(packet)))


func _arrived(event: Dictionary) -> void:
	arrivals.append(event)


func _cover(a: Vector3, b: Vector3) -> Dictionary:
	if barrier and a.z > -3.0 and b.z <= -3.0:
		return {"pos": a.lerp(b, (-3.0 - a.z) / (b.z - a.z)), "surface": "Steel"}
	return {}


func _actors(a: Vector3, b: Vector3) -> Dictionary:
	if a.z > target.pos.z and b.z <= target.pos.z:
		return {"zombie": target.id, "zone": "torso", "pos": a.lerp(b, (target.pos.z - a.z) / (b.z - a.z))}
	return {}


func _refresh() -> Dictionary:
	var d: Dictionary = NetSession.unpack(NetSession.pack(link.refresh(0.1)))
	NetSync.apply_refresh(guest, d, 1)
	return d


func _press() -> void:
	shooter.fire()
	eq(wire.size(), 1, "one reliable action for the entire trigger pull")
	if wire.is_empty():
		return
	eq(wire[0].do, "fire_round", "request flight, never send a victim or a damage value")
	check(guest.flight.flying.is_empty(), "no local damage simulation")
	eq(int(guest.guns.gun().loaded), 0, "immediate local ammo response")
	link.run_action(1, wire[0])
	eq(int(host.players[1].guns.gun().loaded), 0, "one authoritative round spent")
	near(target.hp, 1000.0, "the trigger alone cannot hurt the target")


func test_host_cover_wins_and_eight_pellets_have_one_owner() -> void:
	await _begin("shotgun")
	barrier = true
	_press()
	eq(host.flight.flying.size(), 8, "host rolls all pellet paths")
	if not wire.is_empty():
		link.run_action(1, wire[0])
		eq(host.flight.flying.size(), 8, "duplicate action did not spawn more pellets")
	host.step()
	var sent := _refresh()
	eq(arrivals.size(), 8, "one report for each impact")
	for event: Dictionary in arrivals:
		eq(event.surface, "Steel", "the guest sees the host's obstruction")
		eq(event.owner, 1, "the host attached the shooter")
	NetSync.apply_refresh(guest, sent, 1)
	_refresh()
	eq(arrivals.size(), 8, "same refresh and following refresh cannot repeat impacts")
	host.step()  # queued world sounds become audible on the next tick
	_refresh()
	var clangs := guest.noise.recent.filter(func(s: Dictionary) -> bool: return s.kind == "strike_steel")
	eq(clangs.size(), 1, "one host clang reaches the guest who fired")
	if not clangs.is_empty():
		eq(clangs.front().by, 1, "shot sound credited to the guest")
		near(clangs.front().pos.z, -3.0, "the guest hears the host wall position")
	near(target.hp, 1000.0, "no pellet passed through the host wall")
	await _end()


func test_live_bolt_switch_and_ownership() -> void:
	await _begin("crossbow")
	var before := host.skills.xp.duplicate()
	_press()
	guest.swap_hands()
	if wire.size() == 2:
		link.run_action(1, wire[1])
	host.step()
	_refresh()
	eq(guest.projectiles.size(), 1, "flight is visible on the second PC")
	near(target.hp, 1000.0, "bolt has not arrived")
	for step in 11:
		host.step()
	_refresh()
	check(target.hp < 1000.0, "the original crossbow still hits")
	eq(guest.projectiles.size(), 0, "visual bolt is retired on contact")
	eq(arrivals.size(), 1, "only one bolt arrived")
	eq(host.active, 0, "restored the host slot")
	eq(host.skills.xp, before, "host receives no guest XP")
	check(float(host.players[1].skills.xp.get("firearms", 0)) > 0.0, "guest earned the practice")
	eq(guest.skills.xp, host.players[1].skills.xp, "credit reaches the second copy")
	eq(shooter.last_hit_id, target.id, "late feedback reaches the shooter")
	await _end()


func test_a_recovered_bolt_is_one_shared_item() -> void:
	await _begin("crossbow")
	barrier = true
	_press()
	if host.flight.flying.size() != 1:
		check(false, "expected one live bolt")
		await _end()
		return
	host.flight.flying[0].stats.bolt_survival = 1.0
	for i in 3:
		host.step()
	_refresh()
	eq(guest.projectile_pickups, host.projectile_pickups, "same resting place on both PCs")
	eq(guest.projectile_pickups.size(), 1, "one bolt came to rest at the wall")
	if guest.projectile_pickups.size() == 1:
		var key: String = guest.projectile_pickups.keys()[0]
		guest.player_pos = guest.projectile_pickups[key]
		var before := guest.inventory.count("bolt")
		guest.take_all(key)
		eq(wire.size(), 2, "one request to recover it")
		link.run_action(1, wire.back())
		_refresh()
		eq(guest.inventory.count("bolt"), before + 1, "one bolt returned")
		eq(host.players[1].inventory.count("bolt"), before + 1, "the host agreed")
		eq(host.loot.inventory(key).count("bolt"), 0, "there is no second bolt for the host")
		host.player_pos = guest.player_pos
		var held := host.inventory.count("bolt")
		host.take_all(key)
		eq(host.inventory.count("bolt"), held, "the host cannot take the guest's recovered bolt")
		eq(arrivals.size(), 1, "taking it did not replay the impact")
	await _end()


func test_host_shot_never_gives_the_guest_a_hit_marker() -> void:
	await _begin("pistol")
	_press()
	# Cover stops the guest's shot. The host then hits the target with the same ticket.
	barrier = true
	host.step()
	_refresh()
	barrier = false
	var weapon := host.gear.make("hunting_rifle", "civilian", "white")
	weapon.loaded = 1
	host.gear.pieces.append(weapon)
	host.gear.equip(weapon.uid)
	host.guns.hands = "primary"
	eq(host.fire_round(Vector3.UP * 1.5, Vector3.FORWARD, weapon.uid, true, 0), "", "host also fires")
	for i in 3:
		host.step()
	_refresh()
	check(target.hp < 1000.0, "host shot reached its target")
	eq(arrivals.size(), 2, "both impacts visible")
	eq(shooter.last_hit_id, -1, "host kill feedback cannot be claimed by guest")
	await _end()


func test_origin_and_weapon_checked_by_host() -> void:
	await _begin("pistol")
	shooter.fire()
	if wire.is_empty():
		check(false, "missing shot request")
		await _end()
		return
	var packet := wire[0]
	packet.args[0] = Vector3(0, 1.6, -40)
	link.run_action(1, packet)
	_refresh()
	check(host.flight.flying.is_empty(), "no shot from the far side of the wall")
	eq(guest.gear.gun().loaded, 1, "invalid origin refunded")
	packet.args[0] = Vector3.DOWN * 1.0
	packet.n += 1
	link.run_action(1, packet)
	check(host.flight.flying.is_empty(), "an upstairs player cannot launch below the slab")
	packet.args[0] = Vector3.UP * 1.6
	packet.args[2] += 50
	packet.n += 1
	link.run_action(1, packet)
	check(host.flight.flying.is_empty(), "foreign weapon ID rejected")
	eq(host.players[1].gear.gun().loaded, 1, "rejections do not spend the round")
	await _end()


func test_out_of_order_or_early_shot_cannot_skip_a_reload() -> void:
	await _begin("pistol")
	shooter.fire()
	if wire.is_empty():
		check(false, "missing pistol request")
		await _end()
		return
	var guns: Gunplay = host.players[1].guns
	guns.reloading = 1.0
	guns.gun().loaded = 0
	host.players[1].inventory.give_all({"ammo_standard": 8})
	link.run_action(1, wire[0])
	check(host.flight.flying.is_empty(), "no shot before the reload finishes")
	near(guns.reloading, 1.0, "a rejected request does not finish the reload")
	guns.reloading = 0.0
	guns.gun().loaded = 1
	link.run_action(1, wire[0])
	eq(guns.gun().loaded, 1, "late duplicate is still rejected after reloading")
	check(host.flight.flying.is_empty(), "no unexpected discharge")
	await _end()


func test_stale_weapon_and_old_hits_cannot_deal_damage() -> void:
	await _begin("pistol")
	shooter.fire()
	host.players[1].guns.hands = "melee"
	if not wire.is_empty():
		link.run_action(1, wire[0])
	link.run_action(1, {"do": "shoot_zombie", "args": [target.id, "head"], "n": 12})
	link.run_action(1, {"do": "pellets_hit", "args": [Vector3.ZERO, [[target.id, 1.0]]], "n": 13})
	_refresh()
	near(target.hp, 1000.0, "old hit reports have no authority")
	check(host.flight.flying.is_empty(), "wrong weapon rejected")
	eq(guest.guns.hands, "melee", "rejection restored the guest's current slot")
	eq(int(guest.gear.equipped.sidearm.loaded), 1, "rejected shot did not cost ammunition")
	await _end()
