class_name ZombieView
extends Node3D
## Keeps one ZombieBody per zombie in the horde: adds bodies for new zombies, frees cleared corpses.

var sim: SimWorld
var player: Node3D
var _bodies: Dictionary = {}  # id -> ZombieBody


func setup(p_sim: SimWorld, p_player: Node3D) -> void:
	sim = p_sim
	player = p_player
	sim.flight.actors = _trace_shot
	sim.flight.landed.connect(_on_impact)
	sync()


func _on_impact(event: Dictionary) -> void:
	var body := body_for(int(event["zombie"]))
	if body != null:
		body.react_to_round(event)


## Use the fitted boxes even where the physics areas sleep. Only bodies near a live segment
## need a bone query. A shot through the gap beside an arm continues to the next target.
func _trace_shot(start: Vector3, finish: Vector3) -> Dictionary:
	var best := {}
	if start.is_equal_approx(finish):
		return best
	var nearest := start.distance_squared_to(finish)
	for id: int in _bodies:
		var body: ZombieBody = _bodies[id]
		if body.brain.is_dead() or not sim.horde.zombies.has(id):
			continue
		var root := body.global_position
		if Geometry3D.get_closest_point_to_segment(root, start, finish).distance_squared_to(root) > 9.0:
			continue
		for shape: CollisionShape3D in body._hit_shapes:
			var size := (shape.shape as BoxShape3D).size
			var box := AABB(-size * 0.5, size)
			var local := shape.to_local(start)
			var contact: Variant = local if box.has_point(local) else box.intersects_segment(local, shape.to_local(finish))
			if contact == null:
				continue
			var point := shape.to_global(contact)
			var dist := start.distance_squared_to(point)
			if dist <= nearest:
				nearest = dist
				best = {"pos": point, "normal": (start - finish).normalized(),
						"bone": str(shape.get_parent().get_parent().name),
						"zombie": id, "zone": shape.get_parent().get_meta("zone")}
	return best


func body_for(id: int) -> ZombieBody:
	return _bodies.get(id)


func _physics_process(_delta: float) -> void:
	sync()


func sync() -> void:
	if sim == null:
		return
	for id: int in sim.horde.zombies:
		if not _bodies.has(id):
			var body := ZombieBody.new()
			body.setup(sim.horde.zombies[id], player)
			add_child(body)
			_bodies[id] = body
	for id: int in _bodies.keys():
		if not sim.horde.zombies.has(id):
			_bodies[id].queue_free()
			_bodies.erase(id)
