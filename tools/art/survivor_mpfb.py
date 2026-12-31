"""Build the co-op players' bodies: living survivors, on the zombies' base (tools/art/zombie_mpfb.py).

    blender.exe -b --factory-startup --python tools/art/survivor_mpfb.py
    blender.exe -b --factory-startup --python tools/art/survivor_mpfb.py -- --variant=small

Same MakeHuman/MPFB adult body, same compact 17 bones and the same UAL retarget as the zombies, but with whole
clothes (cut on straight lines, smoothed and given a thickness), a face, hair, a backpack and living motion
(UAL Idle/Walk/Jog/Crouch/Sword_Attack/Driving...). Exports assets/models/survivor_<variant>.glb. Pictures go to
.shots/survivor_<variant>_*.png, rendered on the CPU (no GPU work). The model faces -Y here, +Z in Godot.
"""

import math
import sys
from collections import OrderedDict
from pathlib import Path

import addon_utils
import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import zombie_mpfb as Z  # noqa: E402
from kit import material  # noqa: E402

MAX_TRIANGLES = 45000
CLIPS = OrderedDict((
    ("Idle", (1, "Idle_Loop")), ("Walk", (1, "Walk_Loop")), ("Run", (1, "Jog_Fwd_Loop")),
    ("Sprint", (1, "Sprint_Loop")),
    ("CrouchIdle", (1, "Crouch_Idle_Loop")), ("CrouchWalk", (1, "Crouch_Fwd_Loop")),
    ("Swing", (1, "Sword_Attack")), ("Interact", (1, "Interact")), ("Drive", (1, "Driving_Loop")),
    ("HitReact", (1, "Hit_Chest")), ("Death", (1, "Death01")),
))
LOOPED = {"Idle", "Walk", "Run", "Sprint", "CrouchIdle", "CrouchWalk", "Drive"}
SPEEDS = {"Walk": 1.4, "Run": 3.4, "Sprint": 6.0, "CrouchWalk": 1.0}  # m/s the feet move at speed 1 (SurvivorBody.GAITS)

MACRO = {"gender": 0.92, "age": 0.52, "muscle": 0.48, "weight": 0.50, "proportions": 0.52, "height": 0.52,
         "cupsize": 0.5, "firmness": 0.5}
VARIANTS = OrderedDict((
    ("big", {  # an open work jacket over a grey shirt
        "height": 1.80, "macro": MACRO, "head": 1.0, "top": "jacket", "hat": None,
        "colours": {"skin": (0.46, 0.27, 0.18), "hair": (0.055, 0.032, 0.018), "top": (0.10, 0.135, 0.065),
                    "shirt": (0.40, 0.40, 0.38), "trousers": (0.055, 0.085, 0.16), "shoes": (0.085, 0.045, 0.022),
                    "pack": (0.17, 0.115, 0.060), "trim": (0.035, 0.032, 0.030)},
    }),
    ("small", {  # a red hoodie and a blue cap
        "height": 1.32, "macro": {**MACRO, "gender": 0.80, "age": 0.24, "muscle": 0.42, "weight": 0.50}, "head": 1.26, "top": "hoodie", "hat": "cap",
        "colours": {"skin": (0.50, 0.30, 0.20), "hair": (0.085, 0.048, 0.024), "top": (0.50, 0.035, 0.030),
                    "shirt": (0.60, 0.60, 0.58), "trousers": (0.075, 0.115, 0.21), "shoes": (0.55, 0.55, 0.53),
                    "pack": (0.050, 0.16, 0.36), "trim": (0.55, 0.55, 0.53), "cap": (0.030, 0.11, 0.42)},
    }),
))


def build_materials(spec):
    c = spec["colours"]
    mats = {
        "skin": material("Survivor Skin", c["skin"], 0.0, 0.62),
        "hair": material("Survivor Hair", c["hair"], 0.0, 0.80),
        "white": material("Survivor Eye White", (0.78, 0.77, 0.74), 0.0, 0.30),
        "iris": material("Survivor Iris", (0.060, 0.034, 0.018), 0.0, 0.20),
        "top": material("Survivor Top", c["top"], 0.0, 0.93),
        "shirt": material("Survivor Shirt", c["shirt"], 0.0, 0.93),
        "trousers": material("Survivor Trousers", c["trousers"], 0.0, 0.93),
        "shoes": material("Survivor Shoes", c["shoes"], 0.0, 0.70),
        "pack": material("Survivor Pack", c["pack"], 0.0, 0.88),
        "trim": material("Survivor Trim", c["trim"], 0.0, 0.75),
    }
    if "cap" in c:
        mats["cap"] = material("Survivor Cap", c["cap"], 0.0, 0.88)
    return mats


def cloth(body, name, mat, offset, planes, keep, smooth=5, thick=0.007, shape=None):
    """A garment from the body's own weighted surface: cut along `planes` ((point, normal), so its hems are straight),
    keep the faces `keep(centre, scores)` wants, smooth the anatomy out of it, push it out and give it a thickness."""
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for point, normal in planes:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5,
                               plane_co=point, plane_no=normal)
    layer = bm.verts.layers.deform.verify()
    names = {group.index: group.name for group in obj.vertex_groups}
    drop = []
    for face in bm.faces:
        scores = dict.fromkeys(Z.BONE_NAMES, 0.0)
        for vert in face.verts:
            for index, value in vert[layer].items():
                scores[names[index]] += value / len(face.verts)
        if not keep(face.calc_center_median(), scores):
            drop.append(face)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    # Loose scraps (a few faces a weight threshold left behind) go.
    seen, islands = set(), []
    for start in bm.verts:
        if start in seen:
            continue
        island, stack = [], [start]
        seen.add(start)
        while stack:
            vert = stack.pop()
            island.append(vert)
            for edge in vert.link_edges:
                other = edge.other_vert(vert)
                if other not in seen:
                    seen.add(other)
                    stack.append(other)
        islands.append(island)
    biggest = max(len(island) for island in islands)
    bmesh.ops.delete(bm, geom=[v for island in islands if len(island) < biggest * 0.12 for v in island], context="VERTS")
    bm.normal_update()
    outward = {vert: vert.normal.copy() for vert in bm.verts}
    border = {vert for vert in bm.verts if vert.is_boundary}
    inner = [vert for vert in bm.verts if vert not in border]
    before = {vert: vert.co.copy() for vert in bm.verts}
    for _step in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for vert in bm.verts:
        sunk = max(0.0, (before[vert] - vert.co).dot(outward[vert]))  # smoothing never pulls cloth into the body
        vert.co += outward[vert] * (offset + sunk)
        if shape:
            shape(vert)
    if shape:  # the folds a crease of the body left behind
        for _step in range(6):
            bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for polygon in obj.data.polygons:
        polygon.material_index = 0
        polygon.use_smooth = True
    if thick:
        solid = obj.modifiers.new("Cloth", "SOLIDIFY")
        solid.thickness = thick
        solid.offset = -1.0
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=solid.name)
    return obj


def tube(name, points, radius, mat, weights, flat=1.0, sides=8, centre=None):
    """A strap or cord through `points`; `weights` is {bone: share}. `flat` squashes it along the body's outward way."""
    vertices, faces = [], []
    for i, point in enumerate(points):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        out = point - centre if centre else Vector((point.x * 0.4, point.y, 0.0))
        side = along.cross(out).normalized()
        out = side.cross(along).normalized()
        for k in range(sides):
            a = math.tau * k / sides
            vertices.append(tuple(point + side * math.cos(a) * radius + out * math.sin(a) * radius * flat))
        if i:
            a0, b0 = (i - 1) * sides, i * sides
            faces.extend((a0 + k, a0 + (k + 1) % sides, b0 + (k + 1) % sides, b0 + k) for k in range(sides))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range(len(vertices) - sides, len(vertices))))
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.materials.append(mat)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    for bone, share in weights.items():
        obj.vertex_groups.new(name=bone).add(list(range(len(vertices))), share, "REPLACE")
    for polygon in data.polygons:
        polygon.use_smooth = True
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(data)
    bm.free()
    return obj


def grow_head(body, armature, factor):
    if factor == 1.0:
        return
    pivot = armature.data.bones["Head"].head_local.copy()
    for vertex in body.data.vertices:
        share = Z.vertex_weight_map(body, vertex).get("Head", 0.0)
        vertex.co = pivot + (vertex.co - pivot) * (1.0 + (factor - 1.0) * share)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    bone = armature.data.edit_bones["Head"]
    bone.tail = bone.head + (bone.tail - bone.head) * factor
    bpy.ops.object.mode_set(mode="OBJECT")


def surface_y(body, x, z, reach=0.012):
    """The face's front (lowest y) at x, z."""
    hits = [v.co.y for v in body.data.vertices if abs(v.co.x - x) < reach and abs(v.co.z - z) < reach]
    return min(hits) if hits else min(v.co.y for v in body.data.vertices if abs(v.co.z - z) < 0.03)


def eye_centres(human, rig, floor_z, scale):
    """MakeHuman's own eyeballs (its hidden helper spheres), in the built body's space: {side: (centre, radius)}."""
    evaluated = human.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    to_rig = rig.matrix_world.inverted() @ human.matrix_world
    eyes = {}
    for side in ("l", "r"):
        index = human.vertex_groups[f"helper-{side}-eye"].index
        points = [Z.transformed_point(to_rig @ mesh.vertices[v.index].co, floor_z, scale) for v in human.data.vertices
                  if any(g.group == index and g.weight > 0.5 for g in v.groups)]
        lo = Vector([min(p[i] for p in points) for i in range(3)])
        hi = Vector([max(p[i] for p in points) for i in range(3)])
        eyes[side] = ((lo + hi) * 0.5, (hi.z - lo.z) * 0.5)
    evaluated.to_mesh_clear()
    return eyes


def add_face(body, mats, eyes, k):
    """Eyeballs behind the body's own lids, irises on them, and brows."""
    parts = []
    for side, (centre, radius) in eyes.items():
        parts.append(Z.ico_part(f"Eye {side}", tuple(centre + Vector((0.0, -radius * 0.13, 0.0))), (radius,) * 3, mats["white"], "Head", 3))
        front = centre + Vector((0.0, -radius * 1.06, 0.0))
        parts.append(Z.ico_part(f"Iris {side}", tuple(front), (radius * 0.52, radius * 0.16, radius * 0.52), mats["iris"], "Head", 2))
        away = 1 if centre.x > 0 else -1
        points = []
        for step in range(6):
            bx = centre.x + away * (-0.016 + 0.0075 * step) * k
            bz = centre.z + (0.0215 + 0.0035 * math.sin(math.pi * step / 5.0) - 0.0006 * step) * k
            points.append(Vector((bx, surface_y(body, bx, bz, 0.010 * k) - 0.0002 * k, bz)))
        parts.append(tube(f"Brow {side}", points, 0.0034 * k, mats["hair"], {"Head": 1.0}, flat=0.55, sides=6))
    return parts


def ring_on(obj, point, normal, wanted, count=32):
    """Where a plane cuts `obj`, as an even closed ring of points (the widest at each angle), and its centre."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    cut_edges = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6,
                                       plane_co=point, plane_no=normal)["geom_cut"]
    points = [v.co.copy() for v in cut_edges if isinstance(v, bmesh.types.BMVert) and wanted(v.co)]
    bm.free()
    centre = Vector([(min(p[i] for p in points) + max(p[i] for p in points)) * 0.5 for i in range(3)])
    normal = Vector(normal).normalized()
    u = normal.orthogonal().normalized() if abs(normal.z) < 0.5 else (Vector((1, 0, 0)) - normal * normal.x).normalized()
    v = normal.cross(u)
    polar = sorted((math.atan2((p - centre).dot(v), (p - centre).dot(u)) % math.tau, (p - centre).length) for p in points)
    radii = []
    for step in range(count):
        a = math.tau * step / count
        near = [r for b, r in polar if abs((b - a + math.pi) % math.tau - math.pi) < math.tau / count * 0.9]
        radii.append(max(near) if near else None)
    known = [r for r in radii if r]
    radii = [r or sum(known) / len(known) for r in radii]
    for _step in range(3):
        radii = [(radii[i - 1] + 2 * r + radii[(i + 1) % count]) * 0.25 for i, r in enumerate(radii)]
    return [centre + (u * math.cos(math.tau * i / count) + v * math.sin(math.tau * i / count)) * r
            for i, r in enumerate(radii)], centre


def band(name, ring, centre, grow, radius, mat, weights, flat=1.0, only=None):
    """A rolled edge round a ring_on ring (`only` keeps a stretch of it: a test on each point)."""
    points = [p + (p - centre).normalized() * grow for p in ring]
    if only:
        start = next(i for i in range(len(points)) if not only(points[i - 1]) and only(points[i]))
        points = [p for p in points[start:] + points[:start] if only(p)]
    else:
        points = points + points[:1]
    return tube(name, points, radius, mat, weights, flat=flat, centre=centre)


def make_shoe(name, foot, s, mats, bone):
    """A trainer lofted round the foot: an upper with a rounded toe, on its own sole."""
    ankle = foot.head_local
    parts = []
    # along (forward of the ankle), half width, top
    upper = ((-0.072, 0.020, 0.060), (-0.064, 0.036, 0.074), (-0.030, 0.043, 0.112), (0.020, 0.044, 0.118),
             (0.060, 0.045, 0.098), (0.105, 0.049, 0.080), (0.150, 0.050, 0.066), (0.185, 0.044, 0.056), (0.208, 0.026, 0.044))
    around = 14

    def loft(part, sections, bottom, power, mat):
        vertices, faces = [], []
        for along, half, height in sections:
            for i in range(around):
                a = math.tau * i / around
                cx, cz = math.cos(a), math.sin(a)
                x = half * math.copysign(abs(cx) ** power, cx)
                z = (bottom + height) * 0.5 + (height - bottom) * 0.5 * math.copysign(abs(cz) ** power, cz)
                vertices.append((ankle.x + x * s, ankle.y - along * s, z * s))
        for j in range(len(sections) - 1):
            for i in range(around):
                n = (i + 1) % around
                faces.append((j * around + i, (j + 1) * around + i, (j + 1) * around + n, j * around + n))
        faces.append(tuple(range(around)))
        faces.append(tuple(reversed(range(len(vertices) - around, len(vertices)))))
        data = bpy.data.meshes.new(part)
        data.from_pydata(vertices, [], faces)
        bm = bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(data)
        bm.free()
        obj = bpy.data.objects.new(part, data)
        bpy.context.collection.objects.link(obj)
        return Z.weighted_primitive(obj, mat, bone)

    parts.append(loft(name, upper, 0.012, 0.75, mats["shoes"]))
    sole = [(along * 1.03, half + 0.005, 0.030) for along, half, _top in upper]
    parts.append(loft(f"{name} Sole", sole, 0.0, 0.45, mats["trim"]))
    for i, along in enumerate((0.048, 0.072, 0.096)):
        top = (0.105, 0.094, 0.084)[i]
        parts.append(Z.box_part(f"{name} Lace {i}", (ankle.x, ankle.y - along * s, top * s), (0.052 * s, 0.009 * s, 0.006 * s),
                                mats["trim"], bone, bevel=0.002 * s, rotation=(math.radians(24), 0, 0)))
    return parts


def add_backpack(armature, spec, mats, garment):
    """A school-size pack whose straps lie on the top garment itself (found by rays from inside the chest)."""
    s = spec["height"] / 1.80
    neck_z = armature.data.bones["Neck"].head_local.z
    tree = BVHTree.FromPolygons([v.co for v in garment.data.vertices], [p.vertices for p in garment.data.polygons])

    def skin(origin, direction, lift):
        origin, direction = Vector(origin), Vector(direction).normalized()
        best = None
        for _hit in range(6):  # the outermost layer near here: the cloth has an inside and an outside
            hit, _normal, _index, _distance = tree.ray_cast(origin if best is None else best + direction * 1e-4, direction, 0.03 if best else 1.0)
            if hit is None:
                break
            best = hit
        return best + direction * lift if best else None

    core_z = neck_z - 0.17 * s
    back = max(skin((x * s, 0, z), (0, 1, 0), 0.0).y for x in (-0.08, 0.0, 0.08) for z in (core_z, core_z - 0.12 * s))
    mid = Vector((0.0, back + 0.066 * s, neck_z - 0.215 * s))
    parts = [
        Z.box_part("Pack", tuple(mid), (0.29 * s, 0.135 * s, 0.40 * s), mats["pack"], "Chest", bevel=0.040 * s),
        Z.box_part("Pack Pocket", (0, mid.y + 0.075 * s, mid.z - 0.075 * s), (0.215 * s, 0.050 * s, 0.180 * s),
                   mats["pack"], "Chest", bevel=0.022 * s),
        Z.box_part("Pack Flap", (0, mid.y + 0.006 * s, mid.z + 0.150 * s), (0.300 * s, 0.150 * s, 0.110 * s),
                   mats["pack"], "Chest", bevel=0.036 * s),
        Z.box_part("Pack Buckle", (0, mid.y + 0.082 * s, mid.z + 0.098 * s), (0.032 * s, 0.010 * s, 0.046 * s),
                   mats["trim"], "Chest", bevel=0.004 * s),
    ]
    for side in (-1, 1):
        x = side * 0.112 * s
        points = [Vector((x * 0.8, back + 0.020 * s, neck_z - 0.040 * s))]
        for degrees in range(50, 206, 10):  # over the shoulder (90 = straight up) and down the front
            a = math.radians(degrees)
            hit = skin((x * (1.0 + 0.10 * max(0.0, (degrees - 120) / 80.0)), 0.0, core_z), (0, math.cos(a), math.sin(a)), 0.009 * s)
            if hit:
                points.append(hit)
        low = points[-1].z
        for degrees in (55, 30, 5, -20, -45):  # then round the ribs, under the arm, to the pack
            a = math.radians(degrees)
            hit = skin((0, 0, low - 0.03 * s), (side * math.cos(a), -math.sin(a), 0), 0.009 * s)
            if hit and abs(hit.x) < 0.24 * s:
                points.append(hit)
        points.append(Vector((side * 0.12 * s, back + 0.03 * s, low - 0.04 * s)))
        for _step in range(3):
            points = [points[0]] + [(o + p * 2 + n) * 0.25 for o, p, n in zip(points, points[1:], points[2:])] + [points[-1]]
        parts.append(tube(f"Strap {side}", points, 0.020 * s, mats["trim"], {"Chest": 1.0}, flat=0.40, centre=Vector((0, 0, core_z))))
    return parts, skin


def dress(body, armature, spec, mats, eyes):
    bones = armature.data.bones
    s = spec["height"] / 1.80
    up = Vector((0, 0, 1))
    hips_z = bones["Hips"].head_local.z
    neck_z = bones["Neck"].head_local.z
    ankle_z = bones["Foot.L"].head_local.z
    score = Z.score
    hoodie = spec["top"] == "hoodie"
    parts = [body]

    wrists = {}
    for side in ("L", "R"):
        arm = bones[f"LowerArm.{side}"]
        along = (arm.tail_local - arm.head_local).normalized()
        wrists[side] = (arm.head_local + (arm.tail_local - arm.head_local) * 0.93, along)

    def on_arm(scores):
        return score(scores, "UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R", "Hand.L", "Hand.R") > 0.30

    def past_cuff(centre):
        point, along = wrists["L" if centre.x > 0 else "R"]
        return (centre - point).dot(along)

    # The neckline: a plane tipped forward, lower at the throat than at the nape.
    neck = Vector((0, bones["Neck"].head_local.y, neck_z + 0.022 * s))
    tip = Vector((0, -0.62, 1)).normalized()

    def under_neck(centre):
        return (centre - neck).dot(tip) < 0.0

    # Trousers: waist to ankle, hanging straight from the knee.
    waist, cuff = hips_z + 0.040 * s, ankle_z - 0.004 * s

    def hang(vert):
        side = "L" if vert.co.x > 0 else "R"
        for bone, wide in ((bones[f"UpperLeg.{side}"], 0.092), (bones[f"LowerLeg.{side}"], 0.086)):
            a, b = bone.head_local, bone.tail_local
            t = (vert.co - a).dot(b - a) / (b - a).length_squared
            if (0.35 if wide > 0.09 else 0.0) < t < 1.2:
                axis = a + (b - a) * t
                out = Vector((vert.co.x - axis.x, vert.co.y - axis.y, 0))
                if 1e-6 < out.length < wide * s:
                    vert.co += out.normalized() * (wide * s - out.length) * 0.85
                break

    parts.append(cloth(body, "Trousers", mats["trousers"], 0.012 * s, [((0, 0, waist), up), ((0, 0, cuff), up)],
                       lambda c, w: cuff < c.z < waist and not on_arm(w), shape=hang))

    # The top hangs from the chest over the hips as one round skirt, not round each thigh.
    hem = hips_z - (0.050 if not hoodie else 0.035) * s
    slack = hips_z + 0.14 * s
    hips = [v.co for v in body.data.vertices if abs(v.co.z - (hips_z - 0.01 * s)) < 0.03 * s and abs(v.co.x) < 0.24 * s]
    wide = max(abs(co.x) for co in hips)
    front, rear = min(co.y for co in hips), max(co.y for co in hips)

    def skirt(room):
        def shape(vert):
            t = min(1.0, max(0.0, (slack - vert.co.z) / (slack - hem)))
            if t <= 0.0 or abs(vert.co.x) > wide * 1.35:
                return
            t = t * t * (3 - 2 * t)
            middle = (front + rear) * 0.5
            a = math.atan2((vert.co.y - middle) / ((rear - front) * 0.5), vert.co.x / wide)
            square = [math.copysign(abs(f(a)) ** 0.72, f(a)) for f in (math.cos, math.sin)]  # a rounded box: room for both thighs
            goal = Vector((square[0] * (wide + room), middle + square[1] * ((rear - front) * 0.5 + room), vert.co.z))
            vert.co = vert.co.lerp(goal, t)
        return shape

    def ride_hips(obj):
        """Below the waist the cloth follows the hips, and the thighs only a little."""
        hips_group = obj.vertex_groups["Hips"]
        for vertex in obj.data.vertices:
            weights = Z.vertex_weight_map(obj, vertex)
            for name in ("UpperLeg.L", "UpperLeg.R"):
                if weights.get(name, 0.0) > 0.0:
                    obj.vertex_groups[name].add([vertex.index], weights[name] * 0.35, "REPLACE")
                    weights["Hips"] = weights.get("Hips", 0.0) + weights[name] * 0.65
                    hips_group.add([vertex.index], weights["Hips"], "REPLACE")
        return obj

    cuffs = [(tuple(point), tuple(along)) for point, along in wrists.values()]

    def top_region(c, w):
        if on_arm(w):
            return past_cuff(c) < 0.0
        return c.z > hem and under_neck(c)

    neck_ring, neck_mid = ring_on(body, neck, tip, lambda co: abs(co.x) < 0.13 * s)
    neck_weights = {"Chest": 0.7, "Neck": 0.3}
    planes = [((0, 0, hem), up), (tuple(neck), tuple(tip))] + cuffs
    if hoodie:
        top = ride_hips(cloth(body, "Hoodie", mats["top"], 0.020 * s, planes, top_region, smooth=8, thick=0.009 * s, shape=skirt(0.030 * s)))
        parts.append(band("Neck Rib", neck_ring, neck_mid, 0.014 * s, 0.013 * s, mats["top"], neck_weights))
        hem_ring, hem_mid = ring_on(top, (0, 0, hem + 0.004 * s), up, lambda co: abs(co.x) < wide * 1.4)
        rib = band("Hem Rib", hem_ring, hem_mid, -0.004 * s, 0.022 * s, mats["top"], {"Hips": 1.0}, flat=0.45)
        parts.append(rib)
    else:
        shirt_hem = hips_z - 0.030 * s
        parts.append(ride_hips(cloth(body, "Shirt", mats["shirt"], 0.012 * s, [((0, 0, shirt_hem), up), (tuple(neck), tuple(tip))],
                                     lambda c, w: c.z > shirt_hem and not on_arm(w) and under_neck(c) and (c.y < 0.0 or c.z > neck_z), shape=skirt(0.016 * s))))
        parts.append(band("Shirt Neck", neck_ring, neck_mid, 0.008 * s, 0.008 * s, mats["shirt"], neck_weights))
        gap = 0.058 * s
        top = ride_hips(cloth(body, "Jacket", mats["top"], 0.023 * s, planes + [((gap, 0, 0), (1, 0, 0)), ((-gap, 0, 0), (1, 0, 0))],
                              lambda c, w: top_region(c, w) and not (c.y < 0 and abs(c.x) < gap), smooth=7, thick=0.009 * s,
                              shape=skirt(0.034 * s)))
        parts.append(band("Jacket Collar", neck_ring, neck_mid, 0.020 * s, 0.024 * s, mats["top"], neck_weights, flat=0.36,
                          only=lambda p: p.y > neck_mid.y - 0.030 * s))
    parts.append(top)
    for side, (point, along) in wrists.items():
        ring, middle = ring_on(body, point - along * 0.012 * s, along, lambda co, p=point: (co - p).length < 0.09 * s, 20)
        parts.append(band(f"Cuff {side}", ring, middle, 0.016 * s, 0.016 * s, mats["top"], {f"LowerArm.{side}": 1.0}, flat=0.6))

    for side, name in ((1, "Foot.L"), (-1, "Foot.R")):
        parts.extend(make_shoe(f"Shoe {side}", bones[name], s, mats, name))

    pack, skin = add_backpack(armature, spec, mats, top)
    parts.extend(pack)
    if hoodie:
        nape = max(p.y for p in neck_ring)
        parts.append(Z.ico_part("Hood", (0, nape + 0.022 * s, neck_z + 0.030 * s), (0.105 * s, 0.045 * s, 0.050 * s), mats["top"], "Chest", 3))
        for side in (-1, 1):
            cord = [skin((side * 0.028 * s, 0, neck_z - d * s), (0, -1, 0), 0.003 * s) for d in (0.035, 0.06, 0.085, 0.11, 0.135)]
            parts.append(tube(f"Cord {side}", [p for p in cord if p], 0.0045 * s, mats["trim"], {"Chest": 1.0}, sides=6))

    top_z = max(v.co.z for v in body.data.vertices)
    k = spec["head"] * s
    parts.extend(add_face(body, mats, eyes, k))

    # Hair: cut clean over the brow and behind the ears, longer and lifted at the front.
    head_y = sum(v.co.y for v in body.data.vertices if v.co.z > top_z - 0.05 * k) / max(1, sum(1 for v in body.data.vertices if v.co.z > top_z - 0.05 * k))
    brow, nape_z, behind = top_z - 0.056 * k, top_z - 0.170 * k, head_y + 0.030 * k

    half = max(abs(v.co.x) for v in body.data.vertices if v.co.z > brow)
    temple, ear = head_y - 0.040 * k, top_z - 0.092 * k

    def scalp(c, w):
        return score(w, "Head") > 0.5 and (c.z > brow or abs(c.x) < half * 0.97 and c.y > behind and c.z > nape_z or c.y > temple and c.z > ear)

    def locks(vert):
        lift = min(1.0, max(0.0, (vert.co.z - brow) / (0.05 * k)))
        front_lift = min(1.0, max(0.0, (head_y - vert.co.y) / (0.08 * k)))
        vert.co.z += lift * (0.010 + 0.012 * front_lift) * k
        vert.co += Vector((vert.co.x, vert.co.y - head_y, 0)).normalized() * 0.0028 * k * math.sin(95 * vert.co.x / k + 40 * vert.co.y / k)

    hair = cloth(body, "Hair", mats["hair"], 0.009 * k, [((0, 0, brow), up), ((0, behind, 0), (0, 1, 0)), ((0, 0, nape_z), up), ((0, temple, 0), (0, 1, 0)), ((0, 0, ear), up)],
                 scalp, smooth=4, thick=0.006 * k, shape=None if spec["hat"] else locks)
    parts.append(hair)
    if spec["hat"] == "cap":
        centre, radii = Z.head_fit(body, [hair], top_z - 0.050 * k, 0.005 * k)
        parts.extend(Z.make_hat_dome("Cap Crown", centre, radii, mats["cap"], "Head"))
        rim = [Vector((centre.x + radii.x * math.cos(math.tau * i / 32), centre.y + radii.y * math.sin(math.tau * i / 32),
                       centre.z + 0.003 * k)) for i in range(33)]
        parts.append(tube("Cap Band", rim, 0.0045 * k, mats["cap"], {"Head": 1.0}))
        parts.append(cap_bill(centre, radii, k, mats["cap"]))
        parts.append(Z.ico_part("Cap Button", (centre.x, centre.y, centre.z + radii.z), (0.009 * k,) * 2 + (0.005 * k,),
                                mats["trim"], "Head", 2))

    # Skin nobody can see goes: nothing left to poke through the cloth.
    names = {group.index: group.name for group in body.vertex_groups}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    layer = bm.verts.layers.deform.verify()
    hidden = []
    for face in bm.faces:
        scores = dict.fromkeys(Z.BONE_NAMES, 0.0)
        for vert in face.verts:
            for index, value in vert[layer].items():
                scores[names[index]] += value / len(face.verts)
        c = face.calc_center_median()
        if past_cuff(c) < -0.025 * s if on_arm(scores) else (c - neck).dot(tip) < -0.020 * s:
            hidden.append(face)
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    bm.to_mesh(body.data)
    bm.free()
    return parts


def cap_bill(centre, radii, k, mat):
    """A curved bill: an arc off the crown's front, arched across and dipping forward."""
    vertices, faces = [], []
    across, deep = 13, 5
    for level in (0.0, -0.005 * k):
        for j in range(deep):
            for i in range(across):
                a = math.radians(-90 + (i / (across - 1) - 0.5) * 112)
                side = math.cos(a)
                out = 0.072 * k * (j / (deep - 1)) * max(0.0, -math.sin(a)) ** 0.8
                vertices.append((centre.x + (radii.x - 0.004 * k) * side, centre.y + (radii.y - 0.004 * k) * math.sin(a) - out,
                                 centre.z + 0.004 * k - 0.010 * k * (j / (deep - 1)) - 0.010 * k * side * side + level))
    size = across * deep
    for j in range(deep - 1):
        for i in range(across - 1):
            a = j * across + i
            faces.append((a, a + 1, a + across + 1, a + across))
            faces.append((size + a, size + a + across, size + a + across + 1, size + a + 1))
    rim = [i for i in range(across)] + [j * across + across - 1 for j in range(1, deep)] \
        + [(deep - 1) * across + i for i in range(across - 2, -1, -1)] + [j * across for j in range(deep - 2, 0, -1)]
    for a, b in zip(rim, rim[1:] + rim[:1]):
        faces.append((a, a + size, b + size, b))
    data = bpy.data.meshes.new("Cap Bill")
    data.from_pydata(vertices, [], faces)
    obj = bpy.data.objects.new("Cap Bill", data)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(data)
    bm.free()
    return Z.weighted_primitive(obj, mat, "Head")


def relax(target, clip):
    """UAL's man stands wide and braced, and jogs bent low: ease him into an ordinary person."""
    def ease(name, change):
        bone = target.pose.bones[name]
        direction = (bone.tail - bone.head).normalized()
        Z.aim_pose_bone(bone, change(direction).normalized())
        bpy.context.view_layer.update()

    if clip.endswith("_Idle_Loop") and "Crouch" not in clip:
        before = min(target.pose.bones[n].head.z for n in ("Foot.L", "Foot.R"))
        for name in ("UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R"):
            ease(name, lambda d: Vector((d.x * 0.35, d.y * 0.6, d.z)))
        hips = target.pose.bones["Hips"]
        matrix = hips.matrix.copy()
        matrix.translation.z += before - min(target.pose.bones[n].head.z for n in ("Foot.L", "Foot.R"))
        hips.matrix = matrix
        bpy.context.view_layer.update()
    if clip.endswith(("_Idle_Loop", "_Walk_Loop")) and "Crouch" not in clip:
        for name in ("UpperArm.L", "UpperArm.R", "LowerArm.L", "LowerArm.R"):
            ease(name, lambda d: Vector((d.x * 0.55, d.y * (0.6 if "Walk" in clip else 1.0), d.z)))
        for name in ("Neck", "Head"):  # chin up
            ease(name, lambda d: Vector((d.x, d.y * 0.4, d.z)))
    if clip.endswith("Jog_Fwd_Loop"):
        for name in ("Hips", "Spine", "Chest", "Neck"):
            ease(name, lambda d: Vector((d.x, d.y * 0.6, d.z)))


def animate(armature):
    """The living clips through the zombies' retarget, without its hunch and sway; walks retimed to SPEEDS."""
    Z.CLIP_SOURCE.clear()
    Z.CLIP_SOURCE.update(CLIPS)
    Z.LOOPED.clear()
    Z.LOOPED.update(LOOPED)
    plain = Z.apply_retarget

    def relaxed(source_armature, source_action, source_frame, target):
        plain(source_armature, source_action, source_frame, target)
        relax(target, source_action.name)

    Z.apply_retarget = relaxed
    Z.layer_idle = lambda *_args: None
    Z.layer_run = lambda *_args: None
    source = Z.import_ual(Z.UAL1, "UAL1")
    sources = {1: source}
    actions = {}
    for name, (_library, clip) in CLIPS.items():
        start, end = source["actions"][clip].frame_range
        actions[name] = Z.bake_action(sources, armature, name, (end - start) / bpy.context.scene.render.fps)
    for name, speed in SPEEDS.items():
        natural = Z.baked_foot_speed(armature, actions[name])  # short legs would whirr: past this they slide a little
        Z.retime_to_speed(armature, actions[name], min(speed, natural * 1.9))
    armature.animation_data.action = None
    Z.reset_pose(armature)
    for obj in source["objects"]:
        if obj.name in bpy.data.objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    for action in list(source["actions"].values()):
        bpy.data.actions.remove(action)
    return actions


def pictures(variant, spec, armature, actions):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 6
    scene.render.resolution_x, scene.render.resolution_y = 480, 640
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.70, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.2, 0.12
    sun.rotation_euler = (math.radians(48), 0, math.radians(-34))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.lens = 62
    scene.collection.objects.link(camera)
    scene.camera = camera
    bpy.ops.mesh.primitive_plane_add(size=20)
    ground = bpy.context.object
    ground.data.materials.append(material("Preview Ground", (0.16, 0.15, 0.13), 0.0, 0.95))
    h = spec["height"]
    armature.animation_data_create()
    for name, clip, at, place, look in (
            ("front", "Idle", 0.2, (0.35, -3.9, 1.25), 0.90), ("back", "Idle", 0.2, (1.7, 3.4, 1.5), 0.90),
            ("walk", "Walk", 0.10, (3.2, -2.3, 1.2), 0.88), ("run", "Run", 0.30, (3.2, -2.3, 1.2), 0.88),
            ("face", "Idle", 0.2, (0.28, -1.15, h - 0.08), h - 0.13)):
        action = actions[clip]
        armature.animation_data.action = action
        Z.set_scene_frame(action.frame_range[0] + (action.frame_range[1] - action.frame_range[0]) * at)
        camera.location = place
        Z.look_at(camera, (0, 0, look if name == "face" else look * h / 1.80 + (0.0 if h > 1.7 else 0.03)))
        Z.render_still(Z.SHOT_DIR / f"survivor_{variant}_{name}.png")
    # The menu's picture of them (SurvivorBody.PORTRAITS): head and shoulders on nothing.
    ground.hide_render = True
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 256
    camera.location = (0.45, -1.75, h - 0.10)
    Z.look_at(camera, (0, 0, h - 0.24))
    Z.render_still(Z.ROOT / "assets" / "icons" / f"survivor_{variant}.png")


def build(variant):
    spec = VARIANTS[variant]
    Z.clean_scene()
    material.__globals__["_materials"].clear()
    bpy.context.scene.render.fps = Z.FPS
    mats = build_materials(spec)
    human_service = Z.enable_mpfb()
    human = human_service.create_human(
        mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True, feet_on_ground=False, scale=0.1,
        macro_detail_dict={**spec["macro"], "race": {"asian": 0.33, "caucasian": 0.34, "african": 0.33}})
    rig = human_service.add_builtin_rig(human, "game_engine", import_weights=True)
    floor = {}
    place = Z.transformed_point

    def noted(point, floor_z, scale):
        floor["z"] = floor_z
        return place(point, floor_z, scale)

    Z.transformed_point = noted
    body, armature, scale = Z.build_body(human, rig, spec["height"], mats["skin"])
    Z.transformed_point = place
    pivot = armature.data.bones["Head"].head_local.copy()
    eyes = {side: (pivot + (centre - pivot) * spec["head"], radius * spec["head"])
            for side, (centre, radius) in eye_centres(human, rig, floor["z"], scale).items()}
    grow_head(body, armature, spec["head"])
    parts = dress(body, armature, spec, mats, eyes)
    Z.MAX_TRIANGLES = MAX_TRIANGLES
    Z.APPROVED_MATERIALS = {mat.name for mat in mats.values()}
    survivor = Z.join_and_bind(parts, armature)
    survivor.name = survivor.data.name = "Survivor"
    bpy.data.objects.remove(human, do_unlink=True)
    bpy.data.objects.remove(rig, do_unlink=True)
    addon_utils.disable("bl_ext.blender_org.mpfb", default_set=False)
    actions = animate(armature)
    Z.output_path = lambda name: Z.MODEL_DIR / f"survivor_{name}.glb"
    path = Z.export_glb(variant, survivor, armature)
    print("SURVIVOR", variant, "triangles", len(survivor.data.loop_triangles), "bytes", path.stat().st_size)
    if Z._arg("pictures", "1") != "0":
        Z.SHOT_DIR.mkdir(exist_ok=True)
        pictures(variant, spec, armature, actions)


if __name__ == "__main__":
    asked = Z._arg("variant", "all")
    for wanted in (list(VARIANTS) if asked == "all" else [asked]):
        build(wanted)
    print("SURVIVORS DONE")
