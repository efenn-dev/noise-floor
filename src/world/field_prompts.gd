extends Control
## Reserve space for the current danger, warmth and F1 before fitting complete key hints.
## Draw only when the controls, weather, player warning or window size changes.

const FieldHUD := preload("res://src/world/field_hud.gd")
const HEIGHT := 30
const INK := FieldHUD.INK
const PAPER := FieldHUD.TEXT
const GAP := 18

var _parts := PackedStringArray()
var _hazard := ""
var _key := ""
var _advice := ""
var _urgent := false
var _warmth := -1
var _hints := ""
var _key_face := StyleBoxFlat.new()
var _font: Font


func _ready() -> void:
	name = "FieldPrompts"
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_key_face.set_corner_radius_all(3)
	_key_face.bg_color = Color("e3dec9")
	_key_face.border_width_bottom = 2
	_key_face.border_color = Color("948e7d")


func refresh(hud: FieldHUD, hints: String) -> void:
	if hints == _hints and _hazard == hud.alert and _advice == hud.advice and _key == hud.action_key \
			and _urgent == hud.urgent and _warmth == hud.warmth:
		return
	_hints = hints
	_parts = hints.split(" · ", false)
	_hazard = hud.alert
	_key = hud.action_key
	_advice = hud.advice
	_urgent = hud.urgent
	_warmth = hud.warmth
	queue_redraw()


func _width(s: String, px := 15) -> int:
	return ceili(_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)


func _pair(key: String, hint: String, x: int, paint: bool) -> int:
	var left := x
	if key != "":
		var w := maxi(20, _width(key, 13) + 10)
		if paint:
			draw_style_box(_key_face, Rect2(x, 4, w, 22))
			draw_string(_font, Vector2(x, 19), key, HORIZONTAL_ALIGNMENT_CENTER, w, 13, INK)
		x += w + 6
	if paint:
		draw_string(_font, Vector2(x, 20), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("e3eeea"))
	return x - left + _width(hint)


func _part(s: String, x := 0, paint := false) -> int:
	var words := s.split(" ", true, 1)
	return _pair(words[0], words[1] if words.size() > 1 else "", x, paint)


func _draw() -> void:
	if _parts.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("0c1719ed"))
	draw_line(Vector2.ZERO, Vector2(size.x, 0), Color("63847c"))
	var header := ("!  " if _urgent else "") + _hazard
	var tag := _width(header) + 20
	var weather := "Warmth %d" % _warmth
	var used := 0
	if _hazard != "":
		used += tag + 10 + _pair(_key, _advice, 0, false) + GAP
	if _warmth >= 0:
		used += _width(weather) + 24 + GAP
	var last := _parts.size() - 1  # F1 help
	used += _part(_parts[last])
	var count := 0
	for i in last:
		var extra := _part(_parts[i]) + GAP
		if used + extra > size.x - 24:
			break
		used += extra
		count += 1
	var x := roundi((size.x - used) * .5)
	if _hazard != "":
		var accent := FieldHUD.RED if _urgent else FieldHUD.FOOD
		draw_rect(Rect2(x, 1, tag, HEIGHT - 1), accent)
		draw_string(_font, Vector2(x, 20), header, HORIZONTAL_ALIGNMENT_CENTER, tag, 15, INK)
		x += tag + 10
		x += _pair(_key, _advice, x, true) + GAP
	if _warmth >= 0:
		var c := Vector2(x + 9, 15)
		for axis in 3:
			var ray := Vector2.UP.rotated(axis * PI / 3) * 9
			draw_line(c - ray, c + ray, FieldHUD.WATER, 2, true)
		draw_string(_font, Vector2(x + 24, 20), weather, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, FieldHUD.WATER)
		x += _width(weather) + 24 + GAP
	for i in count:
		x += _part(_parts[i], x, true) + GAP
	_part(_parts[last], x, true)
