"""The railway: track (and its curve), the station with its crane, and the cart. Built on kit.py.

    blender.exe -b --factory-startup --python tools/art/railway.py [-- rail rail_curve rail_station rail_cart]

The rails' tops are RAIL_TOP over the floor everywhere, GAUGE apart, so any two squares meet. The station's two signs
(Sign_Load, Sign_Unload) and the cart's Load are parts the game shows and hides (src/world/rail_view.gd), and the cart's
wheels turn.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import beam, box, cylinder, deg, finish, hazard_stripes, lamp, mat, material, part, quad, reset, sweep  # noqa: E402

GAUGE = 0.42  # each rail this far from the middle
RAIL_TOP = 0.17
SLEEPER = 0.07  # a sleeper's height
# One rail's outline, metres from its own middle and over the floor: foot, web, head.
RAIL = [(-0.055, 0.070), (0.055, 0.070), (0.055, 0.082), (0.014, 0.096), (0.014, 0.134), (0.032, 0.146),
        (0.032, 0.166), (-0.032, 0.166), (-0.032, 0.146), (-0.014, 0.134), (-0.014, 0.096), (-0.055, 0.082)]
TREAD = [(-0.022, 0.166), (0.022, 0.166), (0.022, RAIL_TOP), (-0.022, RAIL_TOP)]  # rubbed bright by the wheels


def wood():
    return material("Weathered Wood", (0.20, 0.13, 0.075), 0.0, 0.92)


def bright():
    return material("Rail Tread", (0.55, 0.57, 0.58), 0.85, 0.28)


def rails(path):
    for tag, x in (("R", GAUGE), ("L", -GAUGE)):
        sweep(f"Rail_{tag}", [(a + x, b) for a, b in RAIL], path, material("Rail Iron", (0.135, 0.092, 0.070), 0.35, 0.80))
        sweep(f"Tread_{tag}", [(a + x, b) for a, b in TREAD], path, bright())


def sleeper(name, x, y, turn, length=1.28, width=0.20):
    box(name, (length, width, SLEEPER), (x, y, SLEEPER / 2), wood(), 0.012, (0, 0, turn))
    c, s = math.cos(turn), math.sin(turn)
    for g in (-GAUGE, GAUGE):  # a steel chair under each rail, a spike either side
        box(f"{name}_Chair_{g}", (0.19, 0.12, 0.012), (x + c * g, y + s * g, SLEEPER + 0.006), mat("bare"), 0.0, (0, 0, turn))


def straight():
    rails([(0.0, 1.0, 0.0), (0.0, -1.0, 0.0)])
    for i, (y, turn, more) in enumerate(((0.75, 0.6, 0.0), (0.25, -1.0, 0.04), (-0.25, 0.4, -0.05), (-0.75, -0.5, 0.02))):
        sleeper(f"Sleeper_{i}", more / 2, y, deg(turn), 1.28 + more)


def rail():
    straight()
    finish("rail", (1.4, 0.2, 2.0), 1200)


def rail_curve():
    """A quarter turn in from the game's left and out of the front (-Y)."""
    corner = (1.0, -1.0)
    path = [(corner[0] - math.sin(a), corner[1] + math.cos(a), 0.0) for a in (math.pi / 2 * i / 16 for i in range(17))]
    path[1:1] = [(path[0][0] - 0.03, path[0][1], 0.0)]  # its ends square to the edges they meet
    path[-1:-1] = [(path[-1][0], path[-1][1] + 0.03, 0.0)]
    rails(path)
    for i, a in enumerate((14.0, 34.7, 55.3, 76.0)):
        s, c = math.sin(deg(a)), math.cos(deg(a))
        sleeper(f"Sleeper_{i}", corner[0] - s, corner[1] + c, deg(90 + a), 1.28, 0.15)
    finish("rail_curve", (2.0, 0.2, 2.0), 2600, centre=False)


def sign(name, key, up):
    """A board over the track, painted on both faces: an arrow down into a cart (loads) or up out of it (unloads)."""
    white = material("Sign White", (0.85, 0.85, 0.80), 0.0, 0.6)
    z = 2.06
    made = [box(f"{name}_Board", (0.92, 0.05, 0.58), (0, 0, z), mat(key), 0.012)]
    for face in (-1.0, 1.0):
        y = face * 0.0275
        shapes = [[(-0.30, -0.22), (0.30, -0.22), (0.24, -0.15), (-0.24, -0.15)],  # the cart: a floor and two sides
                  [(-0.30, -0.22), (-0.24, -0.15), (-0.24, 0.02), (-0.30, 0.02)],
                  [(0.24, -0.15), (0.30, -0.22), (0.30, 0.02), (0.24, 0.02)]]
        tip, tail = (0.24, -0.08) if up else (-0.10, 0.24)
        neck = tip - 0.16 if up else tip + 0.16
        lo, hi = min(neck, tail), max(neck, tail)
        shapes.append([(-0.055, lo), (0.055, lo), (0.055, hi), (-0.055, hi)])
        shapes.append([(-0.15, neck), (0.15, neck), (0.001, tip), (-0.001, tip)])
        for i, shape in enumerate(shapes):
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(shape, shape[1:] + shape[:1]))
            if (area > 0) != (face < 0):
                shape = shape[::-1]
            made.append(quad(f"{name}_{face}_{i}", [(px, y, z + pz) for px, pz in shape], white))
    part(name, made, (0.0, 0.0, 0.0))


def rail_station():
    straight()
    green, dark, bare = mat("body"), mat("body_dark"), mat("bare")
    for s in (-1.0, 1.0):
        box(f"Dock_{s}", (0.24, 1.96, 0.30), (s * 0.88, 0, 0.15), dark, 0.015)  # a dock along each side of the track
        box(f"Dock_Top_{s}", (0.24, 1.96, 0.035), (s * 0.88, 0, 0.3175), wood(), 0.006)
        box(f"Dock_Edge_{s}", (0.05, 1.96, 0.04), (s * 0.785, 0, 0.318), mat("yellow"), 0.005)
        for y in (-0.62, 0.62):  # four legs, leaning in to the beam
            beam(f"Leg_{s}_{y}", (s * 0.92, y, 0.33), (s * 0.90, y * 0.12, 2.06), 0.09, green, 0.012)
            box(f"Foot_{s}_{y}", (0.16, 0.18, 0.03), (s * 0.91, y, 0.35), bare, 0.005)
        beam(f"Tie_{s}", (s * 0.915, -0.42, 0.92), (s * 0.915, 0.42, 0.92), 0.05, bare)
        beam(f"Tie_High_{s}", (s * 0.905, -0.26, 1.38), (s * 0.905, 0.26, 1.38), 0.05, bare)
        beam(f"Knee_{s}", (s * 0.89, 0, 1.38), (s * 0.52, 0, 1.70), 0.05, bare)
    box("Beam", (1.96, 0.16, 0.14), (0, 0, 1.70), green, 0.015)
    for x in (-0.42, 0.42):
        box(f"Sign_Post_{x}", (0.05, 0.05, 0.62), (x, 0.0, 2.05), bare, 0.005)
    for face, y in (("-Y", -0.082), ("+Y", 0.082)):
        hazard_stripes(f"Stripes{face}", (0, y, 1.70), 1.5, 0.10, 9, face)
    # the hoist, its hook hanging clear of a loaded cart
    box("Hoist", (0.30, 0.24, 0.17), (0, 0, 1.55), mat("yellow"), 0.02)
    cylinder("Drum", 0.07, 0.34, (0, 0, 1.56), bare, 12, (0, deg(90), 0))
    cylinder("Cable", 0.012, 0.12, (0, 0, 1.41), mat("black"), 6)
    box("Hook_Block", (0.09, 0.07, 0.08), (0, 0, 1.33), mat("yellow"), 0.01)
    lamp((0.88, 0.0, 2.06), 0.09)
    sign("Sign_Load", "input_blue", False)
    sign("Sign_Unload", "output_orange", True)
    finish("rail_station", (2.0, 2.4, 2.0), 4500)


def rail_cart():
    """Runs along Y, its front at -Y. The axles are 0.5 m each side of its middle (Railway.WHEELS)."""
    red = material("Cart Red Paint", (0.36, 0.055, 0.03), 0.35, 0.70)
    dark, bare, edge = mat("body_dark"), mat("bare"), mat("bare_edge")
    for s in (-1.0, 1.0):
        box(f"Sole_{s}", (0.09, 1.76, 0.12), (s * 0.29, 0, 0.44), dark, 0.012)  # the frame
        for y in (-0.5, 0.5):
            box(f"Axle_Box_{s}_{y}", (0.07, 0.17, 0.20), (s * 0.29, y, 0.32), bare, 0.01)
        box(f"Side_{s}", (0.05, 1.66, 0.44), (s * 0.53, 0, 0.77), red, 0.01)
        box(f"Rim_{s}", (0.08, 1.74, 0.05), (s * 0.53, 0, 1.005), edge, 0.01)
        for y in (-0.66, -0.22, 0.22, 0.66):
            box(f"Rib_{s}_{y}", (0.035, 0.06, 0.42), (s * 0.565, y, 0.77), dark, 0.006)
        box(f"End_{s}", (1.02, 0.05, 0.44), (0, s * 0.83, 0.77), red, 0.01)
        box(f"End_Rim_{s}", (1.10, 0.08, 0.05), (0, s * 0.83, 1.005), edge, 0.01)
        hazard_stripes(f"Stripes_{s}", (0, s * 0.866, 0.72), 0.92, 0.17, 7, "+Y" if s > 0 else "-Y")
        box(f"Buffer_Beam_{s}", (0.96, 0.07, 0.11), (0, s * 0.885, 0.44), dark, 0.01)
        for x in (-0.32, 0.32):
            cylinder(f"Buffer_{s}_{x}", 0.05, 0.05, (x, s * 0.945, 0.44), mat("black"), 12, (deg(90), 0, 0))
            cylinder(f"Lamp_Rim_{s}_{x}", 0.062, 0.05, (x, s * 0.885, 0.90), mat("black"), 12, (deg(90), 0, 0))
            cylinder(f"Headlight_{s}_{x}", 0.048, 0.03, (x, s * 0.905, 0.90), material("Cart Headlight", (1.0, 0.86, 0.55), 0.0, 0.3, 3.0),
                     12, (deg(90), 0, 0))
    box("Floor", (1.04, 1.66, 0.05), (0, 0, 0.53), wood(), 0.008)
    box("Motor", (0.40, 0.50, 0.17), (0, 0, 0.42), bare, 0.02)  # under the floor, between the axles
    cylinder("Motor_Drum", 0.09, 0.44, (0, 0, 0.36), mat("yellow"), 14, (0, deg(90), 0), 0.01)
    crate = material("Crate Wood", (0.34, 0.22, 0.11), 0.0, 0.9)
    slat = material("Weathered Wood", (0.20, 0.13, 0.075), 0.0, 0.92)
    load = []
    for i, (x, y, w, d, h, turn) in enumerate(((-0.22, -0.48, 0.48, 0.56, 0.60, 3.0), (0.26, -0.50, 0.42, 0.50, 0.46, -4.0),
                                               (0.06, 0.12, 0.86, 0.54, 0.54, 2.0), (-0.20, 0.58, 0.52, 0.36, 0.66, -3.0))):
        load.append(box(f"Crate_{i}", (w, d, h), (x, y, 0.555 + h / 2), crate, 0.012, (0, 0, deg(turn))))
        for k in (-1, 1):
            load.append(box(f"Slat_{i}_{k}", (w + 0.02, 0.06, 0.03), (x, y + k * d * 0.36, 0.555 + h + 0.008), slat, 0.004, (0, 0, deg(turn))))
    sack = material("Sack Cloth", (0.17, 0.125, 0.075), 0.0, 0.95)
    load.append(cylinder("Sack", 0.15, 0.40, (0.30, 0.60, 0.98), sack, 12, (deg(90), 0, deg(70)), 0.06))
    part("Load", load, (0, 0, 0.55))
    n = 0
    for y in (-0.5, 0.5):
        for s in (-1.0, 1.0):
            hub = (s * GAUGE, y, RAIL_TOP + 0.15)
            made = [cylinder(f"Tread_{n}", 0.15, 0.07, hub, bare, 20, (0, deg(90), 0)),
                    cylinder(f"Flange_{n}", 0.175, 0.018, (s * (GAUGE - 0.043), y, hub[2]), edge, 20, (0, deg(90), 0)),
                    cylinder(f"Hub_{n}", 0.045, 0.10, (s * (GAUGE + 0.012), y, hub[2]), mat("yellow"), 10, (0, deg(90), 0))]
            for k in range(4):  # spokes, so you see it turn
                a = math.pi / 4 * k
                made.append(box(f"Spoke_{n}_{k}", (0.012, 0.26, 0.026), (s * (GAUGE + 0.036), y, hub[2]), edge, 0.0, (a, 0, 0)))
            part(f"Wheel_{n}", made, hub)
            n += 1
    finish("rail_cart", (1.24, 1.30, 2.0), 5000)


MAKE = {"rail": rail, "rail_curve": rail_curve, "rail_station": rail_station, "rail_cart": rail_cart}
wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(MAKE)
for piece in wanted:
    reset()
    MAKE[piece]()
