"""The conveyor family: belt (and its two curves), sloped belt, belt lift, splitter and merger. Built on kit.py.

    blender.exe -b --factory-startup --python tools/art/belts.py [-- name ...]

Everything that carries runs at DECK over the floor, so any two join level. The moving band is its own material,
"Belt Deck", which the game replaces with one that rolls (BuildView.deck_material; its picture is
tools/art/make_belt_deck.py). Bands are laid V = metres along the way items go.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import beam, box, cylinder, deg, finish, hazard_stripes, mat, material, quad, reset, strip, sweep  # noqa: E402

DECK = 0.32      # the band's top over the floor (PortView.DECK_TOP is this from the middle of a belt's box)
HALF = 0.41      # half its width
STOREY = 2.8     # BuildGrid.STOREY
LEAD = 0.3       # a slope runs level this far at each end (FactoryView.SLOPE_LEAD)
# One side rail's outline: a channel with a chamfered lip (metres right of the middle, metres over the band).
RAIL = [(0.415, -0.13), (0.494, -0.13), (0.494, 0.030), (0.480, 0.045), (0.429, 0.045), (0.415, 0.030)]
LIP = [(0.429, 0.045), (0.480, 0.045), (0.480, 0.050), (0.429, 0.050)]


def mirrored(profile):
    return [(-a, b) for a, b in reversed(profile)]


def deck_mat():
    return material("Belt Deck", (0.03, 0.032, 0.034), 0.0, 0.85)


def carrier(path, length=0.0):
    """The band, the belt coming back under it, both rails and their worn top edges, along `path`."""
    strip("Band", HALF, path, deck_mat(), length)
    sweep("Band_Under", [(-0.38, -0.175), (0.38, -0.175), (0.38, -0.01), (-0.38, -0.01)], path, mat("rubber"))
    for tag, side in (("R", lambda p: p), ("L", mirrored)):
        sweep(f"Rail_{tag}", side(RAIL), path, mat("body"))
        sweep(f"Lip_{tag}", side(LIP), path, mat("bare_edge"))


def legs(x, y, top, turn=0.0, brace=False):
    """A pair of legs under the rails at (x, y), `turn` radians round, up to height `top`."""
    c, s = math.cos(turn), math.sin(turn)
    feet = [(x + c * w, y + s * w) for w in (-0.455, 0.455)]
    for i, (fx, fy) in enumerate(feet):
        box(f"Leg_{x}_{y}_{i}", (0.07, 0.09, top), (fx, fy, top / 2), mat("body_dark"), 0.008, (0, 0, turn))
        box(f"Foot_{x}_{y}_{i}", (0.085, 0.24, 0.022), (fx, fy, 0.011), mat("bare"), 0.005, (0, 0, turn))
    box(f"Cross_{x}_{y}", (0.86, 0.06, 0.05), (x, y, min(top - 0.05, 0.13)), mat("bare"), 0.006, (0, 0, turn))
    if brace:
        a, b = feet
        for i, (p, q) in enumerate(((a, b), (b, a))):
            beam(f"Brace_{x}_{y}_{i}", (p[0], p[1], 0.18), (q[0], q[1], top - 0.12), 0.035, mat("bare"))
        box(f"Cross_Top_{x}_{y}", (0.86, 0.06, 0.05), (x, y, top - 0.06), mat("bare"), 0.006, (0, 0, turn))


def bolts(points):
    for i, (x, y, z) in enumerate(points):
        cylinder(f"Bolt_{i}", 0.016, 0.010, (x, y, z), mat("bare_edge"), 6, (0.0, deg(90), 0.0))


def roller(y, z):
    cylinder(f"Roller_{y}", 0.05, 0.80, (0.0, y, z), mat("bare_edge"), 10, (0.0, deg(90), 0.0))


def belt():
    carrier([(0.0, 1.0, DECK), (0.0, -1.0, DECK)])
    legs(0.0, 0.0, DECK - 0.10)
    for y in (0.945, -0.945):
        roller(y, DECK - 0.062)
    bolts([(x, y, DECK - 0.05) for x in (-0.495, 0.495) for y in (-0.8, -0.27, 0.27, 0.8)])
    for x in (-0.4945, 0.4945):  # a joint plate where the legs meet each rail
        box(f"Plate_{x}", (0.011, 0.20, 0.13), (x, 0.0, DECK - 0.06), mat("bare"), 0.003)
    finish("belt", (1.0, 0.4, 2.0), 1500)


def curve(side):
    """A quarter turn in from the side and out of the front (-Y). `side` +1: in from +X in Blender (the game's left)."""
    corner = (side * 1.0, -1.0)
    path = [(corner[0] - side * math.sin(a), corner[1] + math.cos(a), DECK)
            for a in (math.pi / 2 * i / 16 for i in range(17))]
    path[1:1] = [(path[0][0] - side * 0.04, path[0][1], DECK)]  # its ends square to the edges they meet
    path[-1:-1] = [(path[-1][0], path[-1][1] + 0.04, DECK)]
    carrier(path, 2.0)  # an item crosses it in the time of a straight one, so the band is laid as long
    legs(corner[0] - side * math.sin(deg(45)), corner[1] + math.cos(deg(45)), DECK - 0.10, side * deg(-45) + deg(90))
    finish("belt_curve_left" if side > 0 else "belt_curve_right", (2.0, 0.4, 2.0), 3000, centre=False)


def slope():
    high = DECK + STOREY
    path = [(0.0, 2.0, DECK), (0.0, 1.85, DECK)]
    foot, top = (2.0 - LEAD, DECK), (-2.0 + LEAD, high)
    rise = math.atan2(high - DECK, foot[0] - top[0])
    for centre, sign in ((foot, 1.0), (top, -1.0)):  # each bend rounded over 0.3 m
        for f in (-1.0, -0.4, 0.4, 1.0):
            tilt = 0.0 if (f < 0) == (sign > 0) else rise
            path.append((0.0, centre[0] - f * 0.15 * math.cos(tilt), centre[1] + f * 0.15 * math.sin(tilt)))
    path[1:2] = []
    path.append((0.0, -2.0, high))
    carrier(path, 5.0)
    roller(1.945, DECK - 0.062)
    roller(-1.945, high - 0.062)
    legs(0.0, 1.72, DECK - 0.10)
    for y in (0.35, -1.05):
        legs(0.0, y, DECK + (foot[0] - y) * math.tan(rise) - 0.13, 0.0, True)
    legs(0.0, -1.78, high - 0.12, 0.0, True)
    for x in (-0.455, 0.455):  # a long tie along each side
        beam(f"Tie_{x}", (x, 0.35, 0.30), (x, -1.78, 1.25), 0.04, mat("bare"))
    finish("belt_slope", (1.0, 3.2, 4.0), 3500)


def lift():
    dark, green, bare = mat("body_dark"), mat("body"), mat("bare")
    top = 3.8
    box("Base", (1.3, 1.3, 0.10), (0, 0, 0.05), dark, 0.015)
    for x in (-0.58, 0.58):
        for y in (-0.58, 0.58):
            box(f"Post_{x}_{y}", (0.12, 0.12, top - 0.3), (x, y, (top - 0.3) / 2 + 0.05), green, 0.015)
        # the shaft's sides: a band runs up each, gripping what's between them; a plate behind it, ribs across
        strip(f"Band_{x}", 0.40, [(x * 0.79, 0, 0.16), (x * 0.79, 0, top - 0.36)], deck_mat(), 4.8, (0, 1.0 if x > 0 else -1.0, 0))
        box(f"Side_{x}", (0.05, 1.04, top - 0.5), (x * 0.90, 0, top / 2 - 0.08), dark, 0.008)
        for i in range(6):
            box(f"Rib_{x}_{i}", (0.05, 1.04, 0.05), (x * 1.0, 0, 0.42 + i * 0.56), bare, 0.006)
    for y in (-0.58, 0.58):  # front and back stay open; a brace over and under each opening
        for z in (1.02, 2.62):
            box(f"Rail_{y}_{z}", (1.04, 0.07, 0.07), (0, y, z), green, 0.01)
        beam(f"Brace_{y}", (-0.52, y, 1.06), (0.52, y, 2.58), 0.035, bare)
        beam(f"Brace2_{y}", (0.52, y, 1.06), (-0.52, y, 2.58), 0.035, bare)
    box("Cap", (1.3, 1.3, 0.30), (0, 0, top - 0.15), green, 0.03)
    for facing, x, y in (("-Y", 0, -0.655), ("+Y", 0, 0.655)):
        hazard_stripes(f"Stripes{facing}", (x, y * 0.985, top - 0.15), 1.0, 0.13, 7, facing)
    cylinder("Motor", 0.12, 0.34, (0.34, 0.0, top - 0.42), bare, 12, (deg(90), 0, 0), 0.01)
    for z0 in (0.0, STOREY):
        for y, key in ((1.0, "input_blue"), (-1.0, "output_orange")):
            carrier([(0, y, DECK + z0), (0, y * 0.10, DECK + z0)] if y > 0 else [(0, y * 0.10, DECK + z0), (0, y, DECK + z0)])
            for x in (-0.545, 0.545):  # the painted frame round each opening
                box(f"Port_{z0}_{y}_{x}", (0.09, 0.05, 0.62), (x * 0.985, y * 0.655, z0 + 0.52), mat(key), 0.008)
            box(f"Port_{z0}_{y}", (1.15, 0.05, 0.09), (0, y * 0.655, z0 + 0.86), mat(key), 0.008)
    finish("belt_lift", (1.3, 3.8, 1.3), 5000, overhang=(0.0, 0.35))


def arrow(name, centre, angle, size, key):
    """A flat arrow on top of a box, pointing along `angle` (0 = the front, -Y)."""
    cx, cy, cz = centre
    c, s = math.cos(angle), math.sin(angle)

    def at(u, v):  # u to its right, v forward
        return (cx - u * c + v * s, cy - u * s - v * c, cz)

    w, h = size
    quad(f"{name}_Shaft", [at(-w * 0.22, -h / 2), at(w * 0.22, -h / 2), at(w * 0.22, 0.05 * h), at(-w * 0.22, 0.05 * h)], mat(key))
    quad(f"{name}_Tip", [at(-w / 2, 0.05 * h), at(w / 2, 0.05 * h), at(0.012, h / 2), at(-0.012, h / 2)], mat(key))


def router(name, outs):
    """A sorting box: an opening on each side with a short band through it, blue where things go in, orange where
    they come out, and the same as arrows on its lid. `outs`: the sides that give (0 front, 1/3 the sides, 2 back)."""
    dark, green = mat("body_dark"), mat("body")
    box("Base", (1.36, 1.36, 0.12), (0, 0, 0.06), dark, 0.02)
    box("Lid", (1.28, 1.28, 0.10), (0, 0, 0.735), green, 0.03)
    box("Lid_Rim", (1.34, 1.34, 0.05), (0, 0, 0.685), dark, 0.012)
    for x in (-0.55, 0.55):
        for y in (-0.55, 0.55):
            box(f"Corner_{x}_{y}", (0.24, 0.24, 0.56), (x, y, 0.38), green, 0.025)
            cylinder(f"Lid_Bolt_{x}_{y}", 0.028, 0.012, (x, y, 0.789), mat("bare_edge"), 6)
    box("Inside", (1.02, 1.02, 0.52), (0, 0, 0.40), mat("black"))
    for side in range(4):
        key = "output_orange" if side in outs else "input_blue"
        a = deg(90) * side
        c, s = math.cos(a), math.sin(a)

        def at(u, v, z):  # u to the right of this side's way out, v outward (side 0: the front, -Y)
            return (-u * c + v * s, -u * s - v * c, z)

        inner, outer = at(0, 0.50, DECK), at(0, 0.70, DECK)
        way = [inner, outer] if side in outs else [outer, inner]
        strip(f"Band_{side}", 0.40, way, deck_mat())
        sweep(f"Band_Under_{side}", [(-0.40, -0.16), (0.40, -0.16), (0.40, -0.008), (-0.40, -0.008)], way, mat("rubber"))
        for u in (-0.405, 0.405):
            box(f"Frame_{side}_{u}", (0.07, 0.05, 0.42), at(u, 0.66, 0.46), mat(key), 0.008, (0, 0, a))
        box(f"Frame_{side}", (0.88, 0.05, 0.07), at(0, 0.66, 0.655), mat(key), 0.008, (0, 0, a))
        arrow(f"Arrow_{side}", at(0, 0.40, 0.7915), a if side in outs else a + math.pi, (0.26, 0.34), key)
    box("Hub_Plate", (0.30, 0.30, 0.012), (0, 0, 0.786), mat("bare"), 0.004, (0, 0, deg(45)))
    finish(name, (1.4, 0.8, 1.4), 3500)


ALL = {
    "belt": belt,
    "belt_curve_left": lambda: curve(1.0),
    "belt_curve_right": lambda: curve(-1.0),
    "belt_slope": slope,
    "belt_lift": lift,
    "splitter": lambda: router("splitter", (0, 1, 3)),
    "merger": lambda: router("merger", (0,)),
}
wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(ALL)
for each in wanted:
    reset()
    ALL[each]()
