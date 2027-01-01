class_name SurvivorBody
extends Node3D
## Co-op: a living player's body (PeerView draws the others with it): one of two survivors, a grown-up in a green
## jacket and a kid in a red hoodie and blue cap, built by tools/art/survivor_mpfb.py on the zombies' bones with
## living motion. It idles, walks, jogs, sprints and sneaks by how fast it really moves, and flinches when hit.
## A look only: every body is the same size to the rules.

const MODELS := {"big": "res://assets/models/survivor_big.glb", "small": "res://assets/models/survivor_small.glb"}
const PORTRAITS := {"big": "res://assets/icons/survivor_big.png", "small": "res://assets/icons/survivor_small.png"}
const HEIGHTS := {"big": 1.8, "small": 1.32}
const LOOK_DATA := {
	"materials": {
		"Survivor Top": {"texture": "cloth_workshirt", "tile_m": 0.3},
		"Survivor Shirt": {"texture": "cloth_cotton", "tile_m": 0.28},
		"Survivor Trousers": {"texture": "denim", "tile_m": 0.3},
		"Survivor Shoes": {"texture": "leather_boot", "tile_m": 0.22},
		"Survivor Pack": {"texture": "cloth_workshirt", "tile_m": 0.22},
		"Survivor Cap": {"texture": "cloth_cotton", "tile_m": 0.2},
	},
	"untextured": ["Survivor Skin", "Survivor Hair", "Survivor Eye White", "Survivor Iris", "Survivor Trim"],
}
const LOOPED := ["Idle", "Walk", "Run", "Sprint", "CrouchIdle", "CrouchWalk", "Drive"]
## How fast the feet go in each clip at speed 1 (survivor_mpfb.py SPEEDS), and from which speed it's used.
const GAITS := [["Sprint", 6.0, 5.4], ["Run", 3.4, 2.3], ["Walk", 1.4, 0.25]]
const CROUCH_PACE := 1.0
const MAX_RATE := 1.7  # past this the legs whirr: a little sliding looks better
const BLEND := 0.18
## Co-op C: what the others see you do (PlayerSlot.act): [clip, how much faster, only standing still]. A shot is a
## flash at the muzzle instead.
const ACTS := {"swing": ["Swing", 2.4, false], "throw": ["Swing", 2.0, false], "use": ["Interact", 2.2, true]}
const FLASH := 0.06
## Which way the thumb's side of the right fist points: this far about the fingers from the bone's +Z to its +X. Measured
## on both survivors standing, walking and reaching (18-39 and 30-50 degrees): there a handle points ahead.
const THUMB := deg_to_rad(28.0)

var look := ""
var _anim: AnimationPlayer
var _hurt := 0.0  # seconds left of the flinch
var _acting := 0.0  # seconds left of a swing or of using something
var _hand: BoneAttachment3D
var _flash: OmniLight3D
var held := ""  # what's in its right hand (a weapon's base)


## The look slot `i` wears: its own choice, else the grown-up for the host and the kid for whoever joins.
static func look_for(i: int, chosen: String) -> String:
	return chosen if MODELS.has(chosen) else ("big" if i == 0 else "small")


## [clip, playback rate] for someone moving at `speed` m/s.
static func clip_for(speed: float, sneaking: bool) -> Array:
	if sneaking and speed > 0.25:
		return ["CrouchWalk", clampf(speed / CROUCH_PACE, 0.6, MAX_RATE)]
	for gait: Array in GAITS:
		if speed >= float(gait[2]):
			return [gait[0], clampf(speed / float(gait[1]), 0.6, MAX_RATE)]
	return ["Idle", 1.0]


func setup(p_look: String) -> void:
	look = p_look
	var model := (load(MODELS[look]) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = PI  # built facing +Z; the game looks along -Z
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if source != null and LOOK_DATA["materials"].has(source.resource_name):
				var m: Dictionary = LOOK_DATA["materials"][source.resource_name]
				mesh.set_surface_override_material(i,
						ZombieBody._material_for_look(source, String(m["texture"]), float(m["tile_m"]), source.albedo_color))
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in LOOPED:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play("Idle")
	var bones: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_hand = BoneAttachment3D.new()
	_hand.name = "Held"
	bones.add_child(_hand)
	_hand.bone_name = "Hand.R"


## Puts a weapon in its right hand (Melee.MODELS, Shooter.MODELS), or nothing. In the fist a handle runs to the
## thumb's side (THUMB) and points its striking side, or its muzzle, where the fingers go (+Y).
func hold(what: String) -> void:
	if what == held:
		return
	held = what
	for c: Node in _hand.get_children():
		_hand.remove_child(c)
		c.queue_free()
	_flash = null
	var path := str(Melee.MODELS.get(what, Shooter.MODELS.get(what, "")))
	if path == "" or not ResourceLoader.exists(path):
		return
	var node := (load(path) as PackedScene).instantiate() as Node3D
	var up := Vector3(sin(THUMB), 0, cos(THUMB))
	var across := up.cross(Vector3.DOWN)
	node.transform = Transform3D(Basis(across, up, Vector3.DOWN), Vector3(0, 0.08, 0) - across * 0.025)
	_hand.add_child(node)
	if Shooter.MODELS.has(what):
		Shooter.apply_textured_materials(node)
		_flash = OmniLight3D.new()
		_flash.light_color = Color(1.0, 0.8, 0.45)
		_flash.light_energy = 3.0
		_flash.omni_range = 7.0
		_flash.position = Vector3(0, 0.6, 0)
		_flash.visible = false
		_hand.add_child(_flash)
	else:
		Melee.apply_weapon_materials(node)


## It did something (ACTS), or fired.
func act(what: String, speed: float) -> void:
	if what == "shoot":
		if _flash != null:
			_flash.visible = true
			get_tree().create_timer(FLASH).timeout.connect(_flash.set_visible.bind(false))
		return
	if not ACTS.has(what) or (ACTS[what][2] and speed > 0.4):
		return
	_acting = _anim.get_animation(ACTS[what][0]).length / float(ACTS[what][1])
	_anim.speed_scale = float(ACTS[what][1])
	_anim.stop(true)
	_anim.play(ACTS[what][0], 0.08)


## Each frame: how fast it moves and whether it sneaks.
func move(delta: float, speed: float, sneaking: bool) -> void:
	_hurt = maxf(0.0, _hurt - delta)
	_acting = maxf(0.0, _acting - delta)
	if _hurt > 0.0 or _acting > 0.0:
		return
	var want := clip_for(speed, sneaking)
	if _anim.current_animation != want[0]:
		_anim.play(want[0], BLEND)
	_anim.speed_scale = want[1]


func flinch() -> void:
	_hurt = _anim.get_animation("HitReact").length
	_anim.speed_scale = 1.0
	_anim.stop(true)
	_anim.play("HitReact", 0.05)


func playing() -> String:
	return _anim.current_animation
