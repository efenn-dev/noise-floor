"""The workbench: a heavy plank bench on a steel frame, with a vise, a hammer, a tray of bolts and shelves under it.

    blender.exe -b --factory-startup --python tools/art/workbench.py
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from kit import beam, box, cylinder, deg, finish, hazard_stripes, mat, material, reset  # noqa: E402

reset()
wood = material("Crate Wood", (0.43, 0.245, 0.095), 0.03, 0.88)
old = material("Weathered Wood", (0.2, 0.155, 0.11), 0.05, 0.92)
green, dark, bare, edge = mat("body"), mat("body_dark"), mat("bare"), mat("bare_edge")
TOP = 0.74

for i in range(5):  # the top: five thick planks, one a different wood, bound with steel at the front edge
    box(f"Plank_{i}", (1.58, 0.148, 0.07), (0, -0.316 + i * 0.158, TOP - 0.035), old if i == 3 else wood, 0.008)
box("Edge", (1.60, 0.02, 0.075), (0, -0.39, TOP - 0.036), bare, 0.004)
for x in (-0.70, 0.70):
    for y in (-0.31, 0.31):
        box(f"Leg_{x}_{y}", (0.085, 0.085, TOP - 0.07), (x, y, (TOP - 0.07) / 2), green, 0.01)
        box(f"Foot_{x}_{y}", (0.13, 0.13, 0.025), (x, y, 0.0125), dark, 0.005)
    box(f"Rail_{x}", (0.05, 0.54, 0.06), (x, 0, TOP - 0.11), green, 0.006)
    beam(f"Brace_{x}", (x, 0.28, 0.20), (x, -0.28, TOP - 0.15), 0.03, bare)
box("Rail_Back", (1.34, 0.04, 0.08), (0, 0.32, TOP - 0.12), green, 0.006)
box("Shelf", (1.44, 0.62, 0.035), (0, 0, 0.19), old, 0.006)
for i, (x, w, h) in enumerate(((-0.44, 0.36, 0.20), (-0.02, 0.30, 0.26), (0.42, 0.40, 0.17))):  # boxes on the shelf
    box(f"Box_{i}", (w, 0.40, h), (x, -0.02, 0.2075 + h / 2), (dark, wood, green)[i], 0.012)
    box(f"Box_Lid_{i}", (w + 0.02, 0.42, 0.025), (x, -0.02, 0.2075 + h), (bare, old, bare)[i], 0.005)
box("Drawer", (0.46, 0.05, 0.13), (0.40, -0.37, TOP - 0.145), dark, 0.008)
box("Drawer_Pull", (0.16, 0.02, 0.022), (0.40, -0.39, TOP - 0.145), edge, 0.004)
hazard_stripes("Stripes", (-0.35, -0.372, TOP - 0.115), 0.5, 0.05, 7)

# The vise, at the left of the front edge (its right in the game).
box("Vise_Base", (0.18, 0.20, 0.03), (-0.55, -0.24, TOP + 0.015), dark, 0.006)
box("Vise_Body", (0.12, 0.13, 0.06), (-0.55, -0.20, TOP + 0.055), green, 0.01)
for y in (-0.235, -0.30):
    box(f"Vise_Jaw_{y}", (0.19, 0.035, 0.065), (-0.55, y, TOP + 0.105), edge, 0.006)
cylinder("Vise_Screw", 0.014, 0.16, (-0.55, -0.315, TOP + 0.065), bare, 10, (deg(90), 0, 0))
cylinder("Vise_Handle", 0.008, 0.18, (-0.55, -0.385, TOP + 0.065), edge, 8, (0, deg(90), 0))

# A hammer, a tray of bolts, a roll of plans and an oil can.
cylinder("Hammer_Handle", 0.014, 0.30, (-0.10, -0.12, TOP + 0.02), wood, 8, (deg(90), 0, deg(-52)))
box("Hammer_Head", (0.13, 0.036, 0.036), (0.015, -0.21, TOP + 0.022), bare, 0.006, (0, 0, deg(38)))
box("Tray", (0.26, 0.17, 0.012), (0.30, 0.17, TOP + 0.006), dark, 0.003)
for i, (x, y) in enumerate(((0.22, 0.13), (0.28, 0.20), (0.33, 0.13), (0.37, 0.21), (0.25, 0.22), (0.31, 0.16))):
    cylinder(f"Bolt_{i}", 0.014, 0.022, (x, y, TOP + 0.023), edge, 6)
cylinder("Plans", 0.026, 0.42, (-0.14, 0.24, TOP + 0.026), material("Label Paper", (0.64, 0.55, 0.37), 0.05, 0.82), 10, (0, deg(90), deg(8)))
cylinder("Oil_Can", 0.045, 0.09, (0.62, 0.20, TOP + 0.045), mat("red"), 14, bevel=0.006)
cylinder("Oil_Spout", 0.008, 0.075, (0.62, 0.20, TOP + 0.121), edge, 6)

finish("workbench", (1.6, 0.9, 0.8), 3500)
