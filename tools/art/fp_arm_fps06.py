"""Build Noise Floor's first-person arms from Davlet's Modular FPS Arms Pack 06 (paid, royalty-free licence).

Emmitt bought the pack on Superhive (2026-10-16). Its files are local-only under C:/projects/assets-src/fps-arms
(never in git, like the UAL motion capture; FPS06_DIR overrides the folder); only the exported arms are
committed. Variant 02a: the jacket sleeves (FPS06_Clothing_Base) and Gloves06 v01, skinned to Epic's UE5 skeleton.

Run, after tools/art/fp_arm_fps06_textures.py has prepared the textures:
    blender.exe -b --factory-startup --python tools/art/fp_arm_fps06.py

Each side (the game's right arm is the pack's _r bones) is cut from the pack's meshes, and every vertex is moved
from the pack's rest pose (arms bent in front of an Unreal camera) to the game's contract (see fp_arm_mpfb.py) by
a blend of rigid per-bone transforms: the hand by fp_arm_mpfb's palm alignment turned half a turn so the palm
faces the handle, moved forward until the handle lies across the palm just behind the knuckles and slid until the
palm rests on the 34 mm handle; the fingers and thumb ride the hand rigidly, so they keep the pack's own relaxed
shape (the game's rest pose); the forearm goes onto the Forearm bone keeping the hand's roll, and the upper arm is swung straight on
past the elbow so the sleeve runs off toward the shoulder. The sleeve then twists back the hand's half turn between wrist
and elbow (untwist_sleeve), so the elbow and upper sleeve keep the pack's own shape. Weights go onto the 17-bone contract (Forearm, Hand,
three bones a digit). The pack's own UVs and textures stay: materials "FP Glove" and "FP Sleeve", which
Hands.LOOKS leaves as made. Every measurement is taken from the re-imported GLB.

The grip round the handle is a pose the engine builds (Hands.POSE_BENDS["Grip"]), like every other hand pose.
grip_search() finds its bends on the re-imported glove with the engine's own maths (Hands.build_pose_library: the
fingers turned round the handle's axis, Hands.WRAPS; the thumb about its own curl axis) so that every segment lies
on the handle and no glove vertex goes inside it, and the build prints them as GRIP_POSE_BENDS for hands.gd.
Until 2026-12-14 (Emmitt: "still look a little janky even though we bought the pack") the glove's back rested on
the handle, the fingers were bent backwards round it here, in the mesh, and the engine bent them again for a fist
or an open hand: twice-blended knuckles thinned to tubes.
"""

import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fp_arm_mpfb as base  # noqa: E402  (palm alignment, grip chains, the 17-bone rig, poses, preview kit)

MODEL_DIR = base.MODEL_DIR
SHOT_DIR = base.SHOT_DIR
PACK = Path(os.environ.get("FPS06_DIR", "C:/projects/assets-src/fps-arms"))
FBX = PACK / "extracted" / "fbx" / "FPS06_FBX" / "FPS06_UE5" / "FPS06_Arms_Full_UE5_02a.fbx"
PREPARED = PACK / "prepared"
## The prepared textures are copied here once, shared by both arms; the GLBs point at them (export_keep_originals)
## so Godot imports each picture once, with mipmaps and compression, instead of unpacking a copy per arm.
TEXTURE_DIR = base.ROOT / "assets" / "textures" / "fp_arms"
TEXTURES = ("glove_base", "glove_normal_left", "glove_normal_right", "glove_rm", "sleeve_base", "sleeve_normal",
            "sleeve_rm")
SLEEVE_MESH = "FPS06_Clothing_Base_UE5_01_Full_01"
GLOVE_MESH = {1: "GL06_v01r_UE5", -1: "GL06_v01l_UE5"}
MATERIAL_NAMES = ["FP Glove", "FP Sleeve"]
TRIANGLE_LIMIT = 32000
## Godot-space nudge of the palm on top of the measured palm shift (x mirrored per side); 0 normally.
PALM_OFFSET = Vector((float(os.environ.get('PALM_X', 0.0)), float(os.environ.get('PALM_Y', 0.0)), float(os.environ.get('PALM_Z', 0.0))))
SKIN_BONE = {"Upper": "Forearm"}  # the straightened upper arm rides the forearm bone
HANDLE_RADIUS = 0.017  # the 34 mm handle every grip is built round (Hands' grip centre is its axis, Godot +Y)
## The handle lies across the palm just behind the knuckles, and the palm rests on it. fp_arm_mpfb's wrist target
## was set for a bare MakeHuman hand; on the bought glove it left the knuckles behind the handle (the relaxed fingers
## ran through it) and the palm 25-35 mm off it, so the fingers could only hook round it from a distance (a boxy
## fist). The whole arm moves PALM_FORWARD along the hand's length (the knuckles then level with the handle's axis),
## then slides along the palm's normal until the nearest point of the palm is PALM_GAP outside the handle.
PALM_FORWARD = float(os.environ.get("PALM_FORWARD", 0.02))
PALM_GAP = float(os.environ.get("PALM_GAP", 0.002))
_palm_shift = {}  # side -> Godot-space shift of the whole arm, measured by measure_palm_shift() before the rig
## grip_search(): every glove vertex of a digit at least GRIP_GAP outside the handle in the Grip pose, each segment's
## far part (past GRIP_FAR of its length) pulled as close to that as it goes; bends searched in GRIP_STEP degrees
## from 0 to GRIP_MAX; GRIP_SHAPE (m^2 per rad^2) breaks ties toward a real finger's proportions; the thumb kept
## THUMB_GAP off the closed index finger.
GRIP_GAP = float(os.environ.get("GRIP_GAP", 0.0015))
GRIP_FAR = 0.4
GRIP_STEP = 2.0
GRIP_MAX = 120.0
GRIP_SHAPE = float(os.environ.get("GRIP_SHAPE", 2.0e-6))
THUMB_GAP = 0.004
HINGED = ("Thumb",)  # Hands.HINGED: digits whose outer two joints bend about their own hinge
SLEEVE_UNTWIST = (0.03, 0.40)  # metres from the wrist along the forearm over which the sleeve turns back (untwist_sleeve)


def palm_hand_transform(source_armature, side):
    """fp_arm_mpfb.hand_transform moved by the measured palm shift plus PALM_OFFSET (x mirrored per side)."""
    transform, rotation, wrist_g = _original_hand_transform(source_armature, side)
    offset = _palm_shift.get(side, Vector()) + Vector((side * PALM_OFFSET.x, PALM_OFFSET.y, PALM_OFFSET.z))
    return Matrix.Translation(base.g2b(offset)) @ transform, rotation, wrist_g + offset


_mpfb_hand_transform = base.hand_transform


def turned_hand_transform(source_armature, side):
    """fp_arm_mpfb.hand_transform turned half a turn about the hand's long axis (through the wrist), so the palm faces
    the handle. fp_arm_mpfb's frame lays the pack's palm on the far side (+X on the right arm): until 2026-12-14
    the glove's back rested on the handle and every grip bent the fingers backwards round it. Turned, the index
    knuckle is at the top of the handle (+Y), the thumb on the palm side, and Hands.cradle_basis's "palm faces -X on
    the right hand" holds."""
    transform, rotation, wrist_g = _mpfb_hand_transform(source_armature, side)
    long_b = base.g2b(Vector((side * 0.105, 0.0, -0.9945)).normalized())
    turn = Matrix.Rotation(math.pi, 3, long_b)
    wrist_b = base.g2b(wrist_g)
    return (Matrix.Translation(wrist_b) @ turn.to_4x4() @ Matrix.Translation(-wrist_b) @ transform,
            turn @ rotation, wrist_g)


_original_hand_transform = turned_hand_transform
base.hand_transform = palm_hand_transform


def hand_long_g(side):
    """fp_arm_mpfb.hand_transform's target long axis of the hand, wrist to knuckles (Godot space)."""
    return Vector((side * 0.105, 0.0, -0.9945)).normalized()


def palm_normal_g(side):
    """fp_arm_mpfb.hand_transform's target palm normal (Godot space)."""
    return (side * hand_long_g(side).cross(Vector((0.0, 1.0, 0.0)))).normalized()


def measure_palm_shift(source_armature, glove, side):
    """The Godot-space shift of the whole arm: PALM_FORWARD along the hand's length, then along the palm normal until
    the palm (the glove the exported rig's Hand bone leads, within the grip's height) is PALM_GAP outside the
    handle."""
    s = base.source_side(side)
    transform, _rotation, _wrist = _original_hand_transform(source_armature, side)
    forward = hand_long_g(side) * PALM_FORWARD
    names = {group.index: group.name for group in glove.vertex_groups}
    palm = []
    for vertex in glove.data.vertices:
        summed = {}  # the weights as the exported rig merges them (validate's "led by the Hand bone")
        for item in vertex.groups:
            key = transform_key(names[item.group], s)
            if key:
                summed[SKIN_BONE.get(key, key)] = summed.get(SKIN_BONE.get(key, key), 0.0) + item.weight
        if summed and max(summed, key=summed.get) == "Hand":
            point = base.b2g(transform @ vertex.co) + forward
            if abs(point.y) < 0.06:
                palm.append(point)
    normal = palm_normal_g(side)
    centre = sum(palm, Vector()) / len(palm)
    toward = -normal if centre.dot(normal) > 0.0 else normal

    def room(t):
        return min(math.hypot(p.x + toward.x * t, p.z + toward.z * t) for p in palm) - (HANDLE_RADIUS + PALM_GAP)

    low = -0.05
    assert room(low) > 0.0
    high = low
    while room(high) > 0.0:
        low, high = high, high + 0.0025
        assert high < 0.1, "the palm never reaches the handle"
    for _ in range(32):
        middle = (low + high) / 2.0
        low, high = (middle, high) if room(middle) > 0.0 else (low, middle)
    print("PALM", "right" if side > 0 else "left", f"forward {PALM_FORWARD:.3f}",
          f"gap_before_slide {room(0.0) + PALM_GAP:.4f}", f"slide {low:.4f}", "along",
          tuple(round(c, 3) for c in toward))
    return forward + toward * low


def natural_rest_definition(source_armature, side):
    """fp_arm_mpfb.make_rest_definition with every digit riding the hand rigidly: the pack's own relaxed fingers are
    the rest pose, and the whole arm (the Forearm bone's far end too) moves with the palm shift."""
    suffix = base.source_side(side)
    source_bones = source_armature.data.bones
    hand_xform, hand_rotation, wrist_g = base.hand_transform(source_armature, side)
    shift = wrist_g - _original_hand_transform(source_armature, side)[2]
    definition = {"Forearm": (Vector((side * 0.070, -0.104, 0.424)) + shift, wrist_g, None)}
    source_hand = source_bones[f"hand_{suffix}"]
    definition["Hand"] = (base.b2g(hand_xform @ source_hand.head_local), base.b2g(hand_xform @ source_hand.tail_local),
                          "Forearm")
    chains = {}
    for digit in ("Thumb", *base.FINGERS):
        source_chain = [source_bones[base.source_name(digit, 1, suffix)].head_local.copy()]
        for index in range(1, 4):
            source_chain.append(source_bones[base.source_name(digit, index, suffix)].tail_local.copy())
        chain = [base.b2g(hand_xform @ point) for point in source_chain]
        chains[digit] = chain
        parent = "Hand"
        for index in range(3):
            name = base.output_name(digit, index + 1)
            definition[name] = (chain[index], chain[index + 1], parent)
            parent = name
    assert tuple(definition) == base.BONE_NAMES
    return definition, chains, hand_xform, hand_rotation


base.make_rest_definition = natural_rest_definition


def _radius(point):
    return math.hypot(point.x, point.z)


def engine_frames(armature):
    """Hands.finger_rest on the re-imported rig, in Godot space: per digit its three joints, the directions of the hand
    bone and of its own three bones (each bone's +Y, as the engine reads them), its curl axis, each joint's axis
    ("joint_axes": the curl axis, or a HINGED digit's own hinge for its outer two) and the bends about them, and the
    same bends measured round the handle's axis (Hands.WRAPS: "wrap", "wrap_bends")."""
    bones = armature.data.bones
    frames = {}
    for digit in ("Thumb", *base.FINGERS):
        chain = [bones[f"{digit}{index}"] for index in (1, 2, 3)]
        dirs = [base.b2g(bone.matrix_local.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
                for bone in (chain[0].parent, *chain)]
        axis = sum((dirs[j].cross(dirs[j + 1]) for j in range(3)), Vector()).normalized()
        wrap = Vector((0.0, 1.0 if axis.y >= 0.0 else -1.0, 0.0))
        joint_axes = [axis, axis, axis]
        hinge = dirs[1].cross(dirs[2]) + dirs[2].cross(dirs[3])
        if digit in HINGED and hinge.length > 0.0001:
            joint_axes = [axis, hinge.normalized(), hinge.normalized()]
        frames[digit] = {
            "heads": [base.b2g(bone.head_local) for bone in chain], "dirs": dirs, "axis": axis, "wrap": wrap,
            "joint_axes": joint_axes, "bends": [bend_about(dirs[j], dirs[j + 1], joint_axes[j]) for j in range(3)],
            "wrap_bends": [bend_about(dirs[j], dirs[j + 1], wrap) for j in range(3)]}
    return frames


def bend_about(a, b, axis):
    """Hands.bend_about: the angle (degrees) from direction a to b about `axis`, both seen along it."""
    pa = (a - axis * a.dot(axis)).normalized()
    pb = (b - axis * b.dot(axis)).normalized()
    return math.degrees(math.atan2(pa.cross(pb).dot(axis), pa.dot(pb)))


def grip_frame(frames, digit):
    """The axes Hands turns this digit's three Grip joints about, and its rest bends about them: round the handle for
    a finger, its own joint axes for the thumb."""
    frame = frames[digit]
    if digit == "Thumb":
        return frame["joint_axes"], frame["bends"]
    return [frame["wrap"]] * 3, frame["wrap_bends"]


def _turns(axis, angles):
    """(n, 3, 3) rotations about the unit `axis` by each of `angles` (radians)."""
    x, y, z = axis
    k = np.array([[0.0, -z, y], [z, 0.0, -x], [-y, x, 0.0]])
    c, s = np.cos(angles)[:, None, None], np.sin(angles)[:, None, None]
    return np.eye(3)[None] + s * k[None] + (1.0 - c) * (k @ k)[None]


def _radii(points):
    return np.hypot(points[..., 0], points[..., 2])


def close_digit(frame, axes, rest_bends, segments, thumb, keep_off=None):
    """(cost, [b1, b2, b3], closed glove points) for one digit: its bends, searched in GRIP_STEP degrees from 0 to
    GRIP_MAX, with every glove vertex its bones lead (each segment rigid with its bone while each joint turns about
    its axis in `axes`, carried by the joints before it, from `rest_bends`, as Hands.build_pose_library turns them) GRIP_GAP or more outside the handle and each
    segment's far part as near that as it goes, so every segment lies on the handle. GRIP_SHAPE prefers a finger's
    middle joint at least as bent as its knuckle and its tip following the middle joint, and the thumb near its
    relaxed bends. `keep_off`(points) may refuse a pose (the thumb against the closed index finger)."""
    floor = HANDLE_RADIUS + GRIP_GAP
    steps = np.arange(0.0, GRIP_MAX + 0.5 * GRIP_STEP, GRIP_STEP)
    axes = [np.array(axis) for axis in axes]
    heads = [np.array(head) for head in frame["heads"]]
    dirs = [np.array(direction) for direction in frame["dirs"][1:]]
    rel = [np.array(segments[k]) - heads[k] for k in range(3)]
    far = [part[(part @ dirs[k]) > GRIP_FAR * float(np.max(part @ dirs[k]))] for k, part in enumerate(rel)]
    rot1 = _turns(axes[0], np.radians(steps - rest_bends[0]))
    turn2 = _turns(axes[1], np.radians(steps - rest_bends[1]))
    turn3 = _turns(axes[2], np.radians(steps - rest_bends[2]))
    seg1 = heads[0] + np.einsum("aij,nj->ani", rot1, rel[0])
    near1 = _radii(heads[0] + np.einsum("aij,nj->ani", rot1, far[0])).min(axis=1)
    joint2 = heads[0] + rot1 @ (heads[1] - heads[0])
    best = None
    for a in np.nonzero(_radii(seg1).min(axis=1) >= floor)[0]:
        rot2 = rot1[a] @ turn2
        seg2 = joint2[a] + np.einsum("bij,nj->bni", rot2, rel[1])
        near2 = _radii(joint2[a] + np.einsum("bij,nj->bni", rot2, far[1])).min(axis=1)
        joint3 = joint2[a] + rot2 @ (heads[2] - heads[1])
        for b in np.nonzero(_radii(seg2).min(axis=1) >= floor)[0]:
            rot3 = rot2[b] @ turn3
            seg3 = joint3[b] + np.einsum("cij,nj->cni", rot3, rel[2])
            near3 = _radii(joint3[b] + np.einsum("cij,nj->cni", rot3, far[2])).min(axis=1)
            if thumb:
                shape = (np.radians(steps[a] - rest_bends[0]) ** 2 + np.radians(steps[b] - rest_bends[1]) ** 2
                         + np.radians(steps - rest_bends[2]) ** 2)
            else:
                shape = np.radians(max(0.0, steps[a] - steps[b])) ** 2 + np.radians(steps - 0.7 * steps[b]) ** 2
            cost = (near1[a] - floor) ** 2 + (near2[b] - floor) ** 2 + (near3 - floor) ** 2 + GRIP_SHAPE * shape
            cost[_radii(seg3).min(axis=1) < floor] = np.inf
            for c in np.argsort(cost)[:6]:
                if not np.isfinite(cost[c]) or (best is not None and cost[c] >= best[0]):
                    break
                closed = np.concatenate([seg1[a], seg2[b], seg3[c]])
                if keep_off is not None and not keep_off(closed):
                    continue
                best = (float(cost[c]), [float(steps[a]), float(steps[b]), float(steps[c])], closed)
                break
    return best


def grip_search(frames, glove, side):
    """Hands.POSE_BENDS["Grip"] for the re-imported arm: `glove` maps each digit bone to the glove vertices it leads
    (rest, Godot space). The four fingers close round the handle first, then the thumb, kept THUMB_GAP off the closed
    index finger."""
    bends, closed = {}, {}
    for digit in (*base.FINGERS, "Thumb"):
        axes, rest = grip_frame(frames, digit)
        keep_off = None
        if digit == "Thumb":
            index = closed["Index"][::3]

            def keep_off(points):
                return np.linalg.norm(points[::3, None, :] - index[None, :, :], axis=2).min() >= THUMB_GAP
        found = close_digit(frames[digit], axes, rest, [glove[f"{digit}{index}"] for index in (1, 2, 3)],
                            digit == "Thumb", keep_off)
        assert found is not None, ("no grip keeps the glove off the handle", digit)
        bends[digit], closed[digit] = found[1], found[2]
        print("GRIP_BENDS", "right" if side > 0 else "left", digit, found[1], "rest", [round(b, 1) for b in rest],
              f"glove_to_handle_mm {1000.0 * float(_radii(found[2]).min()):.1f}")
    return bends


def import_pack():
    """The pack's FBX with bones and vertices baked to metres, every object at identity."""
    base.clean_scene(remove_actions=True)
    for block in list(bpy.data.materials):
        bpy.data.materials.remove(block)
    for block in list(bpy.data.images):
        bpy.data.images.remove(block)
    assert FBX.is_file(), f"FPS Arms Pack 06 not found at {FBX}"
    bpy.ops.import_scene.fbx(filepath=str(FBX))
    armature = next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
    meshes = {obj.name: obj for obj in bpy.context.scene.objects if obj.type == "MESH"}
    probe_bone = armature.matrix_world @ armature.data.bones["hand_r"].head_local
    probe_vertex = {name: obj.matrix_world @ obj.data.vertices[0].co for name, obj in meshes.items()}
    # Centimetres under a 0.01-scaled armature: unparent (keeping where they are), then bake every transform.
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes.values():
        obj.select_set(True)
    bpy.context.view_layer.objects.active = next(iter(meshes.values()))
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    assert (armature.data.bones["hand_r"].head_local - probe_bone).length < 1.0e-4
    for name, obj in meshes.items():
        assert (obj.data.vertices[0].co - probe_vertex[name]).length < 1.0e-4, name
    fix_bone_ends(armature, meshes)
    return armature, meshes


def tip_centres(meshes):
    """Per fingertip bone (e.g. "index_03_r"), the middle of the glove vertices it leads: the FBX keeps no bone
    ends, and continuing the middle bone's line (as before) left out the tip's own relaxed curl."""
    sums = {}
    for glove in (meshes[GLOVE_MESH[1]], meshes[GLOVE_MESH[-1]]):
        names = {group.index: group.name for group in glove.vertex_groups}
        for vertex in glove.data.vertices:
            if vertex.groups:
                name = names[max(vertex.groups, key=lambda item: item.weight).group]
                if name[:-2].endswith("_03"):
                    total = sums.setdefault(name, [Vector(), 0])
                    total[0] += vertex.co
                    total[1] += 1
    return {name: total / count for name, (total, count) in sums.items()}


def fix_bone_ends(armature, meshes):
    """FBX keeps where each bone starts; Blender guesses its end. Point every arm and finger bone at the next joint,
    and each fingertip bone through the middle of its tip."""
    centres = tip_centres(meshes)
    bpy.ops.object.select_all(action="DESELECT")
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    bones = armature.data.edit_bones
    for bone in bones:
        bone.use_connect = False
    for s in ("l", "r"):
        def head(name):
            return bones[f"{name}_{s}"].head.copy()
        bones[f"upperarm_{s}"].tail = head("lowerarm")
        bones[f"lowerarm_{s}"].tail = head("hand")
        bones[f"hand_{s}"].tail = head("middle_01")
        for digit in ("thumb", "index", "middle", "ring", "pinky"):
            for index in (1, 2):
                bones[f"{digit}_0{index}_{s}"].tail = head(f"{digit}_0{index + 1}")
            last = bones[f"{digit}_03_{s}"]
            length = (last.head - bones[f"{digit}_02_{s}"].head).length * 0.85
            last.tail = last.head + (centres[f"{digit}_03_{s}"] - last.head).normalized() * length
    bpy.ops.object.mode_set(mode="OBJECT")


def transform_key(group_name, suffix):
    """Which rigid transform carries a vertex weighted to this pack bone (None: not this arm)."""
    if not group_name.endswith("_" + suffix):
        return None
    name = group_name[:-2]
    if name.startswith("clavicle"):
        return "Clavicle"
    if name.startswith(("upperarm", "u_biceps", "u_triceps")):
        return "Upper"
    if name.startswith(("lowerarm", "u_elbow")):
        return "Forearm"
    if name in ("hand", "u_hand_correct", "u_weapon") or name.endswith("metacarpal"):
        return "Hand"
    parts = name.split("_")
    if len(parts) == 2 and parts[0].capitalize() in ("Thumb", *base.FINGERS) and parts[1] in ("01", "02", "03"):
        return f"{parts[0].capitalize()}{int(parts[1])}"
    return None


def side_rig(source_armature, side):
    """The game armature for one side, each transform from the pack's rest to the game's rest, and the rest
    definition (Godot space)."""
    bpy.ops.object.select_all(action="DESELECT")  # build_armature's edit mode must hold only the new rig
    armature, definition, _chains, transforms = base.build_armature(source_armature, side)
    s = base.source_side(side)
    bones = source_armature.data.bones
    shoulder = bones[f"upperarm_{s}"].head_local
    elbow = bones[f"lowerarm_{s}"].head_local
    wrist = bones[f"hand_{s}"].head_local
    forearm_bone = armature.data.bones["Forearm"]
    hand_rotation = transforms["Hand"].to_3x3()
    source_dir = (wrist - elbow).normalized()
    target_dir = (forearm_bone.tail_local - forearm_bone.head_local).normalized()
    # The forearm keeps the roll the hand was given (a plain swing would twist the sleeve at the wrist).
    swing = (hand_rotation @ source_dir).rotation_difference(target_dir).to_matrix()
    forearm = (Matrix.Translation(forearm_bone.tail_local) @ (swing @ hand_rotation).to_4x4()
               @ Matrix.Translation(-wrist))
    assert (forearm @ wrist - forearm_bone.tail_local).length < 1.0e-5
    straighten = (elbow - shoulder).normalized().rotation_difference(source_dir).to_matrix().to_4x4()
    transforms["Forearm"] = forearm
    transforms["Upper"] = forearm @ Matrix.Translation(elbow) @ straighten @ Matrix.Translation(-elbow)
    return armature, definition, transforms


def cut_part(source, side, transforms, mat):
    """One side's share of a pack mesh, moved to the grip rest and weighted to the game's bones (UVs kept)."""
    s = base.source_side(side)
    names = {group.index: group.name for group in source.vertex_groups}
    obj = source.copy()
    obj.data = source.data.copy()
    obj.name = f"{source.name}_{'R' if side > 0 else 'L'}"
    bpy.context.collection.objects.link(obj)
    obj.modifiers.clear()
    keep = []
    skins = []
    for vertex in obj.data.vertices:
        shape = {}
        clavicle = 0.0
        for item in vertex.groups:
            key = transform_key(names[item.group], s)
            if key is None or item.weight <= 0.0:
                continue
            if key == "Clavicle":
                clavicle += item.weight
            else:
                shape[key] = shape.get(key, 0.0) + item.weight
        total = sum(shape.values())
        keep.append(total >= 0.5 and clavicle < 0.3)
        skin = {}
        if total > 1.0e-8:
            point = Vector()
            for key, weight in shape.items():
                point += (transforms[key] @ vertex.co) * (weight / total)
                bone = SKIN_BONE.get(key, key)
                skin[bone] = skin.get(bone, 0.0) + weight / total
            vertex.co = point
        strongest = sorted(skin.items(), key=lambda item: item[1], reverse=True)[:4]
        top = sum(weight for _bone, weight in strongest)
        skins.append({bone: weight / top for bone, weight in strongest} if top > 0.0 else {})
    obj.vertex_groups.clear()
    groups = {name: obj.vertex_groups.new(name=name) for name in base.BONE_NAMES}
    for index, skin in enumerate(skins):
        for bone, weight in skin.items():
            groups[bone].add([index], min(0.999999, weight), "REPLACE")
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    mesh.verts.ensure_lookup_table()
    drop = [face for face in mesh.faces if not all(keep[vert.index] for vert in face.verts)]
    bmesh.ops.delete(mesh, geom=drop, context="FACES")
    bmesh.ops.delete(mesh, geom=[vert for vert in mesh.verts if not vert.link_faces], context="VERTS")
    mesh.to_mesh(obj.data)
    mesh.free()
    assert obj.data.polygons, f"nothing of {source.name} on side {side}"
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.mesh.customdata_custom_splitnormals_clear()  # the pack's normals were for its own pose
    obj.data.shade_smooth()
    return obj


def untwist_sleeve(obj, armature, side):
    """Turns the sleeve back the half turn turned_hand_transform gave the hand, about the forearm (wrist to elbow):
    none at the cuff, so it still meets the glove, all of it from SLEEVE_UNTWIST[1] on. Turning a palm over twists
    the forearm; the elbow and the upper arm stay where they were, so the jacket keeps the pack's shape past the
    elbow (2026-12-14: turned with the hand, its upper sleeve bulged up into the view under a cradled rifle).
    Mirrored per side. Normals follow (cut_part left them to the shape)."""
    bones = armature.data.bones
    wrist = bones["Hand"].head_local.copy()
    axis = (bones["Forearm"].head_local - wrist).normalized()
    near, far = SLEEVE_UNTWIST
    for vertex in obj.data.vertices:
        t = min(max(((vertex.co - wrist).dot(axis) - near) / (far - near), 0.0), 1.0)
        if t > 0.0:
            turn = Matrix.Rotation(side * math.pi * t * t * (3.0 - 2.0 * t), 3, axis)
            vertex.co = wrist + turn @ (vertex.co - wrist)
    obj.data.update()
    return obj


def make_material(name, base_color, normal, rm):
    """Principled BSDF on the prepared textures, wired the way the glTF exporter maps them."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes["Principled BSDF"]

    def image(path, colour_space):
        assert path.is_file(), f"run tools/art/fp_arm_fps06_textures.py first ({path} missing)"
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(path), check_existing=True)
        node.image.colorspace_settings.name = colour_space
        return node

    links.new(image(base_color, "sRGB").outputs["Color"], bsdf.inputs["Base Color"])
    normal_map = nodes.new("ShaderNodeNormalMap")
    links.new(image(normal, "Non-Color").outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(image(rm, "Non-Color").outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
    links.new(split.outputs["Blue"], bsdf.inputs["Metallic"])
    return mat


def finish(parts, armature):
    """One mesh, FPArm, skinned to the game armature at the origin."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    mesh = bpy.context.object
    mesh.name = "FPArm"
    mesh.data.name = "FPArm"
    assert sorted(slot.material.name for slot in mesh.material_slots) == MATERIAL_NAMES
    mesh.parent = armature
    mesh.matrix_parent_inverse.identity()
    modifier = mesh.modifiers.new("Armature", "ARMATURE")
    modifier.object = armature
    modifier.use_vertex_groups = True
    modifier.use_bone_envelopes = False
    return mesh


def export_arm(side, mesh, armature):
    piece_id = "fp_arm_right" if side > 0 else "fp_arm_left"
    output = MODEL_DIR / f"{piece_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=str(output), export_format="GLB", use_selection=True,
        export_yup=True, export_apply=False, export_materials="EXPORT", export_image_format="AUTO",
        export_keep_originals=True,
        export_cameras=False, export_lights=False, export_skins=True,
        export_animations=True, export_animation_mode="ACTIONS",
        export_bake_animation=True, export_force_sampling=False, export_frame_range=True,
    )
    return piece_id, output


def copy_textures():
    import shutil
    TEXTURE_DIR.mkdir(parents=True, exist_ok=True)
    for name in TEXTURES:
        source = PREPARED / f"{name}.jpg"
        assert source.is_file(), f"run tools/art/fp_arm_fps06_textures.py first ({source} missing)"
        shutil.copyfile(source, TEXTURE_DIR / f"{name}.jpg")


def build_side(side):
    source_armature, meshes = import_pack()
    bpy.context.scene.render.fps = base.FPS
    which = "right" if side > 0 else "left"
    glove = make_material("FP Glove", TEXTURE_DIR / "glove_base.jpg", TEXTURE_DIR / f"glove_normal_{which}.jpg",
                          TEXTURE_DIR / "glove_rm.jpg")
    sleeve = make_material("FP Sleeve", TEXTURE_DIR / "sleeve_base.jpg", TEXTURE_DIR / "sleeve_normal.jpg",
                           TEXTURE_DIR / "sleeve_rm.jpg")
    _palm_shift[side] = measure_palm_shift(source_armature, meshes[GLOVE_MESH[side]], side)
    armature, _definition, transforms = side_rig(source_armature, side)
    parts = [cut_part(meshes[GLOVE_MESH[side]], side, transforms, glove),
             untwist_sleeve(cut_part(meshes[SLEEVE_MESH], side, transforms, sleeve), armature, side)]
    for obj in [source_armature, *meshes.values()]:
        bpy.data.objects.remove(obj, do_unlink=True)
    mesh = finish(parts, armature)
    base.make_actions(armature, side)
    piece_id, output = export_arm(side, mesh, armature)
    print("EXPORTED", output, f"{output.stat().st_size // 1024} KB")
    return piece_id, output


def pose_grip(armature, frames, bends):
    """The re-imported rig in the engine's Grip: Hands.build_pose_library's turn of every digit joint from its rest
    bend to the wanted one (the fingers round the handle's axis, the thumb about its own joint axes)."""
    base.reset_pose(armature)
    for digit, wants in bends.items():
        axes, rest = grip_frame(frames, digit)
        for j in range(3):
            bone = armature.data.bones[f"{digit}{j + 1}"]
            pose_bone = armature.pose.bones[bone.name]
            pose_bone.rotation_mode = "QUATERNION"
            pose_bone.rotation_quaternion = Quaternion(
                (bone.matrix_local.to_3x3().inverted() @ base.g2b(axes[j])).normalized(), math.radians(wants[j] - rest[j]))
    armature.data.pose_position = "POSE"
    bpy.context.view_layer.update()


def validate(piece_id, output, side, render=False):
    """Re-import the GLB and measure it: rig, poses, materials, the palm on the handle, the sleeve's reach; find the
    engine's Grip on it (grip_search) and measure that pose's clearance. Returns the Grip bends."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = base.FPS
    bpy.ops.import_scene.gltf(filepath=str(output))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"
              and not any(collection.name == "glTF_not_exported" for collection in obj.users_collection)]
    armatures = [obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"]
    assert len(meshes) == 1 and len(armatures) == 1, (meshes, armatures)
    mesh, armature = meshes[0], armatures[0]
    assert mesh.name == "FPArm" and armature.name == "Armature" and mesh.parent == armature
    materials = sorted(mat.name for mat in mesh.data.materials if mat)
    assert materials == MATERIAL_NAMES, materials
    mesh.data.calc_loop_triangles()
    triangles = len(mesh.data.loop_triangles)
    assert triangles < TRIANGLE_LIMIT, triangles
    bones = armature.data.bones
    assert tuple(bones.keys()) == base.BONE_NAMES, tuple(bones.keys())
    actions = sorted(action.name for action in bpy.data.actions)
    assert actions == sorted(base.ACTION_NAMES), actions
    armature.animation_data_clear()  # the importer makes one baked pose the active action, which would win at render
    armature.data.pose_position = "REST"
    bpy.context.view_layer.update()
    points = base.evaluated_points(mesh)
    glove = next(index for index, mat in enumerate(mesh.data.materials) if mat.name == "FP Glove")
    sleeve = next(index for index, mat in enumerate(mesh.data.materials) if mat.name == "FP Sleeve")
    glove_ids = {i for polygon in mesh.data.polygons if polygon.material_index == glove for i in polygon.vertices}
    sleeve_ids = {i for polygon in mesh.data.polygons if polygon.material_index == sleeve for i in polygon.vertices}
    names = {group.index: group.name for group in mesh.vertex_groups}

    def leader(i):
        groups = mesh.data.vertices[i].groups
        return names[max(groups, key=lambda item: item.weight).group] if len(groups) else "?"

    leaders = {i: leader(i) for i in glove_ids}

    palm_gap = min(_radius(points[i]) for i in glove_ids if abs(points[i].y) < 0.06 and leader(i) == "Hand")
    thickness = {}
    for digit in base.FINGERS:  # how far the glove's middle finger segment reaches from its bone line (median, most)
        a, b = base.b2g(bones[f"{digit}2"].head_local), base.b2g(bones[f"{digit}3"].head_local)
        axis = (b - a).normalized()
        found = sorted(((points[i] - a) - axis * (points[i] - a).dot(axis)).length for i in glove_ids
                       if leader(i) == f"{digit}2")
        thickness[digit] = (round(found[len(found) // 2], 4), round(found[int(len(found) * 0.95)], 4))
    wrist = base.b2g(bones["Hand"].head_local)
    back = (base.b2g(bones["Forearm"].head_local) - wrist).normalized()
    reach = max((points[i] - wrist).dot(back) for i in sleeve_ids)
    lo = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    hi = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    frames = engine_frames(armature)
    glove = {name: np.array([tuple(points[i]) for i in glove_ids if leaders[i] == name])
             for name in base.BONE_NAMES if name[-1] in "123"}
    bends = grip_search(frames, glove, side)
    pose_grip(armature, frames, bends)
    gripped = base.evaluated_points(mesh)
    handle = [i for i in glove_ids if abs(gripped[i].y) < 0.06]
    clearance = min(_radius(gripped[i]) for i in handle)
    tips = {digit: round(1000.0 * max(_radius(gripped[i]) for i in glove_ids if leaders[i] == f"{digit}3"), 1)
            for digit in ("Thumb", *base.FINGERS)}
    by_bone = {}
    for i in handle:
        if _radius(gripped[i]) < HANDLE_RADIUS:
            by_bone[leader(i)] = by_bone.get(leader(i), 0) + 1
    print("VALIDATION", piece_id)
    print("  bounds_godot", f"({lo.x:.3f},{lo.y:.3f},{lo.z:.3f})..({hi.x:.3f},{hi.y:.3f},{hi.z:.3f})")
    print("  triangles", triangles, "materials", materials, "animations", actions)
    print("  palm_to_handle_axis", f"{palm_gap:.4f}", "(handle radius", HANDLE_RADIUS, ")")
    print("  finger_half_thickness (median, 95%)", thickness)
    print("  grip_handle_clearance", f"{clearance:.4f}", "glove_vertices_inside_handle", sum(by_bone.values()),
          dict(sorted(by_bone.items())), "fingertips_farthest_from_axis_mm", tips)
    print("  sleeve_reach_behind_wrist", f"{reach:.3f}")
    assert reach > 0.45, reach
    assert palm_gap > HANDLE_RADIUS, palm_gap
    assert sum(by_bone.values()) == 0, by_bone
    if render:
        render_previews(side, armature)
    return bends


def render_previews(side, armature):
    """The engine's Grip (posed by validate) round a handle from the player's eye, and from the palm side."""
    SHOT_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    camera = base.setup_preview()
    handle = base.add_preview_prop("Grip", side)
    for name, location, target, angle in (
        ("first_person", (0.20, 0.30, 0.55), (0.0, 0.0, 0.0), 70.0),
        ("back", (0.26, -0.03, -0.30), (0.02, 0.0, 0.03), 48.0),
        ("palm", (-0.24, -0.06, -0.28), (0.0, 0.0, 0.03), 48.0),
        ("down_the_handle", (0.0, 0.42, 0.001), (0.0, 0.0, 0.0), 30.0),
    ):
        camera.data.angle_y = math.radians(angle)
        camera.location = base.g2b(location)
        base.look_at(camera, target)
        scene.render.filepath = str(SHOT_DIR / f"fp_arm_fps06_{name}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", scene.render.filepath)
    bpy.data.objects.remove(handle, do_unlink=True)


def main():
    copy_textures()
    built = {1: build_side(1), -1: build_side(-1)}
    bends = {side: validate(*built[side], side, render=side > 0) for side in (-1, 1)}
    print("GRIP_POSE_BENDS (Hands.POSE_BENDS[\"Grip\"]):", bends[1], "left arm the same:", bends[-1] == bends[1])


if __name__ == "__main__":
    main()
