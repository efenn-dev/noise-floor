extends "res://src/world/range/flight_range.gd"
## A disposable stealth drill. The real horde decides where to go. The objective reads
## their positions and sight states, never assigns them an investigation or a route.
const DANGER := Color("ff9376")
const GATE_Z := -23.3
const LANE := 2.27
var remaining := 6
var listening := 0
var outcome := ""
var last_surface := ""
var _foot_clock := 0.0
var _escaped_at := 0.0
var _instruction: Label
var _brief := ""
var _brief_time := 0.0


func _ready() -> void:
	yard = preload("res://src/world/range/diversion_yard.gd").new()
	_install_kit()
	var hud := get_node("RangeHUD") as CanvasLayer
	(hud.get_node("RangeTitle") as Label).text = "FOUNDRY   /   DIVERSION"
	_instruction = _label(hud, 0.5, 0, 0, 86, 19)
	_instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_instruction.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_instruction.modulate = MINT
	reset_lane()


func reset_lane() -> void:
	select_gun(3)
	super()
	_elapsed = 0.0
	_foot_clock = 0.0
	_accumulator = 0.0
	remaining = 6
	listening = 0
	outcome = ""
	last_surface = ""
	_brief = ""
	_brief_time = 0.0
	player.camera.rotation = Vector3.ZERO
	player.flashlight.visible = false
	sim.noise.recent.clear()
	sim.noise._pending.clear()
	sim.horde.zombies.clear()
	view.sync()
	for row in 2:
		for col in 3:
			var at := Vector3(-1.45 + col * 1.35 + row * 0.25, 0.01, -12.4 - row * 2.25)
			var z := sim.horde.spawn("shambler", at)
			z.facing = Vector3.FORWARD
			z._timer = 120.0  # waiting with backs to the line until they see or hear something
	view.sync()
	for z: ZombieBrain in sim.horde.zombies.values():
		view.body_for(z.id).rotation.y = 0.0
	yard.call("set_signal", GOLD)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event.physical_keycode == KEY_H or event.keycode == KEY_H):
		return
	super(event)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_brief_time = maxf(0.0, _brief_time - delta)
	sim.player_pos = player.position
	sim.player_facing = -player.camera.global_basis.z
	sim.player_lit = player.flashlight.visible
	sim.guns.aiming = shooter.aiming()
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	shooter.sprinting = speed > Player.WALK_SPEED + 0.5
	if player.crouching or not player.is_on_floor() or speed < 0.5:
		_foot_clock = 0.0
	else:
		_foot_clock -= delta
		if _foot_clock <= 0.0:
			sim.make_noise(player.position, "footstep_sprint" if shooter.sprinting else "footstep_walk")
			_foot_clock = 0.3 if shooter.sprinting else 0.5
	_accumulator += delta
	while _accumulator >= SimWorld.TICK:
		_accumulator -= SimWorld.TICK
		sim.ticks += 1
		sim.guns.tick(SimWorld.TICK, sim.inventory)
		sim.noise.refresh(sim.factory, SimWorld.TICK)
		sim.flight.advance(sim, SimWorld.TICK)
		sim.horde.tick(SimWorld.TICK, {"player_pos": player.position, "player_dead": false,
				"night": sim.clock.is_night(), "player_lit": sim.player_lit,
				"pieces": sim.build.pieces, "noise": sim.noise})
		_measure()
	if player.position.y < -1.5:
		reset_lane()


func _measure() -> void:
	remaining = 0
	listening = 0
	for z: ZombieBrain in sim.horde.zombies.values():
		if z.state == ZombieBrain.State.INVESTIGATE:
			listening += 1
		if absf(z.pos.x) < LANE and z.pos.z > GATE_Z and not z.is_dead():
			remaining += 1
		if outcome == "" and z.is_dead():
			outcome = "kill"
		if outcome == "" and z.state in [ZombieBrain.State.CHASE, ZombieBrain.State.ATTACK]:
			outcome = "spotted"
	if outcome == "" and player.position.z <= GATE_Z and absf(player.position.x) < LANE:
		outcome = "clear" if remaining == 0 and shots > 0 else "bypass"
		_escaped_at = _elapsed
	var safe := outcome == "clear" or (outcome == "" and remaining == 0)
	yard.call("set_signal", DANGER if outcome in ["spotted", "kill"] else (MINT if safe else GOLD))


func _landed(e: Dictionary) -> void:
	if e.group != _group:
		return
	last_surface = e.surface
	_brief_time = 3.0
	match e.fx:
		"spark": _brief = "Steel rings"
		"wood": _brief = "Wood muffles the hit"
		"glass": _brief = "Glass breaks"
		"dust": _brief = "Stone chips"
		"grit": _brief = "Soft ground"
		_: _brief = "Miss" if e.zombie < 0 else str(e.zone).capitalize() + " hit"
	_brief += "    /    %.0f m" % e.distance


func _process(_delta: float) -> void:
	_update_weapon_hud()
	_mode.text = ("Night" if sim.clock.is_night() else "Day") + "   /   No kills"
	_score.text = "%d in the lane" % remaining
	_score.modulate = GOLD if remaining > 0 else MINT
	_instruction.modulate = MINT
	if outcome == "clear":
		_instruction.text = "Through unseen   /   %d shot%s   /   %.1f s" % [shots, "" if shots == 1 else "s", _escaped_at]
	elif outcome == "spotted":
		_instruction.text = "Spotted. Try again with a quieter approach."
		_instruction.modulate = DANGER
	elif outcome == "kill":
		_instruction.text = "One down. Try drawing all six away alive."
		_instruction.modulate = DANGER
	elif outcome == "bypass":
		_instruction.text = "You slipped through. Now try drawing all six away."
	elif remaining == 0:
		_instruction.text = "Lane clear. Walk through EXIT 02."
	elif listening > 0:
		_instruction.text = "%d investigating. Wait for the lane to clear." % listening
	elif not sim.flight.flying.is_empty():
		_instruction.text = "In flight"
	elif _brief_time > 2.0:
		_instruction.text = "Watch which way they turn."
	elif shots > 0:
		_instruction.text = "Try the steel shutter on the left."
	else:
		_instruction.text = "Hit STEEL with a bolt. Slip through EXIT 02."
	_result.text = _brief if _brief_time > 0.0 else ("T   Try again" if outcome != "" else "Walk quietly. Sprinting makes noise.")
	_result.modulate = GOLD
	_tips.text = "1–4   Weapons    RMB   Aim    R   Reload"
	_controls.text = "N   Day / night    T   Reset    Esc   Exit"
	_result.offset_top = -89
	if get_viewport().get_visible_rect().size.x < 960:
		_tips.text = "1–4   Guns    R   Reload"
		_controls.text = "N   Light    T   Reset    Esc   Exit"
		_result.offset_top = -129
