extends Node3D
## Standalone practice scene. Reuses the player, guns, animated targets, glass, impact effects
## and flight clock. Never starts a campaign, joins a host or reads/writes a save slot.

const BASES := ["pistol", "hunting_rifle", "shotgun", "crossbow", "sks"]
const NAMES := ["Pistol", "Hunting rifle  ·  Bolt action", "Shotgun", "Crossbow", "SKS  ·  Semi-auto"]
const GOLD := Color("ffbe67")
const MINT := Color("8ef3dc")
const WINDOW := "w:3:-5:n"
const Yard := preload("res://src/world/range/range_yard.gd")

var sim := SimWorld.new(8.0)
var player := Player.new()
var shooter := Shooter.new()
var view := ZombieView.new()
var yard: Yard
var shots := 0
var hits := 0
var _group := -1
var _scored := {}
var _targets: Array[ZombieBody] = []
var _guns: Array[Dictionary] = []
var _zones: Array[Node3D] = []
var _show_zones := false
var _elapsed := 0.0
var _accumulator := 0.0
var _index := -1
var _result: Label
var _score: Label
var _weapon: Label
var _tips: Label
var _controls: Label
var _mode: Label
var _cross := Crosshair.new()
var _scope := ScopeOverlay.new()
var _marks: Array[MeshInstance3D] = []
var _pellets := 0
var _summary := ""
var _runner: ZombieBody
var _closing := false
var _handles_close := false


func _ready() -> void:
	yard = Yard.new()
	_install_kit()
	for x: float in [5, 9]:
		yard.block(Vector3(x, 1.42, -10), Vector3(2, 2.84, 0.23), "Brick", "brick")
	yard.block(Vector3(7, 0.08, -10), Vector3(2, 0.16, 0.25), "Sill", "concrete_floor")
	var old_debug := ZombieHitboxes.show
	ZombieHitboxes.show = true
	_dummy("brute", Vector3(-6.65, 0, -10.5))
	_runner = _dummy("runner", Vector3(-5, 0, -17))
	_dummy("shambler", Vector3(8.4, 0, -12))
	_dummy("crawler", Vector3(5.9, 0, -4.6))
	ZombieHitboxes.show = old_debug
	select_gun(1)
	reset_lane()


func _install_kit() -> void:
	InputSetup.register()
	add_child(yard)
	add_child(player)
	player.camera.current = true
	var builder := BuildController.new()
	add_child(builder)
	builder.setup(sim, player.camera, [player.get_rid()])
	builder.process_mode = Node.PROCESS_MODE_DISABLED
	var feel := ViewFeel.new()
	add_child(feel)
	feel.setup(sim, player)
	add_child(shooter)
	shooter.setup(sim, player.camera, builder, [player.get_rid()])
	shooter.feel = feel
	var thrower := Thrower.new()
	add_child(thrower)
	thrower.setup(sim, player.camera, builder)
	var sound := SoundView.new()
	add_child(sound)
	sound.setup(sim)
	_stock()
	var wall := BuildView.new()
	add_child(wall)
	sim.build.restore(WINDOW, {"id": "window", "cell": Vector2i(3, -5), "side": BuildGrid.Side.NORTH, "hp": 40})
	wall.setup(sim.build)
	add_child(view)
	view.setup(sim, player)
	_hud()
	sim.flight.released.connect(_released)
	sim.flight.landed.connect(_landed)
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--range-capture"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_handles_close = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false


func _stock() -> void:
	for base: String in BASES:
		var item := sim.gear.make(base, "civilian", "white")
		sim.gear.pieces.append(item)
		if base == "hunting_rifle":
			var sight := sim.gear.make("scope", "civilian", "white")
			sim.gear.pieces.append(sight)
			sim.gear.attach(item, int(sight["uid"]))
		_guns.append(item)


func select_gun(index: int) -> void:
	if index == _index:
		return
	var item := _guns[index]
	var slot := "sidearm" if index == 0 else "primary"
	if not is_same(sim.gear.equipped.get(slot), item):
		sim.gear.equip(int(item["uid"]))
	_index = index
	sim.guns.draw(slot)
	sim.guns.reloading = 0.0
	sim.guns.raising = float(sim.guns.stats()["handling"])
	sim.guns.bloom = 0.0
	shooter.cancel_inspect()


func _dummy(kind: String, pos: Vector3) -> ZombieBody:
	var z := sim.horde.spawn(kind, pos)
	z.facing = -pos.normalized()
	z.hp = 100000.0
	view.sync()
	var body := view.body_for(z.id)
	body.set_physics_process(false)  # inert test rig, no pathfinding or attacks
	body._animate(0.016)
	for shape: CollisionShape3D in body._hit_shapes:
		var overlay := shape.get_child(0) as Node3D
		overlay.visible = false
		_zones.append(overlay)
	_targets.append(body)
	return body


func reset_lane() -> void:
	shooter._remove_marks()
	ImpactFx.clear_stains()
	sim.flight.flying.clear()
	for key: String in sim.projectile_pickups:
		sim.loot.containers.erase(key)
	sim.projectile_pickups.clear()
	sim.embedded_bolts.clear()
	for m: MeshInstance3D in _marks:
		m.queue_free()
	_marks.clear()
	player.position = Vector3(0, 0.015, 0)
	player.velocity = Vector3.ZERO
	player.set_look(0, 0)
	for item: Dictionary in _guns:
		item["condition"] = 1.0
		item["loaded"] = int(sim.gear.gun_stats(item)["magazine"])
	for ammo: String in ["ammo_standard", "bolt", "shells"]:
		sim.inventory.add(ammo, maxi(0, 150 - sim.inventory.count(ammo)))
	sim.guns.bloom = 0.0
	sim.guns.raising = 0.0
	sim.guns.reloading = 0.0
	sim.guns.cooldown = 0.0
	sim.build.pieces[WINDOW]["hp"] = 40
	sim.build.pieces[WINDOW].erase("shards")
	sim.build.piece_changed.emit(WINDOW)
	for target: ZombieBody in _targets:
		target.clear_reactions()
		target.brain.hp = 100000.0
		target.brain.knockback = Vector3.ZERO
	_elapsed = 0.0
	shots = 0
	hits = 0
	_group = -1
	_scored.clear()
	_summary = "Steel plates  /  10    25    50    80 m"
	_result.modulate = GOLD


func set_night(night: bool) -> void:
	sim.clock.time_of_day = 22.0 if night else 8.0
	yard.set_night(night)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: int = event.physical_keycode if event.physical_keycode else event.keycode
	match k:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			select_gun(k - KEY_1)
		KEY_R:
			sim.reload()
		KEY_T:
			reset_lane()
		KEY_H:
			_show_zones = not _show_zones
			for piece: Node3D in _zones:
				piece.visible = _show_zones
		KEY_N:
			set_night(not sim.clock.is_night())
		KEY_G:
			shooter.no_spread = not shooter.no_spread
		KEY_V:
			shooter.start_inspect()
		KEY_ESCAPE:
			_close_lane()
		_:
			return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _handles_close:
		_close_lane()


## Allow the audio mixer to release the wind loops and any shot still playing.
func _close_lane() -> void:
	if _closing:
		return
	_closing = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for audio in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		audio.stop()
		audio.stream = null
	process_mode = Node.PROCESS_MODE_DISABLED
	var tree := get_tree()
	# Mixing runs on wall time even if the simulation is using --fixed-fps.
	var until := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < until:
		await tree.process_frame
	tree.quit()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if absf(player.position.x) > 6.2 or player.position.z < -1.9 or player.position.y < -1.0:
		player.position = Vector3(0, 0.015, 0)
		player.velocity = Vector3.ZERO
	sim.player_pos = player.position
	sim.guns.aiming = shooter.aiming()
	shooter.sprinting = player.velocity.length() > Player.WALK_SPEED + 1.0
	_runner.position.x = -5.0 + 2.45 * sin(_elapsed * 1.53)
	_runner.velocity.x = 3.75 * cos(_elapsed * 1.53)
	_runner.rotation.y = -signf(_runner.velocity.x) * PI / 2.0
	_runner.brain.pos = _runner.position
	for target: ZombieBody in _targets:
		target._animate(delta)
	_accumulator += delta
	while _accumulator >= SimWorld.TICK:
		_accumulator -= SimWorld.TICK
		sim.ticks += 1
		sim.guns.tick(SimWorld.TICK, sim.inventory)
		sim.noise.refresh(sim.factory, SimWorld.TICK)
		sim.flight.advance(sim, SimWorld.TICK)


func _released(group: int) -> void:
	shots += 1
	_group = group
	_pellets = 0
	_summary = "In flight"
	_result.modulate = GOLD


func _landed(e: Dictionary) -> void:
	var group := int(e["group"])
	var plate := int(e["plate"])
	var body := int(e["zombie"])
	var good := plate >= 0 or body >= 0
	if good and not _scored.has(group):
		hits += 1
		_scored[group] = true
		if _scored.size() > 64:
			_scored.erase(_scored.keys()[0])
		if plate >= 0:
			yard.ping(plate)
	if plate >= 0:
		_stamp(e)
	if group != _group or (not good and _scored.has(group)):
		return
	var what: String = e["surface"]
	if body >= 0:
		what = "%s  /  %s" % [sim.horde.zombies[body].type.capitalize(), str(e["zone"]).capitalize()]
	if good:
		_pellets += 1
		if e["base"] == "shotgun":
			what = "%d of 8 pellets" % _pellets
	_result.modulate = MINT if good else GOLD
	var drop := float(e["drop"])
	var amount := "%.1f cm" % (100.0 * drop) if drop < 1.0 else "%.2f m" % drop
	_summary = "%s    ·    %.1f m    ·    %d ms    ·    %s drop" % [
			what, e["distance"], roundi(e["time"] * 1000.0), amount]


func _stamp(e: Dictionary) -> void:
	var mark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.042
	mesh.height = 0.084
	mark.mesh = mesh
	mark.position = e["pos"] + e["normal"] * 0.047
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = MINT
	mark.material_override = ink
	add_child(mark)
	_marks.append(mark)
	if _marks.size() > 64:
		_marks.pop_front().queue_free()


func _hud() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	hud.add_child(_scope)
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	hud.add_child(_cross)
	var title := _label(hud, 0, 0, 22, 20, 24)
	title.name = "RangeTitle"
	hud.name = "RangeHUD"
	title.text = "FOUNDRY   /   RANGE 01"
	title.modulate = GOLD
	_mode = _label(hud, 0, 0, 22, 51, 17)
	_score = _label(hud, 1, 0, -22, 20, 22)
	_weapon = _label(hud, 0, 1, 22, -89, 22)
	_result = _label(hud, 1, 1, -22, -89, 20)
	_tips = _label(hud, 0, 1, 22, -48, 17)
	_controls = _label(hud, 1, 1, -22, -48, 17)
	_controls.modulate = GOLD


func _label(parent: CanvasLayer, ax: float, ay: float, x: float, y: float, size_px: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.038, 0.05, 0.92))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if ax == 1 else HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(label)
	label.set_anchor(SIDE_LEFT, ax)
	label.set_anchor(SIDE_RIGHT, ax)
	label.set_anchor(SIDE_TOP, ay)
	label.set_anchor(SIDE_BOTTOM, ay)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN if ax == 1 else Control.GROW_DIRECTION_END
	label.offset_left = x
	label.offset_right = x
	label.offset_top = y
	label.offset_bottom = y
	return label


func _update_weapon_hud() -> void:
	_cross.visible = not shooter.aiming()
	_scope.show_scope(shooter.scope_weight())
	_cross.update_from(0.0 if shooter.no_spread else sim.guns.spread_deg(), player.camera)
	var gun := sim.guns.gun()
	var count := int(gun["loaded"])
	var status := "%d / %d" % [count, int(sim.guns.stats()["magazine"])]
	if sim.guns.reloading > 0:
		status = "Reloading"
	elif sim.guns.raising > 0:
		status = "Drawing"
	elif count == 0:
		status = "R   Reload"
	_weapon.text = "%d   %s     %s" % [_index + 1, NAMES[_index], status]


func _process(_delta: float) -> void:
	_update_weapon_hud()
	_mode.text = "%s    /    %s%s" % ["Night" if sim.clock.is_night() else "Day",
			"No spread" if shooter.no_spread else "Normal spread", "    /    Hitboxes" if _show_zones else ""]
	_score.text = "%d  %s    /    %d  %s" % [hits, "hit" if hits == 1 else "hits",
			shots, "shot" if shots == 1 else "shots"]
	_result.text = _summary
	var wide := get_viewport().get_visible_rect().size.x >= 1150
	_tips.text = "1  Pistol    2  Bolt action    3  Shotgun    4  Crossbow    5  SKS    RMB  Aim    R  Reload" if wide else "1–5  Guns    RMB  Aim    R  Reload"
	_controls.text = "H  Hitboxes     G  Spread     N  Light     T  Reset     Esc  Exit"
	if get_viewport().get_visible_rect().size.x < 820:
		_result.offset_top = -129
		_controls.offset_top = -30
	else:
		_result.offset_top = -89
		_controls.offset_top = -48


func _exit_tree() -> void:
	if _handles_close:
		get_tree().auto_accept_quit = true
	ImpactFx.clear_cache()
	Surfaces.clear_cache()
	SoundView.clear_cache()
