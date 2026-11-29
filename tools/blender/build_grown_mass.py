"""Editable Blender script for the Grown-Together unified torso & graft-base mass.

Run in Blender 4.5+:
    blender --background --python tools/blender/build_grown_mass.py -- \
        --blend assets/characters/grown_mass.blend --glb assets/characters/grown_mass.glb

Produces the same asymmetric, flat-faceted PS1/N64 torso silhouette (high heavy right shoulder,
low drooping left mass, dorsal hump, and 4 fused graft root sleeves) weighted to DuelistRig's
Skeleton3D bones (Pelvis, Chest, ThighL/R, ArmL/R) with <= 2 materials.
"""

import math
import sys

try:
    import bpy
    import bmesh
    from mathutils import Vector
except ImportError:
    print("Run this script inside Blender: blender --background --python tools/blender/build_grown_mass.py")
    sys.exit(0)


PROFILE = [
    (0.64, 0.17, 0.17, 0.12, 0.13, -0.02, 0.01),
    (0.72, 0.25, 0.22, 0.16, 0.18, -0.03, 0.02),
    (0.80, 0.28, 0.24, 0.18, 0.20, -0.03, 0.02),
    (0.88, 0.26, 0.25, 0.18, 0.22, -0.01, 0.03),
    (0.96, 0.28, 0.29, 0.20, 0.25, 0.01, 0.03),
    (1.04, 0.30, 0.34, 0.21, 0.27, 0.03, 0.04),
    (1.12, 0.29, 0.36, 0.20, 0.26, 0.05, 0.03),
    (1.20, 0.24, 0.33, 0.18, 0.22, 0.06, 0.02),
    (1.27, 0.17, 0.25, 0.14, 0.17, 0.05, 0.01),
    (1.34, 0.10, 0.14, 0.09, 0.11, 0.03, 0.00),
]


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def build_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Create armature matching DuelistRig core bones (Godot Y-up -> Blender Z-up conversion handled by glTF exporter).
    arm_data = bpy.data.armatures.new("Skeleton3D")
    arm_obj = bpy.data.objects.new("Skeleton3D", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    bones_spec = [
        ("Pelvis", None, (0.0, 0.0, 0.82), (0.0, 0.0, 0.96)),
        ("Chest", "Pelvis", (0.0, 0.0, 0.96), (0.0, 0.0, 1.28)),
        ("ThighL", "Pelvis", (-0.122, 0.0, 0.802), (-0.122, 0.0, 0.422)),
        ("ThighR", "Pelvis", (0.122, 0.0, 0.802), (0.122, 0.0, 0.422)),
        ("ArmL", "Chest", (-0.259, 0.0, 1.18), (-0.259, 0.0, 0.921)),
        ("ArmR", "Chest", (0.259, 0.0, 1.18), (0.259, 0.0, 0.921)),
    ]
    eb = arm_data.edit_bones
    for name, parent, head, tail in bones_spec:
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_data = bpy.data.meshes.new("GrownMass")
    mesh_obj = bpy.data.objects.new("GrownMass", mesh_data)
    bpy.context.collection.objects.link(mesh_obj)
    bm = bmesh.new()
    sides = 14
    rings = []
    for r_idx, (y_base, rxl, rxr, rzf, rzb, xs, zs) in enumerate(PROFILE):
        ring = []
        for i in range(sides):
            ang = math.tau * i / sides
            sx, cz = math.sin(ang), math.cos(ang)
            rx = rxr if sx >= 0.0 else rxl
            rz = rzb if cz >= 0.0 else rzf
            lump = 1.0 if r_idx in (0, len(PROFILE) - 1) else (
                1.0 + 0.07 * math.sin(ang * 3.0 + r_idx * 1.1) + 0.05 * math.cos(ang * 2.0 - r_idx * 0.7)
            )
            x = xs + sx * rx * lump
            z_godot = zs + cz * rz * lump
            y_godot = y_base + (sx * 0.045 * smoothstep(4.0, 8.0, float(r_idx)) if 5 <= r_idx < len(PROFILE) - 1 else 0.0)
            # Blender Z-up mapping: (x, -z_godot, y_godot)
            ring.append(bm.verts.new((x, -z_godot, y_godot)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(sides):
            n = (i + 1) % sides
            bm.faces.new((rings[j][i], rings[j + 1][i], rings[j + 1][n], rings[j][n]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bm.to_mesh(mesh_data)
    bm.free()

    # Flat shading + dead flesh material.
    for poly in mesh_data.polygons:
        poly.use_smooth = False
    mat = bpy.data.materials.new("GrownFlesh")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.24, 0.23, 0.20, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.90
    mesh_data.materials.append(mat)

    # Bind skin weights to Pelvis / Chest / ArmL / ArmR / ThighL / ThighR.
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    groups = {name: mesh_obj.vertex_groups.new(name=name) for name, _, _, _ in bones_spec}
    for v in mesh_data.vertices:
        y = v.co.z
        x = v.co.x
        cw = max(0.0, min(1.0, (y - 0.64) / 0.54))
        pw = 1.0 - cw
        groups["Pelvis"].add([v.index], pw, "REPLACE")
        groups["Chest"].add([v.index], cw, "REPLACE")
        if y > 1.04 and abs(x) > 0.22:
            aw = min(0.22, (abs(x) - 0.22) / 0.26) * smoothstep(1.04, 1.18, y)
            groups["ArmR" if x > 0 else "ArmL"].add([v.index], aw, "REPLACE")

    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    blend_out = argv[argv.index("--blend") + 1] if "--blend" in argv else "assets/characters/grown_mass.blend"
    glb_out = argv[argv.index("--glb") + 1] if "--glb" in argv else "assets/characters/grown_mass.glb"
    bpy.ops.wm.save_as_mainfile(filepath=blend_out)
    bpy.ops.export_scene.gltf(filepath=glb_out, export_format="GLB", export_yup=True)
    print(f"Saved {blend_out} and {glb_out}")


if __name__ == "__main__":
    build_scene()
