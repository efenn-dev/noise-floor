"""Small, bevelled bands for the side silhouettes of the first-person props."""

import bpy
from mathutils import Vector


def band(name, path, width, thickness, mat):
    """Sweep a single solid strip along a rounded centreline in the YZ plane."""
    points = list(map(Vector, path))
    for _ in range(2):
        rounded = [points[0]]
        for a, b in zip(points, points[1:]):
            rounded.extend((a.lerp(b, 0.25), a.lerp(b, 0.75)))
        points = rounded + [points[-1]]

    # Build the bevel into the cross section. A modifier can collapse the
    # shortest edges on the inside of the hook into zero-area triangles.
    w, h = width * 0.5, thickness * 0.5
    b = thickness * 0.18
    section = [(-w + b, -h), (w - b, -h), (w, -h + b), (w, h - b),
               (w - b, h), (-w + b, h), (-w, h - b), (-w, -h + b)]
    n = len(section)
    verts = []
    faces = [tuple(range(n))]
    for i, p in enumerate(points):
        dy, dz = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        normal = Vector((-dz, dy))
        for x, offset in section:
            y, z = p + normal * offset
            verts.append((x, y, z))
        if i:
            base = (i - 1) * n
            for k in range(n):
                left, right = base + k, base + (k + 1) % n
                faces.append((left, left + n, right + n, right))
    faces.append(tuple(len(verts) - 1 - k for k in range(n)))

    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
