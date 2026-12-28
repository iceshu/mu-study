#!/usr/bin/env python3
"""MU HD red-armored swordsman + separate greatsword. Adult 7.5-8 heads."""
from __future__ import annotations
import json, math, sys, traceback
from pathlib import Path
import bpy, bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_PATH = Path(__file__).resolve()
PACK_ROOT = SCRIPT_PATH.parent.parent
BLEND_DIR = PACK_ROOT / "blend"
GLB_DIR = PACK_ROOT / "glb"
TEX_DIR = PACK_ROOT / "textures"
PREV_DIR = PACK_ROOT / "previews"
REF_DIR = PACK_ROOT / "reference"
REPORT_PATH = PACK_ROOT / "build_report.json"
for d in (BLEND_DIR, GLB_DIR, TEX_DIR, PREV_DIR, REF_DIR):
    d.mkdir(parents=True, exist_ok=True)

HEIGHT = 1.80
HEAD = HEIGHT / 8.0
Z_ANKLE, Z_KNEE, Z_HIP = 0.08, 0.50, 0.95
Z_WAIST, Z_CHEST, Z_SHOULDER = 1.08, 1.35, 1.50
Z_NECK, Z_CHIN = 1.58, 1.575

def blender_version_str():
    v = bpy.app.version
    return f"{v[0]}.{v[1]}.{v[2]}"

def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights, bpy.data.images):
        for block in list(coll):
            try: coll.remove(block)
            except Exception: pass

def ensure_collection(name):
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col

def link_only(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    if obj.name not in col.objects:
        col.objects.link(obj)

def apply_all_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for mod in list(obj.modifiers):
        try: bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            try: obj.modifiers.remove(mod)
            except Exception: pass

def shade_smooth(obj, angle_deg=35.0):
    try:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.shade_smooth()
    except Exception: pass
    try:
        mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
        mod.split_angle = math.radians(angle_deg)
        apply_all_modifiers(obj)
    except Exception: pass

def make_mat(name, base, metallic, roughness, emission=None, emission_strength=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial"); out.location = (400, 0)
    bsdf = nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (0, 0)
    bsdf.inputs["Base Color"].default_value = base
    if "Metallic" in bsdf.inputs: bsdf.inputs["Metallic"].default_value = metallic
    if "Roughness" in bsdf.inputs: bsdf.inputs["Roughness"].default_value = roughness
    if emission and emission_strength > 0:
        if "Emission Color" in bsdf.inputs: bsdf.inputs["Emission Color"].default_value = emission
        if "Emission Strength" in bsdf.inputs: bsdf.inputs["Emission Strength"].default_value = emission_strength
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat

def assign_mat(obj, mat):
    if obj.data.materials: obj.data.materials[0] = mat
    else: obj.data.materials.append(mat)

def create_box(name, col, center, size, mat, bevel=0.008, bevel_seg=3, subsurf=0, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    if rotation: obj.rotation_euler = rotation
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    link_only(obj, col); assign_mat(obj, mat)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel; mod.segments = bevel_seg
        mod.limit_method = "ANGLE"; mod.angle_limit = math.radians(30)
    if subsurf > 0:
        mod = obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = subsurf; mod.render_levels = subsurf
    apply_all_modifiers(obj); shade_smooth(obj, 40)
    return obj

def create_cyl(name, col, center, radius, depth, mat, vertices=24, bevel=0.004, rotation=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=center)
    obj = bpy.context.active_object; obj.name = name
    if rotation:
        obj.rotation_euler = rotation
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    link_only(obj, col); assign_mat(obj, mat)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL"); mod.width = bevel; mod.segments = 2
        mod.limit_method = "ANGLE"; mod.angle_limit = math.radians(40)
        apply_all_modifiers(obj)
    shade_smooth(obj, 30); return obj

def create_cone(name, col, center, radius1, depth, mat, vertices=12, rotation=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=0.0, depth=depth, location=center)
    obj = bpy.context.active_object; obj.name = name
    if rotation:
        obj.rotation_euler = rotation
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    link_only(obj, col); assign_mat(obj, mat); shade_smooth(obj, 25); return obj

def create_uv_sphere(name, col, center, radius, mat, segments=24, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=center)
    obj = bpy.context.active_object; obj.name = name
    link_only(obj, col); assign_mat(obj, mat); shade_smooth(obj, 60); return obj

def join_objects(name, objs, col):
    objs = [o for o in objs if o is not None]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object; obj.name = name; link_only(obj, col); return obj

def tri_count(obj):
    me = obj.data; me.calc_loop_triangles(); return len(me.loop_triangles)

def smart_uv(obj):
    bpy.context.view_layer.objects.active = obj; obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")

def set_origin_to_point(obj, world_point):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); bpy.context.view_layer.objects.active = obj
    cursor = bpy.context.scene.cursor; old = cursor.location.copy()
    cursor.location = world_point
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    cursor.location = old

def set_body_origin_feet(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); bpy.context.view_layer.objects.active = obj
    bbox = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_z = min(v.z for v in bbox)
    cx = sum(v.x for v in bbox) / 8; cy = sum(v.y for v in bbox) / 8
    set_origin_to_point(obj, Vector((cx, cy, min_z)))
    obj.location = Vector((0, 0, 0))


def bake_simple_color_texture(obj, path, size=2048):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    img_name = obj.name + "_BaseColor"
    img = bpy.data.images.get(img_name) or bpy.data.images.new(img_name, width=size, height=size, alpha=False)
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes: continue
        nodes = mat.node_tree.nodes
        tex = None
        for n in nodes:
            if n.type == "TEX_IMAGE" and n.image == img: tex = n; break
        if tex is None:
            tex = nodes.new("ShaderNodeTexImage"); tex.image = img; tex.location = (-600, 0)
        for n in nodes: n.select = False
        tex.select = True; nodes.active = tex
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"; scene.cycles.samples = 16
    try:
        bake = scene.render.bake
        bake.use_pass_direct = False; bake.use_pass_indirect = False; bake.use_pass_color = True
    except Exception: pass
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); bpy.context.view_layer.objects.active = obj
    try:
        try: bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
        except TypeError: bpy.ops.object.bake(type="DIFFUSE")
    except Exception as e:
        print("BAKE_WARN", e); return path
    img.filepath_raw = str(path); img.file_format = "PNG"; img.save()
    print("Saved bake", path); return path

def connect_baked_albedo(obj, img):
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes: continue
        nt = mat.node_tree; nodes, links = nt.nodes, nt.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf: continue
        tex = next((n for n in nodes if n.type == "TEX_IMAGE" and n.image == img), None)
        if tex is None:
            tex = nodes.new("ShaderNodeTexImage"); tex.image = img; tex.location = (-400, 200)
        for link in list(bsdf.inputs["Base Color"].links): links.remove(link)
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

def build_materials():
    return {
        "armor_red": make_mat("ArmorDarkRed", (0.28, 0.045, 0.04, 1), 0.85, 0.32),
        "armor_red_dark": make_mat("ArmorOxblood", (0.14, 0.025, 0.022, 1), 0.9, 0.38),
        "trim_gold": make_mat("TrimDarkGold", (0.42, 0.28, 0.10, 1), 0.95, 0.28),
        "trim_bronze": make_mat("TrimBronze", (0.30, 0.18, 0.08, 1), 0.9, 0.35),
        "leather": make_mat("LeatherDark", (0.06, 0.04, 0.03, 1), 0.0, 0.72),
        "cloth": make_mat("ClothDark", (0.05, 0.04, 0.05, 1), 0.0, 0.85),
        "steel": make_mat("SteelBlade", (0.55, 0.57, 0.60, 1), 0.95, 0.22),
        "steel_dark": make_mat("SteelDark", (0.25, 0.26, 0.28, 1), 0.9, 0.35),
        "glow_red": make_mat("GlowRed", (0.55, 0.06, 0.03, 1), 0.35, 0.35, (1.0, 0.15, 0.04, 1), 1.2),
        "skin_dark": make_mat("UnderArmor", (0.08, 0.06, 0.05, 1), 0.0, 0.65),
    }


def build_under_suit(col, mats):
    parts = []
    parts.append(create_box("under_pelvis", col, Vector((0, 0, Z_HIP)), Vector((0.34, 0.22, 0.18)), mats["armor_red_dark"], bevel=0.02, subsurf=1))
    parts.append(create_box("under_torso", col, Vector((0, 0, (Z_WAIST + Z_CHEST) / 2)), Vector((0.36, 0.22, 0.42)), mats["armor_red_dark"], bevel=0.025, subsurf=1))
    parts.append(create_cyl("under_neck", col, Vector((0, 0, Z_NECK)), 0.06, 0.08, mats["armor_red_dark"], vertices=16))
    for side, sx in (("L", 1), ("R", -1)):
        ang = math.radians(18 * sx)
        shoulder = Vector((0.22 * sx, 0, Z_SHOULDER))
        parts.append(create_uv_sphere(f"under_shoulder_{side}", col, shoulder, 0.07, mats["armor_red_dark"], 16, 10))
        mid = Vector((0.38 * sx, 0.02, Z_SHOULDER - 0.16))
        arm = create_cyl(f"under_uarm_{side}", col, mid, 0.055, 0.28, mats["armor_red_dark"], 16)
        arm.rotation_euler = Euler((0, ang, 0))
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        mid2 = Vector((0.52 * sx, 0.04, Z_SHOULDER - 0.42))
        farm = create_cyl(f"under_farm_{side}", col, mid2, 0.045, 0.26, mats["armor_red_dark"], 16)
        farm.rotation_euler = Euler((0, ang * 1.1, 0))
        bpy.context.view_layer.objects.active = farm
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        parts.append(create_box(f"under_hand_{side}", col, Vector((0.62 * sx, 0.05, Z_SHOULDER - 0.58)), Vector((0.07, 0.045, 0.10)), mats["armor_red_dark"], bevel=0.008))
        parts += [arm, farm]
        parts.append(create_cyl(f"under_thigh_{side}", col, Vector((0.11 * sx, 0, (Z_HIP + Z_KNEE) / 2)), 0.08, 0.38, mats["armor_red_dark"], 20))
        parts.append(create_cyl(f"under_calf_{side}", col, Vector((0.11 * sx, 0, (Z_KNEE + Z_ANKLE) / 2 + 0.02)), 0.065, 0.36, mats["armor_red_dark"], 20))
        parts.append(create_box(f"under_foot_{side}", col, Vector((0.11 * sx, 0.06, 0.04)), Vector((0.11, 0.22, 0.07)), mats["armor_red_dark"], bevel=0.01))
    return parts

def build_torso_armor(col, mats):
    parts = []
    parts.append(create_box("chest_main", col, Vector((0, 0.02, Z_CHEST)), Vector((0.44, 0.24, 0.32)), mats["armor_red"], bevel=0.018, bevel_seg=4))
    parts.append(create_box("chest_abs", col, Vector((0, 0.03, Z_WAIST + 0.02)), Vector((0.34, 0.16, 0.16)), mats["armor_red_dark"], bevel=0.012, bevel_seg=3))
    parts.append(create_box("chest_ridge", col, Vector((0, 0.11, Z_CHEST + 0.02)), Vector((0.06, 0.04, 0.22)), mats["trim_gold"], bevel=0.006))
    parts.append(create_box("chest_motif", col, Vector((0, 0.12, Z_CHEST - 0.02)), Vector((0.10, 0.03, 0.10)), mats["trim_gold"], bevel=0.008))
    for sx in (1, -1):
        parts.append(create_box(f"ribs_{sx}", col, Vector((0.20 * sx, 0.0, Z_CHEST - 0.05)), Vector((0.08, 0.16, 0.22)), mats["armor_red"], bevel=0.01))
    parts.append(create_box("belt", col, Vector((0, 0, Z_HIP + 0.02)), Vector((0.38, 0.20, 0.08)), mats["trim_bronze"], bevel=0.008))
    parts.append(create_box("tasset_front", col, Vector((0, 0.06, Z_HIP - 0.12)), Vector((0.16, 0.06, 0.22)), mats["armor_red"], bevel=0.01))
    parts.append(create_box("tasset_front_trim", col, Vector((0, 0.09, Z_HIP - 0.12)), Vector((0.12, 0.02, 0.18)), mats["trim_gold"], bevel=0.004))
    for sx in (1, -1):
        parts.append(create_box(f"tasset_side_{sx}", col, Vector((0.18 * sx, 0.02, Z_HIP - 0.10)), Vector((0.10, 0.08, 0.20)), mats["armor_red_dark"], bevel=0.01))
        parts.append(create_box(f"hip_flare_{sx}", col, Vector((0.24 * sx, 0.0, Z_HIP - 0.02)), Vector((0.06, 0.12, 0.14)), mats["armor_red"], bevel=0.008, rotation=Euler((0, 0, math.radians(12 * sx)))))
    parts.append(create_box("back_plate", col, Vector((0, -0.10, Z_CHEST)), Vector((0.36, 0.10, 0.30)), mats["armor_red_dark"], bevel=0.012))
    for i, z in enumerate([Z_CHEST + 0.08, Z_CHEST, Z_CHEST - 0.08, Z_WAIST + 0.04]):
        parts.append(create_box(f"spine_{i}", col, Vector((0, -0.15, z)), Vector((0.08, 0.05, 0.07)), mats["trim_bronze"], bevel=0.006))
    parts.append(create_box("gorget", col, Vector((0, 0.02, Z_NECK - 0.02)), Vector((0.28, 0.18, 0.08)), mats["armor_red"], bevel=0.01))
    parts.append(create_box("gorget_trim", col, Vector((0, 0.08, Z_NECK)), Vector((0.22, 0.04, 0.04)), mats["trim_gold"], bevel=0.004))
    return parts


def build_pauldrons(col, mats):
    parts = []
    for side, sx in (("L", 1), ("R", -1)):
        base = Vector((0.32 * sx, 0.0, Z_SHOULDER + 0.04))
        parts.append(create_box(f"pauldron_base_{side}", col, base, Vector((0.26, 0.30, 0.18)), mats["armor_red"], bevel=0.016, bevel_seg=4))
        dome = create_uv_sphere(f"pauldron_dome_{side}", col, base + Vector((0.02 * sx, 0.0, 0.06)), 0.12, mats["armor_red"], 24, 16)
        dome.scale = Vector((1.15, 1.25, 0.7))
        bpy.context.view_layer.objects.active = dome
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        parts.append(dome)
        parts.append(create_box(f"pauldron_mid_{side}", col, base + Vector((0.04 * sx, 0.02, 0.10)), Vector((0.18, 0.22, 0.12)), mats["armor_red_dark"], bevel=0.012))
        parts.append(create_box(f"pauldron_top_{side}", col, base + Vector((0.02 * sx, 0.0, 0.16)), Vector((0.14, 0.16, 0.08)), mats["armor_red"], bevel=0.01))
        parts.append(create_box(f"pauldron_trim_{side}", col, base + Vector((0.0, 0.12, 0.04)), Vector((0.16, 0.03, 0.14)), mats["trim_gold"], bevel=0.005))
        for i, (ox, oz, h, thick) in enumerate([
            (0.02, 0.20, 0.24, 0.035), (-0.05, 0.26, 0.32, 0.04), (0.07, 0.18, 0.20, 0.03),
            (0.0, 0.32, 0.22, 0.035), (-0.02, 0.22, 0.18, 0.025),
        ]):
            tip = base + Vector((ox * sx, 0.02, oz))
            # blade-like spike (thin box) instead of fat cone
            sp = create_box(f"pauldron_spike_{side}_{i}", col, tip, Vector((thick, 0.025, h)), mats["trim_gold"] if i % 2 == 0 else mats["armor_red"], bevel=0.004, rotation=Euler((math.radians(-12), math.radians(8 * sx), math.radians(5 * sx))))
            parts.append(sp)
        parts.append(create_box(f"pauldron_wing_{side}", col, base + Vector((0.06 * sx, 0.0, -0.12)), Vector((0.12, 0.18, 0.14)), mats["armor_red"], bevel=0.01, rotation=Euler((0, 0, math.radians(8 * sx)))))
    return parts

def build_arm_armor(col, mats):
    parts = []
    for side, sx in (("L", 1), ("R", -1)):
        ang = math.radians(18 * sx)
        u = create_box(f"vambrace_u_{side}", col, Vector((0.38 * sx, 0.03, Z_SHOULDER - 0.16)), Vector((0.10, 0.12, 0.24)), mats["armor_red"], bevel=0.01)
        u.rotation_euler = Euler((0, ang, 0))
        bpy.context.view_layer.objects.active = u
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        parts.append(u)
        parts.append(create_box(f"elbow_{side}", col, Vector((0.46 * sx, 0.04, Z_SHOULDER - 0.30)), Vector((0.10, 0.10, 0.10)), mats["armor_red_dark"], bevel=0.012))
        parts.append(create_box(f"elbow_flare_{side}", col, Vector((0.50 * sx, 0.0, Z_SHOULDER - 0.30)), Vector((0.05, 0.14, 0.08)), mats["trim_gold"], bevel=0.006))
        f = create_box(f"vambrace_f_{side}", col, Vector((0.52 * sx, 0.05, Z_SHOULDER - 0.44)), Vector((0.09, 0.10, 0.22)), mats["armor_red"], bevel=0.01)
        f.rotation_euler = Euler((0, ang * 1.1, 0))
        bpy.context.view_layer.objects.active = f
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        parts.append(f)
        parts.append(create_box(f"gauntlet_{side}", col, Vector((0.62 * sx, 0.05, Z_SHOULDER - 0.58)), Vector((0.09, 0.08, 0.12)), mats["armor_red"], bevel=0.008))
        parts.append(create_box(f"gauntlet_trim_{side}", col, Vector((0.62 * sx, 0.09, Z_SHOULDER - 0.55)), Vector((0.07, 0.02, 0.08)), mats["trim_gold"], bevel=0.003))
    return parts

def build_leg_armor(col, mats):
    parts = []
    for side, sx in (("L", 1), ("R", -1)):
        parts.append(create_box(f"cuisse_{side}", col, Vector((0.12 * sx, 0.02, (Z_HIP + Z_KNEE) / 2)), Vector((0.16, 0.16, 0.36)), mats["armor_red"], bevel=0.014, bevel_seg=4))
        parts.append(create_box(f"cuisse_trim_{side}", col, Vector((0.12 * sx, 0.09, (Z_HIP + Z_KNEE) / 2)), Vector((0.08, 0.02, 0.28)), mats["trim_gold"], bevel=0.004))
        parts.append(create_box(f"poleyn_{side}", col, Vector((0.12 * sx, 0.06, Z_KNEE)), Vector((0.12, 0.12, 0.12)), mats["armor_red_dark"], bevel=0.014))
        parts.append(create_box(f"poleyn_flare_{side}", col, Vector((0.12 * sx, 0.0, Z_KNEE + 0.02)), Vector((0.04, 0.16, 0.08)), mats["trim_gold"], bevel=0.005))
        parts.append(create_box(f"greave_{side}", col, Vector((0.11 * sx, 0.02, (Z_KNEE + Z_ANKLE) / 2)), Vector((0.14, 0.14, 0.32)), mats["armor_red"], bevel=0.012))
        parts.append(create_box(f"boot_{side}", col, Vector((0.11 * sx, 0.08, 0.06)), Vector((0.13, 0.26, 0.10)), mats["armor_red_dark"], bevel=0.012))
        parts.append(create_box(f"boot_toe_{side}", col, Vector((0.11 * sx, 0.18, 0.05)), Vector((0.10, 0.10, 0.07)), mats["armor_red"], bevel=0.01))
        parts.append(create_box(f"boot_trim_{side}", col, Vector((0.11 * sx, 0.10, 0.11)), Vector((0.11, 0.18, 0.03)), mats["trim_bronze"], bevel=0.004))
    return parts

def build_helmet(col, mats):
    parts = []
    hc = Vector((0, 0, Z_CHIN + HEAD * 0.45))
    parts.append(create_uv_sphere("helm_skull", col, hc, 0.12, mats["armor_red"], 32, 20))
    skull = parts[-1]; skull.scale = Vector((1.05, 1.15, 1.0))
    bpy.context.view_layer.objects.active = skull
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    parts.append(create_box("helm_visor", col, hc + Vector((0, 0.08, -0.02)), Vector((0.18, 0.10, 0.16)), mats["armor_red_dark"], bevel=0.01, bevel_seg=3))
    for sx in (1, -1):
        parts.append(create_box(f"helm_eye_{sx}", col, hc + Vector((0.045 * sx, 0.13, 0.01)), Vector((0.04, 0.02, 0.018)), mats["glow_red"], bevel=0.002))
        parts.append(create_box(f"helm_cheek_{sx}", col, hc + Vector((0.10 * sx, 0.04, -0.04)), Vector((0.05, 0.10, 0.12)), mats["armor_red"], bevel=0.008))
    parts.append(create_box("helm_brow", col, hc + Vector((0, 0.10, 0.06)), Vector((0.16, 0.06, 0.04)), mats["trim_gold"], bevel=0.005))
    crest_specs = [
        (Vector((0.0, -0.02, 0.14)), 0.04, 0.28, Euler((math.radians(-55), 0, 0))),
        (Vector((0.07, -0.04, 0.12)), 0.03, 0.22, Euler((math.radians(-50), math.radians(18), 0))),
        (Vector((-0.07, -0.04, 0.12)), 0.03, 0.22, Euler((math.radians(-50), math.radians(-18), 0))),
        (Vector((0.12, -0.02, 0.08)), 0.025, 0.16, Euler((math.radians(-40), math.radians(28), 0))),
        (Vector((-0.12, -0.02, 0.08)), 0.025, 0.16, Euler((math.radians(-40), math.radians(-28), 0))),
        (Vector((0.0, -0.08, 0.10)), 0.035, 0.20, Euler((math.radians(-70), 0, 0))),
    ]
    for i, (off, r, depth, rot) in enumerate(crest_specs):
        parts.append(create_cone(f"helm_crest_{i}", col, hc + off, r, depth, mats["trim_gold"] if i < 3 else mats["armor_red"], vertices=10, rotation=rot))
    parts.append(create_box("helm_nape", col, hc + Vector((0, -0.10, -0.06)), Vector((0.16, 0.08, 0.10)), mats["armor_red"], bevel=0.008))
    return parts


def build_greatsword(col, mats):
    parts = []
    blade_z = 1.05
    parts.append(create_box("blade_main", col, Vector((0.55, 0, blade_z)), Vector((0.08, 0.022, 0.95)), mats["steel"], bevel=0.004, bevel_seg=2))
    parts.append(create_box("blade_fuller", col, Vector((0.55, 0.0, blade_z)), Vector((0.025, 0.028, 0.80)), mats["glow_red"], bevel=0.002))
    tip = create_box("blade_tip", col, Vector((0.55, 0, blade_z + 0.52)), Vector((0.05, 0.018, 0.12)), mats["steel"], bevel=0.003)
    tip.scale = Vector((0.6, 1, 1))
    bpy.context.view_layer.objects.active = tip
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    parts.append(tip)
    for i, zoff in enumerate([-0.38, -0.32, -0.26]):
        for sx in (1, -1):
            parts.append(create_box(f"jag_{i}_{sx}", col, Vector((0.55 + 0.055 * sx, 0, blade_z + zoff)), Vector((0.03, 0.02, 0.04)), mats["steel_dark"], bevel=0.002))
    parts.append(create_box("guard_bar", col, Vector((0.55, 0, blade_z - 0.48)), Vector((0.28, 0.06, 0.05)), mats["armor_red"], bevel=0.008))
    for sx in (1, -1):
        parts.append(create_box(f"guard_wing_{sx}", col, Vector((0.55 + 0.16 * sx, 0, blade_z - 0.46)), Vector((0.10, 0.04, 0.10)), mats["armor_red_dark"], bevel=0.006, rotation=Euler((0, 0, math.radians(-25 * sx)))))
        parts.append(create_cone(f"guard_spike_{sx}", col, Vector((0.55 + 0.22 * sx, 0, blade_z - 0.42)), 0.02, 0.10, mats["trim_gold"], vertices=8, rotation=Euler((0, math.radians(20 * sx), 0))))
    parts.append(create_cyl("grip", col, Vector((0.55, 0, blade_z - 0.62)), 0.022, 0.22, mats["leather"], vertices=16))
    parts.append(create_box("grip_wrap", col, Vector((0.55, 0, blade_z - 0.62)), Vector((0.04, 0.04, 0.18)), mats["leather"], bevel=0.004))
    parts.append(create_box("pommel", col, Vector((0.55, 0, blade_z - 0.78)), Vector((0.07, 0.05, 0.07)), mats["trim_gold"], bevel=0.01))
    parts.append(create_uv_sphere("pommel_gem", col, Vector((0.55, 0.03, blade_z - 0.78)), 0.02, mats["glow_red"], 12, 8))
    sword = join_objects("Greatsword", parts, col)
    set_origin_to_point(sword, Vector((0.55, 0, blade_z - 0.62)))
    sword.location = Vector((0.55, 0, 0.95))
    return sword

def setup_world_lights():
    world = bpy.data.worlds.new("World"); bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.08, 0.08, 0.10, 1); bg.inputs[1].default_value = 0.6
    def lamp(name, type_, loc, energy, color, size=0.2):
        light_data = bpy.data.lights.new(name=name, type=type_)
        light_data.energy = energy; light_data.color = color
        if hasattr(light_data, "shadow_soft_size"): light_data.shadow_soft_size = size
        obj = bpy.data.objects.new(name, light_data)
        bpy.context.scene.collection.objects.link(obj); obj.location = loc; return obj
    lamp("key", "AREA", Vector((2.5, -2.2, 2.8)), 600, (1.0, 0.97, 0.92), 0.4)
    if hasattr(bpy.data.objects["key"].data, "size"): bpy.data.objects["key"].data.size = 1.5
    lamp("fill", "AREA", Vector((-2.4, -1.2, 1.8)), 220, (0.7, 0.78, 1.0), 0.6)
    if hasattr(bpy.data.objects["fill"].data, "size"): bpy.data.objects["fill"].data.size = 1.8
    lamp("rim", "AREA", Vector((0.2, 2.8, 2.2)), 350, (1.0, 0.75, 0.55), 0.4)
    lamp("front", "AREA", Vector((0.0, -3.0, 1.2)), 280, (1.0, 0.95, 0.9), 0.5)
    if hasattr(bpy.data.objects["front"].data, "size"): bpy.data.objects["front"].data.size = 2.0

def setup_camera(name, loc, look_at, ortho=False, ortho_scale=2.2):
    cam_data = bpy.data.cameras.new(name)
    cam = bpy.data.objects.new(name, cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (look_at - loc).to_track_quat("-Z", "Y").to_euler()
    if ortho: cam_data.type = "ORTHO"; cam_data.ortho_scale = ortho_scale
    else: cam_data.lens = 85
    return cam

def render_view(cam, path, res=1024, transparent=True):
    scene = bpy.context.scene
    scene.camera = cam; scene.render.engine = "CYCLES"; scene.cycles.samples = 64
    scene.render.resolution_x = res; scene.render.resolution_y = res
    scene.render.filepath = str(path)
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.render.film_transparent = transparent
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        for d in prefs.devices: d.use = True
        scene.cycles.device = "GPU"
    except Exception:
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.compute_device_type = "CUDA"
            scene.cycles.device = "GPU"
        except Exception:
            scene.cycles.device = "CPU"
    bpy.ops.render.render(write_still=True); print("Rendered", path)

def export_glb(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); bpy.context.view_layer.objects.active = obj
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True, export_materials="EXPORT", export_image_format="AUTO", export_texcoords=True, export_normals=True)
    print("Exported", path)

def reimport_check(glb_path):
    before = set(bpy.data.objects.keys())
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    after = set(bpy.data.objects.keys())
    new_names = sorted(after - before)
    tris, mats, dims = 0, set(), None
    for n in new_names:
        o = bpy.data.objects[n]
        if o.type != "MESH": continue
        tris += tri_count(o)
        for m in o.data.materials:
            if m: mats.add(m.name)
        bbox = [o.matrix_world @ Vector(c) for c in o.bound_box]
        xs=[v.x for v in bbox]; ys=[v.y for v in bbox]; zs=[v.z for v in bbox]
        dims = (max(xs)-min(xs), max(ys)-min(ys), max(zs)-min(zs))
    return {"imported_objects": new_names, "tris": tris, "materials": sorted(mats), "bbox_size_m": dims}

def write_readme(report):
    gap_txt = "\n".join(f"- {g}" for g in report.get("gaps", []))
    text = f"""# MU HD Swordman Pack

Reference-driven **3D** red-armored swordsman + separate greatsword (Miracle-MU-like silhouette).

## Blender
- Version: **{report.get('blender_version')}**
- Script: `scripts/build_mu_hd_swordman.py`

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --python \\
  tools/blender/mu_hd_swordman/scripts/build_mu_hd_swordman.py
```

## Triangle counts (actual)
- Body (`Swordman_HD`): **{report.get('body_tris')}**
- Greatsword: **{report.get('sword_tris')}**
- Target: body 15k–30k, sword 1k–3k

## Deliverables
| Path | Description |
|------|-------------|
| `blend/mu_hd_swordman.blend` | Editable source |
| `glb/swordman_hd.glb` | Body + armor |
| `glb/greatsword.glb` | Separate weapon, origin at grip |
| `textures/` | Baked basecolor if bake succeeded |
| `previews/` | front/side/back/three_quarter/topdown from **same** model |

## Validation
- Reimport body: `{report.get('reimport_body')}`
- Reimport sword: `{report.get('reimport_sword')}`
- Height: {report.get('body_height_m')} m

## Honest gaps vs Miracle collage
{gap_txt}

## Notes
- Side/back plates are **supplemental** (not traced from missing collage views).
- No rig/animation. Procedural hard-surface (bevel/subsurf), not hand-sculpted filigree.
"""
    (PACK_ROOT / "README.md").write_text(text, encoding="utf-8")


def main():
    report = {"blender_version": blender_version_str(), "gaps": []}
    print("Blender", report["blender_version"])
    clear_scene()
    mats = build_materials()
    body_col = ensure_collection("Swordman")
    sword_col = ensure_collection("Weapon")
    parts = []
    parts += build_under_suit(body_col, mats)
    parts += build_torso_armor(body_col, mats)
    parts += build_pauldrons(body_col, mats)
    parts += build_arm_armor(body_col, mats)
    parts += build_leg_armor(body_col, mats)
    parts += build_helmet(body_col, mats)
    body = join_objects("Swordman_HD", parts, body_col)
    # Soften primitive hard edges slightly (still hard-surface, not organic sculpt)
    try:
        mod = body.modifiers.new("LapSmooth", "LAPLACIANSMOOTH")
        mod.iterations = 5
        mod.lambda_factor = 0.28
        apply_all_modifiers(body)
    except Exception as e:
        print("SMOOTH_WARN", e)
    set_body_origin_feet(body)
    smart_uv(body)
    sword = build_greatsword(sword_col, mats)
    smart_uv(sword)
    body_tris, sword_tris = tri_count(body), tri_count(sword)
    report["body_tris"], report["sword_tris"] = body_tris, sword_tris
    print(f"TRI body={body_tris} sword={sword_tris}")
    if body_tris < 12000:
        print("Applying Subsurf level 1 to body")
        mod = body.modifiers.new("DetailSubsurf", "SUBSURF"); mod.levels = 1; mod.render_levels = 1
        apply_all_modifiers(body); shade_smooth(body, 35); smart_uv(body)
        report["body_tris"] = body_tris = tri_count(body)
        print(f"TRI after subsurf body={body_tris}")
    if sword_tris < 800:
        mod = sword.modifiers.new("DetailSubsurf", "SUBSURF"); mod.levels = 1; mod.render_levels = 1
        apply_all_modifiers(sword); shade_smooth(sword, 30); smart_uv(sword)
        report["sword_tris"] = sword_tris = tri_count(sword)
    bbox = [body.matrix_world @ Vector(c) for c in body.bound_box]
    report["body_height_m"] = round(max(v.z for v in bbox) - min(v.z for v in bbox), 3)
    # Write solid reference color charts (not projecting collage). Keep Principled on mesh
    # so GLB metal/rough stays correct — full-sheet bake was washing colors to grey.
    try:
        _write_solid_texture(TEX_DIR / "swordman_palette.png", [
            ((0.28, 0.045, 0.04), "armor_red"),
            ((0.14, 0.025, 0.022), "oxblood"),
            ((0.42, 0.28, 0.10), "dark_gold"),
            ((0.06, 0.04, 0.03), "leather"),
            ((0.55, 0.57, 0.60), "steel"),
        ], 2048)
        _write_solid_texture(TEX_DIR / "greatsword_palette.png", [
            ((0.55, 0.57, 0.60), "steel"),
            ((0.28, 0.045, 0.04), "guard_red"),
            ((0.42, 0.28, 0.10), "gold"),
            ((0.6, 0.05, 0.02), "fuller"),
        ], 1024)
    except Exception:
        traceback.print_exc()
        report["gaps"].append("Palette texture write failed; meshes still use Principled glTF materials.")
    setup_world_lights()
    look = Vector((0, 0, 0.95))
    cams = {
        "front": setup_camera("cam_front", Vector((0, -3.2, 0.95)), look, True, 2.1),
        "side": setup_camera("cam_side", Vector((3.2, 0, 0.95)), look, True, 2.1),
        "back": setup_camera("cam_back", Vector((0, 3.2, 0.95)), look, True, 2.1),
        "three_quarter": setup_camera("cam_34", Vector((2.2, -2.4, 1.35)), look, False),
        "topdown": setup_camera("cam_top", Vector((0.4, -0.8, 3.6)), look, False),
    }
    for key, cam in cams.items():
        render_view(cam, PREV_DIR / f"swordman_{key}.png", 1024, True)
    body.hide_render = True
    cam_sw = setup_camera("cam_sword", Vector((1.4, -1.6, 1.0)), Vector((0.55, 0, 1.0)), False)
    render_view(cam_sw, PREV_DIR / "greatsword_three_quarter.png", 1024, True)
    body.hide_render = False
    blend_path = BLEND_DIR / "mu_hd_swordman.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path)); print("Saved", blend_path)
    export_glb(body, GLB_DIR / "swordman_hd.glb")
    export_glb(sword, GLB_DIR / "greatsword.glb")
    report["reimport_body"] = reimport_check(GLB_DIR / "swordman_hd.glb")
    report["reimport_sword"] = reimport_check(GLB_DIR / "greatsword.glb")
    report["gaps"].extend([
        "Ornate filigree / dragon engravings from the collage are NOT sculpted — plate blocks + bevels + gold trim only.",
        "Helmet horn crests approximate swept multi-horn silhouette; not 1:1 to collage turnaround.",
        "Pauldron spikes are thin beveled boxes; collage shows more ornate blade-like layered spikes.",
        "No hand fingers / face under helmet; eyes are emission slits.",
        "Back/side armor is supplemental design.",
        "Procedural hard-surface; not retopo of high-res sculpt. Closer than prior blockout, still below hand-authored MU hero art.",
    ])
    if body_tris < 15000:
        report["gaps"].append(f"Body tris {body_tris} below 15k — detail is separate plates, not dense mesh.")
    if body_tris > 30000:
        report["gaps"].append(f"Body tris {body_tris} above 30k — consider decimate for mobile.")
    if sword_tris < 1000 or sword_tris > 3000:
        report["gaps"].append(f"Sword tris {sword_tris} outside 1k–3k band.")
    REPORT_PATH.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    write_readme(report)
    print("DONE", {k: report[k] for k in ("body_tris", "sword_tris", "body_height_m", "blender_version")})
    return 0

if __name__ == "__main__":
    try: sys.exit(main())
    except Exception:
        traceback.print_exc(); sys.exit(1)
