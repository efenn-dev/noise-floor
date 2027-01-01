"""Smooth the wooden surface in the game's rifle GLB during the wear bake.

Use the Blender export's local space. Keep the metal from hunting_rifle.py,
both sling loops, and the small dark insert at the front. Only the wood and
soft end pad need new topology. No scene-time geometry generation.
"""
from copy import deepcopy

import numpy as np


# Silhouette and roundness keys in the artist's frame. Broader, flatter sides
# at the palm contacts. The raised cheek blends into the body of the wood.
#    depth   radius   lower    upper   exponent
WOOD = [
    (-.34975, .0105, -.0090, .017, 3.1),
    (-.346,   .0130, -.0116, .020, 3.2),
    (-.332,   .0140, -.0130, .020, 3.5),
    (-.288,   .0156, -.0168, .020, 3.6),
    (-.235,   .0170, -.0212, .020, 3.8),
    (-.171,   .0182, -.0247, .020, 4.0),
    (-.130,   .0191, -.0268, .020, 4.2),
    (-.087,   .0199, -.0290, .020, 4.2),
    (-.067,   .0200, -.0294, .018, 4.1),
    (-.010,   .0200, -.0305, .018, 4.0),
    ( .083,   .0198, -.0322, .021, 3.8),
    ( .131,   .0174, -.0361, .024, 3.4),
    ( .164,   .0164, -.0303, .022, 3.4),
    ( .189,   .0160, -.0268, .021, 3.6),
    ( .211,   .0169, -.0329, .021, 3.8),
    ( .249,   .0189, -.0504, .022, 3.7),
    ( .263,   .0194, -.0590, .028, 3.9),
    ( .276,   .0199, -.0650, .035, 4.0),
    ( .289,   .0203, -.0677, .035, 4.0),
    ( .360,   .0218, -.0756, .029, 4.1),
    ( .416,   .0223, -.0818, .024, 4.1),
    ( .517,   .0219, -.0931, .015, 4.0),
    ( .528,   .0216, -.0943, .014, 4.0),
]
# The hunter has a higher cheek and a single tapered fore-end. Keep the wrist
# and palm contacts common to both models, including the two sling anchors.
HUNTER = [
    (-.34975, .0105, -.0090, .031, 2.8),
    (-.346,   .0130, -.0116, .034, 3.1),
    (-.332,   .0140, -.0130, .035, 3.2),
    (-.288,   .0156, -.0168, .036, 3.4),
    (-.235,   .0170, -.0212, .036, 3.7),
    (-.171,   .0182, -.0247, .036, 4.0),
    (-.130,   .0191, -.0268, .035, 4.2),
    (-.087,   .0199, -.0290, .033, 4.2),
    (-.070,   .0200, -.0294, .032, 4.1),
    (-.060,   .0200, -.0295, .018, 4.1),
    *(key for key in WOOD if -.060 < key[0] < .249),
    (.249, .0189, -.0504, .025, 3.7),
    (.283, .0203, -.0610, .034, 3.2),
    (.338, .0221, -.0752, .037, 2.9),
    (.390, .0230, -.0827, .034, 2.8),
    (.416, .0230, -.0850, .031, 2.8),
    (.474, .0226, -.0890, .023, 3.2),
    (.517, .0219, -.0931, .015, 3.8),
    (.528, .0216, -.0943, .014, 4.0),
]
# Narrow upper panel with a straight top and a small shoulder along the seam.
# Leave the upper barrel and the dark bands at both ends visible.
COVER = [
    (-.331, .0106, .0190, .031, 3.4),
    (-.328, .0126, .0180, .034, 3.6),
    (-.300, .0131, .0180, .035, 3.7),
    (-.144, .0146, .0180, .035, 3.7),
    (-.121, .0146, .0180, .034, 3.6),
    (-.118, .0126, .0190, .031, 3.4),
]
PAD = [
    (.52625, .0216, -.0940, .0140, 4.0),
    (.528,   .0220, -.0948, .0141, 4.0),
    (.535,   .0220, -.0955, .0135, 4.0),
    (.539,   .0209, -.0943, .0123, 4.0),
    (.54025, .0190, -.0921, .0100, 4.0),
]
# At full aim Shooter fades the near end of the stock. A closed, recessed
# cross section just beyond that fade hides the otherwise exposed interior.
# It shares the wood material and never touches the outer silhouette.
LINING = [
    (.263, .0172, -.052, .025, 3.0),
    (.272, .0172, -.052, .025, 3.0),
]
SIDES = 32
CENTER = -.01811414


def sweep(keys, steps):
    """Monotone Hermite splines avoid overshoot in the narrowest sections."""
    rows = np.asarray(keys)
    dz = np.diff(rows[:, :1], axis=0)
    slope = np.diff(rows, axis=0) / dz
    before, after = slope[:-1], slope[1:]
    tangent = np.divide(2 * before * after, before + after, out=np.zeros_like(before),
                        where=before * after > 0)
    tangent = np.vstack((slope[0], tangent, slope[-1]))
    t = np.arange(steps)[None, :, None] / steps
    blend = t * t * (3 - 2 * t)
    points = ((1 - blend) * rows[:-1, None] + blend * rows[1:, None]
              + (t * (1 - t) * dz[:, None]) *
              ((1 - t) * tangent[:-1, None] - t * tangent[1:, None]))
    return np.vstack((points.reshape(-1, 5), rows[-1]))


def surface(keys, steps):
    z, width, low, high, power = np.split(sweep(keys, steps), 5, axis=1)
    a = np.arange(SIDES)[None, :] * (2 * np.pi / SIDES)
    scale = (abs(np.sin(a))**power + abs(np.cos(a))**power)**(-1 / power)
    x = width * np.sin(a) * scale
    y = 0.5 * (low + high - (high - low) * np.cos(a) * scale)
    if keys is WOOD or keys is HUNTER:
        # A shallow, rounded finger groove and a softened crown. The lower
        # contour still meets the support hand on the original animation.
        inset = np.clip(1 - ((z + .207) / .079)**2 - ((y - .004) / .010)**2, 0, 1)
        x *= 1 - .089 * inset**2 - .12 * np.clip((y - .013) / .033, 0, 1) * (z < -.065)
    p = np.stack((CENTER + x, y, np.broadcast_to(z, y.shape)), axis=2)
    around = np.roll(p, -1, axis=1) - np.roll(p, 1, axis=1)
    normal = np.cross(around, np.gradient(p, axis=0))
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    # Wrap the existing grain around the surface. Its seam runs under the
    # stock. The waves drift along the grain and turn around two darker knots.
    phase = .018 * np.sin(12 * z) + .007 * np.cos(29 * z + 2 * a)
    for centre, side in ((.344, 1.45), (-.146, 4.92)):
        phase += .039 * np.exp(-((z - centre) / .050)**2 - 3 * (1 - np.cos(a - side)))
    uv = np.stack((z / .43 + .36 + .016 * np.sin(2 * a + 7 * z),
                   a / (2 * np.pi) + phase), axis=2)
    # Duplicate only the UV seam. End faces have their own flat normals.
    def wrap(field):
        return np.concatenate((field, field[:, :1]), axis=1).reshape(-1, field.shape[2])
    tex = wrap(uv)
    tex[SIDES::SIDES + 1, 1] += 1
    verts, normals, coords = [wrap(p)], [wrap(normal)], [tex]
    faces = []
    for i in range(len(z) - 1):
        for j in range(SIDES):
            u = i * (SIDES + 1) + j
            v = u + SIDES + 1
            faces.extend(((u, u + 1, v), (v, u + 1, v + 1)))
    for i, sign in ((0, -1), (-1, 1)):
        base = sum(map(len, verts))
        ring = p[i, ::sign]
        verts.append(ring)
        normals.append(np.tile([0, 0, sign], (SIDES, 1)))
        coords.append(ring[:, :2] * 5)
        faces.extend((base, base + j, base + j + 1) for j in range(1, SIDES - 1))
    return (np.vstack(verts), np.vstack(normals), np.vstack(coords), np.array(faces))


def _separate_bolt(doc, data, metal):
    """Give the three connected bolt parts their own pivot in the exported GLB."""
    views, fields = doc["bufferViews"], doc["accessors"]
    streams = dict(metal["attributes"], indices=metal["indices"])
    arrays = {}
    for key, idx in streams.items():
        field = fields[idx]
        view = field["bufferView"]
        if field.get("byteOffset", 0) or "byteStride" in views[view]:
            raise ValueError("Expected packed rifle streams")
        dtype = {5121: "u1", 5123: "<u2", 5126: "<f4"}[field["componentType"]]
        arrays[key] = np.frombuffer(data[view], dtype).reshape(field["count"], -1)
    # In the centred Blender export this box isolates the side rail, lever
    # and knob. Never separate a partial face or leave a second static lever.
    x, y, z = arrays["POSITION"].T
    moving = (x > -.0063) & (y > .005) & (y < .050) & (z > .059) & (z < .142)
    faces = arrays["indices"].reshape(-1, 3)
    if moving.sum() != 628 or np.any(moving[faces].any(1) != moving[faces].all(1)):
        raise ValueError("Review bolt bounds after changing hunting_rifle.py")
    pivot = [-.0011141, .0448, .11325]
    knob = [.036, -.031, 0.]
    bolt = deepcopy(metal)
    for key, idx in streams.items():
        field = fields[idx]
        original = field["bufferView"]
        added = deepcopy(field)
        added["bufferView"] = len(views)
        views.append(deepcopy(views[original]))
        data.append(b"")
        if key == "indices":
            bolt[key] = len(fields)
        else:
            bolt["attributes"][key] = len(fields)
        fields.append(added)
        for dest, keep in ((field, ~moving), (added, moving)):
            if key == "indices":
                values = (keep.cumsum()[faces[keep[faces].all(1)]] - 1).astype(faces.dtype).reshape(-1, 1)
            else:
                values = arrays[key][keep]
            if key == "POSITION" and dest is added:
                values -= pivot
            dest["count"] = len(values)
            if "min" in dest:
                dest.update(min=values.min(0).tolist(), max=values.max(0).tolist())
            data[dest["bufferView"]] = values.tobytes()
    doc["meshes"].append(dict(name="Bolt", primitives=[bolt]))
    doc["nodes"][0]["children"] = [1]
    doc["nodes"].extend([dict(name="Bolt", mesh=1, translation=pivot, children=[2]),
                         dict(name="Knob", translation=knob)])


def sculpt(doc, buf, sks):
    """Replace complete tightly packed attribute streams, preserving all others."""
    views = doc["bufferViews"]
    accessors = doc["accessors"]
    data = [buf[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
    parts = {doc["materials"][p["material"]]["name"]: p for p in doc["meshes"][0]["primitives"]}
    # The short tab changes the export's horizontal bounds. Align both
    # models by the dark nose insert so they can share the same hand poses.
    if sks:
        shift = None
        for material in ("Gun Rubber", "Gun Metal"):
            field = accessors[parts[material]["attributes"]["POSITION"]]
            view = field["bufferView"]
            pos = np.frombuffer(data[view], "<f4").reshape(-1, 3).copy()
            if shift is None:
                tip = pos[pos[:, 2] < -.5, 0]
                shift = CENTER - (float(tip.max()) + float(tip.min())) / 2
            if abs(shift) > 1e-7:
                pos[:, 0] += shift
                field.update(min=pos.min(axis=0).tolist(), max=pos.max(axis=0).tolist())
                data[view] = pos.tobytes()
    stock = WOOD if sks else HUNTER
    for name, keys, steps in (("Gun Wood", stock, 4), ("Gun Rubber", PAD, 2)):
        part = parts[name]
        attrs = part["attributes"]
        streams = [attrs[key] for key in ("POSITION", "NORMAL", "TEXCOORD_0")] + [part["indices"]]
        fields = [accessors[i] for i in streams]
        sizes = (3, 3, 2, 3)
        if ([f["componentType"] for f in fields] != [5126, 5126, 5126, 5123] or
                any(f.get("byteOffset", 0) or "byteStride" in views[f["bufferView"]] for f in fields)):
            raise ValueError("Unexpected rifle stream layout")
        mesh = surface(keys, steps)
        if keys is stock:
            extras = [(COVER, 3), (LINING, 1)] if sks else [(LINING, 1)]
            for profile, density in extras:
                extra = surface(profile, density)
                mesh = [np.vstack((a, b)) for a, b in zip(mesh[:3], extra[:3])] + [
                    np.vstack((mesh[3], extra[3] + len(mesh[0])))]
        if keys is PAD:
            source = [np.frombuffer(data[f["bufferView"]], "<u2" if f["type"] == "SCALAR" else "<f4")
                      .reshape(-1, n) for f, n in zip(fields, sizes)]
            keep = source[0][:, 2] < 0
            triangles = source[3][keep[source[3]].all(axis=1)]
            fixed = [s[keep] for s in source[:3]] + [keep.cumsum()[triangles] - 1]
            mesh = [np.vstack((a, b)) for a, b in zip(fixed[:3], mesh[:3])] + [
                np.vstack((fixed[3], mesh[3] + keep.sum()))]
        for field, values in zip(fields, mesh):
            index = field["type"] == "SCALAR"
            values = values.astype("<u2" if index else "<f4")
            field["count"] = values.size if index else len(values)
            if "min" in field:
                field["min"] = values.min(axis=0).tolist()
                field["max"] = values.max(axis=0).tolist()
            data[field["bufferView"]] = values.tobytes()
        if "COLOR_0" in attrs:
            paint = accessors[attrs["COLOR_0"]]
            view = paint["bufferView"]
            if views[view].get("name") != "First Light II wear":
                raise ValueError("Unexpected stock paint")
            paint["count"] = len(mesh[0])
            data[view] = bytearray(paint["count"] * 4)
    if not sks and len(doc["meshes"]) == 1:
        _separate_bolt(doc, data, parts["Gun Metal"])
    buf.clear()
    for view, raw in zip(views, data):
        view.update(byteOffset=len(buf), byteLength=len(raw))
        buf.extend(raw)
        buf.extend(bytes(-len(buf) % 4))
