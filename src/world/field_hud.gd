extends Control
## The five physical gauges under the quick slots. Read only, including on a guest.
## The prompt strip separately budgets the width left after the current hazard.

const PANEL := Color("111f20f5")
const INK := Color("0a1718")
const EDGE := Color("54706b")
const TEXT := Color("fff5d9")
const RED := Color("ff856f")
const MINT := Color("87efbf")
const FOOD := Color("ffcb70")
const WATER := Color("76d5ff")
const REST := Color("cebcff")
const LOW := 15.0
const HEIGHT := 58
const WIDTH := 854

var health_fraction := 1.0
var reserve := 100.0
var numbers := true
var urgent := false
var alert := ""
var action_key := ""
var advice := ""
var warmth := -1
var _values := PackedInt32Array()
var _healing := false
var _bleeding := false
var _frame := StyleBoxFlat.new()


func _init() -> void:
	name = "FieldHUD"
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame.bg_color = PANEL
	_frame.set_border_width_all(1)
	_frame.border_color = EDGE
	_frame.set_corner_radius_all(6)
	_frame.shadow_size = 3
	_frame.shadow_color = Color(0, 0, 0, .36)


func refresh(world: SimWorld, delta: float, driving: bool, inspect: bool, scoped := false) -> void:
	var p := world.player
	var initial := _values.is_empty() or not visible
	visible = not p.dead and not scoped
	_notice("", "")
	if p.dead:
		warmth = -1
		return
	_prioritize(world, driving)
	warmth = ceili(p.warmth) if p.warmth < 99.5 or p.is_cold() else -1
	var show_values := Settings.hud_numbers or inspect
	# Drop immediately, leave a short pale trace behind a swing or sprint, refill without lag.
	var catch_up := 8.0 + 3.0 * maxf(0.0, reserve - p.stamina)
	var trail := p.stamina if initial or p.stamina >= reserve else move_toward(reserve, p.stamina, delta * catch_up)
	var hp := clampf(p.health / maxf(1, p.max_health), 0, 1)
	var values := PackedInt32Array([ceili(p.health), ceili(p.stamina), ceili(p.food), ceili(p.water), ceili(p.energy)])
	if _values != values or numbers != show_values or _healing != p.is_healing() or _bleeding != p.bleeding \
			or roundi(reserve * 2) != roundi(trail * 2) or roundi(health_fraction * 200) != roundi(hp * 200):
		queue_redraw()
	_values = values
	health_fraction = hp
	numbers = show_values
	_healing = p.is_healing()
	_bleeding = p.bleeding
	reserve = trail


func _notice(title: String, hint: String, key := "", danger := false) -> void:
	alert = title
	advice = hint
	action_key = key
	urgent = danger


func _prioritize(world: SimWorld, driving: bool) -> void:
	var p := world.player
	if p.asleep:
		_notice("SLEEPING", "Any key to wake")
	elif p.bleeding:
		if world.inventory.count("bandage") == 0:
			_notice("BLEEDING", "No bandages", "", true)
		elif driving:  # In the car H is the horn.
			_notice("BLEEDING", "Exit to bandage", "E", true)
		else:
			_notice("BLEEDING", "Bandage", "H", true)
	elif p.is_freezing():
		_notice("FREEZING", "Find heat", "", true)
	elif minf(p.water, p.food) <= 0:
		_supply(world, p.water <= p.food)
	elif p.health <= p.max_health * .3 and world.inventory.count("medkit") > 0:
		_notice("LOW HEALTH", "Exit to treat" if driving else "Med kit", "E" if driving else "H", true)
	elif minf(p.water, p.food) < LOW:
		_supply(world, p.water <= p.food)
	elif p.energy <= 0:
		_notice("EXHAUSTED", "Sleep to sprint again")
	elif p.carry_ratio >= float(p.cfg.get("carry_no_sprint", 1.5)):
		_notice("OVERLOADED", "Drop weight to sprint")
	elif p.is_cold():
		_notice("COLD", "Slower stamina recovery")
	elif p.energy < LOW:
		_notice("TIRED", "Sleep to regain energy")
	elif p.health <= p.max_health * .3 and not p.is_healing():
		_notice("LOW HEALTH", "Eat to heal" if p.food < p.water else "Drink to heal", "", true)


func _supply(world: SimWorld, drink: bool) -> void:
	var value := world.player.water if drink else world.player.food
	var title := ("DEHYDRATED" if drink else "STARVING") if value <= 0 else ("THIRSTY" if drink else "HUNGRY")
	for item: String in world.inventory.items():
		if world.data.item_value(item, "water" if drink else "food") > 0:
			_notice(title, "Drink" if drink else "Eat", "X" if drink else "Z", value <= 0)
			return
	_notice(title, "Find water" if drink else "Find food", "", value <= 0)


func _draw() -> void:
	if _values.is_empty():
		return
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	draw_line(Vector2(8, 2), Vector2(size.x - 8, 2), Color("ffffff1e"))
	for x in [230, 460, 590, 720]:
		draw_line(Vector2(x, 10), Vector2(x, 48), Color("405653"))
		draw_line(Vector2(x + 1, 10), Vector2(x + 1, 48), INK)
	_bar(0, 0, RED, health_fraction)
	_bar(230, 1, MINT, _values[1] * .01)
	_dial(460, 2, FOOD, "FOOD", "HUNGRY")
	_dial(590, 3, WATER, "WATER", "THIRSTY")
	_dial(720, 4, REST, "ENERGY", "TIRED")


func _text(s: String, x: int, baseline: int, px: int, tint: Color, right := false) -> void:
	var font := ThemeDB.fallback_font
	if right:
		x -= ceili(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	draw_string(font, Vector2(x, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


func _bar(x: int, i: int, tint: Color, amount: float) -> void:
	var medical := i == 0
	var warning := (amount <= .3 or _bleeding) if medical else amount < .15
	if warning:
		draw_rect(Rect2(x + 4, 5, 222, 48), Color(tint, .12))
	var label := "HEALTH" if medical else "STAMINA"
	if medical:
		draw_rect(Rect2(x + 15, 15, 18, 6), tint)
		draw_rect(Rect2(x + 21, 9, 6, 18), tint)
		if _bleeding:
			label = "BLEEDING"
		elif warning:
			label = "LOW HEALTH"
		elif _healing:
			label = "HEALING"
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(x+25, 8), Vector2(x+17, 20),
				Vector2(x+24, 20), Vector2(x+21, 29), Vector2(x+33, 15), Vector2(x+26, 15), Vector2(x+30, 8)]), tint)
	_text(label, x + 43, 24, 15, TEXT if not warning else tint)
	if numbers or warning:
		_text(str(_values[i]), x + 215, 27, 23, TEXT, true)
	var left := x + 15
	var fill := roundi(200 * amount)
	draw_rect(Rect2(left - 2, 32, 204, 16), INK)
	draw_rect(Rect2(left, 34, 200, 12), Color("38504d"))
	if not medical:
		draw_rect(Rect2(left, 34, roundi(reserve * 2), 12), Color("c5cabe"))
	if fill > 0:
		draw_rect(Rect2(left, 34, fill, 12), tint)
		draw_rect(Rect2(left, 34, fill, 2), Color("ffffff55"))
		draw_rect(Rect2(left + maxi(0, fill - 2), 34, mini(fill, 2), 12), TEXT)
	# Health is continuous with quarter marks. Effort uses ten separate cells.
	if medical:
		for tick in [50, 100, 150]:
			draw_rect(Rect2(left + tick - 1, 40, 2, 6), INK)
	else:
		for tick in range(20, 200, 20):
			draw_rect(Rect2(left + tick - 1, 34, 3, 12), INK)


func _dial(x: int, index: int, tint: Color, title: String, warning: String) -> void:
	var value := _values[index]
	var low := value < LOW
	var c := Vector2(x + 37, 29)
	var start := PI * .70
	var sweep := PI * 1.6
	draw_circle(c, 23, INK, true, -1, true)
	draw_arc(c, 20, start, start + sweep, 48, Color("405554"), 4, true)
	if value > 0:
		draw_arc(c, 20, start, start + sweep * value * .01, 48, tint, 4, true)
	for tick in range(1, 4):
		var normal := Vector2.RIGHT.rotated(start + tick * sweep / 4)
		draw_line(c + normal * 17, c + normal * 23, INK, 1.5, true)
	if low:
		# The triangle stays visible even after the arc has completely emptied.
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 14), c + Vector2(6, 22), c + Vector2(-6, 22)]), TEXT)
	_icon(c, index, tint)
	var show_value := numbers or low
	_text(warning if low else title, x + 69, 23 if show_value else 34, 13, tint if not low else TEXT)
	if show_value:
		_text(str(value), x + 69, 46, 21, TEXT)


func _icon(c: Vector2, index: int, tint: Color) -> void:
	match index:
		2:  # Tin with two rolled seams and a paper label.
			draw_rect(Rect2(c - Vector2(7, 8), Vector2(14, 16)), tint)
			for dy in [-10, 8]:
				draw_rect(Rect2(c + Vector2(-9, dy), Vector2(18, 2)), tint)
			draw_rect(Rect2(c + Vector2(-7, -5), Vector2(14, 10)), INK)
			draw_rect(Rect2(c + Vector2(-5, -3), Vector2(10, 6)), tint)
		3:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -12), c + Vector2(7, 0), c + Vector2(-7, 0)]), tint)
			draw_circle(c + Vector2(0, 2), 7.4, tint, true, -1, true)
			draw_arc(c + Vector2(0, 2), 4.5, PI * .55, PI, 10, INK, 1.7, true)
		4:
			draw_circle(c, 10, tint, true, -1, true)
			draw_circle(c + Vector2(5, -4), 9, INK, true, -1, true)
			draw_line(c + Vector2(6, -7), c + Vector2(6, -1), tint, 2)
			draw_line(c + Vector2(3, -4), c + Vector2(9, -4), tint, 2)
