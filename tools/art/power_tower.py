"""Steel lattice tower that carries power lines across open country: four footed legs drawing in to a mast, two pairs of
arms with hanging insulators and one on the peak. WireView.LANES holds where the lines sit.

    blender.exe -b --factory-startup --python tools/art/power_tower.py
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import box, cylinder, finish, hazard_stripes, mat, material, reset  # noqa: E402

reset()
steel, edge, rust, yellow = mat("bare_edge"), mat("bare"), mat("rust"), mat("yellow")
glass = material("Insulator Glass", (0.46, 0.60, 0.53), 0.05, 0.15)
concrete = material("Sign White", (0.64, 0.61, 0.50), 0.05, 0.88)


def strut(name: str, a: tuple, b: tuple, r: float, paint) -> None:
    """A square steel bar from `a` to `b`."""
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=r, depth=(b - a).length, location=(a + b) / 2)
    bar = bpy.context.object
    bar.name = name
    bar.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    bar.data.materials.append(paint)


# How far a leg stands from the middle at each joint.
JOINTS = [(0.28, 0.78), (2.5, 0.62), (4.5, 0.48), (6.3, 0.36), (7.9, 0.27), (9.4, 0.22), (10.9, 0.17)]
CORNERS = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
for k, (x, y) in enumerate(CORNERS):
    box(f"Footing_{k}", (0.24, 0.24, 0.30), (x * 0.78, y * 0.78, 0.15), concrete, 0.02)
    for i in range(len(JOINTS) - 1):
        (z0, r0), (z1, r1) = JOINTS[i], JOINTS[i + 1]
        paint = yellow if i == 0 else steel  # painted to head height, so you see it's there
        strut(f"Leg_{k}_{i}", (x * r0, y * r0, z0), (x * r1, y * r1, z1), 0.085 - 0.006 * i, paint)
        x2, y2 = CORNERS[(k + 1) % 4]
        strut(f"Brace_{k}_{i}_a", (x * r0, y * r0, z0), (x2 * r1, y2 * r1, z1), 0.038, steel)
        strut(f"Brace_{k}_{i}_b", (x2 * r0, y2 * r0, z0), (x * r1, y * r1, z1), 0.038, steel)
        strut(f"Ring_{k}_{i}", (x * r1, y * r1, z1), (x2 * r1, y2 * r1, z1), 0.042, rust if i == 2 else steel)
    strut(f"Cap_{k}", (x * 0.17, y * 0.17, 10.9), (0, 0, 11.72), 0.045, steel)

# Two pairs of arms: a level bar each side front and back, and a stay from the joint above.
for name, z, reach, r, up, ru in (("Low", 9.15, 2.05, 0.23, 10.0, 0.20), ("High", 10.85, 1.45, 0.18, 11.45, 0.06)):
    for s in (-1, 1):
        tip = (s * reach, 0, z)
        for y in (-1, 1):
            strut(f"{name}_Arm_{s}_{y}", (s * r, y * r, z), tip, 0.050, steel)
            strut(f"{name}_Stay_{s}_{y}", (s * ru, y * ru, up), tip, 0.036, steel)
        strut(f"{name}_Tie_{s}", (s * reach * 0.55, -r * 0.5, z), (s * reach * 0.55, r * 0.5, z), 0.030, rust)
        cylinder(f"{name}_Pin_{s}", 0.014, 0.10, (tip[0], 0, z - 0.05), edge, 8)
        for d in range(3):
            cylinder(f"{name}_Disc_{s}_{d}", 0.072, 0.028, (tip[0], 0, z - 0.10 - 0.055 * d), glass, 12)
            cylinder(f"{name}_Neck_{s}_{d}", 0.030, 0.055, (tip[0], 0, z - 0.11 - 0.055 * d), glass, 8)
        cylinder(f"{name}_Clamp_{s}", 0.026, 0.05, (tip[0], 0, z - 0.285), edge, 8)
cylinder("Peak_Pin", 0.014, 0.16, (0, 0, 11.78), edge, 8)
cylinder("Peak_Lower", 0.055, 0.04, (0, 0, 11.86), glass, 12)
cylinder("Peak_Cap", 0.042, 0.06, (0, 0, 11.92), glass, 12)
cylinder("Peak_Groove", 0.034, 0.02, (0, 0, 11.97), edge, 12)

# The danger sign, where you walk up to it.
box("Warning_Sign", (0.44, 0.02, 0.36), (0.0, -0.72, 1.75), concrete, 0.01)
strut("Sign_Bar_Low", (-0.67, -0.67, 1.62), (0.67, -0.67, 1.62), 0.02, steel)
strut("Sign_Bar_High", (-0.66, -0.66, 1.88), (0.66, -0.66, 1.88), 0.02, steel)
hazard_stripes("Warning_Hazard", (0.0, -0.735, 1.62), 0.38, 0.07, 5, "-Y")
for i, (a, b) in enumerate((((0.05, 1.88), (-0.05, 1.77)), ((-0.05, 1.77), (0.05, 1.78)), ((0.05, 1.78), (-0.05, 1.67)))):
    strut(f"Bolt_{i}", (a[0], -0.735, a[1]), (b[0], -0.735, b[1]), 0.014, mat("black"))

finish("power_tower", (1.8, 12.0, 1.8), overhang=(1.25, 0.0))
