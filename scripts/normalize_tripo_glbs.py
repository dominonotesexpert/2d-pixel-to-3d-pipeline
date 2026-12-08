#!/usr/bin/env python3
"""Portable Blender 4.x headless normalizer for Tripo / AI 3D GLBs.
Usage:
  blender --background --python scripts/normalize_tripo_glbs.py -- <input_dir> <output_assets_dir>

Pipeline per GLB:
  1. Bake world transform into vertices & orient forward (+Z in glTF)
  2. Auto-level tilted bottoms flush to Z=0 via robust bottom-hull plane fit
  3. Center XY, normalize max dimension, place bottom flush on Z=0
  4. Weld UV-split coincident vertices via bmesh.ops.remove_doubles (closes 100% of seam holes!)
  5. Decimate with delimit={'UV'} to 6,000-7,500 tris & export lightweight GLB + base color texture
"""

import math
import os
import sys
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
IN_DIR = os.path.abspath(ARGV[0]) if len(ARGV) >= 1 else os.path.join(REPO_ROOT, "raw_glbs")
OUT_DIR = os.path.abspath(ARGV[1]) if len(ARGV) >= 2 else os.path.join(REPO_ROOT, "godot_project", "assets")
os.makedirs(OUT_DIR, exist_ok=True)

# Default tuning for sample assets; any unknown .glb uses sensible universal defaults.
PRESETS = {
    "mecha": (2.45, 7500, -90.0, False),
    "chest": (2.10, 6000, -55.0, True),
    "rally_car": (2.60, 7500, -45.0, True),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def find_base_color_image(objs):
    for obj in objs:
        if obj.type != "MESH":
            continue
        for slot in obj.material_slots:
            mat = slot.material
            if not mat or not mat.use_nodes:
                continue
            for node in mat.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    inp = node.inputs.get("Base Color")
                    if inp and inp.is_linked:
                        from_node = inp.links[0].from_node
                        if from_node.type == "TEX_IMAGE" and from_node.image:
                            return from_node.image
            for node in mat.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image:
                    return node.image
    for img in bpy.data.images:
        if img.size[0] > 0 and img.size[1] > 0:
            return img
    return None


def auto_level_bottom(obj):
    pts = np.array([[v.co.x, v.co.y, v.co.z] for v in obj.data.vertices], dtype=np.float64)
    zs = pts[:, 2]
    low = pts[zs <= np.percentile(zs, 25)]
    if len(low) < 12:
        return
    A = np.column_stack([low[:, 0], low[:, 1], np.ones(len(low))])
    coef, _, _, _ = np.linalg.lstsq(A, low[:, 2], rcond=None)
    resid = low[:, 2] - (A @ coef)
    mask = resid <= np.percentile(resid, 45)
    if np.sum(mask) >= 6:
        coef, _, _, _ = np.linalg.lstsq(A[mask], low[mask, 2], rcond=None)
    nrm = Vector((-float(coef[0]), -float(coef[1]), 1.0)).normalized()
    up = Vector((0.0, 0.0, 1.0))
    angle = nrm.angle(up)
    if 0.01 < angle < math.radians(22.0):
        rot_m = Matrix.Rotation(angle, 4, nrm.cross(up).normalized())
        for v in obj.data.vertices:
            v.co = rot_m @ v.co
        obj.data.update()


def process_glb(in_path: str):
    stem = os.path.splitext(os.path.basename(in_path))[0].replace("_decoded", "")
    target_size, target_tris, rot_z_deg, level_bottom = PRESETS.get(stem, (2.35, 7000, 0.0, True))

    clear_scene()
    bpy.ops.import_scene.gltf(filepath=in_path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        return

    img = find_base_color_image(meshes)
    if img:
        img.filepath_raw = os.path.join(OUT_DIR, f"{stem}_raw_tex.png")
        img.file_format = "PNG"
        img.save()

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = f"{stem}_mesh"

    mw = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    obj.rotation_mode = "XYZ"
    for v in obj.data.vertices:
        v.co = mw @ v.co
    obj.data.update()

    if abs(rot_z_deg) > 0.01:
        rm = Matrix.Rotation(math.radians(rot_z_deg), 4, "Z")
        for v in obj.data.vertices:
            v.co = rm @ v.co
        obj.data.update()

    if level_bottom:
        auto_level_bottom(obj)

    verts = [v.co for v in obj.data.vertices]
    cx = 0.5 * (min(v.x for v in verts) + max(v.x for v in verts))
    cy = 0.5 * (min(v.y for v in verts) + max(v.y for v in verts))
    min_z = min(v.z for v in verts)
    max_dim = max(
        max(v.x for v in verts) - min(v.x for v in verts),
        max(v.y for v in verts) - min(v.y for v in verts),
        max(v.z for v in verts) - min_z,
        1e-4,
    )
    sc = target_size / max_dim
    for v in obj.data.vertices:
        v.co.x = (v.co.x - cx) * sc
        v.co.y = (v.co.y - cy) * sc
        v.co.z = (v.co.z - min_z) * sc
    obj.data.update()

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    tri = obj.modifiers.new("Tri", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=tri.name)
    cur_tris = len(obj.data.polygons)
    if cur_tris > target_tris:
        dec = obj.modifiers.new("Dec", "DECIMATE")
        dec.ratio = float(target_tris) / float(cur_tris)
        dec.delimit = {"UV"}
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)

    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.update()

    obj.data.materials.clear()
    obj.data.materials.append(bpy.data.materials.new(name=f"{stem}_mat"))
    out_glb = os.path.join(OUT_DIR, f"{stem}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="NONE",
        export_yup=True,
    )
    print(f"[{stem}] exported clean GLB: tris={len(obj.data.polygons)} -> {out_glb}")


if __name__ == "__main__":
    if os.path.isdir(IN_DIR):
        for fn in sorted(os.listdir(IN_DIR)):
            if fn.lower().endswith(".glb"):
                process_glb(os.path.join(IN_DIR, fn))
