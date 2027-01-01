extends RefCounted
## One clock for the lever, glove, rifle and sounds. The shot still belongs to
## Gunplay. The held mesh has its own slide, the pickup stays closed.
const LIFT := deg_to_rad(61.0)
const STROKE := 0.074
const OPEN_SOUND := 0.325
const CLOSE_SOUND := 0.715
const WORK_POSITION := Vector3(0.016, -0.155, -0.59)
const WORK_ROTATION := Vector3(-0.075, -0.245, 0.31)
# Centre of the space between the skinned index finger and thumb in BoltGrip.
const CONTACT := Vector3(-0.0117, 0.0185, 0.0085)

var bolt: Node3D
var knob: Node3D
var hand: Node3D
var closed: Transform3D
var rest: Transform3D
var progress := 0.0
var weight := 0.0
var _last_pose := "Grip"


func setup(holder: Node3D) -> void:
	bolt = holder.find_child("Bolt", true, false) as Node3D
	if not bolt:
		return  # placeholder
	knob = bolt.get_node("Knob")
	hand = holder.get_node("Hand_R")
	closed = bolt.transform
	rest = hand.transform


func reset() -> void:
	weight = 0.0
	progress = 0.0
	if bolt:
		bolt.transform = closed
		hand.transform = rest
		Hands.bend_wrist(hand, 1.0)
		_pose("Grip")


func _pose(name: String) -> void:
	if name != _last_pose:
		Hands.set_pose(hand, name, 0.052)
		_last_pose = name


## Read the actual cooldown. Repeated snapshots cannot reopen a closed action.
func advance(p: float) -> void:
	progress = clampf(p, progress, 1.0)
	weight = smoothstep(0.045, 0.29, progress) * (1.0 - smoothstep(0.715, 0.985, progress))
	if not bolt:
		return
	var lift := smoothstep(0.235, 0.345, progress) * (1.0 - smoothstep(0.615, 0.725, progress))
	var slide := smoothstep(0.345, 0.465, progress) * (1.0 - smoothstep(0.495, 0.615, progress))
	bolt.transform = closed * Transform3D(Basis(Vector3.BACK, LIFT * lift), Vector3.BACK * STROKE * slide)


## After the usual grip solver. Clear the stock on a bowed path, close the
## fingers around the handle, then travel in lockstep with its moving socket.
func work_hand() -> void:
	if not bolt:
		return
	var reach := smoothstep(0.065, 0.225, progress) * (1.0 - smoothstep(0.735, 0.93, progress))
	if reach <= 0.0:
		_pose("Grip")
		return
	var palm := Basis.from_euler(Vector3(0.427, 0.427, -0.075 + bolt.rotation.z * 0.22))
	var target := bolt.transform * knob.position - palm * CONTACT
	hand.position = rest.origin.lerp(target, reach) + Vector3(0.045, 0.021, 0.004) * (4.0 * reach * (1.0 - reach))
	hand.basis = rest.basis.slerp(palm, reach)
	Hands.bend_wrist(hand, 1.0 - reach)
	if progress >= 0.865:
		_pose("Grip")
	elif progress < 0.177 or progress > 0.735:
		_pose("Open")
	else:
		_pose("BoltGrip")
