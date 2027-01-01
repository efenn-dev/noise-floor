"""Bake wear into the original Noise Floor meshes, after Blender export.

python tools/art/weather_models.py (NumPy). Repaints in place, folds the underside
of the hard hat above the eyes and bakes a smooth rifle stock. Leaves the classic
pistol, skinning, rig and animation tracks alone. Reject unexpected formats.
"""
from pathlib import Path
import json
import struct

import numpy as np

from rifle_stock import sculpt

ROOT = Path(__file__).resolve().parents[2] / "assets" / "models"
BODIES = ("zombie", "zombie_heavy", "zombie_short", "zombie_slim", "zombie_woman")
GUNS = ("hunting_rifle", "sks", "shotgun", "crossbow")
STREAM = "First Light II wear"
WHITE = np.ones(3)


def mix(paint, mask, colour):
    return paint * (1 - np.clip(mask[:, None], 0, 1) * (WHITE - colour))


def stain(x, y, cx, cy, w, h):
    return np.exp(-((x - cx) / w) ** 2 - ((y - cy) / h) ** 2)


def resident(name, material, pos, eyes):
    x, y, z = pos.T
    phase = BODIES.index(name) * 1.39
    dy = eyes[1] - y
    mottling = np.sin(x * 71 + y * 41 + phase) * np.cos(z * 63 + y * 73)
    weather = np.sin(x * 42 + phase + 2 * np.sin(y * 8 + z * 21))
    colour = np.full_like(pos, 0.96)
    if material == "Zombie Skin":
        face = (z > eyes[2] - .06) & (abs(x) < .09)
        # Two depths of bruising. Leave Eyes alone so horde glow still works.
        socket = stain(abs(x), dy, .034, .004, .026, .024)
        mouth = stain(x, dy, .003, .076, .042, .026)
        gaunt = stain(abs(x), dy, .051, .052, .017, .039)
        colour = mix(colour, .32 - .23 * mottling, [.52, .64, .53])
        colour = mix(colour, face * socket * 1.6, [.14, .085, .14])
        colour = mix(colour, face * (mouth * 1.3 + gaunt * .78), [.31, .094, .09])
        # Uneven streak below one eye, dirty fingers and the shadow under the jaw.
        side = 1 if BODIES.index(name) % 2 else -1
        streak = stain(x + .003 * weather, dy, .036 * side, .034, .008, .043)
        colour = mix(colour, face * streak, [.45, .12, .09])
        colour = mix(colour, stain(x, dy, 0, .144, .085, .047), [.31, .33, .24])
        colour = mix(colour, (np.abs(x) - .36) * 4, [.53, .33, .27])
    elif material == "Shirt":
        hem = y - y.min()
        colour = mix(colour, .19 - .16 * mottling, [.42, .38, .32])
        colour = mix(colour, (.132 - hem + weather * .032) * 10, [.24, .16, .12])
        colour = mix(colour, stain(x, dy, 0, .175, .118, .106), [.25, .18, .12])
        front = (z > .054) & (np.abs(x) < .19)
        spill = stain(x + .022 * weather, dy, .058 * np.cos(phase), .33, .054, .19)
        colour = mix(colour, front * spill * (1.2 + .34 * mottling), [.41, .085, .062])
    elif material == "Jeans":
        colour = mix(colour, (.41 - y + .055 * weather) * 3, [.31, .19, .125])
        knee = stain(abs(x), y, .105, .48, .064, .09) * (z > 0)
        colour = mix(colour, .65 - .55 * knee + mottling * .23, [.57, .55, .57])
    elif material == "Boots":
        colour = mix(colour, (.13 - y + .015 * weather) * 10, [.3, .23, .15])
    elif material in ("Vest", "Hard Hat", "Cap", "Hair"):
        colour = mix(colour, .38 + .32 * mottling, [.53, .44, .37])
    else:
        return None
    return colour


def equipment(name, material, pos, normals):
    x, y, z = pos.T
    patina = np.cos(52 * z + 16 * np.sin(43 * x + 17 * y)) * np.sin(29 * z + 61 * y)
    edge = 1 - np.max(np.abs(normals), axis=1)
    colour = np.ones_like(pos)
    if material == "Gun Metal":
        # Lighter worn bevels against blued steel, with a little tarnish.
        shade = {"shotgun": [.50, .58, .59],
                 "hunting_rifle": [.42, .48, .55], "sks": [.46, .46, .49], "crossbow": [.33, .43, .36]}
        colour = mix(colour, .98 - edge * 4, shade[name])
        colour = mix(colour, patina * .43, [.89, .53, .35])
    elif material == "Gun Wood" and name in ("hunting_rifle", "sks"):
        # Broad patches of oil and age under the fine texture. Keep the grip
        # darker than the comb, and the thumb-worn lip a lighter honey colour.
        colour = mix(colour, .72 - .15 * patina, [.97, .79, .61])
        if name == "hunting_rifle":
            colour *= [.52, .50, .55]  # smoked walnut on the bolt action
        colour = mix(colour, .84 * stain(z, y, .201, .002, .066, .047), [.54, .48, .43])
        colour = mix(colour, .38 * stain(z, y, .347, -.018, .043, .013), [.59, .45, .35])
        colour = mix(colour, .56 * stain(z, y, -.207, .004, .070, .007), [.37, .29, .22])
        colour = mix(colour, (.006 - y) * 2.5, [.65, .52, .40])
        colour = mix(colour, (z < -.336).astype(float), [.13, .24, .32])
    elif material == "Gun Wood":
        colour = mix(colour, .75 - .25 * patina, [.95, .62, .37])
        colour = mix(colour, (.035 - y) * 5, [.43, .33, .25])
    elif material == "Gun Polymer":
        colour = mix(colour, .85 - .15 * patina, [.65, .49, .27])
    else:
        return None
    return colour


def paint(path):
    raw = path.read_bytes()
    magic, version, length, n, tag = struct.unpack_from("<4sIII4s", raw)
    if (magic, version, length, tag) != (b"glTF", 2, len(raw), b"JSON") or raw[24+n:28+n] != b"BIN\0":
        raise ValueError(path)
    doc = json.loads(raw[20:20+n])
    doc["asset"].setdefault("extras", {})["noise_floor_paint"] = "First Light II"
    buf = bytearray(raw[28+n:])
    views, accessors = doc["bufferViews"], doc["accessors"]
    split = path.stem == "hunting_rifle" and [m["name"] for m in doc["meshes"]] == ["hunting_rifle", "Bolt"]
    if len(doc["buffers"]) != 1 or (len(doc["meshes"]) != 1 and not split):
        raise ValueError(path)
    if path.stem in ("hunting_rifle", "sks"):
        sculpt(doc, buf, path.stem == "sks")

    def read(index):
        a = accessors[index]
        view = views[a["bufferView"]]
        if a["componentType"] != 5126 or a["type"] != "VEC3" or view.get("byteStride", 12) != 12:
            raise ValueError("Expected unpacked float positions/normals")
        offset = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(buf, "<f4", a["count"] * 3, offset).reshape(-1, 3).copy()

    parts = {doc["materials"][p["material"]]["name"]: p["attributes"]
             for p in doc["meshes"][0]["primitives"]}
    body = path.stem in BODIES
    if body:
        eyes = read(parts["Eyes"]["POSITION"]).mean(axis=0)
    surfaces = list(parts.items())
    if path.stem == "hunting_rifle":
        surfaces.append(("Gun Metal", doc["meshes"][1]["primitives"][0]["attributes"]))
    for material, attr in surfaces:
        pos = read(attr["POSITION"])
        if path.stem == "shotgun" and material == "Gun Metal":
            # Match the satin finish used in play. The unpainted machined
            # suppressor otherwise shares the same imported metal/roughness
            # pair and can supply an override with vertex paint disabled.
            metal = next(m for m in doc["materials"] if m["name"] == material)
            metal["pbrMetallicRoughness"]["roughnessFactor"] = 0.5
        if material == "Hard Hat":
            # The original moulding is a complete ellipsoid. Its bottom half
            # protrudes through the bridge of the nose in the idle animation.
            # Keep its upper silhouette and every original bone assignment.
            floor = eyes[1] + .020
            pos[:, 1] = np.maximum(pos[:, 1], floor)
            a = accessors[attr["POSITION"]]
            start = views[a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
            buf[start:start + pos.nbytes] = pos.tobytes()
            a["min"] = pos.min(axis=0).tolist()
        rgb = (resident(path.stem, material, pos, eyes) if body else
               equipment(path.stem, material, pos, read(attr["NORMAL"])))
        if rgb is None:
            continue
        rgba = np.full((len(pos), 4), 255, dtype="u1")
        rgba[:, :3] = np.rint(255 * np.clip(rgb, 0, 1))
        if "COLOR_0" in attr:
            view = views[accessors[attr["COLOR_0"]]["bufferView"]]
            if view.get("name") != STREAM or view["byteLength"] != rgba.nbytes:
                raise ValueError(f"Preserving artist colours on {path.name}")
            start = view["byteOffset"]
            buf[start:start + rgba.nbytes] = rgba.tobytes()
        else:
            attr["COLOR_0"] = len(accessors)
            accessors.append(dict(bufferView=len(views), componentType=5121, normalized=True,
                                  count=len(pos), type="VEC4"))
            views.append(dict(name=STREAM, buffer=0, byteLength=rgba.nbytes, byteOffset=len(buf), target=34962))
            buf.extend(rgba.tobytes())
    doc["buffers"][0]["byteLength"] = len(buf)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    out = (struct.pack("<4sIII4s", magic, 2, 28 + len(header) + len(buf), len(header), tag)
           + header + struct.pack("<I4s", len(buf), b"BIN\0") + buf)
    if out != raw:
        path.write_bytes(out)
        print("Painted", path.name)


if __name__ == "__main__":
    for model in BODIES + GUNS:
        paint(ROOT / (model + ".glb"))
