class_name RailView
extends Node3D
## Draws the railway (Railway in the sim): turns and bends each square of track to its ends, shows each station's sign
## (blue, arrow down into the cart: loads; orange, arrow up: unloads) and lamp (green: working, amber: waiting for
## something you can put right, red: no track to another station), and runs the carts.
## The sim moves a cart 20 times a second (a joiner hears of it 10 times), so between those it runs on at its speed here
## and is drawn gently back to where the sim says.

const CART := "res://assets/models/rail_cart.glb"
const CART_LIFT := 0.22 + 0.65  # the model's middle over the track's bed: its lowest iron, and half its height (kit.py)
const WHEEL_R := 0.15
const FAR_OFF := 3.0  # metres: further out than this it jumps (a load, a new line)
const LOOK_EVERY := 0.25  # seconds between looks at the lamps
const LAMPS := {"ok": Color(0.25, 1.0, 0.35), "stuck": Color(1.0, 0.65, 0.1), "alone": Color(1.0, 0.18, 0.12),
		"broken": Color(1.0, 0.18, 0.12)}

var sim: SimWorld
var view: BuildView
var carts: Dictionary = {}  # cart key -> {node: Node3D, d: metres along its way as drawn, load: Node3D, wheels: Array}
var _shaped := -1
var _look := 0.0


func _init(p_sim: SimWorld, p_view: BuildView) -> void:
	sim = p_sim
	view = p_view


func _process(delta: float) -> void:
	if _shaped != sim.build.changes:
		_shaped = sim.build.changes
		shape_track()
		_look = 0.0
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		show_stations()
	run_carts(delta)


## Turns and bends every square to the two sides it opens to.
func shape_track() -> void:
	for key: String in sim.build._by_kind.get("rail", {}):
		var p: Dictionary = sim.build.pieces[key]
		var open := sim.rails.ends(p["cell"])
		var straight: bool = open[0] == (open[1] + 2) % 4
		var turned: int = open[0] if straight or (open[0] + 3) % 4 == open[1] else open[1]
		view.bend_track(key, not straight, posmod(int(p["side"]) - turned, 4))


func show_stations() -> void:
	for key: String in sim.rails.stations:
		var body := view.body_for(key)
		if body == null:
			continue
		var loads: bool = sim.rails.stations[key]["load"]
		(body.get_node("Model/Sign_Load") as Node3D).visible = loads
		(body.get_node("Model/Sign_Unload") as Node3D).visible = not loads
		var glow := (body.get_node("Lamp") as MeshInstance3D).material_override as StandardMaterial3D
		var color: Color = LAMPS[sim.rails.state(key)]
		glow.albedo_color = color
		glow.emission_enabled = true
		glow.emission = color
		glow.emission_energy_multiplier = 1.0


func run_carts(delta: float) -> void:
	for key: String in carts.keys():
		if not sim.rails.carts.has(key):
			carts[key]["node"].queue_free()
			carts.erase(key)
	for key: String in sim.rails.carts:
		var c: Dictionary = sim.rails.carts[key]
		if not carts.has(key):
			carts[key] = _make(c["d"])
		var it: Dictionary = carts[key]
		var was: float = it["d"]
		var on := was + float(c["v"]) * delta
		it["d"] = c["d"] if absf(c["d"] - on) > FAR_OFF else lerpf(on, c["d"], clampf(delta * 8.0, 0.0, 1.0))
		var at := sim.rails.cart_at(key, it["d"])
		var node: Node3D = it["node"]
		node.position = at["pos"] + Vector3(0, CART_LIFT, 0)
		node.rotation.y = at["yaw"]
		(it["load"] as Node3D).visible = not (c["cargo"] as Dictionary).is_empty()
		for w: Node3D in it["wheels"]:
			w.rotate_x(-(it["d"] - was) / WHEEL_R)


func _make(d: float) -> Dictionary:
	var node := make_cart()
	add_child(node)
	return {"node": node, "d": d, "load": node.get_node("Load"),
			"wheels": node.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Wheel"))}


## One cart, its front toward -Z.
static func make_cart() -> Node3D:
	var node := (load(CART) as PackedScene).instantiate() as Node3D
	node.name = "RailCart"
	MachineLook.dress(node)
	return node
