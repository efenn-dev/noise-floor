class_name PeerView
extends Node3D
## Co-op B: the other players, drawn where the sim says they are (SimWorld.players, all but `local`): the survivor each
## of them picked (SurvivorBody) with their name over its head, eased toward each refresh. Hidden while that player is
## dead or has left the game; inside a car only the name shows. Co-op C: it holds what they hold and swings, reaches
## and fires when they do (PlayerSlot.act). No rules live here.

const EASE := 12.0
const SPEED_EASE := 9.0  # how fast the measured walking speed settles (refreshes come in steps)

var sim: SimWorld
var bodies: Dictionary = {}  # slot -> Node3D
var _speeds: Dictionary = {}  # slot -> m/s its body is moving on screen
var _acts: Dictionary = {}  # slot -> things it had done when last drawn (PlayerSlot.acts)
var _hits: Dictionary = {}  # slot -> blows it had taken when last drawn


func _init(p_sim: SimWorld) -> void:
	sim = p_sim
	name = "PeerView"


func _process(delta: float) -> void:
	if sim == null:
		return
	for i in sim.players.size():
		if i == sim.local:
			continue
		var s: PlayerSlot = sim.players[i]
		var look := SurvivorBody.look_for(i, s.look)
		var body: SurvivorBody = bodies.get(i)
		if body == null or body.look != look:
			if body != null:
				body.queue_free()
			body = _make(s.name, look)
			body.position = s.pos
			bodies[i] = body
			_speeds[i] = 0.0
			_hits[i] = s.stats.hits_taken
			_acts[i] = s.acts
		body.visible = not s.stats.dead and not s.away
		(body.get_node("Model") as Node3D).visible = s.riding == ""
		(body.get_node("Tag") as Label3D).text = s.name + (" (asleep)" if s.stats.asleep else "")
		var k := clampf(EASE * delta, 0.0, 1.0)
		var was := body.position
		var jumped := body.position.distance_to(s.pos) >= 8.0
		body.position = s.pos if jumped else body.position.lerp(s.pos, k)
		var moved := Vector2(body.position.x - was.x, body.position.z - was.z).length()
		if not jumped and delta > 0.0:
			_speeds[i] = lerpf(_speeds[i], moved / delta, clampf(SPEED_EASE * delta, 0.0, 1.0))
		var f := Vector3(s.facing.x, 0, s.facing.z)
		if f.length_squared() > 1e-4:
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-f.x, -f.z), k)
		if s.stats.hits_taken > int(_hits[i]):
			body.flinch()
		_hits[i] = s.stats.hits_taken
		body.hold(s.held if NetSession.is_joiner() else NetSync.held_look(s))
		if s.acts != int(_acts[i]):
			body.act(s.act, _speeds[i])
		_acts[i] = s.acts
		body.move(delta, _speeds[i], s.sneaking)
	for i: int in bodies.keys():
		if i >= sim.players.size() or i == sim.local:
			bodies[i].queue_free()
			bodies.erase(i)


func _make(p_name: String, look: String) -> SurvivorBody:
	var body := SurvivorBody.new()
	body.name = "Peer_" + p_name.validate_node_name()
	body.setup(look)
	var tag := Label3D.new()
	tag.name = "Tag"
	tag.text = p_name
	tag.font_size = 48
	tag.pixel_size = 0.004
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.outline_size = 10
	tag.position.y = float(SurvivorBody.HEIGHTS[look]) + 0.3
	body.add_child(tag)
	add_child(body)
	return body
