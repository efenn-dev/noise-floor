"""The far land's models (coal and oil) for Noise Floor: deposits, their machines, the landmarks, the two items.

Conventions of :mod:`kit`: metres, FRONT = Blender -Y, each model reset, built, fitted to its box and written to
``assets/models/<id>.glb``. Machines are 1.9 m square at most (one cell); the refinery takes crude in at its back
(blue) and puts gas cans out at its front (orange). The pumpjack's walking beam is its own part ("Beam"), which the
game nods. No randomness.

    blender.exe -b --factory-startup --python tools/art/far_land.py                 # everything
    blender.exe -b --factory-startup --python tools/art/far_land.py -- coal_seam    # just those
    blender.exe -b --factory-startup --python tools/art/far_land.py -- icons        # assets/icons/coal.png, crude_oil.png
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kit  # noqa: E402
from f1_models import cone, frustum, handwheel, ico, prop_mat, torus, tube_between  # noqa: E402
from kit import beam, box, cylinder, deg, finish, hazard_stripes, lamp, mat, material, part, reset  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ICONS = ROOT / "assets" / "icons"
COAL = (0.012, 0.012, 0.014)
CRUDE = (0.006, 0.005, 0.005)


def _lump(name, r, at, m, squash=(1.0, 0.8, 0.75), turn=0.0):
    o = ico(name, r, at, m, squash, 1)
    o.rotation_euler = (turn * 0.7, turn * 1.3, turn)
    return o


# --- Deposits ----------------------------------------------------------------------------------------------------

def coal_seam() -> None:
    rock = prop_mat("Prop Rock", (0.20, 0.185, 0.165), 0.0, 0.97)
    coal = prop_mat("Prop Plastic", COAL, 0.25, 0.30)  # untextured, so it stays black and glints
    wood = prop_mat("Prop Wood", (0.34, 0.21, 0.10), 0.0, 0.9)
    metal = prop_mat("Prop Metal", (0.25, 0.26, 0.26), 0.8, 0.55)
    # a broken bank of rock with the black seam running through it
    for i, (x, y, z, r, s) in enumerate(((-1.05, 0.55, 0.35, 1.0, (1.05, 0.95, 0.75)), (0.25, 0.65, 0.4, 1.1, (1.15, 0.85, 0.75)),
                                         (1.3, 0.45, 0.28, 0.8, (0.95, 1.0, 0.75)))):
        _lump(f"Rock_{i}", r, (x, y, z), rock, s, 0.4 + i)
    for i, (x, y, z, r, s) in enumerate(((-0.9, 0.6, 1.12, 0.72, (1.2, 0.85, 0.42)), (0.35, 0.72, 1.24, 0.8, (1.2, 0.8, 0.42)),
                                         (1.2, 0.55, 0.85, 0.55, (1.1, 0.9, 0.45)))):
        _lump(f"Cap_{i}", r, (x, y, z), rock, s, 0.2 * i)
    seam = ((-1.5, -0.2, .55, .36), (-1.05, -0.36, .66, .40), (-.55, -.34, .74, .38), (-.05, -.32, .80, .42), (.5, -.30, .78, .40),
            (1.0, -.28, .64, .36), (1.45, -.2, .52, .32), (-.8, -.42, .32, .30), (.25, -.42, .38, .34), (.95, -.42, .28, .28))
    for i, (x, y, z, r) in enumerate(seam):
        _lump(f"Seam_{i}", r, (x, y, z), coal, (1.0, 0.75, 0.8), i * 1.17)
    # knocked loose, in front
    for i, (x, y, r) in enumerate(((-1.3, -1.0, .19), (-.85, -1.25, .15), (-.4, -.98, .22), (.1, -1.3, .16), (.45, -1.0, .2),
                                   (.95, -1.2, .17), (1.35, -.95, .15), (-.1, -1.55, .10), (.7, -1.5, .11), (-1.6, -.75, .12))):
        _lump(f"Loose_{i}", r, (x, y, r * .6), coal, (1.0, 0.85, 0.75), i * 0.9)
    beam("Pick_Handle", (-1.62, -0.95, 0.03), (-1.25, -0.45, 0.85), 0.05, wood)
    tube_between("Pick_Head", (-1.5, -0.30, 0.78), (-1.0, -0.62, 0.90), 0.035, metal, 6)


def oil_seep() -> None:
    rock = prop_mat("Prop Rock", (0.17, 0.145, 0.115), 0.0, 0.97)
    crude = prop_mat("Prop Plastic", CRUDE, 0.35, 0.08)
    painted = prop_mat("Prop Painted Metal", (0.12, 0.20, 0.23), 0.4, 0.7)
    rust = prop_mat("Prop Rust", (0.33, 0.09, 0.03), 0.25, 0.9)
    pts = [(1.72, .1), (1.45, .72), (.8, 1.05), (.1, .92), (-.55, 1.12), (-1.25, .85), (-1.7, .3), (-1.55, -.4), (-.95, -.78),
           (-.3, -.62), (.35, -.95), (1.1, -.82), (1.6, -.4)]
    mesh = bpy.data.meshes.new("Pool")
    verts = [(x, y, 0.0) for x, y in pts] + [(x * .94, y * .94, 0.07) for x, y in pts]
    n = len(pts)
    mesh.from_pydata(verts, [], [tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])
    mesh.materials.append(crude)
    bpy.context.collection.objects.link(bpy.data.objects.new("Pool", mesh))
    for i, (x, y, r) in enumerate(((.5, .1, .24), (-.5, .25, .17), (.05, -.35, .12), (1.0, .35, .1), (-1.05, -.1, .12))):
        ico(f"Bubble_{i}", r, (x, y, .07), crude, (1.0, 1.0, .55), 2)
    for i, (x, y, r) in enumerate(((1.8, .55, .34), (1.35, 1.12, .3), (.45, 1.3, .36), (-.5, 1.38, .28), (-1.5, 1.05, .38), (-1.85, -.1, .28),
                                   (-1.45, -.85, .33), (-.5, -1.02, .26), (.6, -1.25, .32), (1.55, -.9, .36))):
        _lump(f"Rock_{i}", r, (x, y, r * .3), rock, (1.1, .9, .75), i * .83)
    cylinder("Drum", 0.3, 0.86, (-1.1, .62, .36), painted, 16, rotation=(deg(24), deg(12), 0))
    for z in (.18, .54):
        torus(f"Drum_Hoop_{z}", .305, .02, (-1.1 + (z - .36) * .2, .62 - (z - .36) * .42, z), rust, 16, 4, (deg(24), deg(12), 0))
    tube_between("Pipe", (.9, .95, .02), (.62, .3, .62), .07, rust, 8)


# --- Machines ----------------------------------------------------------------------------------------------------

def _skid(w=1.8, d=1.8) -> None:
    box("Skid", (w, d, 0.12), (0, 0, 0.06), mat("body_dark"), 0.03)
    for x in (-w / 2 + .09, w / 2 - .09):
        box(f"Rail_{x}", (0.12, d, 0.10), (x, 0, 0.16), mat("bare"), 0.02)


def _out(z=0.42, w=0.72) -> None:
    box("Out_Frame", (w, 0.10, 0.52), (0, -0.88, z), mat("output_orange"), 0.02)
    box("Out_Mouth", (w - .18, 0.04, 0.34), (0, -0.935, z), mat("black"), 0.0)


def coal_drill() -> None:
    _skid()
    box("Housing", (1.25, 0.95, 0.72), (0, -0.30, 0.56), mat("body"), 0.05)
    box("Motor", (0.52, 0.5, 0.42), (-0.52, 0.42, 0.42), mat("body_dark"), 0.04)
    for y in (.26, .38, .5, .62):
        box(f"Fin_{y}", (0.58, 0.03, 0.46), (-0.52, y, 0.42), mat("bare"), 0.0)
    for x in (-.52, .52):  # the mast
        beam(f"Mast_F_{x}", (x, .02, .2), (x * .55, .42, 2.36), .09, mat("yellow"))
        beam(f"Mast_B_{x}", (x, .84, .2), (x * .55, .5, 2.36), .09, mat("yellow"))
        for z in (.95, 1.55):
            beam(f"Brace_{x}_{z}", (x * .86, .2, z - .3), (x * .72, .62, z + .2), .045, mat("bare"))
    for z in (1.15, 1.8, 2.36):
        k = 1 - (z - .2) / 2.16 * .45
        box(f"Rung_{z}", (1.04 * k + .08, .08, .08), (0, .5, z), mat("yellow"), .01)
    box("Crown", (.72, .34, .16), (0, .46, 2.42), mat("body_dark"), .02)
    cylinder("Drill_Rod", .06, 2.05, (0, .48, 1.32), mat("bare_edge"), 12)
    cylinder("Drive_Head", .19, .34, (0, .48, 1.62), mat("body_dark"), 14, bevel=.02)
    for i in range(7):  # the auger's flights
        a = i * 1.1
        cone(f"Flight_{i}", .24, .08, .09, (0, .48, .28 + i * .13), mat("bare_edge"), 12, (0, 0, a))
    frustum("Coal_Tray", (.7, .5), (.98, .72), .30, .92, (0, -.32), mat("bare"))
    coal = material("Hazard Black", (.025, .030, .028), .2, .76)
    for i, (x, y, r) in enumerate(((-.24, -.42, .17), (.02, -.22, .2), (.28, -.4, .16), (.12, -.52, .13), (-.18, -.18, .14))):
        _lump(f"Coal_{i}", r, (x, y, 1.22), coal, (1, .9, .7), i * 1.3)
    hazard_stripes("Stripes", (0, -.785, .80), 1.05, .10)
    _out(.40)
    lamp((.46, -.62, .92))


def pumpjack() -> None:
    _skid(1.7, 1.86)
    dark, body, bare, edge = mat("body_dark"), mat("body"), mat("bare"), mat("bare_edge")
    for x in (-.42, .42):  # the A-frame the beam rocks on
        beam(f"Leg_F_{x}", (x, -.40, .12), (x * .4, .02, 2.12), .10, mat("yellow"))
        beam(f"Leg_B_{x}", (x, .46, .12), (x * .4, .06, 2.12), .10, mat("yellow"))
        box(f"Leg_Tie_{x}", (.06, .56, .07), (x * .72, .03, 1.02), bare, .01)
    cylinder("Pivot", .09, .52, (0, .04, 2.14), edge, 12, rotation=(0, deg(90), 0))
    box("Gearbox", (.56, .5, .56), (0, .56, .46), body, .05)
    cylinder("Crank", .22, .72, (0, .56, .62), dark, 14, rotation=(0, deg(90), 0), bevel=.02)
    for x in (-.40, .40):
        box(f"Counterweight_{x}", (.10, .30, .52), (x, .62, .42), bare, .03)
    box("Tank", (.80, .42, .5), (0, -.56, .42), body, .05)
    cylinder("Wellhead", .10, .62, (-.0, -.70, .92), edge, 12)
    cylinder("Wellhead_Flange", .17, .08, (0, -.70, .76), dark, 12)
    tube_between("Rod", (0, -.70, 1.2), (0, -.70, 1.62), .025, edge, 8)
    handwheel("Valve", (.30, -.70, .98), mat("red"), .12, True)
    tube_between("Side_Pipe", (.08, -.70, .98), (.28, -.70, .98), .035, bare, 8)
    # the walking beam: level at rest; the game nods it about the pivot
    bits = [box("Walk", (.20, 1.62, .20), (0, .02, 2.32), mat("yellow"), .02),
            box("Tail", (.44, .26, .30), (0, .74, 2.28), dark, .03)]
    for i in range(6):  # the horse's head: an arc of plates at the front end
        a = deg(-38 + i * 15)
        bits.append(box(f"Head_{i}", (.24, .13, .17), (0, -.42 - math.cos(a) * .36, 2.34 + math.sin(a) * .42), mat("yellow"), .02,
                        rotation=(-a, 0, 0)))
    bits.append(box("Cheek", (.16, .40, .40), (0, -.58, 2.30), dark, .02))
    part("Beam", bits, (0, .04, 2.14))
    _out(.40, .66)
    lamp((-.62, .74, .20))


def refinery() -> None:
    _skid()
    dark, body, bare, edge = mat("body_dark"), mat("body"), mat("bare"), mat("bare_edge")
    cylinder("Column", .34, 2.35, (-.42, .22, 1.36), body, 18, bevel=.03)
    for z in (.62, 1.15, 1.68, 2.2):
        cylinder(f"Band_{z}", .37, .07, (-.42, .22, z), bare, 18)
    cone("Column_Cap", .34, .12, .24, (-.42, .22, 2.65), dark, 18)
    cylinder("Vent", .05, .32, (-.42, .22, 2.9), edge, 10)
    cylinder("Drum_Tank", .36, .95, (.40, .30, .78), body, 18, bevel=.03)
    cone("Drum_Cap", .36, .10, .2, (.40, .30, 1.35), dark, 18)
    for z in (.5, 1.05):
        cylinder(f"Tank_Band_{z}", .385, .06, (.40, .30, z), bare, 18)
    box("Burner", (1.3, .56, .62), (0, -.50, .44), dark, .04)
    box("Fire_Door", (.34, .05, .24), (-.44, -.80, .50), mat("bare"), .02)
    box("Fire_Glow", (.24, .03, .10), (-.44, -.825, .50), mat("yellow"), 0)
    for i, (z0, z1) in enumerate(((2.2, 1.45), (1.68, 1.25))):  # pipes from column to tank
        y = .10 + i * .18
        tube_between(f"Pipe_A_{i}", (-.2, y, z0), (.36, y, z0), .05, edge, 10)
        tube_between(f"Pipe_B_{i}", (.36, y, z0), (.36, y, z1), .05, edge, 10)
    tube_between("Pipe_C", (-.1, .2, .9), (.1, .3, .9), .06, edge, 10)
    tube_between("Pipe_D", (.78, .30, .55), (.78, -.40, .55), .045, edge, 10)
    cylinder("Stack", .07, 1.5, (.70, -.52, 1.4), edge, 12)
    cone("Stack_Top", .11, .07, .14, (.70, -.52, 2.2), dark, 12)
    handwheel("Valve", (.18, -.80, .98), mat("red"), .13, True)
    tube_between("Valve_Stem", (.18, -.52, .98), (.18, -.78, .98), .03, edge, 8)
    box("Gauge", (.2, .05, .2), (-.14, -.76, .92), edge, .02)
    box("In_Frame", (.72, .10, .52), (0, .88, .40), mat("input_blue"), .02)
    box("In_Mouth", (.54, .03, .34), (0, .93, .40), mat("black"), 0)
    box("In_Duct", (.5, .3, .3), (0, .72, .40), bare, .02)
    _out(.40, .66)
    lamp((-.02, -.5, .75))


def coal_generator() -> None:
    _skid(1.84, 1.86)
    dark, body, bare, edge = mat("body_dark"), mat("body"), mat("bare"), mat("bare_edge")
    cylinder("Boiler", .50, 1.35, (-.32, .12, .84), body, 22, rotation=(deg(90), 0, 0), bevel=.03)
    for y in (-.42, .12, .66):
        cylinder(f"Boiler_Band_{y}", .525, .07, (-.32, y, .84), bare, 22, rotation=(deg(90), 0, 0))
    cylinder("Boiler_Face", .44, .06, (-.32, -.60, .84), dark, 22, rotation=(deg(90), 0, 0))
    box("Fire_Door", (.46, .06, .34), (-.32, -.66, .70), bare, .03)
    box("Fire_Glow", (.34, .03, .07), (-.32, -.695, .62), mat("output_orange"), 0)
    box("Fire_Glow_2", (.34, .03, .07), (-.32, -.695, .74), mat("output_orange"), 0)
    box("Boiler_Foot_A", (.8, .14, .36), (-.32, -.36, .28), dark, .02)
    box("Boiler_Foot_B", (.8, .14, .36), (-.32, .56, .28), dark, .02)
    cylinder("Stack", .15, 1.15, (-.32, .52, 1.78), dark, 16)
    cylinder("Stack_Lip", .19, .09, (-.32, .52, 2.34), bare, 16)
    frustum("Coal_Hopper", (.36, .34), (.78, .66), .42, 1.36, (-.32, -.22), bare)
    coal = mat("black")
    for i, (x, y, r) in enumerate(((-.48, -.34, .15), (-.22, -.30, .17), (-.36, -.10, .16), (-.14, -.08, .13))):
        _lump(f"Coal_{i}", r, (x, y, 1.76), coal, (1, .9, .7), i * 1.7)
    cylinder("Turbine", .33, .62, (.52, .36, .60), body, 18, rotation=(deg(90), 0, 0), bevel=.02)
    cylinder("Turbine_Hub", .15, .75, (.52, .36, .60), edge, 14, rotation=(deg(90), 0, 0))
    box("Alternator", (.62, .62, .58), (.52, -.40, .50), dark, .04)
    for x in (.32, .44, .56, .68):
        box(f"Slot_{x}", (.05, .02, .34), (x, -.72, .52), mat("black"), 0)
    tube_between("Steam_A", (-.1, .30, 1.30), (.52, .30, 1.30), .06, edge, 10)
    tube_between("Steam_B", (.52, .30, 1.30), (.52, .30, .86), .06, edge, 10)
    box("Panel", (.44, .10, .34), (.52, -.40, .98), edge, .02)
    hazard_stripes("Stripes", (.52, -.725, .26), .56, .09)
    lamp((.52, -.40, 1.15))


# --- Landmarks ---------------------------------------------------------------------------------------------------

def _slab(w, d, h=0.06) -> None:
    box("Slab", (w, d, h), (0, 0, h / 2), prop_mat("Prop Concrete", (.24, .23, .21), 0, .95), 0)


def headframe() -> None:
    rust = prop_mat("Prop Rust", (.30, .085, .03), .3, .9)
    metal = prop_mat("Prop Metal", (.20, .20, .20), .7, .6)
    wood = prop_mat("Prop Wood", (.30, .19, .10), 0, .92)
    concrete = prop_mat("Prop Concrete", (.38, .36, .33), 0, .95)
    _slab(7.0, 9.0)
    for x in (-2.6, 2.6):
        for y in (-3.4, .2):
            beam(f"Leg_{x}_{y}", (x, y, 0), (x * .55, -1.6 + (y + 1.6) * .6, 12.6), .42, rust)
        beam(f"Stay_{x}", (x, 4.2, 0), (x * .5, -1.0, 12.5), .38, rust)
        for i, z in enumerate((2.6, 5.4, 8.2)):
            k0, k1 = 1 - z / 12.6 * .45, 1 - (z + 2.6) / 12.6 * .45
            d0, d1 = 1 - z / 12.6 * .4, 1 - (z + 2.6) / 12.6 * .4
            beam(f"Side_Tie_{x}_{i}", (x * k0, -1.6 - 1.8 * d0, z), (x * k0, -1.6 + 1.8 * d0, z), .18, rust)
            beam(f"Side_X_{x}_{i}", (x * k0, -1.6 - 1.8 * d0, z), (x * k1, -1.6 + 1.8 * d1, z + 2.6), .12, metal)
    for i, z in enumerate((2.6, 5.4, 8.2, 10.9)):
        k = 1 - z / 12.6 * .45
        d = 1 - z / 12.6 * .4
        for y in (-1.8, 1.8):
            beam(f"Tie_{i}_{y}", (-2.6 * k, -1.6 + y * d, z), (2.6 * k, -1.6 + y * d, z), .18, rust)
        if i < 3:
            k1 = 1 - (z + 2.7) / 12.6 * .45
            beam(f"Front_X_{i}", (-2.6 * k, -1.6 - 1.8 * d, z), (2.6 * k1, -1.6 - 1.8 * (d - .08), z + 2.7), .12, metal)
            beam(f"Front_Y_{i}", (2.6 * k, -1.6 - 1.8 * d, z), (-2.6 * k1, -1.6 - 1.8 * (d - .08), z + 2.7), .12, metal)
    box("Deck", (3.7, 3.1, .18), (0, -1.4, 12.6), wood, 0)
    for x in (-1.75, 1.75):
        box(f"Rail_{x}", (.07, 3.0, .07), (x, -1.4, 13.5), metal, 0)
        for y in (-2.8, -1.4, 0):
            box(f"Post_{x}_{y}", (.07, .07, .9), (x, y, 13.08), metal, 0)
    for x in (-.62, .62):  # the winding wheels: what says "mine" from half a mile off
        torus(f"Sheave_Rim_{x}", 1.42, .11, (x, -1.4, 14.3), metal, 26, 5, (0, deg(90), 0))
        for i in range(4):
            a = i * math.pi / 4
            v = Vector((0, math.cos(a) * 1.4, math.sin(a) * 1.4))
            tube_between(f"Spoke_{x}_{i}", tuple(Vector((x, -1.4, 14.3)) - v), tuple(Vector((x, -1.4, 14.3)) + v), .045, metal, 6)
    cylinder("Axle", .13, 2.4, (0, -1.4, 14.3), rust, 12, rotation=(0, deg(90), 0))
    for x in (-1.1, 1.1):
        box(f"Bearing_{x}", (.3, .7, 1.5), (x, -1.4, 13.4), rust, 0)
    for x in (-.62, .62):
        tube_between(f"Rope_{x}", (x, -1.4, 1.2), (x, -1.4 - .05, 14.0), .03, metal, 6)
        tube_between(f"Rope_Back_{x}", (x, -.2, 15.0), (x * .6, 4.0, .9), .03, metal, 6)
    box("Collar", (3.6, 3.2, 1.0), (0, -1.6, .55), concrete, .05)
    for i in range(6):
        box(f"Lid_{i}", (.5, 3.0, .1), (-1.35 + i * .54, -1.6, 1.12), wood, .01, rotation=(0, deg((i % 3 - 1) * 2), 0))
    cylinder("Winch", .55, 1.7, (0, 3.9, .75), rust, 18, rotation=(0, deg(90), 0))
    for x in (-.95, .95):
        box(f"Winch_Foot_{x}", (.2, 1.0, 1.1), (x, 3.9, .55), concrete, .02)


def spoil_heap() -> None:
    dirt = prop_mat("Prop Rock", (.075, .07, .068), 0, 1.0)
    rock = prop_mat("Prop Plastic", (.045, .042, .042), .05, .85)
    rings = ((0.0, 7.4, 5.9), (1.1, 6.2, 4.8), (2.4, 4.6, 3.4), (3.8, 2.9, 2.0), (5.0, 1.2, .9))
    n = 20
    verts, faces = [], []
    for j, (z, rx, ry) in enumerate(rings):
        for i in range(n):
            a = i * math.tau / n
            k = 1 + .055 * math.sin(i * 2.7 + j * 1.9) + .035 * math.sin(i * 5.1 + j)
            k = min(k, 1.0 if j == 0 else 1.08)
            verts.append((math.cos(a) * rx * k + .25 * j, math.sin(a) * ry * k, z + (.12 * math.sin(i * 1.7 + j * 2.3) if 0 < j < 4 else 0)))
    for j in range(len(rings) - 1):
        for i in range(n):
            faces.append((j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
    verts.append((1.0, 0, 5.4))
    faces += [(4 * n + i, 4 * n + (i + 1) % n, len(verts) - 1) for i in range(n)]
    mesh = bpy.data.meshes.new("Heap")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(dirt)
    heap = bpy.data.objects.new("Heap", mesh)
    bpy.context.collection.objects.link(heap)
    for i in range(16):
        a = i * 2.399
        d = .55 + .4 * ((i * 7) % 10) / 10
        r = .22 + .05 * (i % 5)
        z = max(.1, 5.2 * (1 - d) * 1.05)
        _lump(f"Stone_{i}", r, (math.cos(a) * 7.0 * d, math.sin(a) * 5.4 * d, z), rock, (1, .9, .8), i * 1.1)


def derrick() -> None:
    rust = prop_mat("Prop Rust", (.32, .10, .035), .3, .9)
    metal = prop_mat("Prop Metal", (.20, .20, .20), .7, .6)
    wood = prop_mat("Prop Wood", (.29, .185, .10), 0, .92)
    _slab(5.0, 5.0)
    top = .22
    levels = (0, 3.2, 6.2, 9.0, 11.6, 14.0, 16.2)
    half = lambda z: 2.2 * (1 - z / 16.2) + top * (z / 16.2) + .1
    for sx in (-1, 1):
        for sy in (-1, 1):
            beam(f"Leg_{sx}_{sy}", (sx * half(0), sy * half(0), 0), (sx * half(16.2), sy * half(16.2), 16.2), .22, rust)
    for i in range(1, len(levels)):
        z0, z1 = levels[i - 1], levels[i]
        a, b = half(z0), half(z1)
        for s in (-1, 1):
            beam(f"Hx_{i}_{s}", (-b, s * b, z1), (b, s * b, z1), .12, rust)
            beam(f"Hy_{i}_{s}", (s * b, -b, z1), (s * b, b, z1), .12, rust)
            beam(f"Xx_{i}_{s}", (-a, s * a, z0), (b, s * b, z1), .07, metal)
            beam(f"Xy_{i}_{s}", (s * a, -a, z0), (s * b, b, z1), .07, metal)
    box("Crown_Deck", (1.3, 1.3, .12), (0, 0, 16.3), wood, 0)
    for x in (-.25, .25):
        torus(f"Crown_Wheel_{x}", .55, .07, (x, 0, 17.1), metal, 18, 4, (0, deg(90), 0))
    cylinder("Crown_Axle", .07, .9, (0, 0, 17.1), rust, 10, rotation=(0, deg(90), 0))
    for x in (-.4, .4):
        box(f"Crown_Post_{x}", (.1, .3, .9), (x, 0, 16.75), rust, 0)
    tube_between("Drill_String", (0, 0, .2), (0, 0, 16.6), .06, metal, 8)
    cylinder("Wellhead", .5, 1.0, (0, 0, .6), rust, 16)
    cylinder("Wellhead_Flange", .72, .16, (0, 0, 1.15), metal, 16)
    handwheel("Valve", (0, -.66, .75), prop_mat("Prop Painted Metal", (.45, .06, .04), .3, .7), .3, True)
    box("Platform", (3.0, .9, .1), (0, 1.35, 3.25), wood, 0)


def oil_tank() -> None:
    painted = prop_mat("Prop Painted Metal", (.42, .41, .37), .3, .8)
    rust = prop_mat("Prop Rust", (.34, .11, .04), .25, .92)
    metal = prop_mat("Prop Metal", (.22, .22, .22), .7, .6)
    label = prop_mat("Prop Label", (.85, .55, .05), 0, .7)
    cylinder("Base", 4.0, .3, (0, 0, .15), prop_mat("Prop Concrete", (.35, .33, .30), 0, .95), 32)
    cylinder("Shell", 3.82, 4.7, (0, 0, 2.62), painted, 32)
    for z in (.42, 1.9, 3.4, 4.9):
        cylinder(f"Seam_{z}", 3.87, .12, (0, 0, z), rust, 32)
    cone("Roof", 3.87, .5, .75, (0, 0, 5.35), rust, 32)
    cylinder("Hatch", .45, .2, (0, 0, 5.8), metal, 16)
    for i in range(9):  # streaks of rust down the side
        a = i * 2.1 + .3
        box(f"Streak_{i}", (.32 + .1 * (i % 3), .05, 1.3 + .4 * (i % 4)), (math.cos(a) * 3.83, math.sin(a) * 3.83, 4.0 - .2 * (i % 4)), rust, 0,
            rotation=(0, 0, a + math.pi / 2))
    for x in (-.28, .28):
        tube_between(f"Ladder_{x}", (x, -3.92, .3), (x, -3.92, 5.2), .035, metal, 6)
    for i in range(12):
        tube_between(f"Rung_{i}", (-.28, -3.92, .6 + i * .38), (.28, -3.92, .6 + i * .38), .025, metal, 6)
    box("Placard", (.9, .05, .9), (1.75, -3.44, 2.2), label, .03, rotation=(0, deg(45), deg(27)))


def old_pumpjack() -> None:
    rust = prop_mat("Prop Rust", (.33, .10, .035), .3, .9)
    painted = prop_mat("Prop Painted Metal", (.36, .25, .07), .3, .8)
    metal = prop_mat("Prop Metal", (.20, .20, .20), .7, .6)
    _slab(3.0, 8.0)
    for x in (-.85, .85):
        beam(f"Leg_F_{x}", (x, -1.5, .05), (x * .3, -.35, 3.5), .24, rust)
        beam(f"Leg_B_{x}", (x, .9, .05), (x * .3, -.15, 3.5), .24, rust)
        box(f"Tie_{x}", (.12, 1.3, .14), (x * .66, -.28, 1.7), rust, 0)
    cylinder("Pivot", .16, 1.0, (0, -.25, 3.55), metal, 14, rotation=(0, deg(90), 0))
    tilt = deg(11)  # stopped long ago, head down
    at = lambda y, z: (0, -.25 + y * math.cos(tilt) - z * math.sin(tilt), 3.75 + y * math.sin(tilt) + z * math.cos(tilt))
    box("Walk", (.42, 5.2, .42), at(.15, 0), painted, .03, rotation=(tilt, 0, 0))
    for i in range(7):
        a = deg(-42 + i * 14)
        box(f"Head_{i}", (.46, .26, .34), at(-2.35 - math.cos(a) * .85, math.sin(a) * 1.05), painted, .02, rotation=(tilt - a, 0, 0))
    box("Cheek", (.30, 1.0, .95), at(-2.7, 0), rust, .02, rotation=(tilt, 0, 0))
    box("Tail_Weight", (.95, .6, .7), at(2.7, -.05), rust, .04, rotation=(tilt, 0, 0))
    box("Gearbox", (1.1, 1.2, 1.2), (0, 2.1, .85), painted, .05)
    cylinder("Crank", .3, 1.7, (0, 2.1, 1.3), metal, 16, rotation=(0, deg(90), 0))
    for x in (-.95, .95):
        box(f"Weight_{x}", (.22, .75, 1.5), (x, 2.3, 1.0), rust, .06, rotation=(deg(14), 0, 0))
        tube_between(f"Pitman_{x}", (x * .85, 2.3, 1.5), (x * .5, at(2.4, 0)[1], at(2.4, 0)[2]), .06, metal, 8)
    box("Engine", (1.0, 1.0, .9), (0, 3.4, .55), rust, .05)
    cylinder("Wellhead", .2, 1.2, (0, -3.55, .65), rust, 14)
    tube_between("Rod", (0, -3.55, 1.2), (0, -3.55, 2.75), .035, metal, 6)


# --- Items -------------------------------------------------------------------------------------------------------

def item_coal() -> None:
    m = material("Item Plastic", COAL, .25, .30)
    m2 = material("Item Rubber", (.02, .02, .022), .1, .5)
    for i, (x, y, z, r) in enumerate(((-.10, .02, .065, .085), (.07, .05, .06, .08), (.02, -.08, .055, .07), (.15, -.04, .045, .055), (-.05, -.09, .04, .05),
                                      (0, .02, .135, .075))):
        _lump(f"Lump_{i}", r, (x, y, z), m if i % 2 == 0 else m2, (1, .85, .72), i * 1.4)


def item_crude_oil() -> None:
    dark = material("Item Dark Metal", (.045, .055, .062), .6, .5)
    band = material("Item Label", (.86, .50, .05), 0, .7)
    oil = material("Item Plastic", CRUDE, .3, .1)
    cylinder("Drum", .145, .40, (0, 0, .20), dark, 20, bevel=.008)
    for z in (.02, .14, .27, .385):
        cylinder(f"Hoop_{z}", .154, .022, (0, 0, z), dark, 20)
    cylinder("Band", .1475, .085, (0, 0, .205), band, 20)
    cylinder("Lid", .125, .012, (0, 0, .402), oil, 20)
    box("Drop", (.052, .02, .052), (0, -.146, .20), oil, .012, rotation=(0, deg(45), 0))


SPECS = {  # id: (box in Godot order, most triangles, builder)
    "coal_seam": ((4.2, 2.4, 3.6), 6000, coal_seam), "oil_seep": ((4.6, 1.2, 3.6), 6000, oil_seep),
    "coal_drill": ((1.9, 2.55, 1.9), 6000, coal_drill), "pumpjack": ((1.9, 2.9, 1.9), 6000, pumpjack),
    "refinery": ((1.9, 3.1, 1.9), 6000, refinery), "coal_generator": ((1.9, 2.4, 1.9), 6000, coal_generator),
    "headframe": ((7.0, 16.0, 9.0), 9000, headframe), "spoil_heap": ((15.0, 5.6, 12.0), 6000, spoil_heap),
    "derrick": ((5.0, 18.0, 5.0), 9000, derrick), "oil_tank": ((8.0, 6.0, 8.0), 6000, oil_tank),
    "old_pumpjack": ((3.0, 5.2, 8.0), 6000, old_pumpjack),
    "item_coal": ((.44, .22, .34), 3000, item_coal), "item_crude_oil": ((.32, .42, .32), 3000, item_crude_oil),
}


def icons() -> None:
    """The two items' pictures: drawn on the processor, clear background."""
    for item in ("coal", "crude_oil"):
        reset()
        SPECS[f"item_{item}"][2]()
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = 48
        scene.render.resolution_x = scene.render.resolution_y = 256
        scene.render.film_transparent = True
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        if scene.world is None:
            scene.world = bpy.data.worlds.new("World")
        scene.world.use_nodes = True
        scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .68, 1)
        scene.world.node_tree.nodes["Background"].inputs[1].default_value = .9
        objs = [o for o in scene.objects if o.type == "MESH"]
        lo, hi = kit._bounds(objs)
        mid = (lo + hi) / 2
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = max((hi - lo).length * .86, .1)
        cam.location = mid + Vector((-.5, -1.2, .75))
        cam.rotation_euler = (mid - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        for loc, energy in (((-1.2, -1.4, 1.8), 60), ((1.5, -.6, .9), 34), ((.2, 1.6, 1.5), 50)):
            light = bpy.data.objects.new("Light", bpy.data.lights.new("Light", "AREA"))
            light.data.energy, light.data.size = energy, .8
            light.location = mid + Vector(loc)
            light.rotation_euler = (mid - light.location).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(light)
        scene.render.filepath = str(ICONS / f"{item}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    import logging
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(SPECS)
    if "icons" in wanted:
        icons()
        wanted.remove("icons")
    for name in wanted:
        size, most, build = SPECS[name]
        reset()
        build()
        finish(name, size, max_triangles=most)
