class_name BuildController
extends Node3D
## Build mode. Aim at the ground or a foundation to see a ghost of the piece, snapped to the 2 m grid:
## green = can build, red = can't (the HUD says why). S3: main.gd turns it on with a piece from the build
## menu (B) or a hotbar key (1-9, 0), and Esc turns it off; the mouse wheel steps through PIECES (the order
## the build menu lists them in). R turns the piece: walls move to the next edge, belts and machines turn to
## face the next way (default: facing away from you). Left-click builds, right-click removes the piece you're
## looking at (full refund). F3: hold left-click and drag to build a straight row. F5: for anything that makes noise,
## rings on the ground round the ghost show how far zombies will hear it: blue at night, orange by day, dented by
## the walls around it (SimWorld.heard_preview), and the HUD says it in metres. P4: belts snap like Satisfactory's
## (Factory.snap_belt_facing: into a machine's IN, on from its OUT, on from a belt ending here) unless you've turned
## this one yourself with R, the build line says what the belt will feed (a tick or an X), and a machine's ghost
## shows its IN (blue, back) and OUT (orange, front) arrows.

## Upper floors: with a foundation picked, looking up aims at the ceiling over you and, upstairs, looking down aims at
## the floor you're on, each snapping to the nearest square something holds up (_floor_aim). R changes the size of
## foundation you lay instead of turning it: SLABS squares a side, laid (and taken down) in one go.
## Power lines: with the Power line picked you don't place a piece, you join two: a click on something powered takes a
## line in your hand (`wire_from`), a click on another joins them, a click on the ground stands a pole there (R: a tower)
## and carries on from it. A click on two joined things takes the line off; held right-click takes every line off one.
const REACH := 8.0
const WIRE_AIM := 14.0  # how far off you can click a powered piece with a power line
const SLABS := [1, 2, 4]
const PIECES := ["foundation", "wall", "ramp", "door", "barricade", "belt", "smelter", "press", "rain_collector",
		"purifier", "planter", "canner", "bed", "storage", "generator", "solar_panel", "power_pole", "power_tower", "power_line", "spikes",
		"nail_turret", "workbench",
		# F2: the Hub and the rescue
		"hub", "radio_mast",
		# F1: extractors (built on resource nodes)
		"salvager", "water_pump", "fuel_pump", "sawmill", "coal_drill", "pumpjack", "refinery", "coal_generator",
		# M15: automated defense (mouse wheel)
		"crossbow_turret", "rifle_turret", "hopper", "motion_sensor", "noise_sensor", "floodlight", "noisemaker",
		"bear_trap", "tripwire", "electric_fence", "repair_station",
		# M16: heat
		"stove", "electric_heater",
		# M17a: unlocked by the water tower
		"water_tap",
		# F3: belt routing
		"splitter", "merger", "belt_slope", "belt_lift",
		# F5: quieting a base
		"soundproof_wall", "dusk_timer", "cart_stop",
		# The railway
		"rail", "rail_station"]
## Shrink the "is anything in the way" box so touching neighbours and the ground don't count.
const CLEARANCE := Vector3(0.1, 0.06, 0.1)
var _rail_asked: Array = []  # what rail_text last worked out, and for which spot
var _rail_joins := 0
const HOLD_TO_REMOVE := 0.6  # P12: seconds right-click is held on a piece before it comes down

var sim: SimWorld
var camera: Camera3D
var remove_hold := 0.0  # P12: seconds right-click has been held on the piece you look at
var _holding := false  # P12: right-click is down since start_remove_hold
var _hold_key := ""  # P12: the piece the hold started on (looking at another starts over)
var exclude: Array[RID] = []

var active := false
var piece_index := 0
var turns := 0  # R presses; walls go on the edge `turns` quarter-turns clockwise from the one ahead

## What the player is aiming at, refreshed every physics frame.
var aim_valid := false
var aim_cell := Vector2i.ZERO
var aim_side := 0
var aim_reason := ""
var aim_remove_key := ""
var last_message := ""
var slab := 1  # how many squares a side a foundation goes down in

var _slab_for: Array = []  # what _slab_plan was worked out for
var _slab_plan: Dictionary = {}  # {"cells", "holds"}: see plan_slab
var wire_from := ""  # the piece the power line in your hand starts at
var wire_to := ""  # the powered piece you look at with the power line picked
var wire_post := "power_pole"  # what a click on the ground stands there
var _line: MeshInstance3D  # the line in your hand
var _line_mat: StandardMaterial3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _ghost_nose: MeshInstance3D  # marks the front of belts and machines
var _ghost_ports: Node3D  # P4: a machine ghost's IN and OUT arrows
var _manual_turn := false  # P4: R pressed on this cell: don't snap the belt
var snapped := false  # P4: the belt ghost was turned to join what's next to it
var _rings: MeshInstance3D  # F5: the heard-radius rings
var _rings_mesh: ImmediateMesh
var _rings_shown: Dictionary = {}  # the preview the rings were last drawn from
## F5: the heard-radius preview for the piece being placed ({} for a quiet piece): see SimWorld.heard_preview.
var heard: Dictionary = {}
const NIGHT_RING := Color(0.45, 0.6, 1.0, 0.9)
const DAY_RING := Color(1.0, 0.6, 0.2, 0.9)
## F3 (building like Satisfactory): hold the place button and drag to lay a straight run ("zoop") of up to
## ZOOP_MAX pieces: foundations, walls along their edge, belts facing the way you drag. Release to build.
const ZOOP_MAX := 32
var dragging := false
var drag_from := Vector2i.ZERO
var drag_side := 0
var _run_ghosts: Array[MeshInstance3D] = []


func setup(p_sim: SimWorld, p_camera: Camera3D, p_exclude: Array[RID]) -> void:
	sim = p_sim
	camera = p_camera
	exclude = p_exclude
	_ghost = MeshInstance3D.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	add_child(_ghost)
	_line = MeshInstance3D.new()
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.top_level = true
	_line.visible = false
	add_child(_line)
	_ghost_nose = MeshInstance3D.new()
	var nose := BoxMesh.new()
	nose.size = Vector3(0.5, 0.3, 0.3)
	_ghost_nose.mesh = nose
	_ghost_nose.material_override = _ghost_mat
	_ghost.add_child(_ghost_nose)
	_ghost_ports = Node3D.new()  # P4
	_ghost_ports.visible = false
	_ghost.add_child(_ghost_ports)
	_rings_mesh = ImmediateMesh.new()
	_rings = MeshInstance3D.new()
	_rings.mesh = _rings_mesh
	_rings.top_level = true
	var rings_mat := StandardMaterial3D.new()
	rings_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rings_mat.vertex_color_use_as_albedo = true
	rings_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rings.material_override = rings_mat
	_rings.visible = false
	add_child(_rings)


func piece() -> String:
	return PIECES[piece_index]


func set_active(on: bool) -> void:
	dragging = false
	active = on
	_holding = false  # P12
	remove_hold = 0.0
	last_message = ""
	wire_from = ""
	if not on:
		_ghost.visible = false
		_rings.visible = false
		_line.visible = false


func select(index: int) -> void:
	piece_index = clampi(index, 0, PIECES.size() - 1)
	last_message = ""
	wire_from = ""
	if _line != null:  # not in the world yet (tests)
		_line.visible = false
	heard = {}  # F5: worked out again for the new piece when the ghost shows


## S3: picks a piece by id (the hotbar and the build menu). Unknown ids are ignored.
func select_id(id: String) -> void:
	var i := PIECES.find(id)
	if i != -1:
		select(i)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("build_next"):
		select((piece_index + 1) % PIECES.size())
		return
	if event.is_action_pressed("build_prev"):
		select((piece_index + PIECES.size() - 1) % PIECES.size())
		return
	if event.is_action_pressed("build_rotate"):
		turn()
	elif InputSetup.captured():
		if event.is_action_pressed("build_place"):
			start_drag()
		elif event.is_action_released("build_place") and dragging:
			finish_drag()
		elif event.is_action_pressed("build_remove"):
			start_remove_hold()  # P12: held, not tapped
	if event.is_action_released("build_remove"):
		cancel_remove_hold()


## R: turns the piece, or changes the size of the foundations you lay.
func turn() -> void:
	if piece() == "foundation":
		slab = SLABS[(SLABS.find(slab) + 1) % SLABS.size()]
		last_message = ""
		return
	if piece() == "power_line":
		wire_post = "power_tower" if wire_post == "power_pole" else "power_pole"
		last_message = ""
		return
	turns = (turns + 1) % 4
	_manual_turn = true  # P4: you chose the way: no snapping on this cell


func _physics_process(delta: float) -> void:
	if active:
		update_aim()
		_rings.visible = _ghost.visible and not heard.is_empty()  # F5
		_tick_remove_hold(delta)  # P12


## P12 (the Hub came down three times in one sitting; Kid's door vanished): a piece comes down after HOLD_TO_REMOVE
## seconds of right-click held on it, not at a tap, since right-click is "block" and "aim" everywhere else. Looking
## at another piece starts over; letting go early cancels and says to hold.
func start_remove_hold() -> void:
	if drop_wire():
		return
	update_aim()
	_holding = true
	_hold_key = aim_remove_key
	remove_hold = 0.0
	if aim_remove_key == "":
		last_message = "Look at something you built" if piece() != "power_line" else "Look at something with a wire on it"


func cancel_remove_hold() -> void:
	if _holding and _hold_key != "":
		sim.stats.remove_taps += 1  # a tap: the log says how often players expect instant removal
		last_message = "Hold right-click to take %s" % ("its wires off" if piece() == "power_line" else "it down")
	_holding = false
	_hold_key = ""
	remove_hold = 0.0


func _tick_remove_hold(delta: float) -> void:
	if not _holding or _hold_frozen:
		return
	if not Input.is_action_pressed("build_remove"):
		cancel_remove_hold()
		return
	if aim_remove_key == "":
		remove_hold = 0.0
		return
	if aim_remove_key != _hold_key:
		_hold_key = aim_remove_key
		remove_hold = 0.0
	remove_hold += delta
	if remove_hold >= HOLD_TO_REMOVE:
		_holding = false
		_hold_key = ""
		remove_hold = 0.0
		try_remove()


## P12: --hold-remove=T: a hold frozen at fraction T of HOLD_TO_REMOVE on whatever you look at (screenshots).
var _hold_frozen := false
func hold_for_shot(t: float) -> void:
	update_aim()
	_holding = true
	_hold_frozen = true
	_hold_key = aim_remove_key
	remove_hold = t * HOLD_TO_REMOVE


## P12: how far through the hold (0-1) the HUD's ring shows; 0 when not holding on a piece.
func remove_progress() -> float:
	if not _holding or aim_remove_key == "":
		return 0.0
	return clampf(remove_hold / HOLD_TO_REMOVE, 0.0, 1.0)


func try_place() -> String:
	if piece() == "power_line":
		return click_wire()
	update_aim()
	if not aim_valid:
		last_message = "Aim at the ground"
	elif slab > 1 and piece() == "foundation":
		drag_from = aim_cell
		return _lay_slab(aim_cell)
	elif aim_reason != "":
		last_message = aim_reason
	else:
		last_message = sim.place_piece(piece(), aim_cell, aim_side, _stock_at())
		if last_message == "":
			SoundView.play_at(self, "build_place", sim.build.center_for(piece(), aim_cell, aim_side), -4.0, randf_range(0.9, 1.1))
		update_aim()
	return last_message


## F3: the place button went down: a run starts here (released at once, it's a single piece).
func start_drag() -> void:
	if piece() == "power_line":
		click_wire()
		return
	update_aim()
	if not aim_valid:
		last_message = "Aim at the ground"
		return
	dragging = true
	drag_from = aim_cell
	drag_side = aim_side


## F3: the place button came up: builds the run from where it went down to where you aim now.
func finish_drag() -> String:
	dragging = false
	_hide_run()
	update_aim()
	var to := aim_cell if aim_valid else drag_from
	if piece() == "foundation":
		return _lay_slab(to)
	var cells := run_cells(sim.build.is_edge(piece()), drag_from, _same_floor(to), drag_side)
	var side := run_side(piece(), drag_from, _same_floor(to), drag_side)
	var placed := 0
	var why := ""
	for c: Vector2i in cells:
		var reason := sim.build.can_place(piece(), c, side, _stock())
		if reason == "" and placement_blocked(piece(), c, side):
			reason = "Something's in the way"
		if reason == "":
			reason = sim.place_piece(piece(), c, side, _stock_at())
		if reason == "":
			placed += 1
		elif why == "":
			why = reason
	if placed > 0:
		SoundView.play_at(self, "build_place", sim.build.center_for(piece(), cells[0], side), -4.0, randf_range(0.9, 1.1))
	var piece_name: String = sim.data.buildables[piece()]["name"]
	if cells.size() == 1:
		last_message = why
	elif placed == cells.size():
		last_message = "Built %d %s" % [placed, piece_name.to_lower()]
	else:
		last_message = "Built %d of %d %s (%s)" % [placed, cells.size(), piece_name.to_lower(), why.to_lower()]
	update_aim()
	return last_message


## `cell` on the floor the drag began on.
func _same_floor(cell: Vector2i) -> Vector2i:
	return BuildGrid.on_level(cell, BuildGrid.level_of(drag_from))


## Builds the foundations plan_slab says, in one go. Squares that have one already don't count.
func _lay_slab(to: Vector2i) -> String:
	var cells: Array = plan_slab(drag_from, to)["cells"]
	var free := []
	var why := ""
	for c: Vector2i in cells:
		if sim.build.has_floor(c):
			why = "Already built" if why == "" else why
		elif placement_blocked("foundation", c, 0):
			why = "Something's in the way" if why in ["", "Already built"] else why
		else:
			free.append(c)
	var done := sim.place_pieces("foundation", free, 0, _stock_at()) if not free.is_empty() else {"built": [], "why": why}
	why = done["why"] if done["why"] != "" else why
	var n: int = done["built"].size()
	if n > 0:
		SoundView.play_at(self, "build_place", sim.build.center_for("foundation", done["built"][0], 0), -4.0, randf_range(0.9, 1.1))
	update_aim()  # first: aiming somewhere new drops the message
	if cells.size() == 1:
		last_message = why
	elif n == cells.size() or (n > 0 and why in ["", "Already built"]):
		last_message = "Built %d foundations" % n
	else:
		last_message = "Built %d of %d foundations (%s)" % [n, cells.size(), why.to_lower()]
	return last_message


## The squares foundations go on from `from` to `to`, nearest first: a square of `slab` a side, or a strip that wide if
## you dragged. {"cells", "holds": the upper ones that will hold (BuildGrid.holding)}. Kept until something changes.
func plan_slab(from: Vector2i, to: Vector2i) -> Dictionary:
	var ahead := _facing_side(-camera.global_basis.z)
	var now := [from, to, slab, ahead, sim.build.changes]
	if now == _slab_for:
		return _slab_plan
	_slab_for = now
	var run := run_cells(false, from, _same_floor(to) if dragging else from, 0)
	var cells: Array[Vector2i] = []
	if run.size() < 2:
		cells = slab_at(from, slab, ahead, sim.build)
	else:
		var across := Vector2i(1, 0) if run[1].x == run[0].x else Vector2i(0, 1)
		for c: Vector2i in run:
			for i in slab:
				cells.append(c + across * (i - (slab - 1) / 2))
	var can_be := cells.filter(func(c: Vector2i) -> bool:  # one with something in it holds nothing up
		return sim.build.can_place("foundation", c, 0, _stock(), {c: true}) in ["", "Not enough materials"] \
				and not placement_blocked("foundation", c, 0))
	_slab_plan = {"cells": cells, "holds": sim.build.holding(can_be)}
	return _slab_plan


## The `n` x `n` squares with `cell` among them to lay (or, `down`, to take down): the way you look and as wide each
## side, unless another way covers more: over a room, the way that covers most of the room. Nearest `cell` first.
static func slab_at(cell: Vector2i, n: int, ahead: int, grid: BuildGrid, down: bool = false) -> Array[Vector2i]:
	var f: Vector2i = Factory.DIRS[ahead]
	var r := Vector2i(-f.y, f.x)
	var best: Array[Vector2i] = []
	var best_score := -1.0
	var worth := {}
	for back in n:
		for left in n:
			var cells: Array[Vector2i] = []
			var score := -0.01 * (back * 2 + absi(left - (n - 1) / 2))
			for i in n:
				for j in n:
					var c := cell + f * (i - back) + r * (j - left)
					cells.append(c)
					if not worth.has(c):
						worth[c] = _worth(c, grid, down)
					score += worth[c]
			if score > best_score:
				best_score = score
				best = cells
	best.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - cell).length_squared() < (b - cell).length_squared())
	return best


## How much a square counts in slab_at: to take down, one of your foundations; to lay, a free one, more over a floor.
static func _worth(c: Vector2i, grid: BuildGrid, down: bool) -> float:
	if down:
		return 1.0 if own_floor(c, grid) else 0.0
	if grid.has_floor(c):
		return 0.0
	return 3.0 if BuildGrid.level_of(c) > 0 and grid.has_floor(c - BuildGrid.UPSTAIRS) else 1.0


static func own_floor(c: Vector2i, grid: BuildGrid) -> bool:
	var p: Variant = grid.pieces.get("f:%d:%d" % [c.x, c.y])
	return p is Dictionary and p["id"] == "foundation" and not p.get("town", false)


## Your foundations that holding right-click takes down with the piece you look at: a whole slab of them, if that's the
## size you're laying. Just that piece otherwise.
func remove_keys() -> Array:
	if aim_remove_key == "":
		return []
	var p: Dictionary = sim.build.pieces[aim_remove_key]
	if slab == 1 or piece() != "foundation" or not own_floor(p["cell"], sim.build) or sim.build.is_edge(p["id"]) \
			or sim.build.is_object(p["id"]):
		return [aim_remove_key]
	return slab_at(p["cell"], slab, _facing_side(-camera.global_basis.z), sim.build, true) \
			.filter(func(c: Vector2i) -> bool: return own_floor(c, sim.build)) \
			.map(func(c: Vector2i) -> String: return "f:%d:%d" % [c.x, c.y])


## F3: the cells of a straight run from `from` toward `to`: along the edge for walls (a wall on a north or south
## edge runs east-west), else along whichever way you dragged further. At most ZOOP_MAX, `from` first.
static func run_cells(edge: bool, from: Vector2i, to: Vector2i, side: int) -> Array[Vector2i]:
	var d := to - from
	var along_x := (side == BuildGrid.Side.NORTH or side == BuildGrid.Side.SOUTH) if edge else absi(d.x) >= absi(d.y)
	var n := absi(d.x) if along_x else absi(d.y)
	var step := Vector2i(signi(d.x), 0) if along_x else Vector2i(0, signi(d.y))
	var out: Array[Vector2i] = []
	for i in mini(n, ZOOP_MAX - 1) + 1:
		out.append(from + step * i)
	return out


## F3: the side a run's pieces face: belts, splitters and mergers face the way you dragged; anything else
## keeps the side it had where the run began.
static func run_side(id: String, from: Vector2i, to: Vector2i, side: int) -> int:
	if not id in ["belt", "splitter", "merger", "rail", "rail_station"] or from == to:
		return side
	var d := to - from
	if absi(d.x) >= absi(d.y):
		return BuildGrid.Side.EAST if d.x > 0 else BuildGrid.Side.WEST
	return BuildGrid.Side.SOUTH if d.y > 0 else BuildGrid.Side.NORTH


func _show_run() -> void:
	var cells := run_cells(sim.build.is_edge(piece()), drag_from, _same_floor(aim_cell), drag_side)
	var side := run_side(piece(), drag_from, _same_floor(aim_cell), drag_side)
	var holds := {}
	if piece() == "foundation":
		var plan := plan_slab(drag_from if dragging else aim_cell, aim_cell)
		cells = plan["cells"]
		holds = plan["holds"]
	if cells.size() < 2:
		_hide_run()
		return
	var stock := _stock()
	var left := [99]  # how many more you can pay for: past that they show red
	var cost: Dictionary = sim.data.buildables[piece()]["cost"]
	for item: String in cost:
		left[0] = mini(left[0], stock.count(item) / int(cost[item]))
	_draw_run(cells, side, func(c: Vector2i) -> bool:
		if left[0] <= 0 or sim.build.can_place(piece(), c, side, stock, holds) != "":
			return false
		if piece() == "foundation" and placement_blocked("foundation", c, 0):
			return false
		left[0] -= 1
		return true)


## Boxes for piece() on `cells`, green where `ok` says yes.
func _draw_run(cells: Array, side: int, ok_at: Callable) -> void:
	while _run_ghosts.size() < cells.size():
		var g := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		g.material_override = mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.top_level = true
		add_child(g)
		_run_ghosts.append(g)
	var size := sim.build.size_of(piece(), cells[0])
	size = Vector3(maxf(size.x - 0.2, 0.05), size.y + 0.02, maxf(size.z - 0.2, 0.05))  # a gap between, so you can count them
	var box: Mesh = _ghost_mesh(piece(), size)
	for i in _run_ghosts.size():
		var g: MeshInstance3D = _run_ghosts[i]
		g.visible = i < cells.size()
		if not g.visible:
			continue
		g.mesh = box
		g.global_position = sim.build.center_for(piece(), cells[i], side)
		g.rotation_degrees = Vector3(0, sim.build.yaw_for(piece(), cells[i], side), 0)
		var ok: bool = ok_at.call(cells[i])
		(g.material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.4, 0.35) if ok else Color(1.0, 0.25, 0.2, 0.35)
	_ghost.visible = false


func _ghost_mesh(id: String, size: Vector3) -> Mesh:
	if sim.build.kind_of(id) == "ramp":
		return BuildView.wedge_mesh(size)
	if sim.build.is_slope(id):
		return BuildView.shape_for(sim.data.buildables[id], size).get_debug_mesh()
	var box := BoxMesh.new()
	box.size = size
	return box


func _hide_run() -> void:
	for g: MeshInstance3D in _run_ghosts:
		g.visible = false


func try_remove() -> String:
	update_aim()
	if piece() == "power_line":
		return _cut(wire_to, "")
	if aim_remove_key == "":
		last_message = "Look at something you built"
	elif remove_keys().size() > 1:
		var all := sim.take_down_all(remove_keys())
		last_message = "" if all["taken"] > 0 else all["why"]
		if all["taken"] > 0:
			sim.add_message(removed_words("foundations (%d)" % all["taken"], all["back"], all["to_crate"]), 5.0)
		update_aim()
	else:
		var down := sim.take_down(aim_remove_key)
		last_message = down["why"]
		if last_message == "":
			sim.add_message(removed_words(String(sim.data.buildables[down["id"]]["name"]),
					down["back"], down["to_crate"], down["held"]), 5.0)
		update_aim()
	return last_message


## P6 (playtest: a door "disappeared"): right-click in build mode takes a piece down without a word, so say
## what came down and where its materials went.
func removed_words(name: String, back: Dictionary, to_crate: bool, held := {}) -> String:
	var words := "Took down the %s" % name
	if not back.is_empty():
		words += ": %s back %s" % [_cost_text(back), "in the crate" if to_crate else "in your pockets"]
	if not held.is_empty():
		words += "\nContents returned to your pockets  ·  %s" % _cost_text(held)
	return words


## Raycasts from the camera and works out the snapped cell/edge, whether it's buildable, and the ghost.
func update_aim() -> void:
	aim_valid = false
	aim_remove_key = ""
	var from := camera.global_position
	var forward := -camera.global_basis.z
	if piece() == "power_line":
		_aim_wire(from, forward)
		return
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * REACH, Layers.WORLD | Layers.BUILT | Layers.TRAP, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not dragging and slab > 1:
		_hide_run()
	var over: Variant = _floor_aim(from, forward, hit) if piece() == "foundation" else null
	if hit.is_empty():
		_ghost.visible = false
		if over != null:
			_aim_at(over, 0)
		return
	var collider: Object = hit["collider"]
	# A piece taken down this frame is still in the physics world until it's freed: not something to remove.
	if collider != null and collider.has_meta("piece_key") and sim.build.pieces.has(collider.get_meta("piece_key")):
		aim_remove_key = collider.get_meta("piece_key")
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if normal.y < 0.7:
		point += normal * 0.05  # hit a side: build on the near side of it
	if over != null:
		_aim_at(over, 0)
		return
	var id := piece()
	var level := _hit_level(collider, point, normal)
	var cell := BuildGrid.on_level(BuildGrid.world_to_cell(point), level)
	var gap := gap_on_ray(id, from, point, level)  # P6: a door goes in the doorway you look through
	if not gap.is_empty():
		cell = gap[0]
	if cell != aim_cell:
		_manual_turn = false  # P4: a new cell snaps again
	var side: int = gap[1] if not gap.is_empty() else snap_side(id, cell, (_facing_side(forward) + turns) % 4)
	_aim_at(cell, side)


## The ghost, or a slab's or a run's ghosts, for piece() on `cell`, and why it can't go there if it can't.
func _aim_at(cell: Vector2i, side: int) -> void:
	var id := piece()
	if cell != aim_cell or side != aim_side:
		last_message = ""  # moved on: drop the old "can't build" message
	aim_cell = cell
	aim_side = side
	aim_valid = true
	var holds := {}  # squares laid together hold each other up
	if id == "foundation" and (dragging or slab > 1):
		holds = plan_slab(drag_from if dragging else aim_cell, aim_cell)["holds"]
	aim_reason = sim.build.can_place(id, aim_cell, aim_side, _stock(), holds)
	if (aim_reason == "" or aim_reason.begins_with("Needs a wall")) and placement_blocked(id, aim_cell, aim_side):
		aim_reason = "Something's in the way"
	_show_ghost(id)
	if dragging or (slab > 1 and id == "foundation"):
		_show_run()  # F3
	if _holding and remove_keys().size() > 1:  # what a slab's worth of right-click will take
		var keys := remove_keys()
		_draw_run(keys.map(func(k: String) -> Vector2i: return sim.build.pieces[k]["cell"]), 0, func(_c: Vector2i) -> bool: return false)


# --- Power lines --------------------------------------------------------------------

## Takes a line in hand from the powered piece `key` (also E on a pole).
func start_wire(key: String) -> String:
	last_message = sim.power.full_why(key)
	if last_message == "":
		wire_from = key
		if sim.build.pieces[key]["id"] == "power_tower":
			wire_post = "power_tower"
		SoundView.play_at(self, "build_place", sim.build.piece_center(key), -8.0, 1.5)
	update_aim()
	return last_message


## Puts the line in your hand down; whether there was one.
func drop_wire() -> bool:
	var had := wire_from != ""
	wire_from = ""
	_line.visible = false
	if had:
		last_message = ""
	return had


## A click with the power line: takes one end, joins the other, or stands the next pole. Returns why not ("" = done).
func click_wire() -> String:
	update_aim()
	if wire_to != "":
		if wire_from == "":
			return start_wire(wire_to)
		if wire_from == wire_to:
			drop_wire()
			return ""
		if sim.power.wired(wire_from, wire_to):
			return _cut(wire_from, wire_to)
		var why := sim.connect_power(wire_from, wire_to, _stock_at())
		if why == "":
			_joined(wire_to)
			wire_from = ""
		update_aim()
		last_message = why
		return why
	if not aim_valid:
		last_message = "Click something that makes or needs power" if wire_from == "" else "Click what it goes to, or the ground to stand a pole"
		return last_message
	if aim_reason != "":
		last_message = aim_reason
		return last_message
	var key := sim.build.key_for(wire_post, aim_cell, aim_side)
	var no := sim.place_piece(wire_post, aim_cell, aim_side, _stock_at())
	if no == "":
		no = sim.connect_power(wire_from, key, _stock_at())
		if no == "":
			_joined(key)
			wire_from = key  # and on from here
	update_aim()
	last_message = no
	return no


func _joined(key: String) -> void:
	SoundView.play_at(self, "build_place", sim.build.piece_center(key), -4.0, randf_range(1.2, 1.35))


## Takes the line between two pieces off, or every line on `a`.
func _cut(a: String, b: String) -> String:
	if a == "" or sim.power.wires_on(a).is_empty():
		last_message = "Look at something with a wire on it"
		return last_message
	var what := String(sim.data.buildables[sim.build.pieces[a]["id"]]["name"]).to_lower()
	var done := sim.disconnect_power(a, b, _stock_at())
	wire_from = ""
	update_aim()
	last_message = "Took %s off the %s%s" % ["the wire" if done["cut"] == 1 else "%d wires" % done["cut"], what,
			"" if done["back"].is_empty() else ": %s back" % _cost_text(done["back"])]
	return ""


## Aiming with the power line: at a powered piece (a near miss counts: poles are thin), or, with a line in hand, at
## where the next pole would stand.
func _aim_wire(from: Vector3, forward: Vector3) -> void:
	_rings.visible = false
	heard = {}
	_hide_run()
	_ghost.visible = false
	sim.power.refresh()
	if wire_from != "" and not sim.power.is_node(wire_from):
		drop_wire()  # it was taken down
	var was := [wire_to, aim_cell]
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * WIRE_AIM, Layers.WORLD | Layers.BUILT | Layers.TRAP, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	wire_to = _powered_at(from, forward, hit)
	var end := from + forward * 3.0 - Vector3(0, 0.4, 0)
	aim_reason = ""
	if wire_to != "":
		var piece_to: Dictionary = sim.build.pieces[wire_to]
		aim_valid = true
		aim_cell = piece_to["cell"]
		aim_side = piece_to["side"]
		aim_remove_key = wire_to if not sim.power.wires_on(wire_to).is_empty() else ""
		end = WireView.ends(sim, wire_to, sim.power.wires_on(wire_to).size())[0]
		if wire_from == "":
			aim_reason = sim.power.full_why(wire_to)
		elif wire_from != wire_to and not sim.power.wired(wire_from, wire_to):
			aim_reason = sim.power.wire_why(wire_from, wire_to)
			if aim_reason == "":
				aim_reason = sim.wire_short(sim.power.metres(wire_from, wire_to), _stock_at())
		_show_box(piece_to)
	elif wire_from != "" and not hit.is_empty() and from.distance_to(hit["position"]) <= REACH:
		end = _aim_post(hit)
	if was != [wire_to, aim_cell]:
		last_message = ""
	if wire_from == "":
		_line.visible = false
		return
	var start: Vector3 = WireView.ends(sim, wire_from, sim.power.wires_on(wire_from).size())[0]
	_line.mesh = WireView.span(start, end)
	var far := Vector2(start.x - end.x, start.z - end.z).length()
	var bad := aim_reason != "" or (not aim_valid and far > _line_reach())
	_line_mat.albedo_color = Color(1.0, 0.25, 0.2) if bad else (Color(0.3, 1.0, 0.4) if aim_valid else Color(1.0, 0.82, 0.2))
	_line.visible = true


## The ghost of the pole or tower a click would stand where `hit` is; returns the top of it.
func _aim_post(hit: Dictionary) -> Vector3:
	var point: Vector3 = hit["position"]
	if (hit["normal"] as Vector3).y < 0.7:
		point += hit["normal"] * 0.05
	aim_valid = true
	aim_cell = BuildGrid.on_level(BuildGrid.world_to_cell(point), _hit_level(hit["collider"], point, hit["normal"]))
	var start := sim.build.piece_center(wire_from)
	var spot := sim.build.center_for(wire_post, aim_cell, 0)
	aim_side = _facing_side(spot - start)  # its arms square to the line
	var far := Vector2(spot.x - start.x, spot.z - start.z).length()
	var need: Dictionary = sim.power.wire_cost(sim.power.wire_lots(far))
	for item: String in sim.data.buildables[wire_post]["cost"]:
		need[item] = int(need.get(item, 0)) + int(sim.data.buildables[wire_post]["cost"][item])
	aim_reason = sim.power.full_why(wire_from)  # the other player may have filled it since
	if aim_reason == "":
		aim_reason = sim.power.too_far(far, _line_reach())
	if aim_reason == "":
		aim_reason = sim.build.can_place(wire_post, aim_cell, aim_side, _stock())
	if aim_reason == "" and placement_blocked(wire_post, aim_cell, aim_side):
		aim_reason = "Something's in the way"
	if aim_reason in ["", "Not enough materials"] and not _stock().has_all(need):
		aim_reason = "Not enough: this takes " + _cost_text(need)
	_show_ghost(wire_post)
	return spot + Vector3(0, sim.data.buildables[wire_post]["size"].y / 2.0, 0)


## How long the line in your hand may be: to the kind of pole you'd stand next.
func _line_reach() -> float:
	return sim.power.wire_reach(sim.build.pieces[wire_from]["id"], wire_post)


## A see-through box round a powered piece you look at with the power line.
func _show_box(piece_at: Dictionary) -> void:
	var size: Vector3 = sim.data.buildables[piece_at["id"]]["size"] + Vector3.ONE * 0.12
	var box := BoxMesh.new()
	box.size = size.max(Vector3(0.45, 0, 0.45))
	_ghost.mesh = box
	_ghost.global_position = sim.build.center_for(piece_at["id"], piece_at["cell"], piece_at["side"])
	_ghost.rotation_degrees = Vector3(0, sim.build.yaw_for(piece_at["id"], piece_at["cell"], piece_at["side"]), 0)
	_ghost_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.3) if aim_reason == "" else Color(1.0, 0.25, 0.2, 0.3)
	_ghost_nose.visible = false
	_ghost_ports.visible = false
	_ghost.visible = true


## The powered piece the look ray meets, or the one it passes nearest to ("" = none near it).
func _powered_at(from: Vector3, forward: Vector3, hit: Dictionary) -> String:
	var wall := WIRE_AIM
	if not hit.is_empty():
		wall = from.distance_to(hit["position"]) + 0.6
		var key := str(hit["collider"].get_meta("piece_key", "")) if hit["collider"] != null else ""
		if sim.power.is_node(key):
			return key
	var flat := Vector2(forward.x, forward.z)
	var best := ""
	var least := INF
	for net: Dictionary in sim.power.networks:
		for key: String in net["keys"]:
			var at := sim.build.piece_center(key)
			var t := Vector2(at.x - from.x, at.z - from.z).dot(flat) / maxf(flat.length_squared(), 1e-4)
			if t <= 0.0 or t > wall:
				continue
			var size: Vector3 = sim.data.buildables[sim.build.pieces[key]["id"]]["size"]
			var p := from + forward * t
			var off := Vector2(p.x - at.x, p.z - at.z).length()
			if off < 0.35 + minf(size.x, size.z) * 0.5 and absf(p.y - at.y) < size.y / 2.0 + 0.4 and off < least:
				least = off
				best = key
	return best


## The build line for the power line: what a click does now.
func wire_text() -> String:
	var post := String(sim.data.buildables[wire_post]["name"]).to_lower()
	var on := "" if wire_to == "" else String(sim.data.buildables[sim.build.pieces[wire_to]["id"]]["name"]).to_lower()
	if wire_from == "":
		return "Click what it starts at: a generator, a machine, a pole" if wire_to == "" \
				else "The %s: %d of %d wires  ·  click to start a line" % [on, sim.power.wires_on(wire_to).size(), sim.power.holds(wire_to)]
	var start := String(sim.data.buildables[sim.build.pieces[wire_from]["id"]]["name"]).to_lower()
	if wire_to == wire_from:
		return "Click again to put the line down"
	if wire_to != "":
		if sim.power.wired(wire_from, wire_to):
			return "They're joined: click to take the line off"
		return "%s  →  %s  ·  %d m" % [start.capitalize(), on, ceili(sim.power.metres(wire_from, wire_to))]
	var me := camera.global_position
	var at := sim.build.piece_center(wire_from)
	return "From the %s: %d of %d m\nClick what it goes to, or the ground for a %s" % [start,
			ceili(Vector2(me.x - at.x, me.z - at.z).length()), int(_line_reach()), post]


## Which floor what the ray hit is on: a built piece's own, or the one under it for a ceiling seen from below.
func _hit_level(collider: Object, point: Vector3, normal: Vector3) -> int:
	if collider != null and collider.has_meta("piece_key") and sim.build.pieces.has(collider.get_meta("piece_key")):
		var level := BuildGrid.level_of(sim.build.pieces[collider.get_meta("piece_key")]["cell"])
		return maxi(0, level - 1) if normal.y < -0.7 else level
	return BuildGrid.level_at(point.y)


## The floor you're standing on, from your eyes.
func _my_level() -> int:
	return clampi(floori((camera.global_position.y - 0.7) / BuildGrid.STOREY), 0, BuildGrid.MAX_LEVEL)


## Upper floors: the square a foundation goes on when you look up (the ceiling over you) or, upstairs, down (the floor
## you're on), or null to aim at the ground as always. Where you look snaps to the nearest square round it that would
## hold, over a floor sooner than out in the open. With none, over a room, it's the square itself, to say why not.
func _floor_aim(from: Vector3, forward: Vector3, hit: Dictionary) -> Variant:
	var level := _my_level()
	var plane := level * BuildGrid.STOREY + sim.build.foundation_top()
	if forward.y > 0.05:
		level += 1
		plane += BuildGrid.STOREY - BuildGrid.SLAB
	elif level == 0 or forward.y > -0.01:
		return null
	if level > BuildGrid.MAX_LEVEL:
		return null
	var seen := from.distance_to(hit["position"]) if not hit.is_empty() else REACH
	var t := (plane - from.y) / forward.y
	var at := from + forward * t
	if t > seen + 0.3:
		if hit.is_empty() or forward.y < 0.0 or not hit["collider"].has_meta("piece_key"):
			return null
		at = hit["position"] + hit["normal"] * 0.3  # a wall, looking up: the ceiling that goes on it, on your side
	var here := BuildGrid.on_level(BuildGrid.world_to_cell(at), level)
	var stock := _stock()
	var best: Variant = null
	var best_d := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := here + Vector2i(dx, dz)
			if sim.build.has_floor(c):
				continue
			var mid := BuildGrid.cell_mid(c)
			var d := Vector2(mid.x - at.x, mid.z - at.z).length() - (1.0 if sim.build.has_floor(c - BuildGrid.UPSTAIRS) else 0.0)
			if d < best_d and sim.build.can_place("foundation", c, 0, stock) in ["", "Not enough materials"]:
				best_d = d
				best = c
	if best == null and (sim.build.has_floor(here) or sim.build.has_floor(here - BuildGrid.UPSTAIRS)):
		return here
	return best


## P6 (playtest: a door taken out of a house wouldn't go back): a wall, door or window goes on the far edge of
## the cell you aim at, so looking through an empty doorway aimed past it, at a wall inside ("Already built").
## Looking through a gap in a wall line (walls on both sides of it, low enough to walk through) with one of
## those picked aims at the gap instead. Returns [cell, side], or [] to keep the usual aim.
func gap_on_ray(id: String, from: Vector3, to: Vector3, level: int = 0) -> Array:
	if not sim.build.is_edge(id) or sim.build.kind_of(id) in BuildGrid.GROUND_EDGES:
		return []
	var top: float = (sim.data.buildables[id]["size"] as Vector3).y
	var steps := ceili(from.distance_to(to) / 0.1)
	var floor_y := level * BuildGrid.STOREY
	var last := BuildGrid.on_level(BuildGrid.world_to_cell(from), level)
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		var c := BuildGrid.on_level(BuildGrid.world_to_cell(p), level)
		if c == last:
			continue
		var d := c - last
		if absi(d.x) + absi(d.y) == 1 and p.y > floor_y and p.y < floor_y + top:
			var side: int = BuildGrid.Side.EAST if d.x > 0 else BuildGrid.Side.WEST if d.x < 0 					else BuildGrid.Side.SOUTH if d.y > 0 else BuildGrid.Side.NORTH
			if is_wall_gap(last, side):
				return [last, side]
		last = c
	return []


## An empty edge with a wall, door or window on both sides of it along the same line.
func is_wall_gap(cell: Vector2i, side: int) -> bool:
	var edge := BuildGrid.canonical_edge(cell, side)
	if sim.build.pieces.has(BuildGrid.key_for_wall_edge(edge[0], edge[1])):
		return false
	var along := Vector2i(0, 1) if edge[1] == BuildGrid.Side.WEST else Vector2i(1, 0)
	for n: Vector2i in [edge[0] - along, edge[0] + along]:
		var key := BuildGrid.key_for_wall_edge(n, edge[1])
		if not sim.build.pieces.has(key) or not sim.build.kind_of(sim.build.pieces[key]["id"]) in ["wall", "door", "window"]:
			return false
	return true


## True if a town building, car, the player, a zombie or anything else on the WORLD layer overlaps the piece.
func placement_blocked(id: String, cell: Vector2i, side: int) -> bool:
	var size := sim.build.size_of(id, cell)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = BuildView.shape_for(sim.data.buildables[id], (size - CLEARANCE * 2.0).max(Vector3.ONE * 0.01))
	params.collision_mask = Layers.WORLD | Layers.ZOMBIE
	if BuildGrid.level_of(cell) > 0:
		params.collision_mask |= Layers.CEILING  # a house's roof
	params.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(sim.build.yaw_for(id, cell, side))),
			sim.build.center_for(id, cell, side))
	return not get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func _show_ghost(id: String) -> void:
	var size := sim.build.size_of(id, aim_cell)
	_ghost.mesh = _ghost_mesh(id, size + Vector3.ONE * 0.02)
	_ghost.global_position = sim.build.center_for(id, aim_cell, aim_side)
	_ghost.rotation_degrees = Vector3(0, sim.build.yaw_for(id, aim_cell, aim_side), 0)
	_ghost_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.4) if aim_reason == "" else Color(1.0, 0.25, 0.2, 0.4)
	_ghost_nose.visible = sim.build.is_object(id)
	_ghost_nose.position = Vector3(0, size.y / 2.0, -size.z / 2.0)
	_show_ghost_ports(id, size)
	_ghost.visible = true
	_show_heard(id)


## P4: the way a piece goes on `cell`: a belt you haven't turned yourself (R) snaps to join what's next to it
## (Factory.snap_belt_facing) and sets `snapped`; anything else keeps `side`.
func snap_side(id: String, cell: Vector2i, side: int) -> int:
	snapped = false
	if not id in ["belt", "belt_lift", "belt_slope", "rail", "rail_station"] or _manual_turn:
		return side
	var snap := sim.rails.snap_facing(cell) if id in Railway.TRACK else sim.factory.snap_belt_facing(cell, id)
	if snap < 0:
		return side
	snapped = true
	return snap


## P4: a machine's ghost shows its IN arrow at the back and its OUT arrow at the front (ghost space: front is -Z).
func _show_ghost_ports(id: String, size: Vector3) -> void:
	var machine := sim.build.kind_of(id) == "machine"
	_ghost_ports.visible = machine
	if not machine:
		return
	if _ghost_ports.get_child_count() == 0:
		var g := BuildGrid.GRID
		_ghost_ports.add_child(PortView.arrow(Vector3(0, 0, g / 2.0 + 0.15), Vector3(0, 0, -1), BuildView.INPUT_COLOR, "IN"))
		_ghost_ports.add_child(PortView.arrow(Vector3(0, 0, -g / 2.0 - 0.15), Vector3(0, 0, -1), BuildView.OUTPUT_COLOR, "OUT"))
	_ghost_ports.position = Vector3(0, -size.y / 2.0 + 0.04, 0)


## P4: the build line for a belt or a machine: what this belt will feed, or which way a machine takes and gives.
func port_text() -> String:
	var id := piece()
	if id == "belt" and aim_valid:
		var link := sim.belt_target(aim_cell, aim_side)
		var mark := "✓ " if link["ok"] else ("X " if link["bad"] else "")
		return "This belt %s%s%s" % [mark, sim.belt_link_words(link), "  (snapped; R turns it yourself)" if snapped else ""]
	if id in Railway.TRACK and aim_valid:
		return rail_text(id)
	if id == "foundation":
		return "R: size (%d m)  ·  look up at a wall's top: ceiling" % (slab * 2)
	if id == "ramp":
		return "Rises away from you, one floor up  ·  R turns it"
	if id == "belt_slope":
		return "Rises away from you, one floor up  ·  carries up or down, from whichever end you feed  ·  R turns it"
	if id == "belt_lift":
		return "In at the bottom, out at the top, or the other way round  ·  R turns it"
	if sim.build.kind_of(id) == "machine":
		return "Takes items IN at the back (blue arrow), puts them OUT at the front (orange arrow). R turns it."
	return ""


## The build line for track and stations: does it join the line? (Worked out once for each square and way round.)
func rail_text(id: String) -> String:
	var at := [id, aim_cell, aim_side, sim.build.changes]
	if at != _rail_asked:
		_rail_asked = at
		_rail_joins = sim.rails.would_join(id, aim_cell, aim_side)
	var turn := "  (snapped; R turns it yourself)" if snapped else "  ·  R turns it"
	if id == "rail":
		return ["Drag to lay a row; corners bend by themselves", "✓ Joins the track", "✓ Joins the track at both ends"][_rail_joins] + turn
	return ("✓ On the track" if _rail_joins > 0 else "Join it to another station with track") + "  ·  put a storage crate beside it" + turn


## F5: works out how far zombies would hear piece `id` where the ghost stands and draws the rings: one line round
## for the night and one for the day, each point as far out as the walls that way let the sound go.
func _show_heard(id: String) -> void:
	if float(sim.data.buildables[id]["loudness"]) <= 0.0:
		heard = {}
		_rings.visible = false
		return
	var center := sim.build.center_for(id, aim_cell, aim_side)
	heard = sim.heard_preview(center, sim.loudness_of(id))
	if is_same(heard, _rings_shown):
		return
	_rings_shown = heard
	var y := center.y - float(sim.data.buildables[id]["size"].y) / 2.0 + 0.08
	_rings_mesh.clear_surfaces()
	_rings_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ring: Array in [[heard["night"], NIGHT_RING], [heard["day"], DAY_RING]]:
		var radii: PackedFloat32Array = ring[0]
		var n := radii.size()
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var r0 := maxf(radii[i], 0.5)
			var r1 := maxf(radii[(i + 1) % n], 0.5)
			_rings_mesh.surface_set_color(ring[1])
			_rings_mesh.surface_add_vertex(Vector3(center.x + cos(a0) * r0, y, center.z + sin(a0) * r0))
			_rings_mesh.surface_set_color(ring[1])
			_rings_mesh.surface_add_vertex(Vector3(center.x + cos(a1) * r1, y, center.z + sin(a1) * r1))
	_rings_mesh.surface_end()


## The cell edge straight ahead of where the player looks (north is -Z).
static func _facing_side(forward: Vector3) -> int:
	if absf(forward.x) > absf(forward.z):
		return BuildGrid.Side.EAST if forward.x > 0.0 else BuildGrid.Side.WEST
	return BuildGrid.Side.SOUTH if forward.z > 0.0 else BuildGrid.Side.NORTH


## Two lines for the HUD.
func status_text() -> String:
	if not active:
		return "B: build menu"
	var info: Dictionary = sim.data.buildables[piece()]
	var lines := PackedStringArray()
	var cost: Dictionary = info["cost"].duplicate()
	if piece() == "foundation":
		for item: String in cost:
			cost[item] *= slab * slab
	if piece() == "power_line":
		lines.append("BUILD  %s  (%s every %d m)" % [info["name"], _cost_text(cost), int(info["per"])])
		lines.append(wire_text())
		if last_message != "" or aim_reason != "":
			lines.append(last_message if last_message != "" else aim_reason)
		return "\n".join(lines)
	lines.append("BUILD  %s  (%s)" % [info["name"], _cost_text(cost)])
	var hint := "1-0 hotbar · wheel: next piece · B menu · R rotate · LMB build (drag: a row) · hold RMB: take down · Esc stop · uses crates within %dm" % int(sim.data.survival["storage_range"])
	if aim_remove_key != "":
		hint += "   [hold RMB to take down this %s]" % sim.data.buildables[sim.build.pieces[aim_remove_key]["id"]]["name"]
	lines.append(hint)
	var ports := port_text()  # P4
	if ports != "":
		lines.append(ports)
	if not heard.is_empty():  # F5
		lines.append("Loudness %d: %s (blue ring: night, orange: day)" % [roundi(float(heard["loudness"])),
				Interactor.heard_words(SimWorld.heard_far(heard["night"]), SimWorld.heard_far(heard["day"]))])
	var msg := last_message if last_message != "" else aim_reason
	if msg == "Not enough materials" and aim_valid:  # P5: say what's missing and where it comes from
		msg = "Not enough: " + sim.missing_words(piece(), _stock())
	if msg != "":
		lines.append(msg)
	return "\n".join(lines)


## Your pockets and carried weight; in build mode, what nearby crates add.
func materials_text() -> String:
	var parts := PackedStringArray()
	var stock: Inventory = _stock() if active else sim.inventory
	for item: String in stock.items():
		parts.append("%s %d" % [sim.data.item_name(item), stock.count(item)])
	var kg := "%.1f / %d kg" % [sim.carried_kg(), roundi(sim.carry_limit())]
	var label := "Pockets + nearby crates: " if active else ""
	return label + ("  ·  ".join(parts) if not parts.is_empty() else "Nothing carried") + "\n" + kg


func _stock() -> Stock:
	return sim.stock_at(_stock_at())


## Whose crates pay: those near the spot you aim at.
func _stock_at() -> Vector3:
	if piece() == "power_line":
		return camera.global_position
	return sim.build.center_for(piece(), aim_cell, aim_side) if aim_valid else camera.global_position


func _cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		parts.append("%d %s" % [cost[item], sim.data.item_name(item)])
	return ", ".join(parts)


## P12: the ring round the HUD's centre dot that fills while right-click is held on a piece (main.gd `_hold_ring`).
class HoldRing extends Control:
	var progress := 0.0

	func set_progress(p: float) -> void:
		if not is_equal_approx(p, progress):
			progress = p
			queue_redraw()
		visible = p > 0.0

	func _draw() -> void:
		if progress <= 0.0:
			return
		var r := 14.0 * maxf(1.0, get_viewport_rect().size.y / 900.0)  # bigger on a bigger screen, like the build menu
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(0, 0, 0, 0.45), 5.0)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(1, 1, 1, 0.3), 3.0)
		draw_arc(Vector2.ZERO, r, -PI / 2.0, -PI / 2.0 + TAU * progress, 48, Color(1.0, 0.62, 0.4, 0.95), 3.5)
