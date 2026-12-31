class_name WorkshopStyle
extends RefCounted
## Shared finishes for the build catalogue and the controls on a placed machine.
const CASE := Color("101b20")
const TILE := Color("1d2b30")
const RIM := Color("3c5054")
const PALE := Color("f4efda")
const DIM := Color("b5c4c4")
const BRASS := Color("ffc26c")
const MINT := Color("87dec6")


static func panel(base: Color, edge: Color, pad := 0, radius := 5) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = base
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM, SIDE_LEFT]:
		style.set_content_margin(side, pad)
	return style


static func case_style() -> StyleBoxFlat:
	var style := panel(CASE, RIM)
	style.border_width_top = 3
	style.border_color = BRASS
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	style.shadow_color = Color(0, 0, 0, 0.46)
	return style


static func button(b: Button, accent := BRASS) -> void:
	var normal := panel(TILE, RIM, 3)
	var hover := panel(TILE.lerp(accent, 0.12), accent, 3)
	var active := panel(CASE.lerp(accent, 0.18), accent, 3)
	active.border_width_bottom = 3
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("hover_pressed", active)
	b.add_theme_stylebox_override("disabled", panel(CASE, TILE, 3))
	b.add_theme_color_override("font_color", accent)
	b.add_theme_color_override("font_pressed_color", PALE)
	b.add_theme_color_override("font_hover_color", PALE)
	b.add_theme_color_override("font_disabled_color", Color("718183"))
