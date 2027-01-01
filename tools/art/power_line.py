"""A coil of black cable with a yellow plug: the Power line's picture in the build menu (it's never stood anywhere).

    blender.exe -b --factory-startup --python tools/art/power_line.py
"""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import box, cylinder, deg, finish, mat, reset  # noqa: E402

reset()
rubber, yellow, steel = mat("rubber"), mat("yellow"), mat("bare_edge")
for i, (r, y, tilt) in enumerate(((0.27, -0.09, 3), (0.285, -0.045, -2), (0.275, 0.0, 2), (0.29, 0.045, -3), (0.27, 0.09, 1))):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.030, major_segments=40, minor_segments=8,
                                     location=(0, y, 0.35), rotation=(deg(90 + tilt), 0, 0))
    ring = bpy.context.object
    ring.name = f"Coil_{i}"
    ring.data.materials.append(rubber)
for i, turn in enumerate((35, 155, 275)):  # ties round the coil
    x, z = math.sin(deg(turn)) * 0.28, math.cos(deg(turn)) * 0.28
    box(f"Tie_{i}", (0.085, 0.27, 0.05), (x, 0, 0.35 + z), yellow, 0.01, rotation=(0, deg(turn), 0))
# the loose end, hanging through the middle with its plug
cylinder("Tail", 0.030, 0.22, (0.0, -0.06, 0.50), rubber, 8)
cylinder("Plug_Grip", 0.065, 0.13, (0.0, -0.06, 0.34), yellow, 12)
cylinder("Plug_Collar", 0.050, 0.03, (0.0, -0.06, 0.26), steel, 12)
for x in (-0.024, 0.024):
    cylinder(f"Plug_Pin_{x}", 0.011, 0.07, (x, -0.06, 0.215), steel, 8)
finish("power_line", (0.7, 0.7, 0.3))
