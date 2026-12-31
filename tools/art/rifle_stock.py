"""Smooth the wooden surface in the game's rifle GLB during the wear bake.

Use the Blender model's local space. Keep all the original metal, including
both sling loops, and the small dark insert at the front. Only the wood and
soft end pad need new topology. No scene-time geometry generation.
"""
import numpy as np


# Silhouette and roundness keys in the artist's frame. Broader, flatter sides
# at the palm contacts. The raised cheek blends into the body of the wood.
#    depth   radius   lower    upper   exponent
WOOD = [
    (-.34975, .0105, -.0090, .034, 2.4),
    (-.346,   .0130, -.0116, .042, 2.7),
    (-.332,   .0140, -.0130, .046, 2.8),
    (-.288,   .0156, -.0168, .048, 3.1),
    (-.235,   .0170, -.0212, .049, 3.5),
    (-.171,   .0182, -.0247, .048, 4.0),
    (-.130,   .0191, -.0268, .046, 4.2),
    (-.107,   .0195, -.0279, .042, 4.2),
    (-.087,   .0199, -.0290, .030, 4.2),
    (-.067,   .0200, -.0294, .018, 4.1),
    (-.010,   .0200, -.0305, .018, 4.0),
    ( .083,   .0198, -.0322, .021, 3.8),
    ( .131,   .0174, -.0361, .024, 3.4),
    ( .164,   .0164, -.0303, .022, 3.4),
    ( .189,   .0160, -.0268, .021, 3.6),
    ( .211,   .0169, -.0329, .021, 3.8),
    ( .249,   .0189, -.0504, .025, 3.7),
    ( .283,   .0203, -.0610, .034, 3.2),
    ( .338,   .0221, -.0752, .037, 2.9),
    ( .390,   .0230, -.0827, .034, 2.8),
    ( .416,   .0230, -.0850, .031, 2.8),
    ( .474,   .0226, -.0890, .023, 2.9),
    ( .517,   .0219, -.0910, .016, 3.0),
    ( .528,   .0216, -.0908, .014, 3.0),
]
PAD = [
    (.52625, .0216, -.0908, .0140, 3.0),
    (.528,   .0220, -.0912, .0141, 3.0),
    (.535,   .0220, -.0927, .0130, 3.0),
    (.539,   .0209, -.0915, .0118, 3.0),
    (.54025, .0190, -.0893, .0095, 3.0),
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
    if keys is WOOD:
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


def sculpt(doc, buf):
    """Replace complete tightly packed attribute streams, preserving all others."""
    views = doc["bufferViews"]
    accessors = doc["accessors"]
    data = [buf[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
    parts = {doc["materials"][p["material"]]["name"]: p for p in doc["meshes"][0]["primitives"]}
    for name, keys, steps in (("Gun Wood", WOOD, 4), ("Gun Rubber", PAD, 2)):
        part = parts[name]
        attrs = part["attributes"]
        streams = [attrs[key] for key in ("POSITION", "NORMAL", "TEXCOORD_0")] + [part["indices"]]
        fields = [accessors[i] for i in streams]
        sizes = (3, 3, 2, 3)
        if ([f["componentType"] for f in fields] != [5126, 5126, 5126, 5123] or
                any(f.get("byteOffset", 0) or "byteStride" in views[f["bufferView"]] for f in fields)):
            raise ValueError("Unexpected rifle stream layout")
        mesh = surface(keys, steps)
        if keys is WOOD:
            lining = surface(LINING, 1)
            mesh = [np.vstack((a, b)) for a, b in zip(mesh[:3], lining[:3])] + [
                np.vstack((mesh[3], lining[3] + len(mesh[0])))]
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
    buf.clear()
    for view, raw in zip(views, data):
        view.update(byteOffset=len(buf), byteLength=len(raw))
        buf.extend(raw)
        buf.extend(bytes(-len(buf) % 4))
