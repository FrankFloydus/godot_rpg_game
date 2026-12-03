"""Render local equipment references from the installed Skyrim SE archives."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from contextlib import ExitStack
from pathlib import Path, PurePosixPath


ROOT = Path(__file__).resolve().parents[2]
CATALOGUE = ROOT / "docs/art/references/skyrim-equipment-mesh-views.json"
MEDIA = PurePosixPath("texture_style_references/skyrim/png/equipment_mesh_views")
TEXTURE_PATH = re.compile(rb"(?i)textures[\\/][\x20-\x7e]{2,190}?\.dds")


def texture_members(nif):
    candidates = {
        value.decode("ascii").replace("\\", "/").casefold()
        for value in TEXTURE_PATH.findall(nif)
    }
    return sorted(
        value for value in candidates
        if ".." not in PurePosixPath(value).parts and ":" not in value
    )


def read_member(stream, size, offset, flags, decompress):
    stream.seek(offset)
    stored_size = size & 0x3FFFFFFF
    payload = stream.read(stored_size)
    if len(payload) != stored_size:
        raise ValueError("Incomplete BSA member")
    if flags & 0x100:
        payload = payload[1 + payload[0]:]
    if bool(flags & 4) ^ bool(size & 0x40000000):
        expected_size = struct.unpack_from("<I", payload)[0]
        payload = decompress(payload[4:])
        if len(payload) != expected_size:
            raise ValueError("Decompressed BSA member size does not match the record")
    return payload


def trusted_relative(value, parent, suffix):
    path = PurePosixPath(value)
    if (
        len(path.parts) < 2 or not path.is_relative_to(parent) or path.suffix != suffix
        or ".." in path.parts or ":" in value or "\\" in value
    ):
        raise ValueError(f"Invalid catalogue path: {value}")
    return path


def prepare_native_inputs(rows, source, data_dir, find_textures=texture_members):
    from lz4.frame import decompress
    from restore_skyrim_reference_textures import read_bsa_index, read_dds, sha256

    sources = {}
    with ExitStack() as stack:
        archives = {}
        used_mesh_archives = {row["archive"] for row in rows}
        for path in sorted(data_dir.glob("*.bsa"), key=lambda path: (not path.stem.startswith("Skyrim - Textures"), path.name)):
            if path.name not in used_mesh_archives and not path.stem.startswith("Skyrim - Textures"):
                continue
            stream = stack.enter_context(path.open("rb"))
            flags, index = read_bsa_index(stream)
            archives[path.name] = (stream, flags, index)
            for member in index:
                if member.startswith("textures/") and member.endswith(".dds"):
                    sources.setdefault(member, path.name)

        prepared = {}
        for row in rows:
            member = str(trusted_relative(row["member"], "meshes", ".nif"))
            if member in prepared:
                row.update(prepared[member])
                continue
            stream, flags, index = archives[row["archive"]]
            size, offset = index[member]
            payload = read_member(stream, size, offset, flags, decompress)
            if not payload.startswith(b"Gamebryo File Format"):
                raise ValueError(f"Archive member is not a Gamebryo NIF: {member}")
            target = source / member
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(payload)
            textures = []
            for name in find_textures(payload):
                archive = sources.get(name)
                if archive is None:
                    continue
                tex_stream, tex_flags, tex_index = archives[archive]
                tex_size, tex_offset = tex_index[name]
                tex_path = source / name
                if not tex_path.is_file():
                    tex_path.parent.mkdir(parents=True, exist_ok=True)
                    tex_path.write_bytes(read_dds(tex_stream, tex_size, tex_offset, tex_flags, decompress))
                textures.append({"archive": archive, "member": name})
            if not textures:
                raise ValueError(f"No installed diffuse candidates in {member}")
            facts = {"nif_sha256": sha256(payload), "texture_sources": textures}
            row.update(facts)
            prepared[member] = facts


def render_native_views(source, addon, job_path):
    import bmesh
    import bpy
    from mathutils import Vector

    sys.path.insert(0, str(addon.parent))
    bpy.ops.preferences.addon_enable(module=addon.name)
    preferences = bpy.context.preferences.addons[addon.name].preferences
    preferences.sky_texture_path_1 = str(source / "textures")
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.dither_intensity = 0
    scene.view_settings.view_transform = "Standard"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_shadows = False
    scene.display.shading.show_cavity = False
    scene.display.shading.show_specular_highlight = False
    scene.display.shading.background_type = "WORLD"
    scene.world.color = (0, 0, 0)
    jobs = json.loads(job_path.read_text(encoding="utf-8"))
    rendered = []

    for row in jobs:
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        for datablocks in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras):
            for datablock in list(datablocks):
                if not datablock.users:
                    datablocks.remove(datablock)
        status = bpy.ops.import_scene.pynifly(
            filepath=str(source / row["member"]), create_bones=False, import_animations=False,
            import_collisions=False, import_tris=False, import_cutpoints=False, blender_xf=True,
            create_collection=False, mesh_only=False,
        )
        if status != {"FINISHED"}:
            raise RuntimeError(f"Could not import {row['member']}: {status}")
        bpy.context.view_layer.update()

        color_maps = set()
        visible = []
        for obj in scene.objects:
            if obj.type != "MESH" or not obj.data.polygons:
                continue
            if obj.get("pynBlockName", "").startswith("BSMultiBound") or obj.display_type == "WIRE":
                obj.hide_render = True
                continue

            part_maps = set()
            for mat in obj.data.materials:
                if not mat or not mat.use_nodes:
                    continue
                for node in mat.node_tree.nodes:
                    if node.type != "TEX_IMAGE" or not node.image or not node.name.startswith("Diffuse"):
                        continue
                    file = Path(bpy.path.abspath(node.image.filepath)).resolve()
                    if file.is_file() and file.is_relative_to(source):
                        if row.get("opaque_diffuse"):
                            node.image.alpha_mode = "NONE"
                        mat.node_tree.nodes.active = node
                        part_maps.add(file.relative_to(source).as_posix())
                        break

            # Blood-effect overlays are drawn by Skyrim when needed. Workbench
            # renders their animated texture layers directly over the blade.
            omitted = ["textures/blood/", *row.get("omit_texture_paths", [])]
            if not part_maps or (omitted and all(any(term in path for term in omitted) for path in part_maps)):
                obj.hide_render = True
                continue

            if row.get("isolate_positive_x") or row.get("one_boot"):
                # This wearable mesh stores the pair on opposing sides of X.
                if row.get("one_boot"):
                    obj.modifiers.clear()
                mesh = bmesh.new()
                mesh.from_mesh(obj.data)
                xs = [(obj.matrix_world @ vertex.co).x for vertex in mesh.verts]
                if min(xs) < 0 < max(xs):
                    opposite = [vertex for vertex in mesh.verts if (obj.matrix_world @ vertex.co).x < 0]
                    bmesh.ops.delete(mesh, geom=opposite, context="VERTS")
                    mesh.to_mesh(obj.data)
                    obj.data.update()
                elif max(xs) <= 0:
                    obj.hide_render = True
                mesh.free()

            if not obj.hide_render and obj.data.polygons:
                visible.append(obj)
                color_maps.update(part_maps)

        if not visible or not color_maps:
            raise ValueError(f"Visible geometry with native diffuse is required: {row['member']}")
        bpy.context.view_layer.update()

        points = [obj.matrix_world @ vertex.co for obj in visible for vertex in obj.data.vertices]
        lower = Vector(tuple(min(point[i] for point in points) for i in range(3)))
        upper = Vector(tuple(max(point[i] for point in points) for i in range(3)))
        center = (lower + upper) * 0.5
        diagonal = (upper - lower).length
        direction = Vector(row["direction"]).normalized()
        camera = bpy.data.objects.new("Equipment reference", bpy.data.cameras.new("Equipment reference"))
        scene.collection.objects.link(camera)
        camera.location = center + direction * diagonal * 2.7
        camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
        camera.data.type = "ORTHO"
        camera.data.clip_start = max(diagonal * 0.0001, 0.001)
        camera.data.clip_end = max(diagonal * 10, 100)
        axes = camera.rotation_euler.to_matrix()
        focus_begin, focus_end = row.get("focus_z_range", (0.0, 1.0))
        if "focus_z_range" in row:
            height = upper.z - lower.z
            points = [point for point in points if lower.z + focus_begin * height <= point.z <= lower.z + focus_end * height]
            if not points:
                raise ValueError(f"No part of {row['subject']} lies in its focus range")
        projected = [axes.transposed() @ (point - center) for point in points]
        left, bottom = (min(point[i] for point in projected) for i in range(2))
        right, top = (max(point[i] for point in projected) for i in range(2))
        camera.location += axes @ Vector(((left + right) * 0.5, (bottom + top) * 0.5, 0))
        camera.data.ortho_scale = max(right - left, top - bottom) * 1.15
        scene.camera = camera
        scene.view_settings.exposure = row.get("exposure", 0.75)
        scene.render.resolution_x = row["width"]
        scene.render.resolution_y = row["height"]
        scene.render.resolution_percentage = 100
        scratch_png = job_path.parent / "renders" / row["output"]
        scratch_png.parent.mkdir(parents=True, exist_ok=True)
        scene.render.filepath = str(scratch_png)
        bpy.ops.render.render(write_still=True)
        rendered.append({
            "output": row["output"], "resolved_color_maps": sorted(color_maps),
            "mesh_parts": len(visible), "faces": sum(len(obj.data.polygons) for obj in visible),
        })
    job_path.with_name("rendered.json").write_text(json.dumps(rendered), encoding="utf-8")


def main():
    from PIL import Image, ImageChops
    from restore_skyrim_reference_textures import sha256

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, required=True, help="Installed Skyrim SE Data directory")
    parser.add_argument("--blender", type=Path, required=True, help="Blender 4.2 executable")
    addon_root = Path(os.environ.get("APPDATA", "")) / "Blender Foundation/Blender/4.2/scripts/addons"
    parser.add_argument("--pynifly-dir", type=Path, default=addon_root / "io_scene_nifly")
    parser.add_argument("--category", action="append", help="Restore only the named equipment category")
    parser.add_argument("--update-catalogue", action="store_true", help="Record actual rendered provenance")
    args = parser.parse_args()
    catalogue = json.loads(CATALOGUE.read_text(encoding="utf-8"))
    rows = [row for row in catalogue["rows"] if not args.category or row["category"] in args.category]
    if not rows:
        parser.error("no equipment views match the selected category")
    if not (args.pynifly_dir / "__init__.py").is_file():
        parser.error("--pynifly-dir must contain the installed PyNifly add-on")
    pending = []
    for row in rows:
        target = ROOT / trusted_relative(row["output"], MEDIA, ".png")
        if target.exists():
            if args.update_catalogue and sha256(target.read_bytes()) != row.get("sha256"):
                parser.error(f"existing PNG differs from the catalogue: {target}")
            if not args.update_catalogue:
                with Image.open(target) as existing:
                    if existing.format != "PNG" or existing.size != (row["width"], row["height"]):
                        parser.error(f"existing PNG has an unexpected format or size: {target}")
                print(f"Kept {row['output']}")
                continue
        pending.append(row)
    if not pending:
        return

    with tempfile.TemporaryDirectory(prefix="skyrim-equipment-views-") as temporary:
        work = Path(temporary).resolve()
        source = work / "data"
        prepare_native_inputs(pending, source, args.data_dir)
        jobs = work / "jobs.json"
        jobs.write_text(json.dumps(pending), encoding="utf-8")
        subprocess.run([
            str(args.blender.resolve()), "--background", "--factory-startup", "--python-exit-code", "1",
            "--python", str(Path(__file__).resolve()), "--", str(source), str(args.pynifly_dir.resolve()), str(jobs),
        ], check=True)
        results = {
            row.pop("output"): row
            for row in json.loads(work.joinpath("rendered.json").read_text(encoding="utf-8"))
        }
        rendered_files = []
        for row in pending:
            target = ROOT / row["output"]
            out = work / "renders" / row["output"]
            with Image.open(out) as rendered:
                if rendered.format != "PNG" or rendered.size != (row["width"], row["height"]):
                    raise ValueError(f"Invalid rendered PNG: {target}")
                rgb = rendered.convert("RGB")
                background = Image.new("RGB", rgb.size, rgb.getpixel((0, 0)))
                bounds = ImageChops.difference(rgb, background).point(lambda value: value if value > 3 else 0).getbbox()
                if not bounds or min(bounds[2] - bounds[0], bounds[3] - bounds[1]) < 4:
                    raise ValueError(f"A visible subject is required: {target}")
                if "focus_z_range" not in row and (
                    min(bounds[:2]) == 0 or bounds[2] == rendered.width or bounds[3] == rendered.height
                ):
                    raise ValueError(f"Expected a margin around the whole subject: {target}")
                row["foreground_bounds_px"] = list(bounds)
            row.update(results[row["output"]])
            row["sha256"] = sha256(out.read_bytes())
            rendered_files.append((row["output"], target, out))

        for relative, target, out in rendered_files:
            target.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".tmp", delete=False) as staged:
                stage = Path(staged.name)
            try:
                shutil.copyfile(out, stage)
                stage.replace(target)
            finally:
                stage.unlink(missing_ok=True)
            print(relative)

    if args.update_catalogue:
        CATALOGUE.write_text(json.dumps(catalogue, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    if "--" in sys.argv:
        render_native_views(*(Path(value) for value in sys.argv[sys.argv.index("--") + 1:]))
    else:
        main()
