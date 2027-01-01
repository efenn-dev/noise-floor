extends RefCounted
## The solo world or the host advances each shot. A guest receives only the result.
signal landed(event: Dictionary)
signal released(group: int)
signal passed(listener: int, at: Vector3, bolt: bool)

# One report per material per trigger. The eight pellets still resolve independently.
const SOUNDS := {"spark": "strike_steel", "wood": "strike_timber", "dust": "strike_stone", "grit": "strike_ground"}

var cover: Callable
var actors: Callable
var straight := false  # the local range and controlled tests can turn off spread
var flying: Array[Dictionary] = []


## SimWorld.fire has already spent the round and saved the pre-recoil cone.
func launch(sim: SimWorld, origin: Vector3, forward: Vector3, group: int) -> void:
	var st := sim.guns.stats()
	var base := sim.guns.base_id()
	var directions := sim.guns.shot_directions(forward, true)
	var speed := float(st["projectile_speed"])
	var damage := sim.guns.damage()
	var limit := float(st["range"]) if base == "shotgun" else float(sim.data.guns["ray_range"])
	if base == "crossbow":
		limit = speed * 4.0  # preserve the old bolt lifetime
	var reports := {}
	for direction: Vector3 in directions:
		var velocity := (forward.normalized() if straight and sim.local == sim.active else direction) * speed
		flying.append({"id": sim._next_projectile, "group": group, "base": base, "stats": st,
				"weapon": str(sim.guns.gun()["name"]), "owner": sim.active, "damage": damage, "reports": reports,
				"start": origin, "pos": origin, "velocity": velocity, "initial": velocity,
				"age": 0.0, "limit": limit / speed})
		sim._next_projectile += 1
	released.emit(group)


func advance(sim: SimWorld, dt: float) -> void:
	if flying.is_empty():
		return
	for shot: Dictionary in flying.duplicate():
		var st: Dictionary = shot["stats"]
		var age := float(shot["age"])
		var elapsed := minf(dt, float(shot["limit"]) - age)
		var start: Vector3 = shot["pos"]
		var velocity: Vector3 = shot["velocity"]
		var gravity := Vector3.DOWN * float(st["projectile_gravity"])
		var finish := start + velocity * elapsed + gravity * (0.5 * elapsed * elapsed)
		# Clip to cover first. The actor query cannot hit through a nearer wall.
		var hit: Dictionary = cover.call(start, finish) if cover.is_valid() else {}
		if actors.is_valid():
			var body: Dictionary = actors.call(start, hit.get("pos", finish))
			if not body.is_empty():
				hit = body
		var fraction := 1.0
		if not hit.is_empty():
			fraction = clampf(start.distance_to(hit["pos"]) / maxf(start.distance_to(finish), 0.00001), 0.0, 1.0)
		shot["age"] = age + elapsed * fraction
		shot["pos"] = hit.get("pos", finish)
		if sim.players.size() > 1:
			_flyby(sim, shot, start, shot["pos"])
		shot["velocity"] = velocity + gravity * elapsed * fraction
		if hit.is_empty() and float(shot["age"]) < float(shot["limit"]) - 0.000001:
			continue
		flying.erase(shot)
		_resolve(sim, shot, hit)


## Clip before checking ears. A wall in front of a teammate stops the pass-by too.
func _flyby(sim: SimWorld, shot: Dictionary, a: Vector3, b: Vector3) -> void:
	if a.is_equal_approx(b):
		return
	for i in sim.players.size():
		var slot: PlayerSlot = sim.players[i]
		if i == shot.owner or slot.away or slot.stats.dead or shot.reports.has(i):
			continue
		var ear := slot.pos + Vector3.UP * (0.95 if slot.sneaking else 1.65)
		var closest := Geometry3D.get_closest_point_to_segment(ear, a, b)
		if (ear - b).dot(b - a) > 0 or (ear - a).dot(b - a) < 0:
			continue
		if closest.distance_squared_to(ear) <= 2.25 and closest.distance_squared_to(shot.start) > 4.0:
			shot.reports[i] = true
			passed.emit(i, closest, shot.base == "crossbow")


static func contact_fx(surface: String) -> String:
	match surface.to_lower():
		"steel", "metal", "backstop", "roof", "wall", "freight":
			return "spark"
		"timber", "frame", "wood", "tree":
			return "wood"
		"ground", "soil", "grass", "soft":
			return "grit"
		"glass":
			return "glass"
	return "dust"


func _resolve(sim: SimWorld, shot: Dictionary, hit: Dictionary) -> void:
	var at: Vector3 = shot["pos"]
	var origin: Vector3 = shot["start"]
	var distance := origin.distance_to(at)
	var st: Dictionary = shot["stats"]
	var damage := float(shot["damage"]) * Gunplay.distance_factor(st, distance)
	var id := int(hit.get("zombie", -1))
	var zone := str(hit.get("zone", ""))
	var surface := str(hit.get("surface", "Miss" if hit.is_empty() else "Cover"))
	var fx := "" if hit.is_empty() else contact_fx(surface)
	var broke := false
	var embedded := false
	var killed := false
	var old_slot := sim.active
	sim.active = int(shot["owner"])
	if id >= 0:
		damage *= sim.zone_multiplier(zone, float(sim.data.guns["head_multiplier"]))
		var result := sim._damage_zombie(id, damage, float(st["knockback"]), origin, shot["weapon"], true)
		if result["hit"]:
			killed = result["killed"]
			var target: ZombieBrain = sim.horde.zombies[id]
			sim._zone_effect(target, zone)
			if zone == "arm":
				target.interrupt_attack(float(sim.data.hit_zones.arm_interrupt))
			surface = "Zombie"
			fx = "blood_head" if zone == "head" else "blood"
		else:
			id = -1
	elif hit.has("piece"):
		var key: String = hit["piece"]
		var material := sim.piece_material(key)
		var result := sim.damage_piece_at(key, damage, "bullet", at, true)
		if result != "":
			broke = result == "broke"
			fx = "glass" if material == "glass" else "wood"
			surface = material.capitalize()
	elif hit.has("plate"):
		fx = "spark"
	# Broken wood and glass have already made their own noise in damage_piece_at.
	if not broke and SOUNDS.has(fx) and not shot.reports.has(fx):
		shot.reports[fx] = true
		sim.noise.emit_kind(at, SOUNDS[fx])
	if shot["base"] == "crossbow" and not hit.is_empty() and sim.bolt_survives(
			sim._ballistic_rng.randf(), float(st["bolt_survival"])):
		if id >= 0:
			embedded = true
			sim.embedded_bolts[id] = int(sim.embedded_bolts.get(id, 0)) + 1
		else:
			sim._drop_bolt_pickup(at + (hit.get("normal", Vector3.UP) as Vector3) * 0.08)
	sim.active = old_slot
	var age := float(shot["age"])
	var initial: Vector3 = shot["initial"]
	landed.emit({"owner": shot["owner"], "group": shot["group"], "base": shot["base"], "pos": at, "start": origin,
			"direction": (shot.velocity as Vector3).normalized(), "embedded": embedded, "broke": broke,
			"piece": hit.get("piece", hit.get("anchor", "")), "bone": hit.get("bone", ""),
			"mobile": hit.get("mobile", false),
			"normal": hit.get("normal", -initial.normalized()), "surface": surface, "fx": fx,
			"distance": distance, "time": age, "drop": maxf(0.0, origin.y + initial.y * age - at.y),
			"zone": zone, "zombie": id, "killed": killed, "plate": hit.get("plate", -1)})
