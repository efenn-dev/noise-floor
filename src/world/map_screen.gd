class_name MapScreen
extends CanvasLayer
## W3e: M. The bigger world at a glance, north up: the named areas (data/areas.json, coloured by kind), every road
## (asphalt, dirt and the highway), the resource nodes (F1) by kind, your base (the middle of what you've built),
## the Hub and the radio mast if you've built them, and you: an arrow pointing the way you face. M, E, Tab or Esc
## closes it. It only draws what the sim and WorldMap know; nothing here is a rule.

const AREA_COLORS := {
	"coal": Color(0.2, 0.19, 0.19), "oil": Color(0.42, 0.34, 0.22),
	"town": Color(0.42, 0.38, 0.34), "industry": Color(0.38, 0.39, 0.42), "farm": Color(0.5, 0.5, 0.26),
	"road": Color(0.26, 0.26, 0.28), "woods": Color(0.17, 0.29, 0.18), "cabin": Color(0.44, 0.31, 0.2),
}
const ROAD_COLORS := {"asphalt": Color(0.66, 0.66, 0.63), "dirt": Color(0.58, 0.44, 0.28), "highway": Color(0.78, 0.78, 0.74)}
const NODE_COLORS := {"scrap_heap": Color(0.75, 0.75, 0.78), "well": Color(0.35, 0.65, 1.0), "fuel_tank": Color(1.0, 0.6, 0.15),
		"coal_seam": Color(0.16, 0.16, 0.19), "oil_seep": Color(0.72, 0.3, 0.95),
		"timber": Color(0.45, 0.85, 0.35)}
const GROUND := Color(0.24, 0.27, 0.2)
const GAP := Color(1.0, 0.22, 0.16)
const ZOOM_MAX := 8.0  # how much closer than the whole map the wheel goes
const ZOOM_START := 2.8  # it opens about as close as the old map was, round you
const ZOOM_STEP := 1.25
const GOLD := Color(0.95, 0.8, 0.55)
const PLAYER := Color(1.0, 0.9, 0.2)

var sim: SimWorld
var _root: Control
var _canvas: MapDraw
var _inside: MapInside
var zoom := ZOOM_START  # 1 = the whole map; kept from one look to the next
var middle := Vector2.ZERO  # the world spot (x, z) in the middle of the screen
var gaps: Array = []  # the old railway's missing squares (their middles), looked up as the map opens
var base_at := Vector3.INF  # the middle of what you've built (tests); INF with nothing built


func setup(p_sim: SimWorld) -> void:
	sim = p_sim
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.04, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_canvas = MapDraw.new()
	_canvas.screen = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_canvas)
	_inside = MapInside.new()
	_inside.screen = self
	_inside.clip_contents = true
	_inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_inside)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	base_at = _base_middle()
	middle = Vector2(sim.player_pos.x, sim.player_pos.z)
	gaps = rail_gaps()
	look(zoom, middle)


func close() -> void:
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Shows the map `p_zoom` times closer than the whole of it, round world spot `at` (as near as the edges let it).
func look(p_zoom: float, at: Vector2) -> void:
	zoom = clampf(p_zoom, 1.0, ZOOM_MAX)
	var e := WorldMap.EXTENT
	var half := e.size / zoom / 2.0
	middle = at.clamp(e.position + half, e.end - half)
	_canvas.queue_redraw()


## The world rectangle showing.
func view() -> Rect2:
	var s := WorldMap.EXTENT.size / zoom
	return Rect2(middle - s / 2.0, s)


## The mouse wheel: closer or further, keeping the spot under the pointer where it is.
func wheel(steps: float, pointer: Vector2) -> void:
	var r := map_rect(_root.size)
	var v := view()
	var at := v.position + (pointer - r.position) / r.size * v.size if r.has_point(pointer) else middle
	var closer := clampf(zoom * pow(ZOOM_STEP, steps), 1.0, ZOOM_MAX)
	look(closer, at + (middle - at) * zoom / closer)


func _pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		wheel(1.0, event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		wheel(-1.0, event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		look(zoom, middle - event.relative / map_rect(_root.size).size * view().size)
	else:
		return false
	return true


## The middles of the old railway's squares with no track on them now.
func rail_gaps() -> Array:
	var out: Array = []
	for id: String in FarPlan.LINES:
		for sq: Dictionary in FarPlan.line(id):
			var key := "o:%d:%d" % [sq["cell"].x, sq["cell"].y]
			if not sim.build.pieces.has(key) or not str(sim.build.pieces[key]["id"]) in Railway.TRACK:
				out.append((Vector2(sq["cell"]) + Vector2(0.5, 0.5)) * BuildGrid.GRID)
	return out


func _input(event: InputEvent) -> void:
	if is_open() and _pointer(event):
		get_viewport().set_input_as_handled()
		return
	if is_open() and (event.is_action_pressed("map") or event.is_action_pressed("interact")
			or event.is_action_pressed("free_mouse") or event.is_action_pressed("inventory")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open():
		_canvas.queue_redraw()  # you can still be moving (a car rolling on)


## Where on the screen's map rectangle `rect` the world spot `at` (x, z) is, when it shows the world rectangle `e`.
static func to_map(rect: Rect2, at: Vector2, e: Rect2 = WorldMap.EXTENT) -> Vector2:
	return rect.position + Vector2((at.x - e.position.x) / e.size.x * rect.size.x, (at.y - e.position.y) / e.size.y * rect.size.y)


## The map's rectangle on a screen `size` big: as large as fits with room for the title and legend, the map's
## own proportions.
static func map_rect(size: Vector2) -> Rect2:
	var e := WorldMap.EXTENT
	var room := size - Vector2(80, 150)
	var k := minf(room.x / e.size.x, room.y / e.size.y)
	var s := e.size * k
	return Rect2(Vector2((size.x - s.x) / 2.0, 70.0 + (room.y - s.y) / 2.0), s)


## A dot with a rim round it: a dark one, or a pale one round coal's black.
static func dot(on: Control, at: Vector2, r: float, color: Color) -> void:
	on.draw_circle(at, r + 1.0, Color(0.85, 0.85, 0.85) if color.get_luminance() < 0.2 else Color.BLACK)
	on.draw_circle(at, r, color)


## The way you face, flat (x, z): the camera's forward.
func facing() -> Vector2:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return Vector2(0, -1)
	var f := -cam.global_basis.z
	var flat := Vector2(f.x, f.z)
	return flat.normalized() if flat.length() > 0.01 else Vector2(0, -1)


func _base_middle() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for key: String in sim.build.pieces:
		if sim.build.player_placeable(sim.build.pieces[key]["id"]) and not sim.build.pieces[key].get("town", false):
			sum += sim.build.piece_center(key)
			n += 1
	return sum / n if n > 0 else Vector3.INF


## The title and the legend, on a full-screen Control; the map itself is the MapInside in the middle of it.
class MapDraw:
	extends Control
	var screen: MapScreen

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var r := MapScreen.map_rect(size)
		screen._inside.position = r.position
		screen._inside.size = r.size
		screen._inside.queue_redraw()
		draw_string(font, Vector2(r.position.x, 44), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, MapScreen.GOLD)
		draw_string(font, Vector2(r.position.x + 90, 44), "Mouse wheel: closer or further   Drag: move it   M, Tab or Esc: close", HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
				Color(0.75, 0.75, 0.75))
		var dots := [["you", MapScreen.PLAYER], ["your base", Color(0.4, 0.9, 1.0)], ["scrap", MapScreen.NODE_COLORS["scrap_heap"]],
				["coal", MapScreen.NODE_COLORS["coal_seam"]], ["oil", MapScreen.NODE_COLORS["oil_seep"]],
				["water", MapScreen.NODE_COLORS["well"]], ["fuel", MapScreen.NODE_COLORS["fuel_tank"]], ["timber", MapScreen.NODE_COLORS["timber"]]]
		var words := "H Hub   R radio mast   red square: a crashed truck   red dots: gaps in the old railway   gold: the named dead"
		var wide := func(s: String) -> float: return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var total := -24.0
		for item: Array in dots:
			total += wide.call(item[0]) + 40.0
		var lx := r.get_center().x - total / 2.0
		var ly := r.end.y + 26
		for item: Array in dots:
			MapScreen.dot(self, Vector2(lx + 6, ly - 5), 5.0, item[1])
			draw_string(font, Vector2(lx + 16, ly), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.85, 0.85))
			lx += wide.call(item[0]) + 40.0
		draw_string(font, Vector2(r.get_center().x - wide.call(words) / 2.0, ly + 24), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MapScreen.GOLD)


## The map, cut off at its edges.
class MapInside:
	extends Control
	var screen: MapScreen

	func _draw() -> void:
		var sim: SimWorld = screen.sim
		var font := ThemeDB.fallback_font
		var r := Rect2(Vector2.ZERO, size)
		var v := screen.view()
		draw_rect(r, MapScreen.GROUND)
		# Areas: the woods first (the cabin's clearing is inside them), then the rest.
		var ids: Array = WorldMap.AREAS.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return (WorldMap.AREAS[a] as Rect2).get_area() > (WorldMap.AREAS[b] as Rect2).get_area())
		for id: String in ids:
			var a: Rect2 = WorldMap.AREAS[id]
			var info: Dictionary = sim.data.areas.get(id, {})
			var p0 := MapScreen.to_map(r, a.position, v)
			var p1 := MapScreen.to_map(r, a.end, v)
			draw_rect(Rect2(p0, p1 - p0), MapScreen.AREA_COLORS.get(str(info.get("kind", "town")), Color(0.4, 0.4, 0.4)))
		for road: Dictionary in WorldMap.ROADS:
			var pts: Array = road["points"]
			var w := maxf(2.0, float(road["width"]) * r.size.x / v.size.x)
			for i in pts.size() - 1:
				draw_line(MapScreen.to_map(r, pts[i], v), MapScreen.to_map(r, pts[i + 1], v), MapScreen.ROAD_COLORS.get(road["kind"], Color.GRAY), w)
		for n: Dictionary in sim.resource_nodes:
			var at := MapScreen.to_map(r, Vector2(n["pos"].x, n["pos"].z), v)
			MapScreen.dot(self, at, 3.5, MapScreen.NODE_COLORS.get(n["kind"], Color.WHITE))
		if screen.base_at.is_finite():
			_house(MapScreen.to_map(r, Vector2(screen.base_at.x, screen.base_at.z), v), Color(0.4, 0.9, 1.0))
		for kind: String in Railway.TRACK:  # the railway: its track, its stations and its carts
			for key: String in sim.build._by_kind.get(kind, {}):
				var tp := sim.build.piece_center(key)
				var half := 1.5 if kind == "rail" else 3.5
				draw_rect(Rect2(MapScreen.to_map(r, Vector2(tp.x, tp.z), v) - Vector2(half, half), Vector2(half, half) * 2.0),
						Color(0.12, 0.12, 0.12) if kind == "rail" else Color(0.3, 0.55, 1.0))
		for at: Vector2 in screen.gaps:
			draw_circle(MapScreen.to_map(r, at, v), 2.4 if screen.zoom < 2.0 else 2.8, MapScreen.GAP)
		for key: String in sim.rails.carts:
			var rp: Vector3 = sim.rails.cart_at(key)["pos"]
			draw_circle(MapScreen.to_map(r, Vector2(rp.x, rp.z), v), 3.0, Color(0.9, 0.25, 0.15))
		for key: String in sim.carts.carts:  # F5: supply carts, a little square on the road
			var cp: Vector3 = sim.carts.cart_at(key)["pos"]
			var at := MapScreen.to_map(r, Vector2(cp.x, cp.z), v)
			draw_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.95, 0.75, 0.2))
		for t: Dictionary in sim.supplies.trucks:  # R1b: a crashed supply truck: red while its horn blares, dark once searched
			var at := MapScreen.to_map(r, Vector2(t["pos"].x, t["pos"].z), v)
			var live := sim.supplies.horn_on(t, sim.clock_hours(), sim.truck_searched)
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color(0.9, 0.2, 0.15) if live else Color(0.45, 0.22, 0.15))
		for p: Dictionary in sim.supplies.piles:  # R1b: forage piles, small pale dots
			var at := MapScreen.to_map(r, Vector2(p["pos"].x, p["pos"].z), v)
			draw_circle(at, 2.5, Color(0.82, 0.8, 0.7))
		for g: Dictionary in sim.named_alive():  # R1b: the named dead still at their posts: a gold disc with their initial
			var at := MapScreen.to_map(r, Vector2(g["pos"].x, g["pos"].z), v)
			draw_circle(at, 6.5, Color.BLACK)
			draw_circle(at, 5.5, MapScreen.GOLD)
			draw_string(font, at + Vector2(-4, 5), str(g["name"]).left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
		for key: String in [sim.hub_key(), sim.mast_key()]:
			if key != "":
				var c := sim.build.piece_center(key)
				var at := MapScreen.to_map(r, Vector2(c.x, c.z), v)
				draw_string(font, at + Vector2(-5, 6), "H" if key == sim.hub_key() else "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MapScreen.GOLD)
		_names(r, v)
		var me := MapScreen.to_map(r, Vector2(sim.player_pos.x, sim.player_pos.z), v)
		var f := screen.facing()
		var side := Vector2(-f.y, f.x)
		var tip := me + f * 11.0
		var tri := PackedVector2Array([tip, me - f * 6.0 + side * 6.5, me - f * 3.0, me - f * 6.0 - side * 6.5])
		draw_colored_polygon(tri, MapScreen.PLAYER)
		draw_polyline(tri + PackedVector2Array([tip]), Color.BLACK, 1.5)
		# North arrow, a 100 m scale bar and the legend.
		var n_at := r.position + Vector2(r.size.x - 24, 26)
		draw_colored_polygon(PackedVector2Array([n_at + Vector2(0, -14), n_at + Vector2(7, 6), n_at + Vector2(-7, 6)]), Color.WHITE)
		draw_string(font, n_at + Vector2(-5, 24), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		var px := 100.0 * r.size.x / screen.view().size.x
		var bar := Vector2(r.position.x + 14, r.end.y - 16)
		draw_line(bar, bar + Vector2(px, 0), Color.WHITE, 3.0)
		draw_string(font, bar + Vector2(px + 8, 6), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	## The places' names, biggest place first; one that would land on another is left off until you look closer.
	func _names(r: Rect2, v: Rect2) -> void:
		var font := ThemeDB.fallback_font
		var ids: Array = WorldMap.AREAS.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return (WorldMap.AREAS[a] as Rect2).get_area() > (WorldMap.AREAS[b] as Rect2).get_area())
		var taken: Array = []
		for id: String in ids:
			var a := (WorldMap.AREAS[id] as Rect2).intersection(v)
			if not a.has_area():
				continue
			var info: Dictionary = screen.sim.data.areas.get(id, {})
			var label := str(info.get("name", id))
			var high := 0.2 if id == "woods" or str(info.get("kind", "")) == "farm" else 0.5  # off the woods' cabin, the farms' wells
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			var at := MapScreen.to_map(r, a.position + a.size * Vector2(0.5, high), v)
			at.x = clampf(at.x, tw / 2.0 + 4.0, maxf(r.size.x - tw / 2.0 - 4.0, tw / 2.0 + 4.0))
			var box := Rect2(at - Vector2(tw / 2.0 + 3.0, 10.0), Vector2(tw + 6.0, 19.0))
			if taken.any(func(t: Rect2) -> bool: return t.intersects(box)):
				continue
			taken.append(box)
			draw_string(font, at + Vector2(-tw / 2.0 + 1, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
			draw_string(font, at + Vector2(-tw / 2.0, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

	func _house(at: Vector2, color: Color) -> void:
		draw_rect(Rect2(at + Vector2(-5, -2), Vector2(10, 8)), color)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -2), at + Vector2(0, -9), at + Vector2(7, -2)]), color)
