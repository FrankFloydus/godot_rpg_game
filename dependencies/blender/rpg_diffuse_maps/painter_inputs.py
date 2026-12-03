"""Prepare the active Blender mesh and Base Color image for Substance Painter."""

from contextlib import contextmanager
import hashlib
from pathlib import Path
import struct
import zlib

import bpy
import numpy as np

from .map_io import _write_chunk
from .material_nodes import _resize_axis, image_dimensions


MATERIAL_NAME = "RPGMaterial"


def _hash_property(digest, collection, attribute, width, dtype):
    values = np.empty(len(collection) * width, dtype=dtype)
    collection.foreach_get(attribute, values)
    digest.update(struct.pack("<Q", len(collection)))
    digest.update(values.astype(values.dtype.newbyteorder("<"), copy=False))


def _mesh_signature(mesh, uv, unit_factor):
    """Fingerprint the geometry and atlas independently of volatile FBX metadata."""
    digest = hashlib.sha256(b"rpg-painter-mesh-v1")
    digest.update(struct.pack("<d", unit_factor))
    _hash_property(digest, mesh.vertices, "co", 3, np.float32)
    _hash_property(digest, mesh.polygons, "loop_start", 1, np.int32)
    _hash_property(digest, mesh.polygons, "loop_total", 1, np.int32)
    _hash_property(digest, mesh.loops, "vertex_index", 1, np.int32)
    _hash_property(digest, uv.uv, "vector", 2, np.float32)
    _hash_property(digest, mesh.corner_normals, "vector", 3, np.float32)
    return digest.hexdigest()


def _check_face_materials(mesh, evaluated, target):
    if not mesh.polygons:
        raise ValueError("The evaluated mesh has no faces to send to Painter.")
    slots = evaluated.material_slots
    faces = np.empty(len(mesh.polygons), dtype=np.int32)
    mesh.polygons.foreach_get("material_index", faces)
    if target.slot_index >= len(slots):
        raise ValueError("The active material is absent from the evaluated mesh.")
    active_slot = slots[target.slot_index].material
    painted_slots = (active_slot, target.material)
    used_materials = [slots[index].material if index < len(slots) else None for index in np.unique(faces)]
    if not any(material in painted_slots for material in used_materials):
        raise ValueError("The active material has no faces on the evaluated mesh.")
    if any(material not in painted_slots for material in used_materials):
        raise ValueError("The evaluated mesh uses more than one material. Send a mesh with one painted atlas.")


@contextmanager
def _evaluated_snapshot(context, target):
    depsgraph = context.evaluated_depsgraph_get()
    evaluated = target.obj.evaluated_get(depsgraph)
    transform = evaluated.matrix_world.copy()
    mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
    try:
        _check_face_materials(mesh, evaluated, target)
        uv = mesh.uv_layers.get(target.uv_name)
        if uv is None:
            raise ValueError(f'The evaluated mesh no longer contains the "{target.uv_name}" UV map.')
        for layer in tuple(mesh.uv_layers):
            if layer != uv:
                mesh.uv_layers.remove(layer)
        uv = mesh.uv_layers[0]
        mesh.uv_layers.active = uv
        uv.active_render = True

        mesh.transform(transform)
        if transform.to_3x3().determinant() < 0:
            mesh.flip_normals()
        mesh.update()
        yield mesh, uv
    finally:
        bpy.data.meshes.remove(mesh)


def mesh_signature(context, target):
    """Fingerprint current evaluated geometry and atlas without writing a file."""
    units = context.scene.unit_settings
    unit_factor = units.scale_length if units.system != "NONE" else 1.0
    with _evaluated_snapshot(context, target) as (mesh, uv):
        return _mesh_signature(mesh, uv, unit_factor)


def export_mesh(context, target, path):
    """Write an evaluated, single-atlas FBX without changing the open asset."""
    path = Path(path)
    if path.suffix.casefold() != ".fbx":
        raise ValueError("Substance Painter mesh input must end in .fbx.")
    if path.exists() or path.is_symlink():
        raise FileExistsError(f"Painter mesh input already exists: {path.name}")

    units = context.scene.unit_settings
    unit_system = units.system
    unit_scale = units.scale_length
    with _evaluated_snapshot(context, target) as (mesh, uv):
        signature = _mesh_signature(mesh, uv, unit_scale if unit_system != "NONE" else 1.0)
        _write_snapshot(context, mesh, path, unit_system, unit_scale)
    return signature


def _write_snapshot(context, mesh, path, unit_system, unit_scale):
    scene = material = snapshot = None
    try:
        material = bpy.data.materials.new(MATERIAL_NAME)
        mesh.materials.clear()
        mesh.materials.append(material)
        mesh.polygons.foreach_set("material_index", np.zeros(len(mesh.polygons), dtype=np.int32))
        snapshot = bpy.data.objects.new("RPG Painter Mesh", mesh)
        scene = bpy.data.scenes.new("RPG Painter Temporary Export")
        scene.unit_settings.system = unit_system
        scene.unit_settings.scale_length = unit_scale
        scene.collection.objects.link(snapshot)
        layer = scene.view_layers[0]
        layer.update()
        layer.objects.active = snapshot
        with context.temp_override(
            scene=scene, view_layer=layer, active_object=snapshot, object=snapshot, selected_objects=[snapshot],
        ):
            result = bpy.ops.export_scene.fbx(
                filepath=str(path), check_existing=False,
                use_selection=True, object_types={"MESH"},
                apply_unit_scale=True, apply_scale_options="FBX_SCALE_UNITS",
                axis_forward="-Z", axis_up="Y",
                use_mesh_modifiers=False, use_triangles=True, use_tspace=True,
                mesh_smooth_type="OFF", bake_anim=False,
                path_mode="STRIP", embed_textures=False, use_metadata=False,
            )
            if "FINISHED" not in result or not path.is_file() or path.stat().st_size == 0:
                raise RuntimeError("Blender did not produce the FBX for Painter.")
    except Exception:
        path.unlink(missing_ok=True)
        raise
    finally:
        if snapshot is not None:
            bpy.data.objects.remove(snapshot, do_unlink=True)
        if scene is not None:
            bpy.data.scenes.remove(scene)
        if material is not None:
            bpy.data.materials.remove(material)


def _to_linear(pixels):
    return np.where(pixels <= 0.04045, pixels / 12.92, ((pixels + 0.055) / 1.055) ** 2.4)


def _to_srgb(pixels):
    return np.where(pixels <= 0.0031308, pixels * 12.92, 1.055 * pixels ** (1 / 2.4) - 0.055)


def _remove_alpha_multiplication(pixels):
    color = pixels[..., :3]
    alpha = pixels[..., 3:4]
    np.divide(color, alpha, out=color, where=alpha > 0)


def _base_color_samples(image, width, height):
    source_width, source_height = image_dimensions(image)
    channels = len(image.pixels) // (source_width * source_height)
    if channels not in (1, 2, 3, 4):
        raise ValueError("Blender did not provide readable base color pixels.")
    space = image.colorspace_settings.name
    if space not in {"sRGB", "Linear Rec.709", "Non-Color"}:
        raise ValueError("Use a Base Color in sRGB or Linear Rec.709 for Painter.")
    buffer = np.empty(source_width * source_height * channels, np.float32)
    image.pixels.foreach_get(buffer)
    source = buffer.reshape(source_height, source_width, channels)
    has_alpha = channels in (2, 4) and image.alpha_mode != "NONE"
    output_channels = 4 if has_alpha else 3
    if channels == output_channels:
        rgba = source
    else:
        rgba = np.empty((source_height, source_width, output_channels), dtype=np.float32)
        rgba[..., :3] = source[..., :3 if channels >= 3 else 1]
        if has_alpha:
            rgba[..., 3] = source[..., -1]
    if not np.isfinite(rgba).all():
        raise ValueError("Painter Base Color contains invalid floating-point samples.")
    if has_alpha:
        np.clip(rgba[..., 3], 0.0, 1.0, out=rgba[..., 3])

    resize = (width, height) != (source_width, source_height)
    color = rgba[..., :3]
    blend_alpha = has_alpha and image.alpha_mode != "CHANNEL_PACKED" and space != "Non-Color"
    # Blender stores float color decoded with associated alpha. Its alpha_mode
    # and color space still describe how the source file is read and written.
    associated = image.is_float and blend_alpha
    linear = image.is_float or space != "sRGB"
    if resize:
        if not linear:
            color[:] = _to_linear(np.clip(color, 0.0, 1.0))
        if blend_alpha and not associated:
            color *= rgba[..., 3:4]
            associated = True
        rgba = _resize_axis(_resize_axis(rgba, width, 1), height, 0)
    if associated:
        _remove_alpha_multiplication(rgba)
    if resize or linear:
        rgba[..., :3] = _to_srgb(np.clip(rgba[..., :3], 0.0, 1.0))

    return rgba


def write_base_color(image, path, width, height):
    """Write an sRGB-tagged PNG, keeping straight alpha and Blender's UV orientation."""
    if width < 1 or height < 1:
        raise ValueError("Painter Base Color dimensions must be positive.")
    path = Path(path)
    samples = _base_color_samples(image, width, height)
    channels = samples.shape[2]
    bits = 16 if image.is_float else 8
    stride = channels * (bits // 8)
    maximum = (1 << bits) - 1
    dtype = ">u2" if bits == 16 else np.uint8
    color_type = 6 if channels == 4 else 2
    compressor = zlib.compressobj()
    with path.open("xb") as stream:
        stream.write(b"\x89PNG\r\n\x1a\n")
        _write_chunk(stream, b"IHDR", struct.pack(">IIBBBBB", width, height, bits, color_type, 0, 0, 0))
        _write_chunk(stream, b"sRGB", b"\x00")
        for row in samples[::-1]:
            pixels = np.rint(np.clip(row, 0.0, 1.0) * maximum).astype(dtype).view(np.uint8).ravel()
            filtered = pixels.copy()
            filtered[stride:] -= pixels[:-stride]
            data = compressor.compress(b"\x01" + filtered.tobytes())
            if data:
                _write_chunk(stream, b"IDAT", data)
        _write_chunk(stream, b"IDAT", compressor.flush())
        _write_chunk(stream, b"IEND", b"")
    return path
