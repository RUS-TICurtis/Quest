import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

BASE_DIR = Path(__file__).resolve().parent
INPUT_DIR = BASE_DIR / "raw_svgs"
RENDER_DIR = BASE_DIR / "renders"
RENDER_DIR.mkdir(parents=True, exist_ok=True)

PRESERVE_COLORS = "--preserve-colors" in sys.argv
GLASS_TOP_LAYER = "--glass-top" in sys.argv

PALETTE = {
    "primary": "#10B981",
    "telegram": "#2AABEE",
    "oneui_blue": "#3B82F6",
    "coral": "#F43F5E",
    "amber": "#F59E0B",
    "violet": "#8B5CF6",
}


def hex_to_linear_rgba(hex_color: str):
    h = hex_color.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4))
    lin = tuple(
        ((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in (r, g, b)
    )
    return (*lin, 1.0)


def setup_studio_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    engines = [
        e.identifier
        for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items
    ]
    scene.render.engine = (
        "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    )

    scene.render.resolution_x = 160
    scene.render.resolution_y = 160
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = -0.35

    if hasattr(scene, "eevee"):
        scene.eevee.taa_render_samples = 24
        if hasattr(scene.eevee, "use_ssr"):
            scene.eevee.use_ssr = True
            scene.eevee.use_ssr_refraction = True

    world = bpy.data.worlds.new("OneUIStudioWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.78, 0.85, 0.96, 1.0)
        bg.inputs["Strength"].default_value = 0.45
    scene.world = world

    cam_data = bpy.data.cameras.new("OrthoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.0
    cam_obj = bpy.data.objects.new("OrthoCam", cam_data)
    scene.collection.objects.link(cam_obj)
    cam_obj.location = (0.0, -3.0, 0.38)
    cam_obj.rotation_euler = (math.radians(82.8), 0.0, 0.0)
    scene.camera = cam_obj

    def add_disk_light(name, energy, loc, rot_deg, color=(1.0, 1.0, 1.0), size=1.4):
        ldata = bpy.data.lights.new(name, type="AREA")
        ldata.shape = "DISK"
        ldata.energy = energy
        ldata.color = color
        ldata.size = size
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = loc
        lobj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        return lobj

    add_disk_light("TopLeftGlossKey", 180.0, (-1.9, -2.4, 2.6), (46.0, 0.0, -36.0), (1.0, 1.0, 1.0), size=1.1)
    add_disk_light("BottomRightRim", 95.0, (2.1, 1.4, -1.8), (128.0, 0.0, 138.0), (0.85, 0.94, 1.0), size=1.8)
    add_disk_light("FrontSoftbox", 55.0, (0.0, -3.6, 0.0), (90.0, 0.0, 0.0), (1.0, 1.0, 1.0), size=3.8)


def create_jewel_gloss_material(name: str, rgba_linear, fake_user=False):
    mat = bpy.data.materials.new(name=name)
    mat.use_fake_user = fake_user
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    # Auto 2-tone vertical gradient (richer bottom -> brighter top) for One UI / iOS pop
    r, g, b, a = rgba_linear
    bottom_col = (r * 0.62, g * 0.62, b * 0.68, a)
    top_col = (min(1.0, r * 1.25 + 0.04), min(1.0, g * 1.25 + 0.04), min(1.0, b * 1.25 + 0.04), a)

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep_xyz = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "B_SPLINE"
    ramp.color_ramp.elements[0].position = 0.05
    ramp.color_ramp.elements[0].color = bottom_col
    ramp.color_ramp.elements[1].position = 0.95
    ramp.color_ramp.elements[1].color = top_col

    nt.links.new(tex_coord.outputs["Generated"], sep_xyz.inputs["Vector"])
    nt.links.new(sep_xyz.outputs["Y"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = 0.14
    bsdf.inputs["IOR"].default_value = 1.48

    if "Subsurface Weight" in bsdf.inputs:
        bsdf.inputs["Subsurface Weight"].default_value = 0.18
        bsdf.inputs["Subsurface Scale"].default_value = 0.04
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 1.0
        bsdf.inputs["Coat Roughness"].default_value = 0.03
    elif "Clearcoat" in bsdf.inputs:
        bsdf.inputs["Clearcoat"].default_value = 1.0
        bsdf.inputs["Clearcoat Roughness"].default_value = 0.03
    return mat


def create_frosted_glass_material(name: str, tint_hex: str = "#FFFFFF", fake_user=True):
    mat = bpy.data.materials.new(name=name)
    mat.use_fake_user = fake_user
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_linear_rgba(tint_hex)
    bsdf.inputs["Roughness"].default_value = 0.20
    bsdf.inputs["IOR"].default_value = 1.45
    bsdf.inputs["Alpha"].default_value = 0.72

    if "Transmission Weight" in bsdf.inputs:
        bsdf.inputs["Transmission Weight"].default_value = 0.78
    elif "Transmission" in bsdf.inputs:
        bsdf.inputs["Transmission"].default_value = 0.78
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 1.0
        bsdf.inputs["Coat Roughness"].default_value = 0.02

    if hasattr(mat, "blend_method"):
        mat.blend_method = "BLEND"
    return mat


def render_glass_icon(svg_path: Path, primary_mat, glass_mat):
    before_objs = set(bpy.data.objects)
    before_cols = set(bpy.data.collections)
    bpy.ops.import_curve.svg(filepath=str(svg_path))
    new_objs = [obj for obj in bpy.data.objects if obj not in before_objs]
    new_cols = [col for col in bpy.data.collections if col not in before_cols]
    curves = [obj for obj in new_objs if obj.type == "CURVE"]
    if not curves:
        return

    bpy.context.view_layer.update()

    min_co = Vector((float("inf"), float("inf"), float("inf")))
    max_co = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in curves:
        for corner in obj.bound_box:
            world_pt = obj.matrix_world @ Vector(corner)
            min_co.x = min(min_co.x, world_pt.x)
            min_co.y = min(min_co.y, world_pt.y)
            min_co.z = min(min_co.z, world_pt.z)
            max_co.x = max(max_co.x, world_pt.x)
            max_co.y = max(max_co.y, world_pt.y)
            max_co.z = max(max_co.z, world_pt.z)

    center = (min_co + max_co) * 0.5
    span = max(max_co.x - min_co.x, max_co.y - min_co.y, 1e-5)
    scale_factor = 1.62 / span  # 19% safe-zone margin for puffy bevels & rim glow

    # Normalized pillow-like extrusion & bevels (converted to pre-scale curve units)
    norm_extrude = 0.09 / scale_factor
    norm_bevel = 0.045 / scale_factor
    layer_step = 0.028 / scale_factor

    parent = bpy.data.objects.new("IconRoot", None)
    bpy.context.scene.collection.objects.link(parent)

    for idx, obj in enumerate(curves):
        obj.data.dimensions = "2D"
        obj.data.fill_mode = "BOTH"
        obj.data.extrude = norm_extrude
        obj.data.bevel_depth = norm_bevel
        obj.data.bevel_resolution = 8

        if GLASS_TOP_LAYER and len(curves) > 1 and idx == len(curves) - 1:
            obj.data.materials.clear()
            obj.data.materials.append(glass_mat)
        elif PRESERVE_COLORS and obj.active_material is not None:
            col = tuple(obj.active_material.diffuse_color)
            mat = create_jewel_gloss_material(f"JewelLayer_{idx}", col, fake_user=False)
            obj.data.materials.clear()
            obj.data.materials.append(mat)
        else:
            obj.data.materials.clear()
            obj.data.materials.append(primary_mat)

        obj.location -= center
        # Stack SVG paint-order layers slightly forward (-Y after 90° X rotation)
        obj.location.z += idx * layer_step
        obj.parent = parent

    parent.scale = (scale_factor, scale_factor, scale_factor)
    parent.rotation_euler = (math.radians(90.0), 0.0, math.radians(6.0))
    bpy.context.view_layer.update()

    out_png = RENDER_DIR / f"{svg_path.stem}.png"
    bpy.context.scene.render.filepath = str(out_png)
    bpy.ops.render.render(write_still=True)

    for obj in curves:
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.objects.remove(parent, do_unlink=True)
    for col in new_cols:
        bpy.data.collections.remove(col)
    bpy.ops.outliner.orphans_purge(
        do_local_ids=True, do_linked_ids=True, do_recursive=True
    )


def main():
    setup_studio_scene()
    primary_mat = create_jewel_gloss_material(
        "TelegramJewel", hex_to_linear_rgba(PALETTE["telegram"]), fake_user=True
    )
    glass_mat = create_frosted_glass_material("OneUIFrostedGlass", "#FFFFFF", fake_user=True)

    svg_files = sorted(INPUT_DIR.glob("*.svg"))
    print(f"Found {len(svg_files)} SVGs (preserve_colors={PRESERVE_COLORS}, glass_top={GLASS_TOP_LAYER})")
    for svg in svg_files:
        render_glass_icon(svg, primary_mat, glass_mat)
    print("Batch Glass-Gloss 3D render complete.")


if __name__ == "__main__":
    main()
