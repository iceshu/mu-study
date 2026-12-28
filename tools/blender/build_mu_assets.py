#!/usr/bin/env python3
"""Procedural MU-inspired ORIGINAL GLB assets for Godot 4.
Visual targets: assets/concepts/*.png + docs/refs/MU-VISUAL-BRIEF.md
NOT based on Webzen BMD/APK — original geometry/materials only.
"""
import bpy
import math
import os
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_CHAR = os.path.join(REPO, "client/godot/assets/models/characters/mu_gen")
OUT_ENV = os.path.join(REPO, "client/godot/assets/models/env/mu_gen")
os.makedirs(OUT_CHAR, exist_ok=True)
os.makedirs(OUT_ENV, exist_ok=True)


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in list(bpy.data.meshes):
        if block.users == 0:
            bpy.data.meshes.remove(block)
    for block in list(bpy.data.materials):
        if block.users == 0:
            bpy.data.materials.remove(block)


def mat(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=0.0, alpha=1.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")

    def set_input(names, value):
        for sn in names:
            if sn in bsdf.inputs:
                bsdf.inputs[sn].default_value = value
                return

    col = list(color)
    if len(col) == 3:
        col = col + [alpha]
    set_input(["Base Color"], col[:4])
    set_input(["Metallic"], metallic)
    set_input(["Roughness"], roughness)
    if emission is not None:
        ecol = list(emission) + [1.0] if len(emission) == 3 else list(emission)
        set_input(["Emission Color", "Emission"], ecol[:4])
        set_input(["Emission Strength"], emission_strength)
    if alpha < 1.0:
        m.blend_method = "BLEND"
        set_input(["Alpha"], alpha)
    return m


def apply_mat(obj, material):
    if obj.data.materials:
        obj.data.materials[0] = material
    else:
        obj.data.materials.append(material)


def add_cube(name, loc, scale, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_mat(obj, material)
    return obj


def add_uvsphere(name, loc, scale, material, segments=16, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    apply_mat(obj, material)
    return obj


def add_cylinder(name, loc, scale, material, vertices=12, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=1, depth=2, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_mat(obj, material)
    return obj


def add_cone(name, loc, scale, material, vertices=8, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=1, depth=2, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_mat(obj, material)
    return obj


def join_all(name="Root"):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    root = bpy.context.active_object
    root.name = name
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    min_z = min((root.matrix_world @ Vector(c)).z for c in root.bound_box)
    root.location.z -= min_z
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return root



def densify_and_smooth(obj, bevel_width=0.012, segments=2):
    """Bevel hard edges + shade smooth so plates read less Minecraft."""
    if obj is None:
        return
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bevel = obj.modifiers.new(name="Bevel", type="BEVEL")
    bevel.width = bevel_width
    bevel.segments = segments
    bevel.limit_method = "ANGLE"
    bevel.angle_limit = math.radians(30)
    bpy.ops.object.modifier_apply(modifier="Bevel")
    bpy.ops.object.shade_smooth()
    try:
        mesh = obj.data
        if hasattr(mesh, "use_auto_smooth"):
            mesh.use_auto_smooth = True
            mesh.auto_smooth_angle = math.radians(45)
    except Exception:
        pass


def export_glb(path):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_materials="EXPORT",
        export_yup=True,
    )
    print("Exported", path, "size", os.path.getsize(path))


# ---------- WARRIOR: user sheet crimson Dragon Knight turnaround ----------
def build_warrior():
    """Dense procedural DK matching mu_user_sheet.png turnaround:
    crimson/red plates + gold filigree, horned helm, glowing eyes,
    multi-tier spiked pauldrons, loincloth, massive spiked broadsword.
    """
    clear_scene()
    iron = mat("IronUnder", (0.12, 0.11, 0.14), metallic=0.92, roughness=0.28,
               emission=(0.45, 0.12, 0.04), emission_strength=0.18)
    crimson = mat("CrimsonPlate", (0.62, 0.06, 0.06), metallic=0.78, roughness=0.26,
                  emission=(0.95, 0.18, 0.05), emission_strength=0.75)
    crimson_dark = mat("CrimsonDark", (0.32, 0.04, 0.05), metallic=0.70, roughness=0.34,
                       emission=(0.55, 0.08, 0.03), emission_strength=0.35)
    gold = mat("GoldFiligree", (0.86, 0.62, 0.14), metallic=0.96, roughness=0.18,
               emission=(1.0, 0.55, 0.10), emission_strength=1.05)
    leather = mat("Loincloth", (0.08, 0.05, 0.04), metallic=0.05, roughness=0.70)
    gem = mat("ChestCore", (1.0, 0.35, 0.08), metallic=0.2, roughness=0.12,
              emission=(1.0, 0.45, 0.08), emission_strength=4.5)
    eyes = mat("HelmEyes", (1.0, 0.12, 0.04), metallic=0.0, roughness=0.1,
               emission=(1.0, 0.15, 0.02), emission_strength=7.0)
    blade = mat("SilverEdge", (0.82, 0.86, 0.92), metallic=1.0, roughness=0.10,
                emission=(0.55, 0.65, 0.95), emission_strength=0.35)
    blade_core = mat("BladeCore", (0.55, 0.08, 0.08), metallic=0.55, roughness=0.28,
                     emission=(0.95, 0.2, 0.05), emission_strength=1.2)

    # --- Boots / greaves (segmented) ---
    for side, sx in (("L", -1), ("R", 1)):
        add_cube(f"Boot{side}", (sx * 0.20, 0.10, 0.12), (0.20, 0.34, 0.14), iron)
        add_cube(f"Toe{side}", (sx * 0.20, 0.26, 0.10), (0.16, 0.12, 0.08), gold)
        add_cone(f"ToeSpike{side}", (sx * 0.20, 0.36, 0.10), (0.04, 0.04, 0.10), gold, rot=(1.2, 0, 0))
        add_cube(f"ShinLow{side}", (sx * 0.18, 0.0, 0.36), (0.14, 0.16, 0.18), crimson)
        add_cube(f"ShinMid{side}", (sx * 0.18, 0.0, 0.55), (0.15, 0.17, 0.16), crimson_dark)
        add_cube(f"ShinHigh{side}", (sx * 0.18, 0.0, 0.72), (0.15, 0.17, 0.14), crimson)
        add_cube(f"Knee{side}", (sx * 0.18, 0.14, 0.68), (0.13, 0.08, 0.12), gold)
        add_cone(f"KneeSpike{side}", (sx * 0.18, 0.22, 0.74), (0.05, 0.05, 0.10), gold, rot=(0.9, 0, 0))
        for i, z in enumerate([0.40, 0.52, 0.64]):
            add_cube(f"GreaveEdge{side}{i}", (sx * 0.28, 0.0, z), (0.04, 0.12, 0.06), gold)

    # --- Faulds + loincloth (sheet front view) ---
    add_cube("Fauld", (0.0, 0.0, 0.88), (0.50, 0.30, 0.14), crimson)
    add_cube("FauldGold", (0.0, 0.12, 0.88), (0.42, 0.06, 0.12), gold)
    add_cube("HipL", (-0.28, 0.05, 0.92), (0.14, 0.16, 0.12), crimson_dark, rot=(0, 0, 0.2))
    add_cube("HipR", (0.28, 0.05, 0.92), (0.14, 0.16, 0.12), crimson_dark, rot=(0, 0, -0.2))
    add_cube("Loincloth", (0.0, 0.08, 0.55), (0.16, 0.04, 0.42), leather, rot=(0.15, 0, 0))
    add_cube("LoinTip", (0.0, 0.12, 0.28), (0.12, 0.03, 0.10), gold)
    for i, x in enumerate([-0.18, 0.18]):
        add_cube(f"SkirtPlate{i}", (x, 0.02, 0.70), (0.10, 0.08, 0.22), crimson, rot=(0.2, 0, x * 0.4))

    # --- Torso layered plates ---
    add_cube("ChestCoreBox", (0.0, 0.0, 1.22), (0.44, 0.28, 0.42), iron)
    add_cube("ChestPlate", (0.0, 0.14, 1.28), (0.38, 0.10, 0.28), crimson)
    add_cube("AbsPlate", (0.0, 0.10, 1.02), (0.32, 0.14, 0.14), crimson_dark)
    add_cube("PecL", (-0.14, 0.18, 1.32), (0.16, 0.08, 0.14), crimson)
    add_cube("PecR", (0.14, 0.18, 1.32), (0.16, 0.08, 0.14), crimson)
    add_uvsphere("ChestGem", (0.0, 0.26, 1.22), (0.07, 0.05, 0.07), gem, segments=12, rings=8)
    add_cube("GemBezel", (0.0, 0.24, 1.22), (0.12, 0.03, 0.12), gold)
    # side ribs / overlapping plates
    for i, z in enumerate([1.05, 1.18, 1.32, 1.44]):
        add_cube(f"RibL{i}", (-0.40, 0.0, z), (0.08, 0.18, 0.07), gold, rot=(0, 0, 0.15))
        add_cube(f"RibR{i}", (0.40, 0.0, z), (0.08, 0.18, 0.07), gold, rot=(0, 0, -0.15))
    # back spine plates (sheet back view)
    for i, z in enumerate([1.00, 1.15, 1.30, 1.45]):
        add_cube(f"Spine{i}", (0.0, -0.22, z), (0.12, 0.08, 0.08), crimson_dark)
        add_cone(f"SpineSpike{i}", (0.0, -0.28, z + 0.06), (0.04, 0.04, 0.10), gold, rot=(-0.6, 0, 0))

    # --- HUGE multi-tier pauldrons with jagged spikes ---
    for side, sx in (("L", -1), ("R", 1)):
        add_cube(f"PaulBase{side}", (sx * 0.55, 0.0, 1.48), (0.28, 0.30, 0.20), crimson, rot=(0.12, sx * 0.35, sx * 0.15))
        add_cube(f"PaulMid{side}", (sx * 0.68, -0.05, 1.55), (0.22, 0.26, 0.16), crimson_dark, rot=(0.18, sx * 0.45, sx * 0.2))
        add_cube(f"PaulTop{side}", (sx * 0.78, -0.08, 1.62), (0.16, 0.20, 0.12), gold, rot=(0.22, sx * 0.5, sx * 0.25))
        add_cube(f"PaulInner{side}", (sx * 0.42, 0.08, 1.42), (0.14, 0.16, 0.14), iron)
        # spikes fan
        for j, (oy, oz, sc) in enumerate([(-0.05, 1.78, 0.22), (0.08, 1.70, 0.16), (-0.12, 1.62, 0.14), (0.02, 1.88, 0.12)]):
            add_cone(f"PaulSpike{side}{j}", (sx * (0.62 + j * 0.06), oy, oz), (0.05 + j * 0.005, 0.05, sc), gold,
                     rot=(0.35 + j * 0.08, sx * (0.25 + j * 0.12), 0))
        # rear wrap spikes
        add_cone(f"PaulRear{side}", (sx * 0.55, -0.22, 1.55), (0.05, 0.05, 0.14), gold, rot=(-0.4, sx * 0.3, 0))

    # --- Arms / gauntlets ---
    for side, sx in (("L", -1), ("R", 1)):
        add_cube(f"Bicep{side}", (sx * 0.48, 0.0, 1.18), (0.13, 0.15, 0.22), crimson)
        add_cube(f"Fore{side}", (sx * 0.50, 0.05, 0.92), (0.12, 0.14, 0.20), crimson_dark)
        add_cube(f"Elbow{side}", (sx * 0.50, 0.08, 1.05), (0.11, 0.10, 0.08), gold)
        add_cube(f"Gaunt{side}", (sx * 0.52, 0.12, 0.72), (0.14, 0.18, 0.12), gold)
        add_cone(f"GauntSpike{side}", (sx * 0.52, 0.24, 0.72), (0.04, 0.04, 0.09), gold, rot=(1.1, 0, 0))
        for k in range(3):
            add_cube(f"ArmPlate{side}{k}", (sx * 0.58, 0.0, 0.85 + k * 0.12), (0.04, 0.10, 0.05), gold)

    # --- Neck + horned dragon helm (sheet close-up) ---
    add_cylinder("Neck", (0.0, 0.0, 1.55), (0.09, 0.09, 0.08), iron, vertices=10)
    add_cube("Gorget", (0.0, 0.05, 1.58), (0.22, 0.18, 0.08), gold)
    add_uvsphere("Head", (0.0, 0.02, 1.74), (0.15, 0.17, 0.17), iron, segments=14, rings=10)
    add_cube("HelmDome", (0.0, 0.0, 1.86), (0.24, 0.26, 0.18), crimson)
    add_cube("HelmJaw", (0.0, 0.12, 1.68), (0.20, 0.14, 0.10), crimson_dark)
    add_cube("VisorBar", (0.0, 0.18, 1.76), (0.18, 0.04, 0.06), gold)
    add_uvsphere("EyeL", (-0.07, 0.20, 1.78), (0.035, 0.025, 0.035), eyes, segments=8, rings=6)
    add_uvsphere("EyeR", (0.07, 0.20, 1.78), (0.035, 0.025, 0.035), eyes, segments=8, rings=6)
    # multiple upward horns
    add_cone("HornL1", (-0.16, -0.04, 2.12), (0.05, 0.05, 0.28), gold, rot=(0.25, 0.35, 0))
    add_cone("HornR1", (0.16, -0.04, 2.12), (0.05, 0.05, 0.28), gold, rot=(0.25, -0.35, 0))
    add_cone("HornL2", (-0.26, -0.02, 2.00), (0.04, 0.04, 0.18), gold, rot=(0.2, 0.55, 0))
    add_cone("HornR2", (0.26, -0.02, 2.00), (0.04, 0.04, 0.18), gold, rot=(0.2, -0.55, 0))
    add_cone("Crest", (0.0, -0.02, 2.18), (0.055, 0.055, 0.20), crimson, rot=(0.12, 0, 0))
    add_cone("CrestTip", (0.0, -0.02, 2.36), (0.03, 0.03, 0.08), gold, rot=(0.1, 0, 0))
    add_cube("CheekL", (-0.18, 0.10, 1.70), (0.06, 0.10, 0.10), gold)
    add_cube("CheekR", (0.18, 0.10, 1.70), (0.06, 0.10, 0.10), gold)

    # --- Cape tabs ---
    add_cube("Cape", (0.0, -0.32, 1.15), (0.48, 0.05, 0.55), crimson_dark, rot=(0.2, 0, 0))
    add_cube("CapeTrim", (0.0, -0.34, 0.85), (0.46, 0.03, 0.06), gold)

    # --- Massive two-hand broadsword (Sword of Courage) ---
    # held to the right side like concept
    sx, sy = 0.72, 0.30
    add_cube("Pommel", (sx, sy, 0.38), (0.08, 0.08, 0.08), gold)
    add_cube("Hilt", (sx, sy, 0.58), (0.05, 0.05, 0.24), crimson_dark)
    add_cube("Guard", (sx, sy, 0.74), (0.36, 0.08, 0.06), gold)
    add_cone("GuardSpikeL", (sx - 0.22, sy, 0.78), (0.04, 0.04, 0.10), gold, rot=(0, 0, 0.4))
    add_cone("GuardSpikeR", (sx + 0.22, sy, 0.78), (0.04, 0.04, 0.10), gold, rot=(0, 0, -0.4))
    # blade wide with silver edge + red core + mid spikes
    add_cube("BladeCore", (sx, sy, 1.35), (0.06, 0.025, 0.70), blade_core)
    add_cube("BladeEdgeL", (sx - 0.05, sy, 1.35), (0.03, 0.02, 0.70), blade)
    add_cube("BladeEdgeR", (sx + 0.05, sy, 1.35), (0.03, 0.02, 0.70), blade)
    add_cube("Fuller", (sx, sy + 0.02, 1.30), (0.02, 0.01, 0.55), gold)
    for i, z in enumerate([0.95, 1.15, 1.35]):
        add_cone(f"BladeSpikeL{i}", (sx - 0.10, sy, z), (0.035, 0.025, 0.08), gold, rot=(0, 0, 1.2))
        add_cone(f"BladeSpikeR{i}", (sx + 0.10, sy, z), (0.035, 0.025, 0.08), gold, rot=(0, 0, -1.2))
    add_cone("Tip", (sx, sy, 2.00), (0.06, 0.025, 0.14), blade, rot=(math.pi, 0, 0))

    root = join_all("mu_warrior")
    densify_and_smooth(root, bevel_width=0.014, segments=3)
    export_glb(os.path.join(OUT_CHAR, "mu_warrior.glb"))


def build_mage():
    """Royal blue + gold trim mage with crystal staff (sheet top row)."""
    clear_scene()
    robe = mat("RoyalBlue", (0.08, 0.14, 0.42), metallic=0.15, roughness=0.40,
               emission=(0.15, 0.30, 0.90), emission_strength=0.45)
    robe_dark = mat("RobeDark", (0.04, 0.06, 0.22), metallic=0.10, roughness=0.48,
                    emission=(0.08, 0.15, 0.55), emission_strength=0.25)
    trim = mat("GoldTrim", (0.88, 0.68, 0.18), metallic=0.92, roughness=0.22,
               emission=(1.0, 0.7, 0.2), emission_strength=0.85)
    ice = mat("IceAccent", (0.35, 0.60, 1.0), metallic=0.45, roughness=0.25,
              emission=(0.40, 0.70, 1.0), emission_strength=1.3)
    skin = mat("Skin", (0.75, 0.58, 0.48), metallic=0.0, roughness=0.55)
    hair = mat("SilverHair", (0.78, 0.82, 0.90), metallic=0.25, roughness=0.35,
               emission=(0.55, 0.65, 0.95), emission_strength=0.35)
    staff = mat("StaffWood", (0.22, 0.14, 0.08), metallic=0.15, roughness=0.55)
    crystal = mat("StaffCrystal", (0.30, 0.55, 1.0), metallic=0.15, roughness=0.12,
                  emission=(0.40, 0.75, 1.0), emission_strength=5.5)

    add_cube("BootL", (-0.14, 0.02, 0.10), (0.12, 0.20, 0.12), robe_dark)
    add_cube("BootR", (0.14, 0.02, 0.10), (0.12, 0.20, 0.12), robe_dark)
    add_cube("RobeLower", (0.0, 0.0, 0.55), (0.44, 0.32, 0.50), robe)
    add_cube("Hem", (0.0, 0.0, 0.16), (0.48, 0.34, 0.06), trim)
    add_cube("PanelL", (-0.18, 0.14, 0.50), (0.12, 0.04, 0.40), ice)
    add_cube("PanelR", (0.18, 0.14, 0.50), (0.12, 0.04, 0.40), ice)
    add_cube("RobeUpper", (0.0, 0.0, 1.20), (0.34, 0.26, 0.38), robe)
    add_cube("ChestGold", (0.0, 0.14, 1.28), (0.22, 0.05, 0.18), trim)
    add_cube("SleeveL", (-0.42, 0.06, 1.10), (0.16, 0.22, 0.36), robe, rot=(0.25, 0.28, 0))
    add_cube("SleeveR", (0.42, 0.06, 1.10), (0.16, 0.22, 0.36), robe, rot=(0.25, -0.28, 0))
    add_cube("CuffL", (-0.44, 0.14, 0.82), (0.12, 0.14, 0.06), trim)
    add_cube("CuffR", (0.44, 0.14, 0.82), (0.12, 0.14, 0.06), trim)
    add_cube("ShoulderL", (-0.32, 0.0, 1.42), (0.16, 0.16, 0.10), trim)
    add_cube("ShoulderR", (0.32, 0.0, 1.42), (0.16, 0.16, 0.10), trim)
    add_cube("Collar", (0.0, 0.0, 1.48), (0.28, 0.24, 0.08), trim)
    add_uvsphere("Head", (0.0, 0.02, 1.68), (0.15, 0.16, 0.17), skin, segments=14, rings=10)
    # silver hair volume
    add_cube("HairBack", (0.0, -0.10, 1.78), (0.18, 0.12, 0.22), hair)
    add_cube("HairSideL", (-0.16, 0.0, 1.70), (0.06, 0.12, 0.20), hair)
    add_cube("HairSideR", (0.16, 0.0, 1.70), (0.06, 0.12, 0.20), hair)
    add_cube("HairTop", (0.0, 0.0, 1.92), (0.16, 0.16, 0.08), hair)
    # tall staff + crystal
    add_cylinder("StaffPole", (0.55, 0.22, 1.10), (0.035, 0.035, 1.10), staff, vertices=8)
    add_cube("StaffGrip", (0.55, 0.22, 0.70), (0.05, 0.05, 0.12), trim)
    add_cube("StaffRing", (0.55, 0.22, 2.05), (0.14, 0.05, 0.05), trim)
    add_uvsphere("Crystal", (0.55, 0.22, 2.28), (0.13, 0.13, 0.16), crystal, segments=14, rings=10)
    add_cone("CrystalTip", (0.55, 0.22, 2.48), (0.05, 0.05, 0.10), ice)
    add_cube("CrystalCageL", (0.48, 0.22, 2.22), (0.02, 0.02, 0.18), trim, rot=(0, 0, 0.4))
    add_cube("CrystalCageR", (0.62, 0.22, 2.22), (0.02, 0.02, 0.18), trim, rot=(0, 0, -0.4))

    root = join_all("mu_mage")
    densify_and_smooth(root, bevel_width=0.012, segments=2)
    export_glb(os.path.join(OUT_CHAR, "mu_mage.glb"))


def build_wings():
    """White feathered angel wings from user sheet (Angel Wings callout)."""
    clear_scene()
    bone = mat("WingBone", (0.90, 0.88, 0.82), metallic=0.35, roughness=0.35,
               emission=(0.95, 0.92, 0.85), emission_strength=0.25)
    feather = mat("WhiteFeather", (0.92, 0.94, 0.98), metallic=0.08, roughness=0.42,
                  emission=(0.75, 0.82, 1.0), emission_strength=0.55, alpha=0.92)
    tip = mat("WingGlow", (0.85, 0.92, 1.0), metallic=0.15, roughness=0.25,
              emission=(0.70, 0.85, 1.0), emission_strength=2.0)

    add_cube("Mount", (0.0, 0.0, 0.12), (0.14, 0.10, 0.16), bone)
    for side, sx in (("L", -1), ("R", 1)):
        # primary bone arcs
        add_cylinder(f"Spar{side}1", (sx * 0.45, -0.10, 0.45), (0.03, 0.03, 0.65), bone, vertices=6,
                     rot=(0.45, sx * 0.95, 0))
        add_cylinder(f"Spar{side}2", (sx * 0.85, -0.05, 0.55), (0.025, 0.025, 0.55), bone, vertices=6,
                     rot=(0.25, sx * 0.55, 0))
        add_cylinder(f"Spar{side}3", (sx * 1.15, 0.0, 0.35), (0.022, 0.022, 0.45), bone, vertices=6,
                     rot=(0.55, sx * 0.35, 0))
        # layered feather panels
        for i, (ox, oy, oz, sx2, sz) in enumerate([
            (0.40, -0.18, 0.35, 0.50, 0.42),
            (0.70, -0.14, 0.50, 0.48, 0.38),
            (1.00, -0.08, 0.40, 0.42, 0.34),
            (0.55, -0.20, 0.10, 0.40, 0.30),
            (0.90, -0.12, 0.15, 0.38, 0.28),
            (1.20, -0.04, 0.20, 0.32, 0.24),
        ]):
            add_cube(f"Feather{side}{i}", (sx * ox, oy, oz), (sx2, 0.02, sz), feather,
                     rot=(0.15 + i * 0.05, sx * (0.35 + i * 0.04), sx * 0.08))
        add_uvsphere(f"Tip{side}", (sx * 1.40, -0.08, 0.55), (0.06, 0.05, 0.06), tip)

    root = join_all("mu_wings")
    densify_and_smooth(root, bevel_width=0.008, segments=2)
    export_glb(os.path.join(OUT_CHAR, "mu_wings.glb"))


def build_skeleton():
    clear_scene()
    bone = mat("Bone", (0.85, 0.82, 0.72), metallic=0.05, roughness=0.52)
    dark = mat("DarkScrap", (0.12, 0.10, 0.14), metallic=0.72, roughness=0.35,
               emission=(0.55, 0.05, 0.02), emission_strength=0.45)
    eyes = mat("EyeGlow", (0.95, 0.08, 0.04), metallic=0.0, roughness=0.15,
               emission=(1.0, 0.15, 0.05), emission_strength=5.0)
    rusty = mat("Rusty", (0.40, 0.24, 0.12), metallic=0.82, roughness=0.42)

    add_cube("FootL", (-0.14, 0.08, 0.06), (0.10, 0.22, 0.06), bone)
    add_cube("FootR", (0.14, 0.08, 0.06), (0.10, 0.22, 0.06), bone)
    add_cylinder("ShinL", (-0.14, 0.0, 0.36), (0.045, 0.045, 0.30), bone, vertices=6)
    add_cylinder("ShinR", (0.14, 0.0, 0.36), (0.045, 0.045, 0.30), bone, vertices=6)
    add_cylinder("ThighL", (-0.14, 0.0, 0.78), (0.055, 0.055, 0.24), bone, vertices=6)
    add_cylinder("ThighR", (0.14, 0.0, 0.78), (0.055, 0.055, 0.24), bone, vertices=6)
    add_cube("Pelvis", (0.0, 0.0, 1.00), (0.24, 0.15, 0.11), bone)
    add_cylinder("Spine", (0.0, 0.0, 1.28), (0.045, 0.045, 0.30), bone, vertices=6)
    for i, z in enumerate([1.15, 1.28, 1.40, 1.52]):
        add_cube(f"Rib{i}", (0.0, 0.0, z), (0.30 - i * 0.025, 0.16, 0.035), bone)
    add_cylinder("ArmL", (-0.34, 0.0, 1.38), (0.04, 0.04, 0.24), bone, vertices=6, rot=(0, 0, 0.45))
    add_cylinder("ArmR", (0.34, 0.0, 1.38), (0.04, 0.04, 0.24), bone, vertices=6, rot=(0, 0, -0.45))
    add_cylinder("ForeL", (-0.45, 0.12, 1.05), (0.035, 0.035, 0.22), bone, vertices=6)
    add_cylinder("ForeR", (0.45, 0.12, 1.05), (0.035, 0.035, 0.22), bone, vertices=6)
    add_uvsphere("Skull", (0.0, 0.02, 1.78), (0.17, 0.19, 0.19), bone, segments=12, rings=8)
    add_cube("Jaw", (0.0, 0.10, 1.62), (0.13, 0.11, 0.06), bone)
    add_uvsphere("EyeL", (-0.07, 0.16, 1.80), (0.04, 0.035, 0.04), eyes)
    add_uvsphere("EyeR", (0.07, 0.16, 1.80), (0.04, 0.035, 0.04), eyes)
    add_cube("PadL", (-0.32, 0.0, 1.58), (0.16, 0.14, 0.11), dark)
    add_cube("PadR", (0.32, 0.0, 1.58), (0.16, 0.14, 0.11), dark)
    add_cube("RustBlade", (0.52, 0.22, 0.92), (0.04, 0.02, 0.48), rusty)

    join_all("mu_skeleton")
    export_glb(os.path.join(OUT_CHAR, "mu_skeleton.glb"))


def build_spider():
    clear_scene()
    carapace = mat("Carapace", (0.12, 0.08, 0.10), metallic=0.38, roughness=0.38,
                   emission=(0.45, 0.05, 0.08), emission_strength=0.40)
    belly = mat("BloodBelly", (0.28, 0.08, 0.08), metallic=0.12, roughness=0.55,
                emission=(0.6, 0.08, 0.05), emission_strength=0.35)
    eyes = mat("SpiderEyes", (1.0, 0.22, 0.05), metallic=0.0, roughness=0.12,
               emission=(1.0, 0.28, 0.05), emission_strength=5.5)
    claw = mat("Claw", (0.58, 0.52, 0.45), metallic=0.75, roughness=0.28)

    add_uvsphere("Abdomen", (0.0, -0.28, 0.48), (0.50, 0.38, 0.35), carapace, segments=16, rings=10)
    add_uvsphere("Cephalothorax", (0.0, 0.28, 0.52), (0.34, 0.30, 0.26), belly, segments=14, rings=8)
    for i, (x, y) in enumerate([(-0.10, 0.45), (0.10, 0.45), (-0.18, 0.38), (0.18, 0.38), (0.0, 0.52), (-0.06, 0.50), (0.06, 0.50)]):
        add_uvsphere(f"Eye{i}", (x, y, 0.66), (0.04, 0.03, 0.04), eyes, segments=8, rings=6)
    add_cone("MandL", (-0.12, 0.52, 0.42), (0.06, 0.06, 0.15), claw, rot=(1.2, 0.3, 0))
    add_cone("MandR", (0.12, 0.52, 0.42), (0.06, 0.06, 0.15), claw, rot=(1.2, -0.3, 0))
    for i in range(4):
        ang = -0.6 + i * 0.35
        z = 0.36
        lx = -0.38 - i * 0.05
        rx = 0.38 + i * 0.05
        ly = -0.15 + i * 0.12
        add_cylinder(f"LegL{i}a", (lx, ly, z), (0.035, 0.035, 0.30), carapace, vertices=6, rot=(0.5, 0.85, ang))
        add_cylinder(f"LegL{i}b", (lx - 0.28, ly + 0.15, z - 0.18), (0.03, 0.03, 0.26), carapace, vertices=6, rot=(1.05, 0.3, ang))
        add_cylinder(f"LegR{i}a", (rx, ly, z), (0.035, 0.035, 0.30), carapace, vertices=6, rot=(0.5, -0.85, -ang))
        add_cylinder(f"LegR{i}b", (rx + 0.28, ly + 0.15, z - 0.18), (0.03, 0.03, 0.26), carapace, vertices=6, rot=(1.05, -0.3, -ang))

    join_all("mu_spider")
    export_glb(os.path.join(OUT_CHAR, "mu_spider.glb"))


def build_giant():
    clear_scene()
    hide = mat("Hide", (0.35, 0.22, 0.15), metallic=0.1, roughness=0.65)
    bone = mat("BoneSpike", (0.8, 0.75, 0.65), metallic=0.2, roughness=0.45)
    metal = mat("CrudeMetal", (0.25, 0.22, 0.2), metallic=0.75, roughness=0.4,
                emission=(0.5, 0.15, 0.05), emission_strength=0.3)
    eyes = mat("AngryEyes", (1.0, 0.3, 0.05), metallic=0.0, roughness=0.2,
               emission=(1.0, 0.2, 0.0), emission_strength=3.0)

    add_cube("FootL", (-0.28, 0.1, 0.15), (0.28, 0.38, 0.18), hide)
    add_cube("FootR", (0.28, 0.1, 0.15), (0.28, 0.38, 0.18), hide)
    add_cube("LegL", (-0.26, 0.0, 0.65), (0.24, 0.26, 0.45), hide)
    add_cube("LegR", (0.26, 0.0, 0.65), (0.24, 0.26, 0.45), hide)
    add_cube("Torso", (0.0, 0.0, 1.4), (0.55, 0.35, 0.55), hide)
    add_cube("Belly", (0.0, 0.08, 1.1), (0.5, 0.32, 0.25), hide)
    add_cube("ShoulderL", (-0.55, 0.0, 1.75), (0.32, 0.3, 0.25), metal)
    add_cube("ShoulderR", (0.55, 0.0, 1.75), (0.32, 0.3, 0.25), metal)
    add_cube("ArmL", (-0.65, 0.05, 1.25), (0.2, 0.22, 0.4), hide)
    add_cube("ArmR", (0.65, 0.05, 1.25), (0.2, 0.22, 0.4), hide)
    add_cube("FistL", (-0.7, 0.15, 0.85), (0.22, 0.24, 0.2), hide)
    add_cube("FistR", (0.7, 0.15, 0.85), (0.22, 0.24, 0.2), hide)
    add_uvsphere("Head", (0.0, 0.05, 2.05), (0.28, 0.28, 0.28), hide, segments=10, rings=8)
    add_cone("HornL", (-0.2, -0.05, 2.4), (0.08, 0.08, 0.25), bone, rot=(0.2, 0.3, 0))
    add_cone("HornR", (0.2, -0.05, 2.4), (0.08, 0.08, 0.25), bone, rot=(0.2, -0.3, 0))
    add_uvsphere("EyeL", (-0.1, 0.25, 2.1), (0.05, 0.04, 0.05), eyes)
    add_uvsphere("EyeR", (0.1, 0.25, 2.1), (0.05, 0.04, 0.05), eyes)
    add_cube("Club", (0.95, 0.3, 1.0), (0.18, 0.18, 0.7), metal)

    join_all("mu_giant")
    export_glb(os.path.join(OUT_CHAR, "mu_giant.glb"))


def build_merchant():
    clear_scene()
    cloth = mat("MerchantCloth", (0.45, 0.28, 0.12), metallic=0.05, roughness=0.6)
    trim = mat("Gold", (0.85, 0.65, 0.15), metallic=0.9, roughness=0.25,
               emission=(0.9, 0.6, 0.1), emission_strength=0.5)
    skin = mat("Skin", (0.65, 0.48, 0.38), metallic=0.0, roughness=0.55)

    add_cube("BootL", (-0.14, 0.0, 0.1), (0.12, 0.18, 0.12), cloth)
    add_cube("BootR", (0.14, 0.0, 0.1), (0.12, 0.18, 0.12), cloth)
    add_cube("Robe", (0.0, 0.0, 0.7), (0.35, 0.25, 0.55), cloth)
    add_cube("Belly", (0.0, 0.1, 1.0), (0.38, 0.28, 0.25), cloth)
    add_cube("ArmL", (-0.35, 0.05, 1.15), (0.12, 0.14, 0.28), cloth)
    add_cube("ArmR", (0.35, 0.05, 1.15), (0.12, 0.14, 0.28), cloth)
    add_uvsphere("Head", (0.0, 0.02, 1.55), (0.16, 0.17, 0.17), skin)
    add_cube("Hat", (0.0, 0.0, 1.78), (0.22, 0.22, 0.12), trim)
    add_cone("HatTip", (0.0, 0.0, 1.95), (0.1, 0.1, 0.16), trim)
    add_cube("Satchel", (0.28, -0.05, 0.95), (0.14, 0.1, 0.18), trim)

    join_all("mu_merchant")
    export_glb(os.path.join(OUT_CHAR, "mu_merchant.glb"))


def build_lantern():
    clear_scene()
    iron = mat("Iron", (0.15, 0.15, 0.18), metallic=0.85, roughness=0.35)
    flame = mat("Flame", (1.0, 0.55, 0.15), metallic=0.0, roughness=0.3,
                emission=(1.0, 0.55, 0.1), emission_strength=6.0)
    glass = mat("Glass", (0.6, 0.7, 0.9), metallic=0.0, roughness=0.15,
                emission=(1.0, 0.7, 0.25), emission_strength=1.2, alpha=0.7)

    add_cylinder("Pole", (0.0, 0.0, 1.0), (0.05, 0.05, 1.0), iron, vertices=8)
    add_cube("Base", (0.0, 0.0, 0.08), (0.25, 0.25, 0.08), iron)
    add_cube("Cage", (0.0, 0.0, 2.15), (0.22, 0.22, 0.28), iron)
    add_uvsphere("Light", (0.0, 0.0, 2.15), (0.12, 0.12, 0.12), flame)
    add_cube("GlassPane", (0.0, 0.0, 2.15), (0.18, 0.18, 0.22), glass)

    join_all("mu_lantern")
    export_glb(os.path.join(OUT_ENV, "mu_lantern.glb"))


def build_pillar():
    clear_scene()
    stone = mat("DarkStone", (0.22, 0.22, 0.28), metallic=0.15, roughness=0.55,
                emission=(0.15, 0.2, 0.4), emission_strength=0.15)
    moss = mat("Moss", (0.12, 0.28, 0.12), metallic=0.0, roughness=0.75)
    rune = mat("Rune", (0.3, 0.55, 1.0), metallic=0.4, roughness=0.3,
               emission=(0.3, 0.6, 1.0), emission_strength=1.5)

    add_cube("Plinth", (0.0, 0.0, 0.15), (0.55, 0.55, 0.15), stone)
    add_cylinder("Shaft", (0.0, 0.0, 1.2), (0.28, 0.28, 1.05), stone, vertices=10)
    add_cube("Capital", (0.0, 0.0, 2.35), (0.45, 0.45, 0.18), stone)
    add_cube("RuneBand", (0.0, 0.0, 1.5), (0.3, 0.3, 0.12), rune)
    add_cube("MossBit", (0.2, 0.2, 0.4), (0.15, 0.12, 0.2), moss)

    join_all("mu_pillar")
    export_glb(os.path.join(OUT_ENV, "mu_pillar.glb"))


def build_chest():
    clear_scene()
    wood = mat("DarkWood", (0.28, 0.16, 0.08), metallic=0.05, roughness=0.6)
    metal = mat("ChestMetal", (0.55, 0.45, 0.15), metallic=0.9, roughness=0.28,
                emission=(0.8, 0.55, 0.1), emission_strength=0.7)

    add_cube("Box", (0.0, 0.0, 0.28), (0.55, 0.35, 0.28), wood)
    add_cube("Lid", (0.0, 0.0, 0.52), (0.57, 0.37, 0.1), wood)
    add_cube("Band1", (0.0, 0.0, 0.35), (0.58, 0.08, 0.32), metal)
    add_cube("Band2", (0.0, 0.0, 0.2), (0.58, 0.08, 0.32), metal)
    add_cube("Lock", (0.0, 0.2, 0.38), (0.1, 0.06, 0.12), metal)

    join_all("mu_chest")
    export_glb(os.path.join(OUT_ENV, "mu_chest.glb"))


def main():
    builders = [
        build_warrior, build_mage, build_wings, build_skeleton,
        build_spider, build_giant, build_merchant,
        build_lantern, build_pillar, build_chest,
    ]
    for fn in builders:
        print("===", fn.__name__, "===")
        fn()
    print("DONE ->", OUT_CHAR, OUT_ENV)


main()
