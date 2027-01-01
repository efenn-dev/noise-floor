class_name HomewardGate
extends Node3D
## Sheet steel, ceramic paint and a four-digit receipt printer. The cabinets
## are solids in the nav bake. The middle stays open for a car or a crowd.

const IVORY := Color("eadab4")
const TRIM := Color("b2ac92")
const DARK := Color("24373a")
const RUBBER := Color("162628")
const ORANGE := Color("eb5721")
const YELLOW := Color("ffbd41")
const METAL := Color("627170")
const MINT := Color("93ffce")
const PAPER := Color("fff2ca")
const LEFT := -2.48
const RIGHT := 2.48

var ticket: Label3D
var _counter: Label3D
var _lamp: StandardMaterial3D
var _radio: Homeward
var _paper: Node3D
var _last := -1
var _feed := 0.0


## The matching charging cradle lives on the supply crate. The player
## already carries the receiver, so removing the crate can never lock it away.
static func starter_kit(body: Node3D) -> void:
	var kit := StreetDetail.frontage(body, "WaylineCradle", Vector3(0, .55, 0), -PI / 2 - body.rotation.y)
	var m := TownMesh.new()
	m.box(Vector3.ZERO, Vector3(.67, .13, .41), RUBBER)
	m.box(Vector3(0, .035, 0), Vector3(.61, .13, .42), IVORY)
	m.box(Vector3(0, .10, 0), Vector3(.45, .032, .28), DARK)
	m.box(Vector3(0, .13, -.096), Vector3(.39, .064, .043), METAL)
	for i in 5:
		m.box(Vector3(-.06 + .03 * i, .123, 0), Vector3(.018, .022, .06), YELLOW)
	m.box(Vector3(0, -.261, .53), Vector3(1.02, .374, .042), DARK)
	m.mark(Vector3(0, -.261, .554), .988, .336, IVORY)
	_stripes(m, Vector3(-.365, -.212, .56), .106)
	m.mark(Vector3(0, -.363, .556), .985, .128, ORANGE)
	StreetDetail.lettering(kit, "WAYLINE  88", Vector3(.096, -.204, .561), .104, DARK, 14)
	StreetDetail.lettering(kit, "[ J ]   FIELD LOCATOR", Vector3(0, -.361, .562), .071, PAPER, 14)
	m.finish(kit, "ChargingDock", TownMesh.paint(.6, .14), 32)


func setup(radio: Homeward) -> void:
	name = "Gate04"
	_radio = radio
	position = Homeward.GATE
	rotation.y = -PI / 2
	var steel := TownMesh.new()
	var paint := TownMesh.new()
	var bulbs := TownMesh.new()
	for x: float in [LEFT, RIGHT]:
		_column(steel, paint, bulbs, x)
		_solid(Vector3(x, 1.46, .04), Vector3(.91, 2.92, .84))
		_horn(steel, x)
	_solid(Vector3(0, 3.62, 0), Vector3(5.86, 1.12, .58))
	steel.box(Vector3(0, 3.61, 0), Vector3(5.93, 1.16, .55), DARK)
	steel.box(Vector3(0, 4.22, 0), Vector3(6.05, .08, .77), METAL)
	steel.box(Vector3(0, 3.00, 0), Vector3(5.99, .08, .69), ORANGE)
	for x: float in [-1.84, 1.84]:
		steel.rod(Vector3(signf(x) * 2.46, 2.16, 0), Vector3(x, 3.15, 0), .13, METAL)
	for i in 2:
		var face := StreetDetail.frontage(self, "Enamel", Vector3.ZERO, PI * i)
		var enamel := TownMesh.new()
		enamel.mark(Vector3(-.59, 3.61, .28), 4.56, .98, IVORY)
		enamel.mark(Vector3(2.31, 3.61, .282), 1.1, .98, ORANGE)
		_stripes(enamel, Vector3(-2.37, 3.73, .29), .42)
		StreetDetail.lettering(face, "HOMEWARD", Vector3(-.17, 3.755, .293), .525, DARK, 74)
		StreetDetail.lettering(face, "E A S T   Y A R D     /     E V A C U A T I O N", Vector3(-.58, 3.308, .293), .155, DARK, 40)
		StreetDetail.lettering(face, "04", Vector3(2.31, 3.60, .293), .676, PAPER, 66)
		for x: float in [-2.81, 1.62, 1.85, 2.78]:
			for y: float in [3.18, 4.04]:
				enamel.mark(Vector3(x, y, .296), .038, .038, METAL)
		enamel.finish(face, "Badge", TownMesh.paint(.47, .12), 92)
	# Direction chevrons in the receiving lane match the handheld's amber pointer.
	paint.box(Vector3(0, .008, 0), Vector3(5.98, .026, 5.6), Color("59615b"))
	for side: float in [-1.0, 1.0]:
		paint.box(Vector3(side * 1.91, .024, 0), Vector3(.094, .005, 5.38), YELLOW)
		for k in 12:
			paint.box(Vector3(side * 2.44, .025, -2.4 + k * .44), Vector3(.86, .006, .19),
					YELLOW, Basis(Vector3.UP, side * .35))
		for z: float in [-1.7, -.9, .9, 1.7]:
			paint.box(Vector3(side * .40, .026, z), Vector3(.96, .006, .15),
					IVORY, Basis(Vector3.UP, -side * signf(z) * .52))
		paint.box(Vector3(0, .024, side * Homeward.PAD), Vector3(3.87, .005, .115), YELLOW)
	# Work lamps, flashing amber call indicators and an insulated antenna.
	steel.pipe(Vector3(1.86, 4.25, -.2), .04, 1.47, DARK, .36)
	steel.pipe(Vector3(1.86, 4.25, -.2), .1, .22, ORANGE)
	bulbs.box(Vector3(0, 2.94, 0), Vector3(2.1, .05, .19), PAPER)
	_printer(steel, paint)
	steel.finish(self, "PostsAndSpeakers", TownMesh.paint(.48, .36), 100)
	paint.finish(self, "PorcelainAndPaint", TownMesh.paint(.71, .08), 90)
	_lamp = TownMesh.paint(.42)
	_lamp.emission_enabled = true
	_lamp.emission = Color("ffae40")
	bulbs.finish(self, "Beacon", _lamp, 85)
	_process(0)


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.set_meta("shot_surface", "Steel")
	body.position = at
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	add_child(body)


static func _stripes(batch: TownMesh, at: Vector3, height: float) -> void:
	for i in 3:
		batch.mark(at + Vector3.RIGHT * (i - 1) * height * .46, height * .31, height * 1.1, ORANGE, -.38)


func _column(m: TownMesh, paint: TownMesh, bulbs: TownMesh, x: float) -> void:
	m.box(Vector3(x, 1.5, 0), Vector3(.43, 3, .49), METAL)
	m.box(Vector3(x, .14, .04), Vector3(1, .28, .96), DARK)
	m.box(Vector3(x, .32, .04), Vector3(.94, .105, .87), YELLOW)
	paint.box(Vector3(x, 1.23, .04), Vector3(.88, 1.73, .8), IVORY)
	paint.box(Vector3(x, 2.12, .04), Vector3(.92, .09, .86), DARK)
	paint.box(Vector3(x, 1.27, .45), Vector3(.77, 1.45, .04), TRIM)
	paint.box(Vector3(x, 1.27, .47), Vector3(.74, 1.42, .03), IVORY)
	for k in 5:
		m.mark(Vector3(x, .647 + .049 * k, .492), .53, .023, DARK)
	for off: float in [-.31, .31]:
		for y: float in [.61, 1.93]:
			m.mark(Vector3(x + off, y, .498), .033, .033, DARK)
	m.pipe(Vector3(x, 2.9, 0), .21, 1.48, DARK)
	m.pipe(Vector3(x, 4.27, 0), .26, .17, RUBBER)
	bulbs.pipe(Vector3(x, 4.44, 0), .17, .24, YELLOW, .93)
	m.pipe(Vector3(x, 4.68, 0), .165, .045, DARK)
	bulbs.box(Vector3(x - .447 * signf(x), 1.48, .03), Vector3(.028, .62, .14), YELLOW)
	if x == LEFT:
		m.mark(Vector3(x, 1.445, .5), .67, .81, DARK)
		_stripes(paint, Vector3(x, 1.665, .507), .16)
		StreetDetail.lettering(self, "EVERYONE\nWALKS\nHOME", Vector3(x, 1.321, .509), .102, PAPER, 19)
		StreetDetail.lettering(self, "STANDBY  /  24 V", Vector3(x, .972, .5), .06, DARK, 13)


func _horn(m: TownMesh, x: float) -> void:
	var base := Vector3(x, 2.59, .25)
	m.box(base, Vector3(.32, .32, .33), RUBBER)
	var rim := base + Vector3.BACK * .50
	for i in 20:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 20)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / 20)
		m.face(base + a * .11, base + b * .11, rim + b * .365, rim + a * .365, TRIM)
		m.face(rim + a * .33, rim + b * .33, base + b * .095, base + a * .095, DARK)
	m.ring(rim, .37, .055, IVORY)
	m.box(base + Vector3.BACK * .2, Vector3(.09, .09, .29), METAL)


func _printer(m: TownMesh, paint: TownMesh) -> void:
	m.box(Vector3(RIGHT, 1.66, .50), Vector3(.66, .44, .10), DARK)
	paint.mark(Vector3(RIGHT, 1.65, .556), .585, .33, Color("0b302a"))
	_counter = StreetDetail.lettering(self, "", Vector3(RIGHT, 1.65, .568), .224, MINT, 22)
	_counter.shaded = false
	m.box(Vector3(RIGHT, 1.37, .52), Vector3(.611, .095, .10), DARK)
	_paper = StreetDetail.frontage(self, "Ticket", Vector3(RIGHT, 1.35, .591), 0)
	var slip := TownMesh.new()
	slip.mark(Vector3(0, -.206, 0), .536, .412, PAPER)
	for x: float in [-.242, .242]:
		for i in 9:
			slip.mark(Vector3(x, -.02 - .045 * i, .001), .012, .016, METAL)
	slip.finish(_paper, "Roll", TownMesh.paint(.91), 16)
	ticket = StreetDetail.lettering(_paper, "", Vector3(0, -.204, .004), .052, DARK, 16)


func _process(delta: float) -> void:
	if _radio == null:
		return
	if _last != _radio.total:
		_feed = .04 if _last >= 0 else 1.0
		_last = _radio.total
		_counter.text = "%02d" % _last
		_paper.visible = _last > 0
		ticket.text = "OCT 89    /    04\n- - - - - - - - - -\n%02d RECEIVED\nRESCUE OK" % _last
	_feed = move_toward(_feed, 1.0, delta * 2.5)
	_paper.scale.y = _feed
	_lamp.emission_energy_multiplier = 4.5 if _radio.pa_left > 8 and fmod(_radio.pa_left, .6) > .27 else .55
