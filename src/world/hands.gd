class_name Hands
extends RefCounted
## V12 (Sprint 4, Emmitt: "work on the animations"): first-person hands. A gloved hand and sleeved forearm
## are attached to each held weapon as children, so they follow every swing and kick. V13 prefers the new
## rigged arms, keeps the old static hands as a fallback, and lets reload/inspect poses temporarily move a
## hand away from its grip. Model convention: the hand grips a handle along its local +Y through the origin,
## the forearm runs back toward +Z, the right hand's back faces +X.

const ARM_MODELS := {"right": "res://assets/models/fp_arm_right.glb", "left": "res://assets/models/fp_arm_left.glb"}
const MODELS := {"right": "res://assets/models/fp_hand_right.glb", "left": "res://assets/models/fp_hand_left.glb"}
const LOOKS := {
	"materials": {
		"Arm Glove": {"texture": "leather_boot", "tile_m": 0.08, "tint": Color(0.78, 0.58, 0.4), "metallic": 0.0, "roughness": 0.8},
		"Arm Sleeve": {"texture": "cloth_cotton", "tile_m": 0.1, "tint": Color(0.3, 0.27, 0.22), "metallic": 0.0, "roughness": 0.95},
		# V22: the bare-wrist band is an open ring that showed as a peach scroll from some angles; it's the
		# jacket's cuff now, so the sleeve meets the glove.
		"Arm Skin": {"texture": "cloth_cotton", "tile_m": 0.1, "tint": Color(0.26, 0.23, 0.19), "metallic": 0.0, "roughness": 0.95},
	},
	# V37: the bought arms (tools/art/fp_arm_fps06.py) bring their own textured glove and jacket sleeve.
	"untextured": ["FP Glove", "FP Sleeve"],
}
## Materials drawn from both sides: a pose can turn a sleeve's open end or a glove's cuff toward you.
const DOUBLE_SIDED := ["Arm Sleeve", "Arm Skin", "FP Sleeve", "FP Glove"]
## Where each hand goes on each weapon: [position, rotation in degrees] in the weapon model's own space.
## Melee models: grip at the origin, pointing up +Y (tools/art/melee_common.py).
const MELEE := {
	"pipe": {"right": [Vector3.ZERO, Vector3.ZERO]},
	"bat": {"right": [Vector3.ZERO, Vector3.ZERO], "left": [Vector3(0, -0.07, 0), Vector3(0, 0, 0)]},
	# V39 (Emmitt: "the axe has a finger that looks off, maybe rethink the grip with 2 hands"): the hands were
	# 9 cm apart at the foot of the handle, the left's fingers poking out past the right. Now a two-handed hold:
	# a right-hander's chopping grip, the left hand at the foot and the right 30 cm up the handle (the other way
	# round, the upper left hand faced you palm-first with its fingers splayed behind the handle).
	# 2026-12-30: the handle bows, so each hand closes round its middle there (z), not round the model's axis.
	"axe": {"right": [Vector3(0, 0.30, -0.008), Vector3.ZERO], "left": [Vector3(0, -0.02, -0.002), Vector3.ZERO]},
	"machete": {"right": [Vector3.ZERO, Vector3.ZERO]},
	"knife": {"right": [Vector3.ZERO, Vector3.ZERO]},
}
const PISTOL_SUPPORT := Vector3(-0.0225, -0.038, 0.058)
const PISTOL_TURN := Vector3(-17, -16, 1.5)
const GUNS := {
	"pistol": {"right": [Vector3(0.0017, -0.0244, 0.077), Vector3(-4.5, 17.5, -6.3)],
			"left": [PISTOL_SUPPORT, PISTOL_TURN]},
	# A long gun's hands rest on its outside (STOCKS, CRADLES), so these are where each palm touches the wood, not a
	# point inside it. A left hand's place is also in Shooter's reload keys and pump_pose.
	"hunting_rifle": {"right": [Vector3(-0.017, -0.018, 0.219), Vector3(-15, 0, 0)],
			"left": [Vector3(-0.02, -0.013, -0.17), Vector3(90, 0, 0)]},
	"sks": {"right": [Vector3(-0.017, -0.018, 0.219), Vector3(-15, 0, 0)],
			"left": [Vector3(-0.02, -0.013, -0.17), Vector3(90, 0, 0)]},
	"shotgun": {"right": [Vector3(0.017, -0.03, 0.267), Vector3(-15, 0, 0)],
			"left": [Vector3(0.0, -0.036, -0.23), Vector3(90, 0, 0)]},
	"crossbow": {"right": [Vector3(0.011, -0.05, 0.145), Vector3(-15, 0, 0)],
			"left": [Vector3(0.0, -0.044, -0.18), Vector3(90, 0, 0)]},
}

## V39 (Emmitt: "the left hand should be palm up and the arm is floating"): a long gun's fore-end rests in the
## left palm, the forearm running back and down toward the left shoulder. The wrap-round grip, rolled like the
## gun hand, could only set the forearm square to the barrel: straight out to the left, as if floating. Per gun,
## in the gun's space (it points -Z, up +Y): which way the palm faces, which way the hand runs (knuckles to wrist),
## which way the forearm runs from there, and the fingers' pose. The hand keeps this until it leaves the barrel's line
## (a reload), not when it slides along it (the shotgun's pump).
## 2026-12-15: the palm rests on the wood now (it was up to 30 mm inside the crossbow's, 18 mm below the rifle's) and the
## wrist bends so the elbow hangs under the gun: the straight arm rose toward it, across the left of the sights.
const CRADLES := {
	"hunting_rifle": {"palm": Vector3(0.3, 1.0, 0.0), "wrist": Vector3(-0.6, -0.5, 0.62),
			"forearm": Vector3(-0.45, -0.25, 0.85), "pose": "RifleForeEnd"},
	"sks": {"palm": Vector3(0.3, 1.0, 0.0), "wrist": Vector3(-0.6, -0.5, 0.62),
			"forearm": Vector3(-0.45, -0.25, 0.85), "pose": "RifleForeEnd"},
	"shotgun": {"palm": Vector3(0.3, 1.0, 0.0), "wrist": Vector3(-0.6, -0.5, 0.62),
			"forearm": Vector3(-0.45, -0.25, 0.85), "pose": "ForeEnd"},
	"crossbow": {"palm": Vector3(0.3, 1.0, 0.0), "wrist": Vector3(-0.6, -0.5, 0.62),
			"forearm": Vector3(-0.45, -0.25, 0.85), "pose": "ForeEnd"},
}
## 2026-12-15 (Emmitt: "Fix it first", of the fingertips that came out through the rifle's and the shotgun's stocks): how
## the trigger hand holds a long gun, like CRADLES. The Grip pose fits a 34 mm handle; a stock is about twice as wide,
## so the fingers closed straight through it. Here the palm lies against the stock's right side, the fingers go under it
## to the left and the thumb over the top (along the body on the crossbow, whose grip is under it). The hand points
## forward along a straight stock, so its wrist bends 50 degrees for the forearm to run down to the elbow.
const STOCKS := {
	"hunting_rifle": {"palm": Vector3(-0.81, 0.5, 0.3), "wrist": Vector3(0.45, 0.22, 0.86),
			"forearm": Vector3(0.5, -0.62, 0.6), "pose": "RifleStock"},
	"sks": {"palm": Vector3(-0.81, 0.5, 0.3), "wrist": Vector3(0.45, 0.22, 0.86),
			"forearm": Vector3(0.5, -0.62, 0.6), "pose": "RifleStock"},
	"shotgun": {"palm": Vector3(-0.81, 0.5, 0.3), "wrist": Vector3(0.45, 0.22, 0.86),
			"forearm": Vector3(0.5, -0.62, 0.6), "pose": "ShotgunStock"},
	"crossbow": {"palm": Vector3(-0.81, 0.5, 0.3), "wrist": Vector3(0.45, 0.22, 0.86),
			"forearm": Vector3(0.5, -0.62, 0.6), "pose": "CrossbowStock"},
}

## V30 throwables sit across the right palm with the forearm leaving the lower-right of the view.
const THROWABLES := {
	"pipe_bomb": {"right": [Vector3(0.0, -0.04, 0.0), Vector3(0, 0, 78)]},
	"bottle": {"right": [Vector3(0.0, -0.10, 0.0), Vector3(0, 0, 12)]},
}


## Which way each forearm should leave the screen with the weapon at rest, in camera space: down and back,
## the right arm toward the bottom-right corner, the left toward the bottom-left.
const ARM_DIR := {"right": Vector3(0.35, -0.75, 0.55), "left": Vector3(-0.45, -0.75, 0.5)}
const FOREARM := Vector3(0.0, -0.2588, 0.9659)  # the model's forearm direction: +Z, 15 degrees down
## A real grip holds a handle at a slant across the palm, not square to the forearm: the hand is tipped this
## much about its own X, which also swings the forearm back toward you.
const WRIST_TILT := deg_to_rad(25.0)
## V22: where each shoulder is, in camera space (below and beside the eye, a little behind it), and how far a hand
## must move off its grip before its forearm swings fully toward that shoulder.
const SHOULDER := {"right": Vector3(0.22, -0.38, 0.12), "left": Vector3(-0.22, -0.38, 0.12)}
const FREE_AT := 0.06


## The hand's basis in the weapon: the config's alignment, the roll about the handle, then the wrist's slant.
static func hand_basis(base: Basis, roll: float) -> Basis:
	return base * Basis(Vector3.UP, roll) * Basis(Vector3.RIGHT, WRIST_TILT)


## V39: the hand's basis that faces its palm along `palm` and runs its forearm along `forearm` (both in the
## weapon's space). The model's palm faces -X on the right hand and +X on the mirrored left; its forearm is FOREARM.
static func cradle_basis(palm: Vector3, forearm: Vector3, side: String) -> Basis:
	var palm_h := Vector3.LEFT if side == "right" else Vector3.RIGHT
	var fore_h := (FOREARM - palm_h * FOREARM.dot(palm_h)).normalized()
	var p := palm.normalized()
	var f := (forearm - p * forearm.dot(p)).normalized()
	return Basis(p, f, p.cross(f)) * Basis(palm_h, fore_h, palm_h.cross(fore_h)).inverse()


## Adds the hands a weapon needs as children named Hand_R / Hand_L. `table` is MELEE or GUNS. Each hand is
## rolled about its grip axis so that, with the weapon in its resting pose (`rest`, camera space), the forearm
## runs off toward the bottom corner of the screen instead of up past the camera.
static func attach(weapon: Node3D, id: String, table: Dictionary, rest: Basis = Basis()) -> void:
	if table == GUNS:
		WeaponFinish.dress(weapon, id)
	var cfg: Dictionary = table.get(id, {})
	for side: String in ["right", "left"]:
		if not cfg.has(side):
			continue
		var hand := make(side)
		hand.name = "Hand_R" if side == "right" else "Hand_L"
		var pr: Array = cfg[side]
		var r: Vector3 = pr[1]
		var base := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
		hand.set_meta("base", base)
		hand.set_meta("grip_base", base)
		hand.set_meta("grip_position", pr[0])
		hand.set_meta("side", side)
		hand.transform = Transform3D(hand_basis(base, best_roll(base, rest, ARM_DIR[side].normalized())), pr[0])
		var holds: Dictionary = CRADLES if side == "left" else STOCKS
		if table == GUNS and id == "pistol":
			# The left palm cups the right fingers. Keep both palms in gun
			# space while the wrists take up the angle down to the elbows.
			hand.basis = base
			hand.set_meta("sidearm_hold", base)
			hand.set_meta("cradle_pose", "Sidearm" if side == "right" else "Support")
			var forearm: Vector3 = ARM_DIR[side]
			hand.set_meta("wrist_bend", Quaternion(FOREARM.normalized(), (base.inverse() * forearm).normalized()))
			bend_wrist(hand, 1.0)
		elif table == GUNS and holds.has(id):
			var hold: Dictionary = holds[id]
			hand.basis = cradle_basis(hold["palm"], hold["wrist"], side)
			hand.set_meta("cradle", hand.basis)
			hand.set_meta("cradle_pose", hold["pose"])
			hand.set_meta("wrist_bend", Quaternion(FOREARM.normalized(), (hand.basis.inverse() * (hold["forearm"] as Vector3)).normalized()))
			bend_wrist(hand, 1.0)
		weapon.add_child(hand)
		set_pose(hand, "Grip")


## Bends a rigged arm's wrist by `amount` (0 straight, 1 its hold's full bend, the meta "wrist_bend"): the forearm swings
## about the wrist and the hand stays as it is. The finger poses don't key these two bones.
static func bend_wrist(hand: Node3D, amount: float) -> void:
	var sk := hand.get_node_or_null(SKELETON_PATH) as Skeleton3D
	if sk == null or sk.find_bone("Forearm") < 0 or is_equal_approx(amount, float(hand.get_meta("wrist_bent", -1.0))):
		return
	if sk.is_inside_tree():
		hand.set_meta("wrist_bent", amount)  # a bone set before the arm is in the tree isn't drawn: set it again there
	var arm_bone := sk.find_bone("Forearm")
	var hand_bone := sk.find_bone("Hand")
	var arm_rest := sk.get_bone_global_rest(arm_bone)
	var hand_rest := sk.get_bone_global_rest(hand_bone)
	var swing := Basis(Quaternion.IDENTITY.slerp(hand.get_meta("wrist_bend"), amount))
	var bent := Transform3D(swing, hand_rest.origin - swing * hand_rest.origin) * arm_rest
	sk.set_bone_pose(arm_bone, sk.get_bone_rest(arm_bone) * arm_rest.affine_inverse() * bent)
	sk.set_bone_pose(hand_bone, bent.affine_inverse() * hand_rest)


## The roll about the hand's grip axis (radians) that points its forearm closest to `dir` (camera space), with
## the weapon's basis in camera space `rest`. Exact (the best angle of a vector spun about one axis), so the
## hands turn smoothly when this runs every frame.
static func best_roll(base: Basis, rest: Basis, dir: Vector3) -> float:
	var v := Basis(Vector3.RIGHT, WRIST_TILT) * FOREARM  # the forearm before the roll
	var d := ((rest * base).inverse() * dir)  # the wanted direction, in the hand's unrolled frame
	var a := d.x * v.x + d.z * v.z
	var b := d.x * v.z - d.z * v.x
	return atan2(b, a)


## V12: re-aims every hand under `holder` (Hand_R / Hand_L made by attach) for the holder's current basis in
## camera space, so the forearms keep running off the bottom of the screen through a whole swing instead of
## sticking out wherever the weapon points. Melee and Shooter call it each frame after posing the weapon.
static func reaim(holder: Node3D, cam_basis: Basis) -> void:
	for hand_name: String in ["Hand_R", "Hand_L"]:
		var hand := holder.get_node_or_null(hand_name) as Node3D
		if hand == null or not hand.has_meta("base"):
			continue
		var base: Basis = hand.get_meta("grip_base", hand.get_meta("base"))
		var position: Vector3 = hand.get_meta("grip_position", hand.position)
		if hand.has_meta("target_base"):
			var weight: float = clampf(float(hand.get_meta("target_weight", 1.0)), 0.0, 1.0)
			var target_base: Basis = hand.get_meta("target_base")
			var target_position: Vector3 = hand.get_meta("target_position")
			base = base.slerp(target_base, weight)
			position = position.lerp(target_position, weight)
		var side: String = hand.get_meta("side")
		hand.position = position
		hand.basis = hand_basis(base, best_roll(base, cam_basis, ARM_DIR[side].normalized()))
		var free := 0.0
		if hand.has_meta("target_base"):
			free = clampf(float(hand.get_meta("target_weight", 1.0)) * position.distance_to(hand.get_meta("grip_position", position))
					/ FREE_AT, 0.0, 1.0)
		if hand.has_meta("sidearm_hold"):
			hand.basis = (hand.get_meta("sidearm_hold") as Basis).slerp(hand.basis.orthonormalized(), free)
			bend_wrist(hand, 1.0 - free)
		elif hand.has_meta("cradle"):
			# V39: cradled until it leaves the barrel's line; sliding along it (the pump) keeps the cradle.
			var off := position - (hand.get_meta("grip_position", position) as Vector3)
			free = clampf(Vector2(off.x, off.y).length() / FREE_AT, 0.0, 1.0)
			hand.basis = (hand.get_meta("cradle") as Basis).slerp(hand.basis.orthonormalized(), free)
			bend_wrist(hand, 1.0 - free)
		if free > 0.0:
			_point_at_shoulder(hand, holder, cam_basis, side, free)


## V22: a hand that has let go of the weapon (reaching for a magazine, racking the slide, loading rounds) turns
## so its forearm runs back toward that side's shoulder, below and beside the eye, the way a real arm hangs;
## otherwise a keyframed hand near the camera could point its sleeve straight at you. `amount` 0-1 blends it in
## as the hand leaves the grip, so a hand on the grip keeps its exact hold.
static func _point_at_shoulder(hand: Node3D, holder: Node3D, cam_basis: Basis, side: String, amount: float) -> void:
	var hand_cam := holder.position + cam_basis * hand.position
	var shoulder: Vector3 = SHOULDER[side]
	var want := (shoulder - hand_cam).normalized()
	var now := (cam_basis * hand.basis * FOREARM).normalized()
	if now.dot(want) > 0.9999:
		return
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), amount))
	hand.basis = (cam_basis.inverse() * turn * cam_basis * hand.basis).orthonormalized()


## V13: an absolute target in the holder's space. reaim() blends from the authored grip, then rolls the
## forearm toward the bottom of the screen as before. Rotation is in radians, like Node3D.rotation.
static func set_target(hand: Node3D, position: Vector3, rotation: Vector3, weight: float = 1.0) -> void:
	if hand == null:
		return
	hand.set_meta("target_position", position)
	hand.set_meta("target_base", Basis.from_euler(rotation))
	hand.set_meta("target_weight", clampf(weight, 0.0, 1.0))


static func clear_target(hand: Node3D) -> void:
	if hand == null:
		return
	for key: StringName in [&"target_position", &"target_base", &"target_weight"]:
		if hand.has_meta(key):
			hand.remove_meta(key)


## V13: cross-fades a rigged arm to one of its single-pose animations. Static hands and placeholders have
## no AnimationPlayer, so this deliberately does nothing for them.
static func set_pose(hand: Node3D, pose: String, blend: float = 0.12) -> void:
	if pose == "Grip" and hand != null and hand.has_meta("cradle_pose"):
		pose = String(hand.get_meta("cradle_pose"))
	if hand == null:
		return
	var players := hand.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	if player == null or not player.has_animation(pose):
		return
	if player.current_animation != pose or not player.is_playing():
		player.play(pose, blend)


## V22 (Emmitt: "fix the hands in the engine"): the finger poses are built here from the rig's own rest pose
## instead of using the animations baked in Blender (every Blender pass bent some finger the wrong way once it
## reached Godot). Each pose gives, per finger, how bent each joint should be (degrees between a bone and the one
## before it, seen along the axis the joint turns about: knuckle, middle, tip), and each joint is turned about
## that axis (the finger's own curl axis, measured from the rest bones; see WRAPS and HINGED) by the difference.
## Since 2026-12-14 (Emmitt: "still look a little janky even though we bought the pack") the rest pose is the
## bought pack's own relaxed hand, its palm (not its back) on the handle, and the grip round the 34 mm handle is a
## pose like the others; before, the grip was baked into the mesh, bent backwards round the handle, and every other
## pose bent the knuckles a second time.
const FINGERS := {
	"Thumb": ["Thumb1", "Thumb2", "Thumb3"], "Index": ["Index1", "Index2", "Index3"],
	"Middle": ["Middle1", "Middle2", "Middle3"], "Ring": ["Ring1", "Ring2", "Ring3"],
	"Pinky": ["Pinky1", "Pinky2", "Pinky3"],
}
## Bends per pose; "*" is every finger but the thumb unless the finger is listed; a digit a pose leaves out stays
## as modelled. "Grip" closes every digit round the 34 mm handle: tools/art/fp_arm_fps06.py's grip_search() finds
## it on the glove with these same maths (every segment on the handle, nothing inside it) and prints it
## (GRIP_POSE_BENDS) when the arms are rebuilt; copy it here. Its fingers are measured round the handle (WRAPS).
const POSE_BENDS := {
	"Grip": {"Index": [38.0, 78.0, 8.0], "Middle": [62.0, 42.0, 52.0], "Ring": [58.0, 34.0, 50.0],
			"Pinky": [40.0, 34.0, 38.0], "Thumb": [44.0, 62.0, 54.0]},
	"Fist": {"*": [100.0, 110.0, 70.0], "Thumb": [45.0, 54.0, 64.0]},  # V37; thumb 2026-12-14, folded over the fingers
	"Open": {"*": [14.0, 18.0, 10.0], "Thumb": [16.0, 8.0, 4.0]},
	"Flat": {"*": [2.0, 2.0, 2.0], "Thumb": [8.0, 2.0, 0.0]},
	"Pinch": {"Index": [38.0, 48.0, 30.0], "Middle": [46.0, 58.0, 36.0], "Ring": [54.0, 66.0, 40.0],
			"Pinky": [60.0, 70.0, 44.0], "Thumb": [34.0, 32.0, 26.0]},
	"BoltGrip": {"Index": [46.0, 86.0, 28.0], "Middle": [58.0, 58.0, 42.0], "Ring": [56.0, 48.0, 48.0],
			"Pinky": [46.0, 42.0, 42.0], "Thumb": [45.0, 64.0, 52.0]},
	"Sidearm": {"Index": [1.0, 56.0, 44.0], "Middle": [51.0, 42.0, 50.0], "Ring": [48.0, 34.0, 52.0],
			"Pinky": [35.0, 33.0, 40.0], "Thumb": [68.0, 10.0, 63.0]},
	"Support": {"Index": [34.0, 45.0, 22.0], "Middle": [40.0, 45.0, 30.0], "Ring": [40.0, 44.0, 24.0],
			"Pinky": [36.0, 34.0, 26.0], "Thumb": [12.0, 13.0, 10.0]},
	"HoldMag": {"*": [44.0, 34.0, 38.0], "Index": [20.0, 18.0, 12.0], "Thumb": [26.0, 23.0, 4.0]},
	# 2026-12-15: the long guns' holds, each finger closed until it touches that gun (STOCKS, then CRADLES; the shotgun's
	# and the crossbow's fore-ends are close enough in size to share one). The rifle's index finger is on the trigger.
	"RifleStock": {"Index": [-20.0, 30.0, 50.0], "Middle": [48.0, 54.0, 50.0], "Ring": [52.0, 55.0, 42.0],
			"Pinky": [52.0, 55.0, 43.0], "Thumb": [39.0, 10.0, 39.0]},
	"ShotgunStock": {"Index": [4.0, 53.0, 31.0], "Middle": [39.0, 40.0, 31.0], "Ring": [44.0, 46.0, 36.0],
			"Pinky": [40.0, 50.0, 30.0], "Thumb": [62.0, -10.0, 30.0]},
	"CrossbowStock": {"Index": [24.0, 41.0, 30.0], "Middle": [43.0, 49.0, 34.0], "Ring": [47.0, 54.0, 39.0],
			"Pinky": [47.0, 59.0, 41.0], "Thumb": [15.0, -10.0, 10.0]},
	"RifleForeEnd": {"Index": [18.0, 44.0, 31.0], "Middle": [48.0, 54.0, 44.0], "Ring": [42.0, 71.0, 46.0],
			"Pinky": [48.0, 76.0, 51.0], "Thumb": [6.0, 30.0, 22.0]},
	"ForeEnd": {"Index": [16.0, 41.0, 25.0], "Middle": [28.0, 54.0, 33.0], "Ring": [34.0, 62.0, 40.0],
			"Pinky": [40.0, 67.0, 41.0], "Thumb": [2.0, 30.0, 21.0]},
}
## Poses whose four fingers close round the handle like a ring: each joint turns about the model's grip axis (+Y,
## the handle; the arm's skeleton sits at the grip centre) instead of the finger's own curl axis, and the bends are
## measured round that axis (finger_rest's "wrap_bends"). A finger's own curl runs a little across the handle, so
## curling it shut walked it along the handle instead of round it.
const WRAPS := ["Grip", "BoltGrip", "Sidearm", "Support"]
## Digits whose outer two joints bend about their own hinge (the axis of those two joints at rest) while the base
## joint turns about the digit's curl axis. A thumb's curl axis is mostly its spread from the hand (the base joint's
## big angle), so curling all of it about that axis could only swing the thumb out in front of a fist, never fold
## it down across the fingers (2026-12-14, the bought pack's relaxed thumb).
const HINGED := ["Thumb"]
const SKELETON_PATH := "Armature/Skeleton3D"
## The jacket sleeve: one tapered tube on the Forearm bone from over the glove's cuff, up the forearm and on
## past the elbow toward the shoulder, so the arm always runs off the screen and reads as one sleeve.
## V31: the model's own sleeve runs straight down the bone, but its hand and cuff sit about 8 cm to one side of
## that line, so on a long gun's fore-end the sleeve showed as a separate pipe beside the wrist. The tube is
## centred on the cuff now (measured from the mesh) and the model's own sleeve is hidden.
const SLEEVE_EXTENSION := {"wrist_gap": 0.0, "past_elbow": 0.45, "wrist_radius": 0.042, "shoulder_radius": 0.066}
static var _pose_libraries: Dictionary = {}  # side -> AnimationLibrary, built once
static var _cuff_centres: Dictionary = {}  # side -> Vector3, measured once
static var _hidden: StandardMaterial3D


## The finger's curl axis in skeleton space (the sum of the joints' bend axes, so a nearly straight joint doesn't
## decide it), the axis each joint turns about ("joint_axes": the curl axis, or for a HINGED digit its own hinge for
## the outer two) and how bent each joint of `bones` is about its axis in the rest pose (bend_about: degrees between
## a bone and its parent, seen along the axis; a finger's slight splay doesn't count, so a pose's bends are reached
## exactly). Also "wrap_axis", the model's grip axis (+Y, the way round it this finger curls), and "wrap_bends", the
## same joints measured round it (seen down the handle), for the poses in WRAPS.
static func finger_rest(sk: Skeleton3D, bones: Array) -> Dictionary:
	var dirs: Array[Vector3] = []
	var parent := sk.get_bone_parent(sk.find_bone(bones[0]))
	dirs.append(sk.get_bone_global_rest(parent).basis.y.normalized())
	for b: String in bones:
		dirs.append(sk.get_bone_global_rest(sk.find_bone(b)).basis.y.normalized())
	var axis := Vector3.ZERO
	for j in bones.size():
		axis += dirs[j].cross(dirs[j + 1])
	axis = axis.normalized() if axis.length() > 0.0001 else Vector3.UP
	var wrap := Vector3.UP if axis.y >= 0.0 else Vector3.DOWN
	var joint_axes: Array[Vector3] = [axis, axis, axis]
	var hinge := dirs[1].cross(dirs[2]) + dirs[2].cross(dirs[3])
	if HINGED.has(String(bones[0]).trim_suffix("1")) and hinge.length() > 0.0001:
		joint_axes = [axis, hinge.normalized(), hinge.normalized()]
	var bends: Array[float] = []
	var wrap_bends: Array[float] = []
	for j in bones.size():
		bends.append(bend_about(dirs[j], dirs[j + 1], joint_axes[j]))
		wrap_bends.append(bend_about(dirs[j], dirs[j + 1], wrap))
	return {"axis": axis, "joint_axes": joint_axes, "bends": bends, "wrap_axis": wrap, "wrap_bends": wrap_bends}


## The angle (degrees) from direction `a` to direction `b` about `axis`, both seen along it: positive the way the
## axis turns (a finger curling), negative bent back.
static func bend_about(a: Vector3, b: Vector3, axis: Vector3) -> float:
	var pa := (a - axis * a.dot(axis)).normalized()
	var pb := (b - axis * b.dot(axis)).normalized()
	return rad_to_deg(atan2(pa.cross(pb).dot(axis), pa.dot(pb)))


## The local rotation that bends `bone` by `delta_deg` about the skeleton-space `axis`, starting from its rest. On a
## turned parent the axis turns with it (each joint's axis is its own, carried by the joints before it).
static func bent_rotation(sk: Skeleton3D, bone: int, axis: Vector3, delta_deg: float) -> Quaternion:
	var rest_global := sk.get_bone_global_rest(bone).basis.orthonormalized()
	var local_axis := (rest_global.inverse() * axis).normalized()
	var rest_local := sk.get_bone_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	return rest_local * Quaternion(local_axis, deg_to_rad(delta_deg))


## The hand poses as one-key animations on this rig (every finger bone keyed in each, so cross-fades blend
## cleanly). Built from `sk`'s rest pose.
static func build_pose_library(sk: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var rests := {}
	for finger: String in FINGERS:
		rests[finger] = finger_rest(sk, FINGERS[finger])
	for pose: String in POSE_BENDS:
		var spec: Dictionary = POSE_BENDS[pose]
		var anim := Animation.new()
		anim.length = 0.1
		for finger: String in FINGERS:
			var bones: Array = FINGERS[finger]
			var rest: Dictionary = rests[finger]
			var wraps_handle: bool = WRAPS.has(pose) and finger != "Thumb"
			var wrap: Vector3 = rest["wrap_axis"]
			var axes: Array = [wrap, wrap, wrap] if wraps_handle else rest["joint_axes"]
			var have: Array = rest["wrap_bends"] if wraps_handle else rest["bends"]
			var want: Array = spec.get(finger, spec.get("*", []) if finger != "Thumb" else [])
			for j in bones.size():
				var bone := sk.find_bone(bones[j])
				var delta := 0.0 if want.is_empty() else float(want[j]) - float(have[j])
				var track := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(track, NodePath("%s:%s" % [SKELETON_PATH, bones[j]]))
				anim.rotation_track_insert_key(track, 0.0, bent_rotation(sk, bone, axes[j], delta))
		lib.add_animation(pose, anim)
	return lib


## Swaps the rig's baked poses for the engine-built ones and adds the sleeve extension. Does nothing to a model
## without the V13 skeleton (the V12 static hands, the placeholder).
static func _prepare_rig(node: Node3D, side: String) -> void:
	var sk := node.get_node_or_null(SKELETON_PATH) as Skeleton3D
	var player := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if sk == null or player == null or sk.find_bone("Forearm") < 0:
		return
	if not _pose_libraries.has(side):
		_pose_libraries[side] = build_pose_library(sk)
	for lib_name: StringName in player.get_animation_library_list():
		player.remove_animation_library(lib_name)
	player.add_animation_library("", _pose_libraries[side])
	# The rest pose is the pack's relaxed hand: close it on its grip now, so no frame shows it open.
	var grip: Animation = (_pose_libraries[side] as AnimationLibrary).get_animation("Grip")
	for t in grip.get_track_count():
		var bone := sk.find_bone(String(grip.track_get_path(t).get_concatenated_subnames()))
		sk.set_bone_pose_rotation(bone, grip.rotation_track_interpolate(t, 0.0))
	if _sleeve_material(node) == null:
		return  # V37: an arm with its own sleeve on to the shoulder (the bought arms) needs no extension
	var attach := BoneAttachment3D.new()
	attach.name = "SleeveExtension"
	attach.bone_name = "Forearm"
	sk.add_child(attach)
	if not _cuff_centres.has(side):
		_cuff_centres[side] = cuff_centre(node, sk)
	var cuff: Vector3 = _cuff_centres[side]
	var tube := MeshInstance3D.new()
	# The Forearm bone runs +Y from the elbow end (its head) to the wrist; the Hand bone starts at the wrist.
	var forearm_len := sk.get_bone_rest(sk.find_bone("Hand")).origin.length()
	var wrist_end := forearm_len - float(SLEEVE_EXTENSION["wrist_gap"])
	var shoulder_end := -float(SLEEVE_EXTENSION["past_elbow"])
	var mesh := CylinderMesh.new()
	mesh.top_radius = SLEEVE_EXTENSION["wrist_radius"]  # the cylinder's top (+Y) is the wrist end
	mesh.bottom_radius = SLEEVE_EXTENSION["shoulder_radius"]
	mesh.height = wrist_end - shoulder_end
	mesh.radial_segments = 24
	mesh.rings = 3
	tube.mesh = mesh
	tube.position = Vector3(cuff.x, (wrist_end + shoulder_end) / 2.0, cuff.z)
	tube.material_override = _sleeve_material(node)
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attach.add_child(tube)
	_hide_model_sleeve(node)


## V31: the middle of the glove's cuff ("Arm Skin") across the Forearm bone, in that bone's space (y is 0). The
## arm is skinned in its rest pose, so the mesh's own vertices give it. Zero if the model has no cuff.
static func cuff_centre(node: Node3D, sk: Skeleton3D) -> Vector3:
	var to_bone := sk.get_bone_global_rest(sk.find_bone("Forearm")).affine_inverse()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			if source == null or source.resource_name != "Arm Skin":
				continue
			var sum := Vector3.ZERO
			var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for v in verts:
				sum += to_bone * (mesh.transform * v)
			if verts.size() > 0:
				return Vector3(sum.x / verts.size(), 0.0, sum.z / verts.size())
	return Vector3.ZERO


## V31: the model's own sleeve runs down the bone, off to one side of the hand; the extension replaces it.
static func _hide_model_sleeve(node: Node3D) -> void:
	if _hidden == null:
		_hidden = StandardMaterial3D.new()
		_hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_hidden.albedo_color = Color(0, 0, 0, 0)
		_hidden.resource_name = "Arm Sleeve (hidden)"
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			if source != null and source.resource_name == "Arm Sleeve":
				mesh.set_surface_override_material(i, _hidden)


## The arm's own (already textured) sleeve material, so the extension matches it.
static func _sleeve_material(node: Node3D) -> Material:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i)
			if source != null and source.resource_name == "Arm Sleeve":
				var over := mesh.get_surface_override_material(i)
				return over if over != null else source
	return null


## One hand: prefer the V13 rigged arm, then the V12 static hand, else a placeholder; shadows stay off.
static func make(side: String) -> Node3D:
	var node: Node3D
	if ResourceLoader.exists(ARM_MODELS[side]):
		node = (load(ARM_MODELS[side]) as PackedScene).instantiate() as Node3D
		apply_materials(node)
		_prepare_rig(node, side)  # V22: engine-built finger poses and the sleeve on to the shoulder
	elif ResourceLoader.exists(MODELS[side]):
		node = (load(MODELS[side]) as PackedScene).instantiate() as Node3D
		apply_materials(node)
	else:
		node = _placeholder(side)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func apply_materials(node: Node3D) -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null:
				continue
			if not LOOKS["materials"].has(source.resource_name):
				if source.resource_name in DOUBLE_SIDED and source.cull_mode != BaseMaterial3D.CULL_DISABLED:
					var own := source.duplicate() as StandardMaterial3D  # V37: the model's own textures, both sides
					own.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh.set_surface_override_material(i, own)
				continue
			var m: Dictionary = LOOKS["materials"][source.resource_name]
			var mat := Shooter._gun_material(source, String(m["texture"]), float(m["tile_m"]), m.get("tint", Color.WHITE), m)
			if source.resource_name in DOUBLE_SIDED and mat.cull_mode != BaseMaterial3D.CULL_DISABLED:
				mat = mat.duplicate() as StandardMaterial3D
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # V16: when a pose turns the open end of the sleeve toward you, you see cloth, not a hole
			mesh.set_surface_override_material(i, mat)


## A fist and a forearm out of boxes, following the model convention.
static func _placeholder(side: String) -> Node3D:
	var root := Node3D.new()
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color(0.32, 0.22, 0.14)
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color(0.16, 0.15, 0.13)
	var sx := 1.0 if side == "right" else -1.0
	var fist := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.08, 0.09, 0.075)
	fist.mesh = fb
	fist.position = Vector3(0.012 * sx, 0, 0.005)
	fist.material_override = glove
	root.add_child(fist)
	var arm := MeshInstance3D.new()
	var ab := BoxMesh.new()
	ab.size = Vector3(0.075, 0.075, 0.34)
	arm.mesh = ab
	arm.material_override = sleeve
	var tilt := deg_to_rad(15.0)
	arm.rotation.x = tilt  # leaves the hand toward +Z and a little down
	arm.position = Vector3(0.01 * sx, -sin(tilt) * 0.2, cos(tilt) * 0.2)
	root.add_child(arm)
	return root
