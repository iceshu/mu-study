#!/usr/bin/env python3
"""
MU-style simplified low-poly mobile asset pack for Godot.
Regenerable Blender Python script — run with:

  /Applications/Blender.app/Contents/MacOS/Blender --background \\
    --python tools/blender/mu_lowpoly_pack/scripts/build_mu_lowpoly_pack.py

Order: longsword first, then swordman / shield / helmet / hp_potion.
Outputs under tools/blender/mu_lowpoly_pack/{blend,exports,renders}/
"""
from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector, Matrix, Euler

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_PATH = Path(__file__).resolve()
PACK_ROOT = SCRIPT_PATH.parent.parent  # mu_lowpoly_pack/
BLEND_DIR = PACK_ROOT / "blend"
EXPORT_DIR = PACK_ROOT / "exports"
RENDER_DIR = PACK_ROOT / "renders"
REPORT_PATH = PACK_ROOT / "tri_report.json"

for d in (BLEND_DIR, EXPORT_DIR, RENDER_DIR):
    d.mkdir(parents=True, exist_ok=True)

# ---------------------------------------------------------------------------
# Scene helpers
# ---------------------------------------------------------------------------

def blender_version_str() -> str:
    v = bpy.app.version
    return f"{v[0]}.{v[1]}.{v[2]}"


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras,
                 bpy.data.lights, bpy.data.images, bpy.data.collections):
        for block in list(coll):
            try:
                coll.remove(block)
            except Exception:
                pass
    # Keep default collection
    if "Collection" not in bpy.data.collections:
        bpy.data.collections.new("Collection")


def ensure_collection(name: str) -> bpy.types.Collection:
    if name in bpy.data.collections:
        col = bpy.data.collections[name]
    else:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def link_to_collection(obj: bpy.types.Object, col: bpy.types.Collection) -> None:
    # unlink from all, link to target
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    if obj.name not in col.objects:
        col.objects.link(obj)


def set_origin_world(obj: bpy.types.Object, world_point: Vector) -> None:
    """Move object origin to world_point without moving mesh visually."""
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    cursor = bpy.context.scene.cursor
    prev = cursor.location.copy()
    cursor.location = world_point
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    cursor.location = prev
    obj.select_set(False)


def apply_transforms(obj: bpy.types.Object, loc=False, rot=True, scale=True) -> None:
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=loc, rotation=rot, scale=scale)
    obj.select_set(False)


def count_tris(obj: bpy.types.Object) -> int:
    if obj.type != "MESH" or obj.data is None:
        return 0
    mesh = obj.data
    # Prefer evaluated for modifiers; we have none, so raw is fine
    tris = 0
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    return tris


def count_tris_objects(objs) -> int:
    return sum(count_tris(o) for o in objs if o is not None)


def make_mat(name: str, color, metallic=0.0, roughness=0.45,
             emission=None, emission_strength=0.0, alpha=1.0) -> bpy.types.Material:
    # Reuse if exists
    if name in bpy.data.materials:
        m = bpy.data.materials[name]
    else:
        m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        nt.nodes.clear()
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def set_in(candidates, value):
        for n in candidates:
            if n in bsdf.inputs:
                sock = bsdf.inputs[n]
                try:
                    sock.default_value = value
                except Exception:
                    # scalar vs color
                    if hasattr(sock, "default_value"):
                        try:
                            sock.default_value = float(value) if isinstance(value, (int, float)) else value
                        except Exception:
                            pass
                return

    col = list(color)
    if len(col) == 3:
        col = col + [1.0]
    col[3] = alpha
    set_in(["Base Color"], col[:4])
    set_in(["Metallic"], float(metallic))
    set_in(["Roughness"], float(roughness))
    if emission is not None:
        ecol = list(emission)
        if len(ecol) == 3:
            ecol = ecol + [1.0]
        set_in(["Emission Color", "Emission"], ecol[:4])
        set_in(["Emission Strength"], float(emission_strength))
    if alpha < 1.0:
        set_in(["Alpha"], float(alpha))
        # Blender 4+/5 blend method
        if hasattr(m, "blend_method"):
            m.blend_method = "BLEND"
        if hasattr(m, "surface_render_method"):
            try:
                m.surface_render_method = "BLENDED"
            except Exception:
                pass
    return m


def apply_mat(obj: bpy.types.Object, material: bpy.types.Material) -> None:
    if obj.data.materials:
        obj.data.materials[0] = material
    else:
        obj.data.materials.append(material)


def add_cube(name, loc, size_xyz, material, rot=(0, 0, 0), col=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size_xyz
    apply_transforms(obj)
    apply_mat(obj, material)
    if col:
        link_to_collection(obj, col)
    return obj


def add_cylinder(name, loc, radius, depth, material, vertices=12, rot=(0, 0, 0), col=None):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rot
    )
    obj = bpy.context.active_object
    obj.name = name
    apply_transforms(obj)
    apply_mat(obj, material)
    if col:
        link_to_collection(obj, col)
    return obj


def add_uvsphere(name, loc, radius, material, segments=12, rings=8, col=None):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments, ring_count=rings, radius=radius, location=loc
    )
    obj = bpy.context.active_object
    obj.name = name
    apply_transforms(obj)
    apply_mat(obj, material)
    if col:
        link_to_collection(obj, col)
    return obj


def add_cone(name, loc, radius1, depth, material, vertices=10, rot=(0, 0, 0), col=None):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices, radius1=radius1, radius2=0.0, depth=depth,
        location=loc, rotation=rot
    )
    obj = bpy.context.active_object
    obj.name = name
    apply_transforms(obj)
    apply_mat(obj, material)
    if col:
        link_to_collection(obj, col)
    return obj


def join_objects(objs, name: str) -> bpy.types.Object:
    objs = [o for o in objs if o is not None]
    if not objs:
        raise RuntimeError("join_objects: empty")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    return joined


def parent_keep(child: bpy.types.Object, parent: bpy.types.Object) -> None:
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


# ---------------------------------------------------------------------------
# Materials (shared palette)
# ---------------------------------------------------------------------------

def palette():
    return {
        "steel": make_mat("MU_Steel", (0.72, 0.74, 0.78), metallic=0.85, roughness=0.35),
        "steel_dark": make_mat("MU_SteelDark", (0.28, 0.30, 0.33), metallic=0.8, roughness=0.4),
        "gold": make_mat("MU_Gold", (0.85, 0.65, 0.18), metallic=0.9, roughness=0.28),
        "gem_red": make_mat("MU_GemRed", (0.75, 0.05, 0.08), metallic=0.15, roughness=0.2,
                            emission=(0.9, 0.05, 0.05), emission_strength=0.6),
        "armor_red": make_mat("MU_ArmorRed", (0.45, 0.08, 0.08), metallic=0.55, roughness=0.38),
        "armor_dark": make_mat("MU_ArmorDark", (0.18, 0.18, 0.20), metallic=0.65, roughness=0.42),
        "leather": make_mat("MU_Leather", (0.22, 0.14, 0.10), metallic=0.0, roughness=0.7),
        "skin": make_mat("MU_Skin", (0.72, 0.55, 0.45), metallic=0.0, roughness=0.55),
        "cork": make_mat("MU_Cork", (0.42, 0.28, 0.14), metallic=0.0, roughness=0.85),
        "glass": make_mat("MU_GlassSimple", (0.85, 0.9, 0.95), metallic=0.0, roughness=0.15, alpha=0.35),
        "liquid_red": make_mat("MU_LiquidRed", (0.7, 0.05, 0.08), metallic=0.0, roughness=0.35,
                               emission=(0.6, 0.02, 0.02), emission_strength=0.25),
        "liquid_red_opaque": make_mat("MU_LiquidRedOpaque", (0.65, 0.04, 0.06), metallic=0.0, roughness=0.4),
    }


# ---------------------------------------------------------------------------
# Lighting + camera for renders
# ---------------------------------------------------------------------------

def setup_studio_lights(col: bpy.types.Collection) -> None:
    # Key
    bpy.ops.object.light_add(type="AREA", location=(2.2, -2.5, 2.8))
    key = bpy.context.active_object
    key.name = "Light_Key"
    key.data.energy = 250
    key.data.size = 2.5
    key.rotation_euler = (math.radians(50), 0, math.radians(35))
    link_to_collection(key, col)
    # Fill
    bpy.ops.object.light_add(type="AREA", location=(-2.0, -1.5, 1.8))
    fill = bpy.context.active_object
    fill.name = "Light_Fill"
    fill.data.energy = 80
    fill.data.size = 3.0
    fill.rotation_euler = (math.radians(60), 0, math.radians(-40))
    link_to_collection(fill, col)
    # Rim
    bpy.ops.object.light_add(type="AREA", location=(0.5, 2.5, 2.0))
    rim = bpy.context.active_object
    rim.name = "Light_Rim"
    rim.data.energy = 120
    rim.data.size = 2.0
    rim.rotation_euler = (math.radians(40), 0, math.radians(180))
    link_to_collection(rim, col)


def setup_camera_three_quarter(target: Vector, distance: float = 2.4,
                               elev_deg: float = 18.0, azim_deg: float = -40.0,
                               col: bpy.types.Collection | None = None) -> bpy.types.Object:
    elev = math.radians(elev_deg)
    azim = math.radians(azim_deg)
    loc = target + Vector((
        distance * math.cos(elev) * math.sin(azim),
        -distance * math.cos(elev) * math.cos(azim),
        distance * math.sin(elev),
    ))
    bpy.ops.object.camera_add(location=loc)
    cam = bpy.context.active_object
    cam.name = "Cam_ThreeQuarter"
    # Look at target
    direction = target - loc
    rot_quat = direction.to_track_quat("-Z", "Y")
    cam.rotation_euler = rot_quat.to_euler()
    cam.data.lens = 50
    cam.data.clip_start = 0.05
    cam.data.clip_end = 100
    bpy.context.scene.camera = cam
    if col:
        link_to_collection(cam, col)
    return cam


def setup_camera_ortho(axis: str, target: Vector, scale: float,
                       col: bpy.types.Collection | None = None) -> bpy.types.Object:
    """axis: front (+Y looking -Y), side (+X looking -X), back (-Y looking +Y)."""
    dist = 4.0
    if axis == "front":
        loc = target + Vector((0, -dist, 0))
        # Look +Y direction from -Y: track -Z toward target
    elif axis == "side":
        loc = target + Vector((dist, 0, 0))
    elif axis == "back":
        loc = target + Vector((0, dist, 0))
    else:
        raise ValueError(axis)
    bpy.ops.object.camera_add(location=loc)
    cam = bpy.context.active_object
    cam.name = f"Cam_Ortho_{axis}"
    direction = target - loc
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    bpy.context.scene.camera = cam
    if col:
        link_to_collection(cam, col)
    return cam


def configure_render(res=1024) -> None:
    scene = bpy.context.scene
    # Prefer EEVEE
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    if "BLENDER_EEVEE_NEXT" in engines:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    elif "BLENDER_EEVEE" in engines:
        scene.render.engine = "BLENDER_EEVEE"
    else:
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 64

    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.film_transparent = True
    # World dark transparent-ish
    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.02, 0.02, 0.03, 1)
        bg.inputs[1].default_value = 0.3


def render_to(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    if not path.exists():
        raise RuntimeError(f"Render failed, missing: {path}")


def export_glb(objects, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        if o is None:
            continue
        o.select_set(True)
        # also select children
        for c in o.children_recursive:
            c.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    # Blender 3+/4+/5 glTF export
    kwargs = dict(
        filepath=str(path),
        use_selection=True,
        export_apply=True,
    )
    # Compatibility across versions
    try:
        bpy.ops.export_scene.gltf(
            filepath=str(path),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
        )
    except TypeError:
        # older/newer signature differences
        bpy.ops.export_scene.gltf(
            filepath=str(path),
            export_format="GLB",
            use_selection=True,
        )
    if not path.exists() or path.stat().st_size < 100:
        raise RuntimeError(f"GLB export failed or empty: {path}")


def iter_hierarchy(roots):
    seen = set()
    stack = list(roots)
    while stack:
        o = stack.pop()
        if o is None or o.name in seen:
            continue
        seen.add(o.name)
        yield o
        stack.extend(list(o.children))


def isolate_for_render(keep_roots: list) -> list:
    """Hide everything except keep hierarchy + lights/cameras. Returns list of (obj, hide_render, hide_viewport) to restore."""
    keep = {o.name for o in iter_hierarchy(keep_roots)}
    restore = []
    for obj in bpy.data.objects:
        restore.append((obj, obj.hide_render, obj.hide_viewport, obj.hide_set if False else None))
        if obj.type in ("CAMERA", "LIGHT"):
            obj.hide_render = False
            obj.hide_viewport = False
            continue
        hide = obj.name not in keep
        obj.hide_render = hide
        obj.hide_viewport = hide
    # Force view layer update
    bpy.context.view_layer.update()
    return restore


def restore_visibility(restore) -> None:
    for item in restore:
        obj, hr, hv = item[0], item[1], item[2]
        try:
            obj.hide_render = hr
            obj.hide_viewport = hv
        except ReferenceError:
            pass


# ---------------------------------------------------------------------------
# 1) LONGSWORD
# ---------------------------------------------------------------------------

def build_longsword(mats, col) -> tuple[bpy.types.Object, dict]:
    """
    Silver-grey wide blade, gold crossguard, red gem.
    Origin at grip (hand hold point).
    Parts joined into one mesh object 'Longsword' for export simplicity,
    but built from separate primitives first.
    """
    parts = []
    # Blade: wide, flat-ish (along +Z from guard toward tip for MU-ish vertical sword in hand)
    # We'll orient sword with tip +Z, grip at origin — common for attachment.
    # Blade body
    blade = add_cube("LS_Blade", (0, 0, 0.55), (0.06, 0.014, 0.55), mats["steel"], col=col)
    parts.append(blade)
    # Blade tip taper via cone
    tip = add_cone("LS_Tip", (0, 0, 1.15), 0.06, 0.12, mats["steel"], vertices=4,
                   rot=(0, 0, math.radians(45)), col=col)
    # Flatten tip a bit
    tip.scale = (1.0, 0.28, 1.0)
    apply_transforms(tip)
    parts.append(tip)
    # Fuller / center ridge (darker)
    fuller = add_cube("LS_Fuller", (0, 0, 0.55), (0.012, 0.014, 0.48), mats["steel_dark"], col=col)
    parts.append(fuller)
    # Crossguard
    guard = add_cube("LS_Guard", (0, 0, 0.02), (0.16, 0.035, 0.03), mats["gold"], col=col)
    parts.append(guard)
    # Guard ends balls
    for sx in (-0.085, 0.085):
        ball = add_uvsphere(f"LS_GuardEnd_{sx}", (sx, 0, 0.02), 0.022, mats["gold"],
                            segments=10, rings=6, col=col)
        parts.append(ball)
    # Red gem in guard center
    gem = add_uvsphere("LS_Gem", (0, 0.028, 0.02), 0.02, mats["gem_red"],
                       segments=10, rings=6, col=col)
    parts.append(gem)
    # Grip
    grip = add_cylinder("LS_Grip", (0, 0, -0.10), 0.022, 0.18, mats["leather"],
                        vertices=10, col=col)
    parts.append(grip)
    # Pommel
    pommel = add_uvsphere("LS_Pommel", (0, 0, -0.22), 0.032, mats["gold"],
                          segments=10, rings=6, col=col)
    parts.append(pommel)

    sword = join_objects(parts, "Longsword")
    link_to_collection(sword, col)
    # Origin at grip center (approx z=-0.08 between guard and grip mid)
    # After join, object origin may be at first part; reset to grip
    set_origin_world(sword, Vector((0, 0, -0.08)))
    # Move so origin is at world 0 for clean export
    sword.location = (0, 0, 0)
    apply_transforms(sword, loc=True, rot=True, scale=True)

    tris = count_tris(sword)
    info = {"name": "Longsword", "tris": tris, "objects": ["Longsword"]}
    if tris > 1500:
        print(f"WARNING: Longsword tris {tris} > 1500")
    return sword, info


# ---------------------------------------------------------------------------
# 2) SHIELD
# ---------------------------------------------------------------------------

def build_shield(mats, col) -> tuple[bpy.types.Object, dict]:
    parts = []
    # Main face
    face = add_cube("SH_Face", (0, 0, 0.28), (0.32, 0.04, 0.42), mats["armor_dark"], col=col)
    parts.append(face)
    # Metal rim (slightly larger, thinner)
    rim = add_cube("SH_Rim", (0, 0, 0.28), (0.36, 0.03, 0.46), mats["steel"], col=col)
    # Inset rim visually by scaling Y smaller — actually join as border look via bigger plate behind
    parts.append(rim)
    # Red geometric emblem (diamond)
    emblem = add_cube("SH_Emblem", (0, 0.03, 0.30), (0.10, 0.02, 0.10), mats["gem_red"],
                      rot=(0, math.radians(45), 0), col=col)
    parts.append(emblem)
    # Inner red cross bars (simple)
    bar_h = add_cube("SH_BarH", (0, 0.028, 0.30), (0.18, 0.015, 0.03), mats["armor_red"], col=col)
    bar_v = add_cube("SH_BarV", (0, 0.028, 0.30), (0.03, 0.015, 0.18), mats["armor_red"], col=col)
    parts.append(bar_h)
    parts.append(bar_v)
    # Grip bar on back (for origin at grip)
    grip = add_cylinder("SH_Grip", (0, -0.05, 0.28), 0.025, 0.16, mats["leather"],
                        vertices=8, rot=(math.radians(90), 0, 0), col=col)
    parts.append(grip)

    shield = join_objects(parts, "Shield")
    link_to_collection(shield, col)
    # Origin at grip / wear center (back grip)
    set_origin_world(shield, Vector((0, -0.05, 0.28)))
    shield.location = (0, 0, 0)
    apply_transforms(shield, loc=True, rot=True, scale=True)

    tris = count_tris(shield)
    info = {"name": "Shield", "tris": tris, "objects": ["Shield"]}
    if tris > 1500:
        print(f"WARNING: Shield tris {tris} > 1500")
    return shield, info


# ---------------------------------------------------------------------------
# 3) HELMET
# ---------------------------------------------------------------------------

def build_helmet(mats, col) -> tuple[bpy.types.Object, dict]:
    parts = []
    # Dome
    dome = add_uvsphere("HM_Dome", (0, 0, 0.08), 0.14, mats["armor_dark"],
                        segments=12, rings=8, col=col)
    # Flatten bottom half by deleting? Use boolean-ish: scale and cut with cubes — keep simple:
    # Scale dome, add face plate
    dome.scale = (1.05, 1.1, 0.85)
    apply_transforms(dome)
    parts.append(dome)
    # Face plate with eye slit (two plates leaving gap)
    # Brow ridge (slightly above eye line)
    brow = add_cube("HM_Brow", (0, -0.125, 0.115), (0.14, 0.045, 0.035), mats["armor_red"], col=col)
    cheek_l = add_cube("HM_CheekL", (-0.075, -0.12, 0.015), (0.055, 0.04, 0.09), mats["armor_dark"], col=col)
    cheek_r = add_cube("HM_CheekR", (0.075, -0.12, 0.015), (0.055, 0.04, 0.09), mats["armor_dark"], col=col)
    chin = add_cube("HM_Chin", (0, -0.11, -0.045), (0.11, 0.04, 0.04), mats["armor_dark"], col=col)
    parts.extend([brow, cheek_l, cheek_r, chin])
    # Dark eye-slit cavity (NOT red) — reads as opening
    eye_in = add_cube("HM_EyeInset", (0, -0.14, 0.055), (0.11, 0.025, 0.028), mats["steel_dark"], col=col)
    parts.append(eye_in)
    # Small crest ridge
    crest = add_cube("HM_Crest", (0, 0, 0.18), (0.02, 0.08, 0.06), mats["gold"], col=col)
    parts.append(crest)
    # Side flanges
    for sx, nm in ((-0.14, "L"), (0.14, "R")):
        fl = add_cube(f"HM_Flange{nm}", (sx, 0, 0.04), (0.03, 0.10, 0.10), mats["steel"], col=col)
        parts.append(fl)

    helmet = join_objects(parts, "Helmet")
    link_to_collection(helmet, col)
    # Origin at wear center (approx head center)
    set_origin_world(helmet, Vector((0, 0, 0.06)))
    helmet.location = (0, 0, 0)
    apply_transforms(helmet, loc=True, rot=True, scale=True)

    tris = count_tris(helmet)
    info = {"name": "Helmet", "tris": tris, "objects": ["Helmet"]}
    if tris > 1500:
        print(f"WARNING: Helmet tris {tris} > 1500")
    return helmet, info


# ---------------------------------------------------------------------------
# 4) HP POTION (bottle + liquid separate)
# ---------------------------------------------------------------------------

def build_hp_potion(mats, col) -> tuple[list[bpy.types.Object], dict]:
    # Bottle body (simple opaque-friendly glass + separate liquid)
    bottle_body = add_uvsphere("PotionBottle_Body", (0, 0, 0.09), 0.07, mats["glass"],
                               segments=12, rings=8, col=col)
    bottle_body.scale = (1.0, 1.0, 1.35)
    apply_transforms(bottle_body)
    # Neck
    neck = add_cylinder("PotionBottle_Neck", (0, 0, 0.20), 0.028, 0.06, mats["glass"],
                        vertices=10, col=col)
    # Rim
    rim = add_cylinder("PotionBottle_Rim", (0, 0, 0.235), 0.034, 0.02, mats["steel_dark"],
                       vertices=10, col=col)
    bottle = join_objects([bottle_body, neck, rim], "PotionBottle")
    link_to_collection(bottle, col)

    # Liquid (separate object) — opaque fallback material also available via liquid_red_opaque
    liquid = add_uvsphere("PotionLiquid", (0, 0, 0.08), 0.055, mats["liquid_red_opaque"],
                          segments=10, rings=7, col=col)
    liquid.scale = (1.0, 1.0, 1.15)
    apply_transforms(liquid)
    link_to_collection(liquid, col)

    # Cork / stopper (part of bottle group but separate mesh for clarity — join to cork object)
    cork = add_cylinder("PotionCork", (0, 0, 0.26), 0.026, 0.04, mats["cork"],
                        vertices=10, col=col)
    link_to_collection(cork, col)

    # Parent liquid + cork under empty? Keep three objects; root empty for origin
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(0, 0, 0))
    root = bpy.context.active_object
    root.name = "HP_Potion"
    link_to_collection(root, col)
    parent_keep(bottle, root)
    parent_keep(liquid, root)
    parent_keep(cork, root)
    # Origin already at base-ish; move so origin at bottle bottom center
    # Bottom of body approx z=0 after sphere — shift up so feet of bottle at 0
    # Current lowest ~ -0.01; set root at 0
    set_origin_world(root, Vector((0, 0, 0)))

    objs = [root, bottle, liquid, cork]
    tris = count_tris_objects([bottle, liquid, cork])
    info = {
        "name": "HP_Potion",
        "tris": tris,
        "objects": ["HP_Potion", "PotionBottle", "PotionLiquid", "PotionCork"],
        "note": "Bottle and liquid are separate meshes; liquid uses opaque material (no complex transparency).",
    }
    if tris > 1500:
        print(f"WARNING: HP_Potion tris {tris} > 1500")
    return objs, info


# ---------------------------------------------------------------------------
# 5) SWORDMAN (A-pose) — body only; gear kept separate
# ---------------------------------------------------------------------------

def build_swordman(mats, col) -> tuple[bpy.types.Object, dict]:
    """
    ~1.8m, ~5-head male, dark red + dark grey armor, large shoulders.
    A-pose. No fingers, no hair strands, no cloth sim, no rig.
    Origin at feet center.
    """
    parts = []
    # Proportions: total height 1.8m, head ~0.36m (5 heads)
    # Feet at z=0
    # Legs
    for sx, side in ((-0.11, "L"), (0.11, "R")):
        thigh = add_cube(f"SM_Thigh{side}", (sx, 0, 0.55), (0.09, 0.10, 0.28), mats["armor_dark"], col=col)
        shin = add_cube(f"SM_Shin{side}", (sx, 0, 0.22), (0.08, 0.09, 0.26), mats["armor_dark"], col=col)
        boot = add_cube(f"SM_Boot{side}", (sx, 0.04, 0.05), (0.10, 0.16, 0.09), mats["armor_dark"], col=col)
        parts.extend([thigh, shin, boot])
        # Knee pad
        knee = add_cube(f"SM_Knee{side}", (sx, 0.02, 0.38), (0.07, 0.06, 0.07), mats["steel"], col=col)
        parts.append(knee)

    # Pelvis / belt
    pelvis = add_cube("SM_Pelvis", (0, 0, 0.78), (0.24, 0.14, 0.14), mats["armor_dark"], col=col)
    belt = add_cube("SM_Belt", (0, 0, 0.86), (0.26, 0.15, 0.05), mats["gold"], col=col)
    parts.extend([pelvis, belt])

    # Torso
    torso = add_cube("SM_Torso", (0, 0, 1.12), (0.28, 0.16, 0.36), mats["armor_red"], col=col)
    chest_plate = add_cube("SM_Chest", (0, 0.02, 1.18), (0.22, 0.14, 0.22), mats["armor_dark"], col=col)
    parts.extend([torso, chest_plate])
    # Abs / lower chest accent
    accent = add_cube("SM_Accent", (0, 0.09, 1.05), (0.12, 0.03, 0.10), mats["steel"], col=col)
    parts.append(accent)

    # Neck
    neck = add_cylinder("SM_Neck", (0, 0, 1.36), 0.05, 0.08, mats["skin"], vertices=10, col=col)
    parts.append(neck)

    # Head (simplified face — eye sockets as dark cubes)
    head = add_uvsphere("SM_Head", (0, 0, 1.52), 0.12, mats["skin"], segments=12, rings=8, col=col)
    head.scale = (1.0, 1.05, 1.1)
    apply_transforms(head)
    parts.append(head)
    # Brow / jaw hint
    jaw = add_cube("SM_Jaw", (0, -0.06, 1.44), (0.10, 0.06, 0.06), mats["skin"], col=col)
    parts.append(jaw)
    for sx, nm in ((-0.04, "L"), (0.04, "R")):
        eye = add_cube(f"SM_Eye{nm}", (sx, -0.11, 1.54), (0.025, 0.015, 0.015), mats["steel_dark"], col=col)
        parts.append(eye)

    # Large shoulder pads + connected A-pose arms (no floating gaps)
    # Arm chain along local +X then rotate around Y? Use Z-up, arms swing out in XZ via placement.
    for side, sign in (("L", -1.0), ("R", 1.0)):
        sx = sign * 0.30
        shoulder = add_cube(f"SM_Shoulder{side}", (sx, 0, 1.30), (0.20, 0.17, 0.15), mats["armor_red"], col=col)
        shoulder_top = add_cube(f"SM_ShoulderTop{side}", (sx, 0, 1.41), (0.15, 0.13, 0.06), mats["steel"], col=col)
        parts.extend([shoulder, shoulder_top])
        # Upper arm: from shoulder down-out
        u_cx = sign * 0.48
        u_cz = 1.10
        uarm = add_cube(f"SM_UpperArm{side}", (u_cx, 0, u_cz), (0.10, 0.10, 0.28), mats["armor_dark"], col=col)
        uarm.rotation_euler = (0, 0, math.radians(sign * 28))
        apply_transforms(uarm)
        # Gold band mid upper-arm
        band = add_cube(f"SM_ArmBand{side}", (sign * 0.48, 0, 1.10), (0.11, 0.11, 0.06), mats["gold"], col=col)
        parts.append(band)
        # Forearm continues out-down
        f_cx = sign * 0.70
        f_cz = 0.86
        farm = add_cube(f"SM_ForeArm{side}", (f_cx, 0, f_cz), (0.085, 0.085, 0.26), mats["armor_dark"], col=col)
        farm.rotation_euler = (0, 0, math.radians(sign * 28))
        apply_transforms(farm)
        # Fist block at end
        fist = add_cube(f"SM_Fist{side}", (sign * 0.90, 0, 0.66), (0.08, 0.09, 0.09), mats["leather"], col=col)
        parts.extend([uarm, farm, fist])

    # Back plate
    back = add_cube("SM_Back", (0, -0.08, 1.12), (0.26, 0.06, 0.32), mats["armor_dark"], col=col)
    parts.append(back)

    body = join_objects(parts, "Swordman")
    link_to_collection(body, col)
    # Origin at feet center
    set_origin_world(body, Vector((0, 0, 0)))
    body.location = (0, 0, 0)
    apply_transforms(body, loc=True, rot=True, scale=True)

    # Scale to ~1.8 m height (feet stay near z=0)
    xs = [v.co.x for v in body.data.vertices]
    ys = [v.co.y for v in body.data.vertices]
    zs = [v.co.z for v in body.data.vertices]
    height = max(zs) - min(zs)
    target_h = 1.8
    if height > 0.01:
        s = target_h / height
        body.scale = (s, s, s)
        apply_transforms(body, loc=False, rot=False, scale=True)
        # Re-seat origin at feet (min z -> 0)
        zs2 = [v.co.z for v in body.data.vertices]
        zmin = min(zs2)
        body.location.z -= zmin
        apply_transforms(body, loc=True, rot=False, scale=False)
        set_origin_world(body, Vector((0, 0, 0)))
        body.location = (0, 0, 0)
        apply_transforms(body, loc=True, rot=True, scale=True)
    xs = [v.co.x for v in body.data.vertices]
    ys = [v.co.y for v in body.data.vertices]
    zs = [v.co.z for v in body.data.vertices]
    height = max(zs) - min(zs)
    tris = count_tris(body)
    info = {
        "name": "Swordman",
        "tris": tris,
        "height_m": round(height, 3),
        "bbox": {
            "x": [round(min(xs), 3), round(max(xs), 3)],
            "y": [round(min(ys), 3), round(max(ys), 3)],
            "z": [round(min(zs), 3), round(max(zs), 3)],
        },
        "objects": ["Swordman"],
    }
    if tris > 6000:
        print(f"WARNING: Swordman tris {tris} > 6000")
    print(f"Swordman height≈{height:.3f}m tris={tris}")
    return body, info


# ---------------------------------------------------------------------------
# Layout for master blend (place assets apart so they don't overlap)
# ---------------------------------------------------------------------------

LAYOUT = {
    "Longsword": Vector((-2.5, 0, 0)),
    "Shield": Vector((-1.2, 0, 0)),
    "Helmet": Vector((0.0, 0, 0)),
    "HP_Potion": Vector((1.2, 0, 0)),
    "Swordman": Vector((3.2, 0, 0)),
}


def place(obj, key: str):
    if obj is None:
        return
    obj.location = LAYOUT.get(key, Vector((0, 0, 0)))


# ---------------------------------------------------------------------------
# Render helpers per asset
# ---------------------------------------------------------------------------

def bounds_center_size(objs):
    coords = []
    for o in objs:
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            coords.append(o.matrix_world @ v.co)
        for c in o.children_recursive:
            if c.type == "MESH":
                for v in c.data.vertices:
                    coords.append(c.matrix_world @ v.co)
    if not coords:
        return Vector((0, 0, 0.5)), 1.5
    xs = [c.x for c in coords]
    ys = [c.y for c in coords]
    zs = [c.z for c in coords]
    center = Vector(((min(xs)+max(xs))/2, (min(ys)+max(ys))/2, (min(zs)+max(zs))/2))
    size = max(max(xs)-min(xs), max(ys)-min(ys), max(zs)-min(zs))
    return center, max(size, 0.2)


def render_asset_three_quarter(root_names: list[str], out_path: Path, distance_factor=2.35):
    objs = [bpy.data.objects[n] for n in root_names if n in bpy.data.objects]
    if not objs:
        raise RuntimeError(f"No objects for render: {root_names}")
    restore = isolate_for_render(objs)
    all_objs = list(iter_hierarchy(objs))
    center, size = bounds_center_size(all_objs)
    rcol = ensure_collection("_RenderTemp")
    for o in list(rcol.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)
    setup_studio_lights(rcol)
    # Fit subject with padding so tip/feet are not clipped
    dist = max(size * distance_factor, 0.55)
    cam = setup_camera_three_quarter(center, distance=dist, elev_deg=20, azim_deg=-42, col=rcol)
    # Widen FOV slightly for tall subjects
    cam.data.lens = 45 if size > 1.0 else 55
    configure_render(1024)
    try:
        render_to(out_path)
    finally:
        restore_visibility(restore)


def render_swordman_orthos(swordman_name: str):
    obj = bpy.data.objects[swordman_name]
    restore = isolate_for_render([obj])
    center, size = bounds_center_size([obj])
    rcol = ensure_collection("_RenderTemp")
    for o in list(rcol.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)
    setup_studio_lights(rcol)
    ortho_scale = size * 1.45
    try:
        for axis, fname in (("front", "swordman_front.png"),
                            ("side", "swordman_side.png"),
                            ("back", "swordman_back.png")):
            for o in list(rcol.objects):
                if o.type == "CAMERA":
                    bpy.data.objects.remove(o, do_unlink=True)
            setup_camera_ortho(axis, center, ortho_scale, col=rcol)
            configure_render(1024)
            render_to(RENDER_DIR / fname)
    finally:
        restore_visibility(restore)


# ---------------------------------------------------------------------------
# Phase runners
# ---------------------------------------------------------------------------

def phase_longsword_only() -> dict:
    """Build, render, export longsword alone for early verification."""
    clear_scene()
    mats = palette()
    assets_col = ensure_collection("Assets")
    render_col = ensure_collection("_RenderTemp")
    sword, info = build_longsword(mats, assets_col)
    place(sword, "Longsword")
    # Export
    export_glb([sword], EXPORT_DIR / "longsword.glb")
    # Render
    render_asset_three_quarter(["Longsword"], RENDER_DIR / "longsword.png", distance_factor=2.8)
    # Save partial blend
    blend_path = BLEND_DIR / "mu_lowpoly_pack.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    return info


def build_all() -> dict:
    clear_scene()
    mats = palette()
    assets_col = ensure_collection("Assets")

    report = {
        "blender_version": blender_version_str(),
        "bpy_app_version": list(bpy.app.version),
        "assets": {},
    }

    # 1 Longsword
    sword, info = build_longsword(mats, assets_col)
    place(sword, "Longsword")
    report["assets"]["longsword"] = info
    print(f"[OK] Longsword tris={info['tris']}")

    # 2 Swordman
    body, sinfo = build_swordman(mats, assets_col)
    place(body, "Swordman")
    report["assets"]["swordman"] = sinfo
    print(f"[OK] Swordman tris={sinfo['tris']} height={sinfo['height_m']}")

    # 3 Shield
    shield, shinfo = build_shield(mats, assets_col)
    place(shield, "Shield")
    report["assets"]["shield"] = shinfo
    print(f"[OK] Shield tris={shinfo['tris']}")

    # 4 Helmet
    helmet, hinfo = build_helmet(mats, assets_col)
    place(helmet, "Helmet")
    report["assets"]["helmet"] = hinfo
    print(f"[OK] Helmet tris={hinfo['tris']}")

    # 5 HP Potion
    potion_objs, pinfo = build_hp_potion(mats, assets_col)
    place(potion_objs[0], "HP_Potion")
    report["assets"]["hp_potion"] = pinfo
    print(f"[OK] HP_Potion tris={pinfo['tris']}")

    # Save master blend BEFORE moving for export (keep layout)
    blend_path = BLEND_DIR / "mu_lowpoly_pack.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    print(f"[OK] Saved blend {blend_path}")

    # Exports — temporarily move each to origin for clean pivot
    def export_at_origin(obj_or_list, key, filename):
        objs = obj_or_list if isinstance(obj_or_list, list) else [obj_or_list]
        root = objs[0]
        old = root.location.copy()
        root.location = (0, 0, 0)
        bpy.context.view_layer.update()
        export_glb(objs, EXPORT_DIR / filename)
        root.location = old
        bpy.context.view_layer.update()
        print(f"[OK] Exported {filename}")

    export_at_origin(sword, "Longsword", "longsword.glb")
    export_at_origin(body, "Swordman", "swordman.glb")
    export_at_origin(shield, "Shield", "shield.glb")
    export_at_origin(helmet, "Helmet", "helmet.glb")
    export_at_origin(potion_objs, "HP_Potion", "hp_potion.glb")

    # Renders (assets at layout positions — hide others)
    # For consistent framing, move each to origin temporarily for render too
    def render_one(root_names, key, png_name, df=2.6, beauty_yaw_deg=0.0):
        main = bpy.data.objects[root_names[0]]
        old_loc = main.location.copy()
        old_rot = main.rotation_euler.copy()
        main.location = (0, 0, 0)
        if beauty_yaw_deg:
            main.rotation_euler[2] = math.radians(beauty_yaw_deg)
        bpy.context.view_layer.update()
        try:
            render_asset_three_quarter(root_names, RENDER_DIR / png_name, distance_factor=df)
        finally:
            main.location = old_loc
            main.rotation_euler = old_rot
            bpy.context.view_layer.update()
        print(f"[OK] Rendered {png_name}")

    # Closer framing for thin props; swordman a bit tighter
    render_one(["Longsword"], "Longsword", "longsword.png", 1.35, beauty_yaw_deg=70)
    render_one(["Shield"], "Shield", "shield.png", 2.05, beauty_yaw_deg=200)
    render_one(["Helmet"], "Helmet", "helmet.png", 2.05)
    render_one(["HP_Potion"], "HP_Potion", "hp_potion.png", 2.1)
    render_one(["Swordman"], "Swordman", "swordman.png", 2.15)

    # Orthographics from SAME swordman model
    main = bpy.data.objects["Swordman"]
    old = main.location.copy()
    main.location = (0, 0, 0)
    bpy.context.view_layer.update()
    render_swordman_orthos("Swordman")
    main.location = old
    bpy.context.view_layer.update()
    print("[OK] Swordman orthos front/side/back")

    # Re-save blend with final state (layout positions)
    # ensure nothing left hidden
    for obj in bpy.data.objects:
        obj.hide_render = False
        obj.hide_viewport = False
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    REPORT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")
    return report


def write_readme(report: dict) -> None:
    readme = PACK_ROOT / "README.md"
    assets = report.get("assets", {})
    lines = [
        "# MU Low-Poly Mobile Asset Pack",
        "",
        "Simplified dark-fantasy (MU-inspired) low-poly assets for Godot mobile.",
        "Original geometry — not ripped from Webzen assets.",
        "",
        "## Blender version",
        "",
        f"- Built with: **Blender {report.get('blender_version', 'unknown')}**",
        f"- `bpy.app.version`: `{report.get('bpy_app_version')}`",
        "",
        "## How to regenerate",
        "",
        "```bash",
        "/Applications/Blender.app/Contents/MacOS/Blender --background \\",
        "  --python tools/blender/mu_lowpoly_pack/scripts/build_mu_lowpoly_pack.py",
        "```",
        "",
        "Outputs:",
        "",
        "- `blend/mu_lowpoly_pack.blend` — editable master file (all assets)",
        "- `exports/*.glb` — per-asset GLB",
        "- `renders/*.png` — 1024×1024 transparent PNGs",
        "- `tri_report.json` — triangle counts",
        "",
        "## Triangle counts (actual)",
        "",
        "| Asset | Tris | Limit |",
        "|-------|------|-------|",
    ]
    limits = {
        "swordman": 6000,
        "longsword": 1500,
        "shield": 1500,
        "helmet": 1500,
        "hp_potion": 1500,
    }
    for key, limit in limits.items():
        a = assets.get(key, {})
        tris = a.get("tris", "?")
        lines.append(f"| {key} | {tris} | ≤{limit} |")
    if "swordman" in assets:
        lines += [
            "",
            f"- Swordman height: **{assets['swordman'].get('height_m', '?')} m** (target ~1.8 m)",
            f"- Swordman bbox: `{assets['swordman'].get('bbox')}`",
        ]
    lines += [
        "",
        "## Contents",
        "",
        "1. **Swordman** — A-pose body (~5-head), dark red / dark grey armor, large shoulders. No fingers/hair/rig.",
        "2. **Longsword** — silver blade, gold guard, red gem. Origin at grip.",
        "3. **Shield** — dark face, metal rim, red geometric emblem. Origin at back grip.",
        "4. **Helmet** — matching armor, eye opening, angular. Origin at wear center.",
        "5. **HP Potion** — bottle + liquid as **separate** meshes; opaque liquid material (no complex glass).",
        "",
        "Sword / shield / helmet are **not** merged into the swordman mesh.",
        "",
        "## Known limits",
        "",
        "- Procedural primitives only (cubes/cylinders/spheres/cones) — stylized low-poly, not sculpted high detail.",
        "- No armature / animation / cloth / finger topology.",
        "- Glass on potion uses simple alpha + opaque liquid fallback for mobile.",
        "- Orthographic front/side/back are rendered from the **same** Swordman object in the blend.",
        "- Materials are Principled BSDF only; no paid plugins or external image textures.",
        "",
        "## Import check",
        "",
        "Open `blend/mu_lowpoly_pack.blend` in Blender, or File → Import → glTF 2.0 the `exports/*.glb` files.",
        "",
    ]
    readme.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"[OK] Wrote {readme}")


def main():
    mode = "all"
    if "--longsword-only" in sys.argv:
        mode = "longsword"
    print(f"=== MU lowpoly pack builder | Blender {blender_version_str()} | mode={mode} ===")
    if mode == "longsword":
        info = phase_longsword_only()
        print(json.dumps(info, indent=2))
    else:
        report = build_all()
        write_readme(report)
        print(json.dumps(report, indent=2))
    print("=== DONE ===")


if __name__ == "__main__":
    main()
