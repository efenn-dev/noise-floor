"""The ammo hopper: a steel funnel on a frame, with a sight window, and a feed chute at the front for the turret there.

    blender.exe -b --factory-startup --python tools/art/hopper.py
"""

import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import beam, box, cylinder, deg, finish, hazard_stripes, mat, material, reset  # noqa: E402

reset()
green, dark, bare, edge = mat("body"), mat("body_dark"), mat("bare"), mat("bare_edge")


def funnel(name, top, bottom, z_top, z_bottom, material_, thick=0.03):
    """Four sloping plates, open at both ends: `top` and `bottom` are its half widths."""
    verts, faces = [], []
    for half, z in ((top, z_top), (bottom, z_bottom), (bottom - thick, z_bottom), (top - thick, z_top)):
        verts += [(-half, -half, z), (half, -half, z), (half, half, z), (-half, half, z)]
    for ring in range(4):
        a, b = ring * 4, (ring + 1) % 4 * 4
        faces += [(a + i, b + i, b + (i + 1) % 4, a + (i + 1) % 4) for i in range(4)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material_)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)


funnel("Bin", 0.47, 0.47, 0.98, 0.70, green)
funnel("Funnel", 0.47, 0.13, 0.71, 0.36, green)
for s in (-1, 1):  # a worn lip round the top, and a rib on each sloping side
    box(f"Lip_X_{s}", (1.0, 0.045, 0.04), (0, s * 0.4775, 0.98), edge, 0.006)
    box(f"Lip_Y_{s}", (0.045, 1.0, 0.04), (s * 0.4775, 0, 0.98), edge, 0.006)
    beam(f"Rib_X_{s}", (0, s * 0.475, 0.70), (0, s * 0.14, 0.36), 0.035, dark)
    beam(f"Rib_Y_{s}", (s * 0.475, 0, 0.70), (s * 0.14, 0, 0.36), 0.035, dark)
box("Load", (0.86, 0.86, 0.04), (0, 0, 0.88), dark)  # what's in it, in the dark
for i in range(16):
    cylinder(f"Round_{i}", 0.035, 0.24, (-0.30 + (i % 4) * 0.2, -0.28 + (i // 4) * 0.19, 0.915), material("Brass", (0.52, 0.32, 0.09), 0.6, 0.4), 8,
             (deg(90), 0, deg(i * 47)))
box("Window_Frame", (0.40, 0.02, 0.19), (0, -0.478, 0.84), bare, 0.005)
box("Window", (0.33, 0.016, 0.12), (0, -0.485, 0.84), material("Brass", (0.52, 0.32, 0.09), 0.6, 0.4))
for x in (-0.42, 0.42):
    for y in (-0.42, 0.42):
        box(f"Leg_{x}_{y}", (0.07, 0.07, 0.74), (x, y, 0.37), dark, 0.008)
        box(f"Foot_{x}_{y}", (0.12, 0.12, 0.025), (x, y, 0.0125), bare, 0.005)
    beam(f"Brace_{x}", (x, 0.40, 0.10), (x, -0.40, 0.52), 0.03, bare)
box("Tie", (0.80, 0.05, 0.05), (0, 0.42, 0.16), dark, 0.006)
box("Gate", (0.32, 0.32, 0.12), (0, 0, 0.32), dark, 0.012)  # the gate, and the chute it drops into
box("Chute", (0.22, 0.50, 0.05), (0, -0.20, 0.235), bare, 0.006, (deg(8), 0, 0))
for x in (-0.12, 0.12):
    box(f"Chute_Side_{x}", (0.022, 0.50, 0.11), (x, -0.20, 0.265), bare, 0.004, (deg(8), 0, 0))
box("Mouth", (0.32, 0.05, 0.20), (0, -0.455, 0.25), mat("output_orange"), 0.01)
box("Mouth_Dark", (0.22, 0.02, 0.11), (0, -0.484, 0.25), mat("black"))
hazard_stripes("Stripes", (0, 0.480, 0.84), 0.6, 0.10, 6, "+Y")

finish("hopper", (1.0, 1.0, 1.0), 3000)
