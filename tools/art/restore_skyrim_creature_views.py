"""Render anatomy references from a local Skyrim SE installation."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOGUE = ROOT / "docs/art/references/skyrim-creature-mesh-views.json"
MEDIA = "texture_style_references/skyrim/png/creatures"
DIRECTIONS = {
    "aquatic": (1.7, -1.2, 0.3),
    "arthropod": (1.3, -1.5, 1.1),
    "avian": (1.8, -1.35, 0.5),
    "dragon": (1.55, -1.4, 1.0),
    "wildlife": (1.9, -1.18, 0.40),
}
DEFAULT_DIRECTION = (1.05, -1.8, 0.30)
# FaceGen NIFs also store paths relative to the textures directory.
FACEGEN_TEXTURE_PATH = re.compile(
    rb"(?i)(?<![a-z0-9_\\/])(?:actors|clothes|armor|effects|cubemaps)[\\/][\x20-\x7e]{2,190}?\.dds"
)


def creature_texture_members(nif):
    from restore_skyrim_equipment_views import texture_members

    names = set(texture_members(nif))
    for raw_path in FACEGEN_TEXTURE_PATH.findall(nif):
        path = "textures/" + raw_path.decode("ascii").replace("\\", "/").casefold()
        if ".." not in Path(path).parts and ":" not in path:
            names.add(path)
    return sorted(names)


def decode_diffuse_candidates(source, rows):
    from PIL import Image

    members = {
        texture["member"]
        for row in rows if row.get("texture_decoder") != "dds"
        for part in mesh_inputs(row)
        for texture in part["texture_sources"]
    }
    for member in sorted(members):
        original = source / member
        try:
            with Image.open(original) as image:
                cached = source.parent / "decoded" / Path(member).with_suffix(".png")
                cached.parent.mkdir(parents=True, exist_ok=True)
                image.convert("RGBA").save(cached, compress_level=1)
        except (OSError, NotImplementedError):
            # Some BSAs contain auxiliary formats outside the diffuse path.
            continue


def mesh_inputs(row):
    return [row, *row.get("components", [])]


def configure_workbench(scene):
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.dither_intensity = 0
    scene.view_settings.view_transform = "Standard"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.studio_light = "paint.sl"
    shading.color_type = "TEXTURE"
    shading.show_shadows = False
    shading.show_cavity = False
    shading.show_specular_highlight = False
    shading.background_type = "WORLD"
    scene.world.color = (0.055, 0.055, 0.055)


def load_meshes(source, row):
    import bpy

    visible = []
    color_maps = set()
    for part in mesh_inputs(row):
        bpy.context.view_layer.objects.active = None
        before = set(bpy.data.objects)
        status = bpy.ops.import_scene.pynifly(
            filepath=str(source / part["member"]), create_bones=False, import_animations=False,
            import_collisions=False, import_tris=False, import_cutpoints=False, blender_xf=True,
            create_collection=False, mesh_only=False,
            apply_skinning=part.get("apply_skinning", row.get("apply_skinning", True)),
        )
        if status != {"FINISHED"}:
            raise RuntimeError(f"Could not import {part['member']}: {status}")
        first_visible = len(visible)
        imported = set(bpy.data.objects) - before

        for obj in imported:
            if obj.type != "MESH" or not obj.data.polygons:
                continue
            if obj.display_type == "WIRE" or obj.get("pynBlockName", "").startswith("BSMultiBound"):
                obj.hide_render = True
                continue
            omits = part.get("omit_object_names", row.get("omit_object_names", []))
            if any(name in obj.name.casefold() for name in omits):
                obj.hide_render = True
                continue
            maps = set()
            for material in obj.data.materials:
                if not material or not material.use_nodes:
                    continue
                for node in material.node_tree.nodes:
                    if node.type != "TEX_IMAGE" or not node.image or not node.name.startswith("Diffuse"):
                        continue
                    file = Path(bpy.path.abspath(node.image.filepath)).resolve()
                    if not file.is_file() or not file.is_relative_to(source):
                        continue
                    relative = file.relative_to(source).with_suffix(".dds").as_posix()
                    cached = source.parent / "decoded" / Path(relative).with_suffix(".png")
                    if row.get("texture_decoder") != "dds" and cached.is_file():
                        node.image = bpy.data.images.load(str(cached), check_existing=True)
                    if part.get("opaque_diffuse", row.get("opaque_diffuse", False)):
                        node.image.alpha_mode = "NONE"
                    material.node_tree.nodes.active = node
                    maps.add(relative)
                    break
            omit_textures = part.get("omit_texture_paths", row.get("omit_texture_paths", []))
            if not maps or all(any(prefix in name for prefix in omit_textures) for name in maps):
                obj.hide_render = True
                continue
            visible.append(obj)
            color_maps.update(maps)
        if len(visible) == first_visible:
            raise ValueError(f"No visible mesh with native diffuse: {part['member']}")

    if not visible or not color_maps:
        raise ValueError(f"No visible mesh with native diffuse: {row['subject']}")
    return visible, color_maps


def fit_and_render(scene, objects, row, output):
    import bpy
    from mathutils import Vector

    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    meshes = [obj.evaluated_get(depsgraph) for obj in objects]
    points = [obj.matrix_world @ vertex.co for obj in meshes for vertex in obj.data.vertices]
    lower = Vector(tuple(min(point[i] for point in points) for i in range(3)))
    upper = Vector(tuple(max(point[i] for point in points) for i in range(3)))
    center = (lower + upper) * 0.5
    diagonal = (upper - lower).length
    direction = Vector(row.get("direction", DIRECTIONS.get(row["category"], DEFAULT_DIRECTION))).normalized()
    orientation = (-direction).to_track_quat("-Z", "Y")
    inverse = orientation.inverted()
    projected = [inverse @ (point - center) for point in points]
    left, bottom = (min(point[i] for point in projected) for i in range(2))
    right, top = (max(point[i] for point in projected) for i in range(2))
    offset = orientation @ Vector(((left + right) * 0.5, (bottom + top) * 0.5, 0))
    camera = bpy.data.objects.new("Creature reference", bpy.data.cameras.new("Creature reference"))
    scene.collection.objects.link(camera)
    camera.location = center + offset + direction * diagonal * 2.7
    camera.rotation_euler = orientation.to_euler()
    camera.data.type = "ORTHO"
    camera.data.clip_start = max(diagonal * 0.0001, 0.001)
    camera.data.clip_end = max(diagonal * 10, 100)
    camera.data.ortho_scale = max(right - left, top - bottom) * 1.16
    scene.camera = camera
    scene.view_settings.exposure = row.get("exposure", 0.45)
    scene.render.resolution_x = row["width"]
    scene.render.resolution_y = row["height"]
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(output)
    bpy.ops.render.render(write_still=True)


def render_in_blender(source, addon, jobs_path):
    import bpy
    import traceback

    sys.path.insert(0, str(addon.parent))
    bpy.ops.preferences.addon_enable(module=addon.name)
    bpy.context.preferences.addons[addon.name].preferences.sky_texture_path_1 = str(source / "textures")
    scene = bpy.context.scene
    configure_workbench(scene)
    results = {}
    for row in json.loads(jobs_path.read_text(encoding="utf-8")):
        try:
            for obj in list(bpy.data.objects):
                bpy.data.objects.remove(obj, do_unlink=True)
            for datablocks in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.cameras, bpy.data.images):
                for datablock in list(datablocks):
                    if not datablock.users and datablock.name != "Render Result":
                        datablocks.remove(datablock)
            objects, color_maps = load_meshes(source, row)
            fit_and_render(scene, objects, row, jobs_path.parent / f"{row['subject']}.png")
            results[row["subject"]] = {
                "resolved_color_maps": sorted(color_maps),
                "mesh_parts": len(objects),
                "faces": sum(len(obj.data.polygons) for obj in objects),
            }
        except Exception as error:
            traceback.print_exc()
            results[row["subject"]] = {"error": str(error)}
    jobs_path.with_name("rendered.json").write_text(json.dumps(results), encoding="utf-8")


def validate_png(path, row):
    from PIL import Image, ImageChops

    with Image.open(path) as image:
        if image.format != "PNG" or image.size != (row["width"], row["height"]):
            raise ValueError(f"Unexpected PNG format or size: {path}")
        rgb = image.convert("RGB")
        difference = ImageChops.difference(rgb, Image.new("RGB", rgb.size, rgb.getpixel((0, 0))))
        bounds = difference.point(lambda value: value if value > 3 else 0).getbbox()
        if not bounds or min(bounds[2] - bounds[0], bounds[3] - bounds[1]) < 20:
            raise ValueError(f"No readable creature silhouette: {path}")
        if min(bounds[:2]) == 0 or bounds[2] == image.width or bounds[3] == image.height:
            raise ValueError(f"Subject is clipped at the image edge: {path}")
        return list(bounds)


def main():
    from restore_skyrim_equipment_views import prepare_native_inputs, trusted_relative
    from restore_skyrim_reference_textures import sha256

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, required=True, help="Installed Skyrim SE Data directory")
    parser.add_argument("--blender", type=Path, required=True, help="Blender 4.2 executable")
    addons = Path(os.environ.get("APPDATA", "")) / "Blender Foundation/Blender/4.2/scripts/addons"
    parser.add_argument("--pynifly-dir", type=Path, default=addons / "io_scene_nifly")
    parser.add_argument("--category", action="append", help="Restore only the named creature family")
    parser.add_argument("--subject", action="append", help="Restore only the named subjects")
    parser.add_argument("--catalogue", type=Path, default=CATALOGUE, help="Catalog path")
    parser.add_argument("--force", action="store_true", help="Replace the selected generated previews")
    parser.add_argument("--update-catalogue", action="store_true", help="Record rendered provenance")
    args = parser.parse_args()
    catalogue = json.loads(args.catalogue.read_text(encoding="utf-8"))
    rows = [
        row for row in catalogue["rows"]
        if (not args.category or row["category"] in args.category)
        and (not args.subject or row["subject"] in args.subject)
    ]
    if not rows:
        parser.error("no creatures match the selected filters")
    if len({row["subject"] for row in rows}) != len(rows):
        parser.error("creature subjects must be unique")
    if not (args.pynifly_dir / "__init__.py").is_file():
        parser.error("--pynifly-dir must contain the installed PyNifly add-on")

    pending = []
    for row in rows:
        target = ROOT / trusted_relative(row["output"], MEDIA, ".png")
        if args.force or not target.is_file() or (args.update_catalogue and not row.get("sha256")):
            pending.append(row)
            continue
        validate_png(target, row)
        print(f"Kept {row['output']}")
    if not pending:
        return

    failures = []
    with tempfile.TemporaryDirectory(prefix="skyrim-creature-views-") as work_path:
        work = Path(work_path)
        source = work / "data"
        prepare_native_inputs(
            [part for row in pending for part in mesh_inputs(row)], source, args.data_dir, creature_texture_members,
        )
        decode_diffuse_candidates(source, pending)
        jobs = work / "jobs.json"
        jobs.write_text(json.dumps(pending), encoding="utf-8")
        subprocess.run([
            str(args.blender.resolve()), "--background", "--factory-startup", "--threads", "4",
            "--python-exit-code", "1", "--python", str(Path(__file__).resolve()), "--",
            str(source), str(args.pynifly_dir.resolve()), str(jobs),
        ], check=True)
        results = json.loads(work.joinpath("rendered.json").read_text(encoding="utf-8"))
        for row in pending:
            result = results[row["subject"]]
            if "error" in result:
                failures.append(f"{row['subject']}: {result['error']}")
                continue
            out = work / f"{row['subject']}.png"
            target = ROOT / row["output"]
            row["foreground_bounds_px"] = validate_png(out, row)
            row.update(result)
            target.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".tmp", delete=False) as staged:
                stage = Path(staged.name)
            try:
                shutil.copyfile(out, stage)
                stage.replace(target)
            finally:
                stage.unlink(missing_ok=True)
            row["sha256"] = sha256(out.read_bytes())
            print(f"Rendered {row['output']}")

    if args.update_catalogue:
        args.catalogue.write_text(json.dumps(catalogue, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    if failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    if "--" in sys.argv:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        render_in_blender(*(Path(value) for value in sys.argv[sys.argv.index("--") + 1:]))
    else:
        main()
