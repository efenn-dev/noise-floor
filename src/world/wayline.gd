class_name Wayline
extends Control
## A hand-held instrument. World up on the dial is the direction of the camera.
## No simulation writes here except the explicit ping/PA actions through SimWorld.

const W := 414.0
const H := 566.0
const CENTRE := Vector2(207, 225)
const INK := Color("182928")
const BLACK := Color("101b1c")
const MINT := Color("94ffcb")
const DIM := Color("65bf96")
const GRID := Color("225545")
const GOLD := Color("ffcf68")
const AMBER := Color("f56b30")
const IVORY := Color("e9dcbd")
const RED := Color("ff8e74")
const BEARINGS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

var drawn := false
var band := 0
var _sim: SimWorld
var _read := {}
var _motion: Array[Vector3] = []
var _t := 0.0
var _tick_in := 0.0
var _tick: AudioStreamPlayer
var _forward := Vector2.UP
var _right := Vector2.RIGHT
var _stamp := 0.0
var _previous := -1
var _raster := StyleBoxFlat.new()
var _strip: Array[Texture2D] = []
var _read_in := 0.0


func setup(world: SimWorld, start_open: bool) -> void:
	name = "Wayline88"
	_sim = world
	drawn = start_open
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	for id: String in ["salvager", "smelter", "press", "nail_turret"]:
		_strip.append(InventoryScreen.icon_for("piece_" + id))
	_tick = AudioStreamPlayer.new()
	add_child(_tick)
	_tick.stream = SoundView.stream("click")
	_tick.volume_db = -27
	if AudioServer.get_bus_index(SoundView.WORLD_BUS) >= 0:
		_tick.bus = SoundView.WORLD_BUS


func handle(event: InputEvent) -> bool:
	if event.is_action_pressed("locator"):
		drawn = not drawn
		_read_in = 0.0
		return true
	if not drawn:
		return false
	if event.is_action_pressed("locator_band"):
		band = (band + 1) % Homeward.BANDS.size()
	elif event.is_action_pressed("locator_ping") or event.is_action_pressed("locator_pa"):
		var why := _sim.locator_pulse(event.is_action_pressed("locator_pa"))
		if why != "":
			_sim.add_message(why, 1.6)
	else:
		return false
	_read_in = 0.0
	return true


func refresh(delta: float, can_use: bool, top: float, bottom: float) -> void:
	var radio := _sim.homeward
	visible = drawn and can_use
	if not visible:
		_read_in = 0.0
		return
	var view := get_viewport_rect().size
	# A long gun name plus a heat warning can use a third line at 960x540.
	# Keep the receiver and its audio live even during a transient zero-size resize.
	var fit := clampf(minf(view.x * .325 / W, (bottom - maxf(top, 88)) / H), .32, 1.12)
	scale = Vector2.ONE * fit
	position = (Vector2(view.x - 18.0, bottom) - size * fit).round()
	var face := _sim.player_facing
	_forward = Vector2(face.x, face.z).normalized()
	_right = Vector2(-_forward.y, _forward.x)
	_t += delta
	_read_in -= delta
	if _read_in <= 0.0:
		_read = radio.reading(_sim, Homeward.BANDS[band])
		_motion = radio.contacts(_sim)
		_read_in = .10
	if _previous != radio.total and radio.linked(_sim.player_pos):
		_stamp = 6.0 if _previous != -1 and radio.total > 0 else 0.0
		_previous = radio.total
	_stamp = move_toward(_stamp, 0, delta)
	_tick_in -= delta
	if _tick_in <= 0 and not _read.is_empty():
		_tick_in = lerpf(1.72, .29, _read.strength)
		# An earpiece cue, not a NoiseField event.
		if SoundView.audible and _tick.stream != null:
			_tick.pitch_scale = lerpf(.83, 1.43, _read.strength)
			_tick.play()
	queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	var radio := _sim.homeward
	var linked := radio.linked(_sim.player_pos)
	var pulse := radio.remaining(_sim.active)
	var pa := radio.pa_left
	var relay := pa > Homeward.RELAY - 3.2
	_case()
	_dial(linked, pulse, relay)
	_readout(linked, pulse, relay)
	_button(30, "J", "STOW", false, true)
	_button(151, "P", "PING" if pulse <= 0 else "%d s" % ceili(pulse), pulse > 0 and not relay, true)
	var call := "YARD PA" if pa <= 0 else "PA %d s" % ceili(pa)
	_button(272, "F2", call if linked else "OFFLINE", relay, linked)
	_box(27, 509, 360, 33, BLACK, 5)
	_text("F3   TUNE   /   " + Homeward.NAMES[band], 42, 531, 15, IVORY)
	_text("%02d  /  %02d" % [band + 1, Homeward.BANDS.size()], 296, 531, 14, GOLD)
	for i in 6:
		_box(170 + i * 13, 550, 8, 4, INK, 2)


func _box(x: float, y: float, w: float, h: float, color: Color, radius := 0) -> void:
	if radius == 0:
		draw_rect(Rect2(x, y, w, h), color)
		return
	_raster.bg_color = color
	_raster.set_corner_radius_all(radius)
	draw_style_box(_raster, Rect2(x, y, w, h))


func _text(s: String, x: float, y: float, px: int, color: Color, width := -1.0, centre := false) -> void:
	var align := HORIZONTAL_ALIGNMENT_CENTER if centre else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(ThemeDB.fallback_font, Vector2(x, y), s, align, width, px, color)


func _case() -> void:
	_box(3, 6, 412, 565, Color("040e0fc4"), 34)
	_box(0, 0, W, H, BLACK, 32)
	_box(5, 5, 404, 555, Color("938975"), 29)
	_box(8, 5, 398, 548, Color("fff2d6"), 28)
	_box(9, 9, 396, 544, IVORY, 26)
	for side: float in [0, 1]:
		for i in 6:
			_box(side * 400, 142 + i * 32, 14, 20, INK, 4)
		for y: float in [31, 530]:
			var screw := Vector2(23 + 368 * side, y)
			draw_circle(screw, 7.5, Color("fff6dd"), true, -1, true)
			draw_circle(screw, 6, Color("625d4e"), true, -1, true)
			draw_line(screw + Vector2(-3, 3), screw + Vector2(3, -3), BLACK, 2, true)
	for i in 3:
		var x := 42 + 13 * i
		draw_colored_polygon(PackedVector2Array([Vector2(x, 51), Vector2(x + 10, 23),
				Vector2(x + 20, 23), Vector2(x + 10, 51)]), AMBER)
	_text("WAYLINE", 94, 48, 29, INK)
	_text("WAYLINE", 95, 48, 29, INK)
	_text("88", 236, 48, 29, Color("b94a20"))
	for x in 8:
		_box(286 + 11 * x, 24, 6, 26, Color("fff1d2"), 3)
		_box(286 + 11 * x, 22, 6, 26, Color("524f44"), 3)
	_box(23, 62, 368, 374, Color("fff2db"), 26)
	_box(22, 60, 370, 374, Color("6b6555"), 26)
	_box(24, 63, 366, 369, INK, 24)
	_box(32, 72, 350, 350, Color("071718"), 20)
	_box(37, 78, 340, 338, Color("0b302a"), 16)


func _button(x: float, key: String, label: String, down: bool, enabled: bool) -> void:
	_box(x - 3, 445, 116, 54, BLACK, 9)
	var y := 452 if down else 446
	_box(x, y, 110, 50 if not down else 44, Color("9f947a"), 7)
	_box(x, y, 110, 42, AMBER if down else Color("fff4d9"), 7)
	_box(x + 6, y + 8, 29, 26, INK, 4)
	_text(key, x + 6, y + 27, 16, IVORY, 29, true)
	_text(label, x + 35, y + 27, 15, INK if enabled else Color("847c6b"), 75, true)


func _local(v: Vector2) -> Vector2:
	return Vector2(v.dot(_right), -v.dot(_forward))


func _relative(at: Vector3, metres: float) -> Vector2:
	var d := at - _sim.player_pos
	return CENTRE + _local(Vector2(d.x, d.z)).limit_length(metres) * (94.0 / metres)


static func bearing(direction: Vector2) -> String:
	var quarter := roundi(atan2(direction.x, -direction.y) * 4 / PI)
	return BEARINGS[posmod(quarter, 8)]


func _dial(linked: bool, pulse: float, relay: bool) -> void:
	var mode := "PA LIVE" if relay else ("RANGING" if pulse > 0 else "RX ONLY")
	draw_circle(Vector2(56, 98), 4, GOLD if relay else MINT)
	_text("EAST YARD" if linked else "FIELD RX", 67, 104, 16, MINT)
	_text(mode, 208, 104, 15, GOLD if pulse > 0 or relay else DIM)
	for i in 6:
		var height := 5 + 2 * i
		_box(303 + 9 * i, 105 - height, 6, height, GOLD if _read.get("strength", 0.0) * 6 > i else GRID)
	_box(50, 113, 314, 1, DIM)
	for i in range(-4, 5):
		var x := CENTRE.x + i * 33
		var y := CENTRE.y + i * 24
		draw_line(Vector2(x, 119), Vector2(x, 329), GRID)
		draw_line(Vector2(49, y), Vector2(365, y), GRID)
	for r in [34, 67, 100]:
		draw_arc(CENTRE, r, 0, TAU, 96, Color("397561"), 1.2, true)
	for i in 24:
		var d := Vector2.UP.rotated(TAU * i / 24)
		draw_line(CENTRE + d * 97, CENTRE + d * (104 if i % 3 == 0 else 100), DIM, 1.5, true)
	if pulse > 0:
		var wave := fmod((Homeward.FIX - pulse) * .83, 1.0)
		draw_arc(CENTRE, 102 * wave, 0, TAU, 80, Color(MINT, 1 - wave), 2.5, true)
	_text(bearing(_forward), 49, 142, 18, MINT, 37, true)
	var zoom := clampf(_sim.player_pos.distance_to(Homeward.GATE) + 6, 25, 72) if linked else 34.0
	if linked:
		var at := _relative(Homeward.GATE, zoom)
		draw_circle(at, 13, INK)
		_box(at.x - 8, at.y - 3, 6, 7, MINT)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-4, -3), at + Vector2(3, -8),
				at + Vector2(3, 8), at + Vector2(-4, 3)]), MINT)
		for r in [8, 12]:
			draw_arc(at, r, -.70, .70, 15, GOLD if relay else MINT, 1.7, true)
		for z: Vector3 in _motion:
			var dot := _relative(z, zoom)
			draw_circle(dot, 8 + sin(5 * _t), Color(RED, .22))
			draw_circle(dot, 4.8, BLACK)
			draw_circle(dot, 3.5, RED)
	if not _read.is_empty() and _read.direction != Vector2.ZERO:
		var direction := _local(_read.direction)
		var range_m := float(_read.get("metres", zoom))
		var point := CENTRE + direction * clampf(range_m * 94 / zoom, 37, 94)
		draw_dashed_line(CENTRE + direction * 16, point, GOLD, 2, 4)
		draw_circle(point, 14, INK)
		draw_arc(point, 13, 0, TAU, 36, GOLD, 2, true)
		_glyph(point)
		var aim := CENTRE + direction * 27
		var side := direction.orthogonal() * 6
		draw_polyline(PackedVector2Array([aim - direction * 8 - side, aim, aim - direction * 8 + side]), GOLD, 3, true)
	draw_circle(CENTRE, 12, Color("17352c"))
	draw_colored_polygon(PackedVector2Array([CENTRE + Vector2(0, -11), CENTRE + Vector2(8, 9),
			CENTRE + Vector2(0, 5), CENTRE + Vector2(-8, 9)]), MINT)
	_box(50, 336, 314, 1, DIM)
	for i in 75:
		_box(43, 116 + 3 * i, 328, 1, Color(0, 0, 0, .105))


func _glyph(p: Vector2) -> void:
	if band == 0:
		for v: Vector2 in [Vector2(-4, 3), Vector2(4, 3), Vector2(0, -3)]:
			_box(p.x + v.x - 3.4, p.y + v.y - 2, 6.8, 4, GOLD, 1)
	elif band == 1:
		for i in 3:
			draw_line(p + Vector2(-5, i * 5 - 5), p + Vector2(5, i * 5 - 5), GOLD, 3)
	elif band == 4:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 5), p + Vector2(-4, -5),
				p + Vector2(4, -7), p + Vector2(8, 4), p + Vector2(4, 7)]), GOLD)
	else:
		draw_circle(p + Vector2.DOWN * 2, 5.5, GOLD)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(0, -8), p + Vector2(5, 0)]), GOLD)


func _readout(linked: bool, pulse: float, relay: bool) -> void:
	var nameplate: String = Homeward.NAMES[band]
	if _read.is_empty():
		nameplate += "   - -"
	elif _read.near:
		nameplate += "   HERE"
	elif pulse > 0 and _read.has("metres"):
		nameplate += "   %d m" % ceili(_read.metres)
	else:
		nameplate += "   " + bearing(_read.direction)
	_text(nameplate, 53, 363, 19, GOLD)
	var count := _sim.homeward.total
	if linked and count > 0:
		_text("%02d RESCUED" % count, 224, 363, 18, MINT)
	elif linked:
		_text("%02d MOTION" % _motion.size(), 224, 363, 18, RED if _motion else DIM)
	else:
		_text("NO LINK", 244, 363, 17, DIM)
	var tip := "Ping draws them here. PA calls them there."
	if not linked:
		tip = "No yard signal. The ping is still audible."
	elif _stamp > 0:
		tip = "GATE 04     /     RESCUE SUCCESSFUL"
	elif relay:
		tip = "Calling evacuees to Gate 04"
	elif _read.get("near", false):
		tip = "Face the deposit and press E to gather"
	elif band == 0 and pulse > 0:
		_chain()
		return
	elif pulse > 0:
		tip = "They can hear your last position"
	_text(tip, 47, 395, 14, MINT if _stamp > 0 else IVORY, 320, true)


func _chain() -> void:
	var words := ["Salvage", "Smelt", "Press", "Turret"]
	for i in 4:
		var x := 53 + 80 * i
		if _strip[i] != null:
			draw_texture_rect(_strip[i], Rect2(x + 17, 366, 32, 32), false)
		_text(words[i], x, 409, 12, MINT, 66, true)
		if i < 3:
			_text(">", x + 68, 391, 16, GOLD)
