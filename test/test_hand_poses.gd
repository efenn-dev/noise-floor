extends "res://test/base_test.gd"
## V22: the finger poses are built in the engine from the arm rig's rest pose (Hands.build_pose_library), each
## joint bent about its finger's measured curl axis, so the bends you ask for are the bends you get. Also the
## sleeve that carries the arm on to the shoulder, and a free hand's forearm turning toward its shoulder.

const ARM := "res://assets/models/fp_arm_right.glb"
const HANDLE_MM := 17.0  # the radius of the 34 mm handle every grip is built round


## The arm in the scene tree: a Skeleton3D only recomputes its global bone poses there (and asking for one
## before that freezes the cache), so tests pose it in the tree and wait a frame before measuring.
func _skeleton() -> Skeleton3D:
	var root := (load(ARM) as PackedScene).instantiate() as Node3D
	tree.root.add_child(root)
	return root.get_node(Hands.SKELETON_PATH) as Skeleton3D


## Puts `anim`'s one key on `sk` and returns each finger bone's bend (degrees from its parent). A finger in `axes`
## (its three joints' rest axes: Hands.finger_rest's "joint_axes", or its grip axis for Hands.WRAPS poses) is
## measured the way poses are asked for: each joint about its axis as the joints before it have turned it
## (Hands.bend_about); any other, as the plain angle between the bones.
func _bends_after(sk: Skeleton3D, anim: Animation, axes := {}) -> Dictionary:
	for t in anim.get_track_count():
		var bone := sk.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
		sk.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(t, 0.0))
	await tree.process_frame  # the first update after entering the tree lands a frame late
	await tree.process_frame
	var out := {}
	for finger: String in Hands.FINGERS:
		var bones: Array = Hands.FINGERS[finger]
		var parent := sk.get_bone_parent(sk.find_bone(bones[0]))
		var prev := sk.get_bone_global_pose(parent).basis.y.normalized()
		var bends: Array[float] = []
		for j in bones.size():
			var bone := sk.find_bone(bones[j])
			var dir := sk.get_bone_global_pose(bone).basis.y.normalized()
			if axes.has(finger):
				var turned := sk.get_bone_global_pose(parent).basis.orthonormalized() \
						* sk.get_bone_global_rest(parent).basis.orthonormalized().inverse()
				bends.append(Hands.bend_about(prev, dir, (turned * (axes[finger][j] as Vector3)).normalized()))
			else:
				bends.append(rad_to_deg(prev.angle_to(dir)))
			prev = dir
			parent = bone
		out[finger] = bends
	return out


func test_every_pose_is_built_with_every_finger_bone() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var sk := _skeleton()
	var lib := Hands.build_pose_library(sk)
	for pose: String in ["Grip", "Open", "Flat", "HoldMag", "Pinch", "Fist"]:
		check(lib.has_animation(pose), "%s is built" % pose)
		eq(lib.get_animation(pose).get_track_count(), 15, "%s keys all fifteen finger bones" % pose)
	sk.get_parent().get_parent().queue_free()


func test_the_bends_you_ask_for_are_the_bends_you_get() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var sk := _skeleton()
	var lib := Hands.build_pose_library(sk)
	var measured := {}
	for finger: String in Hands.FINGERS:
		measured[finger] = Hands.finger_rest(sk, Hands.FINGERS[finger])
	await _bends_after(sk, lib.get_animation("Grip"))  # warm-up: right after the rest reads above, the first pose set lands one pose late
	for pose: String in ["Grip", "Fist", "Flat", "Open", "Pinch", "HoldMag"]:
		var axes := {}
		var modelled := {}
		for finger: String in Hands.FINGERS:
			var round_handle: bool = Hands.WRAPS.has(pose) and finger != "Thumb"
			var wrap: Vector3 = measured[finger]["wrap_axis"]
			axes[finger] = [wrap, wrap, wrap] if round_handle else measured[finger]["joint_axes"]
			modelled[finger] = measured[finger]["wrap_bends" if round_handle else "bends"]
		var got: Dictionary = await _bends_after(sk, lib.get_animation(pose), axes)
		var spec: Dictionary = Hands.POSE_BENDS[pose]
		for finger: String in Hands.FINGERS:
			var want: Array = spec.get(finger, spec.get("*", []) if finger != "Thumb" else [])
			for j in 3:
				var expected: float = float(want[j]) if not want.is_empty() else float(modelled[finger][j])
				near(float(got[finger][j]), expected, "%s %s joint %d bent %.0f deg" % [pose, finger, j + 1, expected], 1.0)
	sk.get_parent().get_parent().queue_free()


## 2026-12-14 (Emmitt: the hands "still look a little janky even though we bought the pack"): the glove's palm faces
## the handle. Until then the arm build laid the bought hand with its back on the handle (its palm faced away, +X on
## the right arm), so every grip bent the fingers backwards round it. A right hand's palm faces (index knuckle -
## little-finger knuckle) x (knuckles - wrist), a left hand's the other way; on each arm it must point at the grip's
## axis (the right palm -X and the mirrored left +X, as Hands.cradle_basis assumes), with the index knuckle at the
## top of the handle (+Y).
func test_the_palm_faces_the_handle() -> void:
	for side: String in ["right", "left"]:
		var path := "res://assets/models/fp_arm_%s.glb" % side
		if not ResourceLoader.exists(path):
			continue
		var root := (load(path) as PackedScene).instantiate() as Node3D
		tree.root.add_child(root)
		var sk := root.get_node(Hands.SKELETON_PATH) as Skeleton3D
		var heads := {}
		for b: String in ["Hand", "Index1", "Middle1", "Ring1", "Pinky1"]:
			heads[b] = sk.get_bone_global_rest(sk.find_bone(b)).origin
		var knuckles: Vector3 = (heads["Index1"] + heads["Middle1"] + heads["Ring1"] + heads["Pinky1"]) / 4.0
		var across: Vector3 = heads["Index1"] - heads["Pinky1"]
		var palm := across.cross(knuckles - heads["Hand"]).normalized() * (1.0 if side == "right" else -1.0)
		var toward := Vector3.LEFT if side == "right" else Vector3.RIGHT
		check(palm.dot(toward) > 0.8, "%s arm: the palm faces the handle (%s)" % [side, palm])
		check(across.y > 0.04, "%s arm: the index knuckle is at the top of the handle" % side)
		root.queue_free()


## The rest pose is the pack's own relaxed hand and Grip is a pose like the others. Closed, the glove (skinned as
## the game skins it) wraps the 34 mm handle (the model's grip axis, +Y through its origin): no part of it inside,
## and every segment of every finger resting on it, not hooked round it from a distance.
func test_the_grip_closes_round_the_handle() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var sk := _skeleton()
	var lib := Hands.build_pose_library(sk)
	await _bends_after(sk, lib.get_animation("Open"))  # warm-up, as above
	await _bends_after(sk, lib.get_animation("Grip"))
	var nearest := {}
	var inside := 0
	for vertex: Array in _skinned(sk.get_parent().get_parent() as Node3D, sk):
		var p: Vector3 = vertex[0]
		if absf(p.y) > 0.06:
			continue
		var r := Vector2(p.x, p.z).length() * 1000.0
		if r < HANDLE_MM:
			inside += 1
		nearest[vertex[1]] = minf(float(nearest.get(vertex[1], INF)), r)
	eq(inside, 0, "Grip: no part of the glove goes inside the handle")
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		for b: String in Hands.FINGERS[finger]:
			check(float(nearest.get(b, INF)) < HANDLE_MM + 4.0,
					"Grip: the %s rests on the handle (%.1f mm from its axis)" % [b, float(nearest.get(b, INF))])
	sk.get_parent().get_parent().queue_free()


## The vertices of one material (the glove by default) as the game skins them in `sk`'s current pose (skeleton
## space: bone pose * bind pose), each with the name of the bone that leads it: [[point, bone name], ...].
func _skinned(root: Node3D, sk: Skeleton3D, material := "FP Glove") -> Array:
	var out := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null:
			continue
		var moved: Array[Transform3D] = []
		var names: Array[String] = []
		for b in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(b))
			moved.append(sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
			names.append(sk.get_bone_name(bone))
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or mat.resource_name != material:
				continue
			var arrays := mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / verts.size()
			for v in verts.size():
				var p := Vector3.ZERO
				var top := 0
				for k in per:
					var w := weights[v * per + k]
					if w > 0.0:
						p += (moved[bones[v * per + k]] * verts[v]) * w
					if w > weights[v * per + top]:
						top = k
				out.append([p, names[bones[v * per + top]]])
	return out


## The palm rests on the handle (tools/art/fp_arm_fps06.py slides the arm until it does): the glove's palm, where
## the hand bone leads, comes to within a few millimetres of the 34 mm handle, never inside it. Before, it sat
## 35 mm off and the fingers hooked round the handle from there (a boxy fist).
func test_the_palm_rests_on_the_handle() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var root := (load(ARM) as PackedScene).instantiate() as Node3D
	var sk := root.get_node(Hands.SKELETON_PATH) as Skeleton3D
	var nearest := INF
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or mat.resource_name != "FP Glove":
				continue
			var arrays := mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / verts.size()
			for v in verts.size():
				var top := 0
				for k in per:
					if weights[v * per + k] > weights[v * per + top]:
						top = k
				var bind := bones[v * per + top]
				var bone := mi.skin.get_bind_bone(bind) if mi.skin else -1
				if bone < 0 and mi.skin:
					bone = sk.find_bone(mi.skin.get_bind_name(bind))
				var p: Vector3 = mi.transform * verts[v]
				if bone == sk.find_bone("Hand") and absf(p.y) < 0.06:
					nearest = minf(nearest, Vector2(p.x, p.z).length() * 1000.0)
	check(nearest > HANDLE_MM and nearest < HANDLE_MM + 5.0,
			"the palm rests on the handle (%.1f mm from its axis; the handle is %.0f mm round)" % [nearest, HANDLE_MM])
	root.free()


func test_a_fist_is_closed_and_flat_is_straight() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var sk := _skeleton()
	var lib := Hands.build_pose_library(sk)
	var fist: Dictionary = await _bends_after(sk, lib.get_animation("Fist"))
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		var total: float = float(fist[finger][0]) + float(fist[finger][1]) + float(fist[finger][2])
		check(total > 220.0, "Fist: the %s curls into the palm (%.0f deg in all)" % [finger, total])
	var flat: Dictionary = await _bends_after(sk, lib.get_animation("Flat"))
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		check(float(flat[finger][1]) < 10.0 and float(flat[finger][2]) < 10.0, "Flat: the %s is straight" % finger)
	sk.get_parent().get_parent().queue_free()


## V37: the bought arms' own jacket sleeve runs from the glove on past the elbow toward the shoulder, so no
## extension tube is added (the old arms' V31 tube stays for models with an "Arm Sleeve").
func test_the_sleeve_carries_on_to_the_shoulder() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var arm := Hands.make("right")
	check(arm.find_child("SleeveExtension", true, false) == null, "the arm brings its own sleeve: no tube added")
	var sk := arm.get_node(Hands.SKELETON_PATH) as Skeleton3D
	var wrist := sk.get_bone_global_rest(sk.find_bone("Hand")).origin
	var back := (sk.get_bone_global_rest(sk.find_bone("Forearm")).origin - wrist).normalized()
	var reach := 0.0
	var looks := {}
	for mi: MeshInstance3D in arm.find_children("*", "MeshInstance3D", true, false):
		for i in (mi.mesh.get_surface_count() if mi.mesh else 0):
			var source := mi.mesh.surface_get_material(i)
			if source == null:
				continue
			var shown := mi.get_surface_override_material(i)
			looks[source.resource_name] = shown if shown != null else source
			if source.resource_name == "FP Sleeve":
				for v: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					reach = maxf(reach, (mi.transform * v - wrist).dot(back))
	check(reach > 0.6, "the sleeve runs %.2f m back from the wrist, past the elbow" % reach)
	for name: String in ["FP Glove", "FP Sleeve"]:
		check(looks.has(name), "the arm has its %s" % name)
		var mat := looks.get(name) as StandardMaterial3D
		check(mat != null and mat.albedo_texture != null, "%s keeps the pack's own texture" % name)
		check(mat != null and mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "%s is drawn from both sides" % name)
	var player := arm.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(player.has_animation("Fist") and player.get_animation("Fist").get_track_count() == 15,
			"the arm plays the engine-built poses")
	arm.free()


func test_a_free_hand_turns_its_forearm_to_the_shoulder() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0.2, -0.2, -0.42)
	Hands.attach(holder, "pistol", Hands.GUNS)
	var left := holder.get_node("Hand_L") as Node3D
	Hands.reaim(holder, Basis())
	var on_grip := left.basis
	Hands.set_target(left, Vector3(-0.05, 0.02, -0.03), Vector3(deg_to_rad(72), deg_to_rad(-10), deg_to_rad(-18)))
	Hands.reaim(holder, Basis())
	var hand_cam := holder.position + left.position
	var want := (Vector3(Hands.SHOULDER["left"]) - hand_cam).normalized()
	var forearm := (left.basis * Hands.FOREARM).normalized()
	check(forearm.dot(want) > 0.99, "off the grip, the left forearm runs back to the left shoulder (dot %.3f)" % forearm.dot(want))
	Hands.clear_target(left)
	Hands.reaim(holder, Basis())
	check(left.basis.is_equal_approx(on_grip), "back on the grip it holds exactly as before")
	holder.free()


## V39 (Emmitt: "the left hand should be palm up and the arm is floating"): under a long gun's fore-end the left
## hand cradles it palm-up with the forearm running back and down to the left; it keeps that sliding along the
## barrel (the shotgun's pump) and lets go of it when it leaves the barrel's line (a reload).
func test_long_guns_rest_in_a_palm_up_cradle() -> void:
	for gun: String in ["hunting_rifle", "sks", "shotgun", "crossbow"]:
		var holder := Node3D.new()
		holder.position = Vector3(0.2, -0.25, -0.5)
		Hands.attach(holder, gun, Hands.GUNS)
		var left := holder.get_node("Hand_L") as Node3D
		var grip: Vector3 = left.get_meta("grip_position")
		Hands.set_target(left, grip, Vector3.ZERO)
		Hands.reaim(holder, Basis())
		var cradle: Dictionary = Hands.CRADLES[gun]
		check((left.basis * Vector3.RIGHT).normalized().dot(Vector3.UP) > 0.85, "%s: the left palm faces up" % gun)
		var palm := (cradle["palm"] as Vector3).normalized()
		var along := ((cradle["wrist"] as Vector3) - palm * (cradle["wrist"] as Vector3).dot(palm)).normalized()
		check((left.basis * Hands.FOREARM).normalized().dot(along) > 0.99, "%s: the hand runs back and off to the left" % gun)
		var forearm := _forearm(left)
		check(forearm.dot((cradle["forearm"] as Vector3).normalized()) > 0.99 and forearm.x < -0.3 and forearm.y < -0.2 and forearm.z > 0.3,
				"%s: from a bent wrist the forearm runs back, left and down to the elbow (%s)" % [gun, forearm])
		var cradled := left.basis
		Hands.set_target(left, grip + Vector3(0, 0, 0.1), Vector3.ZERO)
		Hands.reaim(holder, Basis())
		check(left.basis.is_equal_approx(cradled), "%s: sliding along the barrel keeps the cradle" % gun)
		Hands.set_target(left, grip + Vector3(0, -0.12, 0.05), Vector3(1.2, 0, 0))
		Hands.reaim(holder, Basis())
		check(not left.basis.is_equal_approx(cradled), "%s: off the barrel's line it lets go of the cradle" % gun)
		check(_forearm(left).dot((left.basis * Hands.FOREARM).normalized()) > 0.99, "%s: and its wrist is straight again" % gun)
		holder.free()
	var pistol := Node3D.new()
	Hands.attach(pistol, "pistol", Hands.GUNS)
	check(not (pistol.get_node("Hand_L") as Node3D).has_meta("cradle"), "a pistol's left hand still wraps the grip")
	pistol.free()


## 2026-12-15 (Emmitt: "Fix it first", of the fingertips that came out through the rifle's and the shotgun's stocks):
## hands hold a long gun from the outside. The grip that fits a 34 mm handle closed straight through a stock twice as
## wide, and two of the left hands sat up to 30 mm deep in the fore-end. Every long gun at rest, both gloves skinned
## as the game skins them: no point more than 3 mm inside the gun, the palm on it and the gripping fingertips at it.
func test_both_hands_hold_a_long_gun_from_outside() -> void:
	if not ResourceLoader.exists(ARM):
		return
	for gun: String in ["hunting_rifle", "sks", "shotgun", "crossbow"]:
		var holder := (load(Shooter.MODELS[gun]) as PackedScene).instantiate() as Node3D
		var solids := _solids(holder)
		check(_into(solids, Hands.GUNS[gun]["right"][0] + Vector3(0, 0, 0.12)) > 0.0, "%s: the probe finds the middle of the stock inside" % gun)
		check(_into(solids, Vector3(0, 0.3, 0)) < 0.0, "%s: and the air above it outside" % gun)
		Hands.attach(holder, gun, Hands.GUNS)
		tree.root.add_child(holder)
		for hand_name: String in ["Hand_R", "Hand_L"]:
			var hand := holder.get_node(hand_name) as Node3D
			var sk := hand.get_node(Hands.SKELETON_PATH) as Skeleton3D
			var player := hand.find_child("AnimationPlayer", true, false) as AnimationPlayer
			Hands.reaim(holder, Basis())
			await _bends_after(sk, player.get_animation(String(hand.get_meta("cradle_pose", "Grip"))))
			var deep := 0
			var deepest := 0.0
			var nearest := {}
			for vertex: Array in _skinned(hand, sk):
				var into := _into(solids, hand.transform * (vertex[0] as Vector3)) * 1000.0
				deepest = maxf(deepest, into)
				deep += 1 if into > 3.0 else 0
				nearest[vertex[1]] = minf(float(nearest.get(vertex[1], INF)), absf(into))
			var who := "%s %s" % [gun, "right" if hand_name == "Hand_R" else "left"]
			check(deep == 0, "%s: no part of the glove goes into the gun (%d points do, the deepest %.1f mm)" % [who, deep, deepest])
			for bone: String in ["Hand", "Middle3", "Ring3", "Pinky3"]:
				check(float(nearest.get(bone, INF)) < 6.0, "%s: its %s rests on the gun (%.1f mm off)"
						% [who, "palm" if bone == "Hand" else bone, float(nearest.get(bone, INF))])
		holder.queue_free()


func test_pistol_and_bolt_finger_contacts() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var pistol := Node3D.new()
	Hands.attach(pistol, "pistol", Hands.GUNS)
	tree.root.add_child(pistol)
	Hands.reaim(pistol, Basis())
	var right := pistol.get_node("Hand_R") as Node3D
	var left := pistol.get_node("Hand_L") as Node3D
	var held := [right.transform, left.transform]
	Hands.reaim(pistol, Basis.from_euler(Vector3(-0.28, 0.8, 0.43)))
	check(right.transform.is_equal_approx(held[0]) and left.transform.is_equal_approx(held[1]),
			"turning the pistol keeps both palms anchored")
	for hand: Node3D in [right, left]:
		var sk := hand.get_node(Hands.SKELETON_PATH) as Skeleton3D
		var player := hand.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var hold := "Sidearm" if hand == right else "Support"
		eq(hand.get_meta("cradle_pose"), hold, "different firing and support fingers")
		player.stop()
		await _bends_after(sk, player.get_animation(hold))
		var near_trigger := INF
		var buried := 0
		for row: Array in _skinned(hand, sk):
			var point := hand.transform * (row[0] as Vector3)
			if row[1] == "Index3":
				near_trigger = minf(near_trigger, point.distance_to(Vector3(0, -0.004, 0.016)))
			# Interior of the raked grip, leaving its rounded outside edge free.
			var grip := Basis(Vector3.RIGHT, deg_to_rad(14)) * (point - Vector3(0, -0.0235, 0.0715))
			if absf(grip.x) < 0.010 and absf(grip.y) < 0.047 and absf(grip.z) < 0.017:
				buried += 1
		eq(buried, 0, hold + " stays outside the pistol grip")
		check(near_trigger < 0.009 if hand == right else near_trigger > 0.01, hold + " trigger clearance")
		if hand == right:
			await _bends_after(sk, player.get_animation("BoltGrip"))
			var distance := {"Index3": INF, "Thumb3": INF}
			for row: Array in _skinned(hand, sk):
				if distance.has(row[1]):
					distance[row[1]] = minf(distance[row[1]], (row[0] as Vector3).distance_to(Shooter.RifleBolt.CONTACT))
			for digit: String in distance:
				check(absf(distance[digit] - 0.007) < 0.002, digit + " closes on the knob")
	pistol.queue_free()


## A gun model's surfaces (wood, metal, rubber), each as [the mesh to cast rays at, its faces], in `gun`'s own space.
func _solids(gun: Node3D) -> Array:
	var out := []
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false) + ([gun] if gun is MeshInstance3D else []):
		var to_gun := gun.transform.affine_inverse() * _up_to_camera(mi)
		for i in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var faces := PackedVector3Array()
			for v: int in arrays[Mesh.ARRAY_INDEX]:
				faces.append(to_gun * verts[v])
			var solid := TriangleMesh.new()
			solid.create_from_faces(faces)
			out.append([solid, faces])
	return out


## How far (m) `p` is inside one of `solids`, along the nearest axis; negative: how far outside them all. On the way out
## of a closed part a ray leaves one face more than it enters, or one less (the rifle's wood is wound inside out).
func _into(solids: Array, p: Vector3) -> float:
	var inside := 0.0
	var outside := INF
	for solid: Array in solids:
		var mesh: TriangleMesh = solid[0]
		var faces: PackedVector3Array = solid[1]
		var left := 0
		var hit := mesh.intersect_ray(p, Vector3.RIGHT)
		while not hit.is_empty():
			var f := int(hit["face_index"]) * 3
			left += 1 if Plane(faces[f], faces[f + 1], faces[f + 2]).normal.x > 0.0 else -1
			hit = mesh.intersect_ray(hit["position"] + Vector3.RIGHT * 0.00001, Vector3.RIGHT)
		var nearest := INF
		for dir: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			hit = mesh.intersect_ray(p, dir)
			if not hit.is_empty():
				nearest = minf(nearest, p.distance_to(hit["position"]))
		if left != 0:
			inside = maxf(inside, nearest)
		outside = minf(outside, nearest)
	return inside if inside > 0.0 else -outside


## Which way a hand's forearm runs from its wrist, in the gun's space.
func _forearm(hand: Node3D) -> Vector3:
	var sk := hand.get_node(Hands.SKELETON_PATH) as Skeleton3D
	var arm := sk.get_bone_pose(sk.find_bone("Forearm"))  # a root bone: its pose is in the skeleton's space
	var wrist := arm * sk.get_bone_pose(sk.find_bone("Hand")).origin
	return (hand.basis * (arm.origin - wrist)).normalized()


## 2026-12-14: turning the hand over (palm to the handle) turned the jacket's sleeve with it, so under a cradled
## long gun its upper sleeve rose into the view's lower left as a huge tube, its open end showing. A real elbow stays
## put when the palm turns over: the sleeve twists back along the forearm (fp_arm_fps06.py untwist_sleeve). Every
## gun at the hip, both arms: no part of the sleeve in view (75 degree view, 16:9) is nearer the eye than 17 cm
## (turned with the hand, the rifle's came to 12 cm and the shotgun's to 15; the old arms' and these stay past 18).
func test_at_the_hip_the_sleeves_stay_clear_of_the_eye() -> void:
	if not ResourceLoader.exists(ARM):
		return
	var tan_v := tan(deg_to_rad(75.0) * 0.5)
	var tan_h := tan_v * 16.0 / 9.0
	for gun: String in Shooter.HOLD:
		var holder := Node3D.new()
		holder.position = Shooter.HOLD[gun]
		Hands.attach(holder, gun, Hands.GUNS)
		tree.root.add_child(holder)  # in the tree, so the bent wrists count (see _skeleton)
		Hands.reaim(holder, Basis())
		await tree.process_frame
		await tree.process_frame
		for hand_name: String in ["Hand_R", "Hand_L"]:
			var hand := holder.get_node_or_null(hand_name) as Node3D
			if hand == null:
				continue
			var sk := hand.get_node(Hands.SKELETON_PATH) as Skeleton3D
			var to_cam := _up_to_camera(sk)
			var nearest := INF
			for vertex: Array in _skinned(hand, sk, "FP Sleeve"):
				var p := to_cam * (vertex[0] as Vector3)
				if p.z < -0.05 and absf(p.y) < -p.z * tan_v and absf(p.x) < -p.z * tan_h:
					nearest = minf(nearest, -p.z)
			check(nearest > 0.17, "%s %s: the sleeve in view stays clear of the eye (nearest %.2f m)"
					% [gun, "right" if hand_name == "Hand_R" else "left", nearest])
		holder.queue_free()


## The transform from `node`'s space to the space its top ancestor stands in (a gun holder's: camera space).
func _up_to_camera(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
