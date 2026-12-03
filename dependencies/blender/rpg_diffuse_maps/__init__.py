"""Author texture maps from the material on the active Blender mesh."""

bl_info = {
    "name": "RPG Diffuse Maps",
    "author": "godot_rpg_game",
    "version": (1, 3, 0),
    "blender": (4, 2, 0),
    "location": "3D View > Sidebar > Diffuse Maps",
    "description": "Preview and save normal, roughness, metallic, occlusion and ORM maps from a diffuse",
    "category": "Material",
}

from dataclasses import dataclass, field
from pathlib import Path
from time import monotonic

import bpy
import numpy as np
from bpy.app.handlers import persistent
from bpy.props import BoolProperty, EnumProperty, FloatProperty, FloatVectorProperty, IntProperty, PointerProperty, StringProperty

from . import map_viewer, painter_bridge, studio_lighting
from .curve_controls import curve_signature, finish_roughness, roughness_curve
from .map_io import filename_prefix, output_folder, pack_orm, publish_maps
from .map_math import generate_maps
from .map_thumbnails import _resize as reduce_map, thumbnail_id, update_thumbnail
from .metallic_map import generate_metallic
from .preview_worker import PreviewWorker
from .material_nodes import (
    choose_uv,
    display_preview,
    limit_dimensions,
    make_preview_images,
    material_copy,
    output_dimensions,
    read_diffuse,
    _resize_axis,
    remove_images,
    source_texture,
    set_preview_image,
    write_preview_pixels,
)
from .mesh_ao import bake_mesh_ao


@dataclass
class Target:
    obj: bpy.types.Object
    slot_index: int
    link: str
    material: bpy.types.Material
    source: bpy.types.Image
    uv_name: str
    size: tuple
    mask: bpy.types.Image | None


@dataclass
class Preview:
    target: Target
    scene: bpy.types.Scene
    source_pixels: np.ndarray
    mask_pixels: np.ndarray | None
    proxy_pixels: np.ndarray
    images: dict
    material: bpy.types.Material
    baked_ao: np.ndarray | None = None
    bake_settings: tuple | None = None
    bake_cache: dict = field(default_factory=dict)
    proxy_images: dict = field(default_factory=dict)
    full_images: dict = field(default_factory=dict)
    full_raw: dict = field(default_factory=dict)
    full_keys: dict = field(default_factory=dict)
    proxy_keys: dict = field(default_factory=dict)
    pending: dict = field(default_factory=dict)
    roughness_thumbnail: np.ndarray | None = None
    roughness_signature: tuple | None = None
    proxy_worker: PreviewWorker | None = None
    full_worker: PreviewWorker | None = None
    proxy_request: dict = field(default_factory=dict)
    full_request: dict = field(default_factory=dict)
    viewer: bpy.types.Image | None = None
    viewer_role: str | None = None
    viewer_key: tuple | None = None
    viewer_worker: PreviewWorker | None = None
    viewer_request: tuple | None = None
    failed_configuration: tuple | None = None


_ROLES = ("normal", "roughness", "ao", "height", "metallic")
_PROXY_LIMIT = 384
_SETTLE = .32
_POSITIVE_FLOAT = float(np.finfo(np.float32).tiny)
_preview = None
_last_edit = 0.0


def _preview_for(context):
    if _preview:
        target = _preview.target
        obj = context.object
        if obj == target.obj and obj.active_material_index == target.slot_index and obj.active_material == _preview.material:
            return _preview
    return None


def _target(context, settings):
    obj = context.object
    if not obj or obj.type != "MESH" or obj.mode != "OBJECT":
        raise ValueError("Select an active mesh in Object Mode.")
    if not obj.material_slots:
        raise ValueError("Assign a material to the selected mesh.")
    slot = obj.material_slots[obj.active_material_index]
    current = _preview_for(context)
    if current:
        material, original_link = current.target.material, current.target.link
    else:
        material, original_link = painter_bridge.original_material_for(context) or (slot.material, slot.link)
    source, node = source_texture(material, settings.source_image)
    return Target(obj, obj.active_material_index, original_link, material, source,
                  choose_uv(obj.data, node, settings.uv_map), output_dimensions(source, str(settings.output_pixels) if settings.resolution == "CUSTOM" else settings.resolution),
                  settings.metallic_input if settings.metallic_mode == "MASK" else None)


def _discard():
    global _preview
    session, _preview = _preview, None
    if not session:
        return
    for worker in (session.proxy_worker, session.full_worker, session.viewer_worker):
        if worker:
            worker.close()
    if session.viewer:
        map_viewer.release_preview_images([session.viewer])
        remove_images({"viewer": session.viewer})
    target = session.target
    try:
        slot = target.obj.material_slots[target.slot_index]
        if slot.material == session.material:
            slot.material = target.material
            slot.link = target.link
    except (IndexError, ReferenceError):
        pass
    if not session.material.users:
        bpy.data.materials.remove(session.material)
    remove_images(session.proxy_images)
    remove_images(session.full_images)


def _bake_key(settings):
    return settings.bake_distance, settings.bake_samples, settings.bake_margin


def _preview_dimensions(target, settings):
    if settings.preview_size == "OUTPUT":
        return target.size
    limit = settings.preview_pixels if settings.preview_size == "CUSTOM" else int(settings.preview_size)
    return limit_dimensions(*target.size, limit)


def _params(settings, width, output_width):
    scale = width / output_width
    return dict(
        normal_strength=settings.normal_strength,
        detail_scale=settings.detail_scale * scale,
        invert_height=settings.invert_height,
        wrap=settings.wrap,
        height_source=settings.height_source,
        height_bias=settings.height_bias,
        height_contrast=settings.height_contrast,
        normal_fine=settings.normal_fine,
        normal_medium=settings.normal_medium,
        normal_broad=settings.normal_broad,
        normal_pinch=settings.normal_pinch,
        normal_smooth=settings.normal_smooth * scale,
        normal_sharpen=settings.normal_sharpen,
        roughness_source=settings.roughness_source,
        roughness_radius=settings.roughness_radius * scale,
        roughness_blur=settings.roughness_blur * scale,
        roughness_raw=True,
        ao_strength=settings.ao_strength if settings.ao_mode != "MESH" else 0,
        ao_radius=settings.ao_radius * scale,
        ao_depth=settings.ao_depth,
        ao_angle=settings.ao_angle,
        ao_directional=settings.ao_directional,
    )


def _metallic_params(settings):
    color = tuple(
        12.92 * value if value <= .0031308 else 1.055 * value ** (1 / 2.4) - .055
        for value in settings.metallic_color
    )
    return dict(mode=settings.metallic_mode, value=settings.metallic, color=color,
                tolerance=settings.metallic_tolerance, softness=settings.metallic_softness,
                gamma=settings.metallic_gamma, low=min(settings.metallic_low, settings.metallic_high),
                high=settings.metallic_high, invert=settings.metallic_invert)


def _read_mask(target, settings, width, height):
    if settings.metallic_mode != "MASK":
        return None
    if not target.mask:
        raise ValueError("Choose a grayscale Metallic Mask Image.")
    if target.mask.colorspace_settings.name != "Non-Color":
        raise ValueError("Set the Metallic Mask Image color space to Non-Color.")
    return np.ascontiguousarray(read_diffuse(target.mask, width, height)[..., 0])


def _map_keys(settings, params, metallic):
    relief = tuple(value for key, value in params.items()
                   if key.startswith(("height_", "normal_")) and key != "normal_strength")
    relief += (params["detail_scale"], params["invert_height"], params["wrap"])
    return {
        "height": relief,
        "normal": (*relief, params["normal_strength"]),
        "roughness": (params["wrap"], params["roughness_source"], params["roughness_radius"], params["roughness_blur"]),
        "ao": (*relief, *(value for key, value in params.items() if key.startswith("ao_")),
               settings.ao_mode, settings.ao_gamma, settings.ao_floor, settings.mesh_ao_strength, _bake_key(settings)),
        "metallic": tuple(metallic.values()),
    }


def _raw_maps(settings, pixels, output_size, mask, roles):
    core = [role for role in roles if role != "metallic"]
    maps = generate_maps(pixels, roles=core, **_params(settings, pixels.shape[1], output_size[0])) if core else {}
    if "metallic" in roles:
        metallic = generate_metallic(pixels, mask=mask, **_metallic_params(settings))
        maps["metallic"] = np.broadcast_to(np.float32(metallic), pixels.shape[:2])
    return maps


def _finish_ao(settings, raw, baked):
    ao = raw.copy()
    if settings.ao_mode in {"MESH", "BLEND"} and baked is not None:
        mesh = 1.0 - (1.0 - baked) * settings.mesh_ao_strength
        if settings.ao_mode == "MESH":
            ao = mesh
        else:
            ao *= mesh
    np.clip(ao, 0.0, 1.0, out=ao)
    np.power(ao, 1.0 / settings.ao_gamma, out=ao)
    np.maximum(ao, settings.ao_floor, out=ao)
    return ao


def _compute(settings, pixels, output_size, baked_ao=None, *, mask=None, roles=_ROLES):
    maps = _raw_maps(settings, pixels, output_size, mask, roles)
    if "roughness" in maps:
        maps["roughness"] = finish_roughness(settings, maps["roughness"])
    if "ao" in maps:
        maps["ao"] = _finish_ao(settings, maps["ao"], baked_ao)
    return maps


def _baked_for(session, settings, data):
    if session.baked_ao is None or session.bake_settings != _bake_key(settings):
        return None
    shape = data.shape[:2]
    if shape == session.baked_ao.shape:
        return session.baked_ao
    if shape not in session.bake_cache:
        if max(shape) < max(session.baked_ao.shape):
            result = reduce_map(session.baked_ao, max(shape))
        else:
            height, width = shape
            source = session.baked_ao[..., None]
            result = _resize_axis(_resize_axis(source, width, 1), height, 0)[..., 0]
        session.bake_cache[shape] = result
    return session.bake_cache[shape]


def _roughness_key(settings):
    return (settings.roughness_base, settings.roughness_variation, settings.roughness_invert,
            settings.roughness_input_min, settings.roughness_input_max, settings.roughness_gamma,
            settings.roughness_output_min, settings.roughness_output_max, curve_signature(settings))


def _refresh_roughness(session, settings):
    session.roughness_signature = _roughness_key(settings)
    if session.roughness_thumbnail is not None:
        image = session.images["roughness"]
        result = finish_roughness(settings, session.roughness_thumbnail)
        update_thumbnail(image, result)


def _redraw(context):
    if context.window_manager:
        for window in context.window_manager.windows:
            for area in window.screen.areas:
                if area.type in {"VIEW_3D", "IMAGE_EDITOR"}:
                    area.tag_redraw()


def _apply_display_only(settings, context):
    if _preview_for(context):
        display_preview(_preview.material, settings)
        _refresh_roughness(_preview, settings)
        _redraw(context)
    elif painter_bridge.original_material_for(context):
        painter_bridge.refresh_display(settings, context)
        _redraw(context)


def _queue_update(settings, context):
    global _last_edit
    if _preview_for(context):
        _last_edit = monotonic()


def _live_levels(settings, context):
    _apply_display_only(settings, context)
    _queue_update(settings, context)


def _display_result(session, settings, role, raw, *, full):
    images = session.full_images if full else session.proxy_images
    pixels = _finish_ao(settings, raw, _baked_for(session, settings, raw)) if role == "ao" else raw
    image = images.get(role)
    if image is None:
        image = make_preview_images({role: pixels}, thumbnail=role != "roughness")[role]
        images[role] = image
    else:
        write_preview_pixels(image, pixels, thumbnail=role != "roughness")
    if full:
        session.full_raw[role] = raw
    if session.images[role] != image:
        set_preview_image(session.material, role, image)
        session.images[role] = image
    if role == "roughness":
        session.roughness_thumbnail = reduce_map(raw, 192)
        _refresh_roughness(session, settings)


def _restore_current_full_maps(session, settings, keys):
    for role, key in session.full_keys.items():
        image = session.full_images[role]
        if keys[role] == key and session.images[role] != image:
            set_preview_image(session.material, role, image)
            session.images[role] = image
            session.proxy_keys.pop(role, None)
            if role == "roughness":
                session.roughness_thumbnail = reduce_map(session.full_raw[role], 192)
                _refresh_roughness(session, settings)


def _update_viewer(session, settings, keys, metallic):
    if not session.viewer or map_viewer.viewer_image() != session.viewer:
        if session.viewer_worker:
            session.viewer_worker.close()
            session.viewer_worker, session.viewer_request = None, None
        return
    role = session.viewer_role
    key = keys[role], _roughness_key(settings) if role == "roughness" else None
    if session.viewer_key == key:
        return
    if session.target.size == session.source_pixels.shape[1::-1]:
        if session.full_keys.get(role) != keys[role]:
            return
        raw = session.full_raw[role]
    else:
        if session.viewer_worker is None:
            width, height = session.target.size
            source = read_diffuse(session.target.source, width, height)
            mask = _read_mask(session.target, settings, width, height)
            session.viewer_worker = PreviewWorker(source, mask_pixels=mask)
        if session.viewer_request != keys[role]:
            params = _params(settings, session.target.size[0], session.target.size[0])
            session.viewer_worker.submit(params, (role,), metallic_params=metallic)
            session.viewer_request = keys[role]
        result = session.viewer_worker.poll()
        if result is None:
            return
        raw = result[role]
        session.viewer_request = None
    if role == "roughness":
        raw = finish_roughness(settings, raw)
    elif role == "ao":
        raw = _finish_ao(settings, raw, _baked_for(session, settings, raw))
    write_preview_pixels(session.viewer, raw, thumbnail=False)
    session.viewer_key = key


def _update_timer():
    session = _preview
    if not session:
        return None
    context = bpy.context
    if not _preview_for(context) or context.scene != session.scene:
        return .12
    settings = session.scene.rpg_diffuse_maps
    configuration = None
    try:
        if session.roughness_signature != _roughness_key(settings):
            if settings.curve_graph:
                settings.curve_graph.update_tag()
            _refresh_roughness(session, settings)
            _redraw(context)

        settled = monotonic() - _last_edit >= _SETTLE
        target = _target(context, settings)
        dimensions = _preview_dimensions(target, settings)
        if target != session.target or dimensions != session.source_pixels.shape[1::-1]:
            if settled:
                _start_preview(context, settings)
            return .04

        params = _params(settings, dimensions[0], target.size[0])
        metallic = _metallic_params(settings)
        keys = _map_keys(settings, params, metallic)
        configuration = tuple(keys.values()), session.viewer_role
        if session.failed_configuration == configuration:
            return .17
        session.failed_configuration = None
        _restore_current_full_maps(session, settings, keys)
        changed = [role for role in _ROLES if session.full_keys.get(role) != keys[role]]
        proxy_is_full = dimensions == session.proxy_pixels.shape[1::-1]

        if session.proxy_worker and session.proxy_worker.busy:
            result = session.proxy_worker.poll()
            if result is not None:
                for role, raw in result.items():
                    if role in changed:
                        _display_result(session, settings, role, raw, full=proxy_is_full)
                        applied_keys = session.full_keys if proxy_is_full else session.proxy_keys
                        applied_keys[role] = session.proxy_request[role]
                _redraw(context)
        if not settled or proxy_is_full:
            applied_keys = session.full_keys if proxy_is_full else session.proxy_keys
            proxy_roles = [role for role in changed if applied_keys.get(role) != keys[role]]
            if proxy_roles and not session.proxy_worker:
                mask = reduce_map(session.mask_pixels, _PROXY_LIMIT) if session.mask_pixels is not None else None
                session.proxy_worker = PreviewWorker(session.proxy_pixels, mask_pixels=mask, persistent=True)
            if proxy_roles and not session.proxy_worker.busy:
                proxy_params = _params(settings, session.proxy_pixels.shape[1], target.size[0])
                session.proxy_worker.submit(proxy_params, proxy_roles, metallic_params=metallic)
                session.proxy_request = {role: keys[role] for role in proxy_roles}

        if session.full_worker and session.full_worker.busy:
            result = session.full_worker.poll()
            if result is not None:
                for role, raw in result.items():
                    if session.full_request[role] == keys[role]:
                        session.pending[role] = (keys[role], raw)
                session.full_request.clear()
        if settled and not proxy_is_full:
            request = {role: keys[role] for role in changed
                       if role not in session.pending or session.pending[role][0] != keys[role]}
            if request and request != session.full_request:
                if not session.full_worker:
                    session.full_worker = PreviewWorker(session.source_pixels, mask_pixels=session.mask_pixels)
                session.full_worker.submit(params, request, metallic_params=metallic)
                session.full_request = request

        if session.pending:
            role = next(iter(session.pending))
            key, raw = session.pending.pop(role)
            if key == keys[role]:
                _display_result(session, settings, role, raw, full=True)
                session.full_keys[role] = key
                _redraw(context)
        if settled:
            _update_viewer(session, settings, keys, metallic)
        if settings.ao_mode in {"MESH", "BLEND"} and _baked_for(session, settings, session.proxy_pixels) is None:
            status = "Bake mesh occlusion to preview it."
        elif changed:
            status = "Interactive preview"
        else:
            status = f"Preview · {dimensions[0]} × {dimensions[1]}"
        if status != settings.status:
            settings.status = status
        return .034 if changed or not settled else .085
    except (RuntimeError, ValueError, OSError, ReferenceError) as error:
        session.failed_configuration = configuration
        for name in ("full_worker", "proxy_worker", "viewer_worker"):
            worker = getattr(session, name)
            if worker:
                worker.close()
                setattr(session, name, None)
        session.full_request.clear()
        session.proxy_request.clear()
        session.viewer_request = None
        if settings.status != str(error):
            settings.status = str(error)
        return .17


def _start_preview(context, settings, *, mesh_ao=False):
    global _preview, _last_edit
    target = _target(context, settings)
    current = _preview_for(context)
    width, height = _preview_dimensions(target, settings)
    source_pixels = read_diffuse(target.source, width, height)
    mask = _read_mask(target, settings, width, height)
    proxy_pixels = reduce_map(source_pixels, _PROXY_LIMIT)
    proxy_mask = reduce_map(mask, _PROXY_LIMIT) if mask is not None else None
    baked, bake_key = None, None
    if mesh_ao:
        baked = bake_mesh_ao(context, target.obj, target.uv_name, width, height,
                             distance=settings.bake_distance, samples=settings.bake_samples,
                             margin=round(settings.bake_margin * width / target.size[0]))
        bake_key = _bake_key(settings)
    elif (current and current.target.uv_name == target.uv_name
          and current.baked_ao is not None and current.bake_settings == _bake_key(settings)
          and current.baked_ao.shape == (height, width)):
        baked, bake_key = current.baked_ao, current.bake_settings
    roughness_curve(settings, create=True)
    raw = _raw_maps(settings, proxy_pixels, target.size, proxy_mask, _ROLES)
    visible = dict(raw)
    baked_proxy = reduce_map(baked, _PROXY_LIMIT) if baked is not None else None
    visible["ao"] = _finish_ao(settings, raw["ao"], baked_proxy)
    images = make_preview_images(visible)
    material = None
    viewer, viewer_role = None, None
    try:
        material = material_copy(target.material, target.uv_name, images, preview=True)
        display_preview(material, settings)
        if current and current.viewer and tuple(current.viewer.size) == target.size:
            viewer, viewer_role = current.viewer, current.viewer_role
            current.viewer = None
        _discard()
        painter_bridge.restore()
        slot = target.obj.material_slots[target.slot_index]
        slot.link = "OBJECT"
        slot.material = material
    except Exception:
        if material is not None and not material.users:
            bpy.data.materials.remove(material)
        remove_images(images)
        if viewer:
            map_viewer.release_preview_images([viewer])
            remove_images({"viewer": viewer})
        raise
    session = Preview(target, context.scene, source_pixels, mask, proxy_pixels, dict(images), material, baked, bake_key)
    session.viewer, session.viewer_role = viewer, viewer_role
    params = _params(settings, width, target.size[0])
    keys = _map_keys(settings, params, _metallic_params(settings))
    if source_pixels.shape == proxy_pixels.shape:
        session.full_images, session.full_raw, session.full_keys = images, raw, keys
    else:
        session.proxy_images, session.proxy_keys = images, keys
    session.roughness_thumbnail = reduce_map(raw["roughness"], 192)
    _refresh_roughness(session, settings)
    _preview = session
    _last_edit = 0.0
    if not bpy.app.timers.is_registered(_update_timer):
        bpy.app.timers.register(_update_timer, first_interval=.03)
    session.proxy_worker = PreviewWorker(proxy_pixels, mask_pixels=proxy_mask, persistent=True)
    if context.area and context.area.type == "VIEW_3D":
        shading = context.space_data.shading
        if shading.type not in {"MATERIAL", "RENDERED"}:
            shading.type = "MATERIAL"
        context.area.tag_redraw()
    settings.status = "Interactive preview"


def _destination(context, settings, target):
    folder = output_folder(bpy.data.filepath, settings.folder)
    prefix = filename_prefix(target.source.filepath, bpy.data.filepath, target.material.name,
                             multiple_materials=len(target.obj.material_slots) > 1, override=settings.prefix)
    return folder, prefix


class RPGDM_Settings(bpy.types.PropertyGroup):
    source_image: PointerProperty(name="Diffuse Image Override", type=bpy.types.Image, update=_queue_update)
    uv_map: StringProperty(name="UV Map Override", update=_queue_update)
    resolution: EnumProperty(name="Save Resolution", items=[
        ("SOURCE", "Match Diffuse", "Keep the exact diffuse dimensions"),
        ("1024", "1K", "Set the longest side to 1024 px"),
        ("2048", "2K", "Set the longest side to 2048 px"),
        ("4096", "4K", "Set the longest side to 4096 px"),
        ("CUSTOM", "Custom", "Specify the longest side in pixels"),
    ], default="SOURCE", update=_queue_update)
    output_pixels: IntProperty(name="Output Long Side", default=4096, min=1, update=_queue_update)
    preview_size: EnumProperty(name="Preview Resolution", items=[
        ("OUTPUT", "Match Output", "Evaluate the full output size"),
        ("512", "512", ""), ("1024", "1K", ""), ("2048", "2K", ""), ("4096", "4K", ""),
        ("CUSTOM", "Custom", "Specify an interactive preview size in pixels"),
    ], default="OUTPUT", update=_queue_update)
    preview_pixels: IntProperty(name="Preview Long Side", default=2048, min=1, update=_queue_update)
    map_tab: EnumProperty(name="Edit Map", items=[
        ("NORMAL", "Normal", ""), ("ROUGHNESS", "Roughness", ""), ("AO", "AO", ""), ("HEIGHT", "Height", ""), ("METALLIC", "Metallic", ""),
    ], default="NORMAL")
    height_source: EnumProperty(name="Relief Input", items=[
        ("LUMA", "Luminance", ""), ("RED", "Red", ""), ("GREEN", "Green", ""),
        ("BLUE", "Blue", ""), ("SATURATION", "Saturation", ""),
    ], default="LUMA", update=_queue_update)
    height_bias: FloatProperty(name="Height Offset", soft_min=-.5, soft_max=.5, update=_queue_update)
    height_contrast: FloatProperty(name="Height Contrast", soft_min=0, soft_max=4, default=1, update=_queue_update)
    normal_strength: FloatProperty(name="Normal Strength", default=1.0, soft_min=0, soft_max=4, update=_queue_update)
    detail_scale: FloatProperty(name="Detail Radius", description="Filter radius in output texture pixels",
                                default=.85, min=0.0, soft_max=12, update=_queue_update)
    normal_fine: FloatProperty(name="Fine Detail", soft_min=0, soft_max=4, default=1, update=_queue_update)
    normal_medium: FloatProperty(name="Medium Detail", soft_min=0, soft_max=4, default=1, update=_queue_update)
    normal_broad: FloatProperty(name="Broad Form", soft_min=0, soft_max=4, default=.08, update=_queue_update)
    normal_pinch: FloatProperty(name="Edge Pinch", soft_min=0, soft_max=2, update=_queue_update)
    normal_smooth: FloatProperty(name="Soften (px)", min=0, soft_max=12, update=_queue_update)
    normal_sharpen: FloatProperty(name="Sharpen", soft_min=0, soft_max=2, update=_queue_update)
    invert_height: BoolProperty(name="Invert Relief", update=_queue_update)
    wrap: BoolProperty(name="Tileable Diffuse", description="Wrap filtering across the image edges", update=_queue_update)
    roughness_source: EnumProperty(name="Roughness Input", items=[
        ("DETAIL", "Local Detail", ""), ("LUMINANCE", "Diffuse Luminance", ""), ("MIXED", "Detail + Luminance", ""),
    ], default="DETAIL", update=_queue_update)
    roughness_base: FloatProperty(name="Base Roughness", default=.58, soft_min=0, soft_max=1, update=_live_levels)
    roughness_variation: FloatProperty(name="Variation", default=.25, soft_min=0, soft_max=1, update=_live_levels)
    roughness_invert: BoolProperty(name="Invert Response", update=_live_levels)
    roughness_radius: FloatProperty(name="Detail Radius (px)", default=3, min=0, soft_max=32, update=_queue_update)
    roughness_blur: FloatProperty(name="Blur (px)", min=0, soft_max=12, update=_queue_update)
    roughness_input_min: FloatProperty(name="Input Black", soft_min=0, soft_max=1, update=_live_levels)
    roughness_input_max: FloatProperty(name="Input White", soft_min=0, soft_max=1, default=1, update=_live_levels)
    roughness_output_min: FloatProperty(name="Output Min", min=0, max=1, subtype="FACTOR", update=_live_levels)
    roughness_output_max: FloatProperty(name="Output Max", min=0, max=1, default=1, subtype="FACTOR", update=_live_levels)
    roughness_gamma: FloatProperty(name="Midtone Gamma", min=_POSITIVE_FLOAT, soft_min=.2, soft_max=4, default=1, update=_live_levels)
    roughness_use_curve: BoolProperty(name="Use Roughness Curve", update=_live_levels)
    curve_graph: PointerProperty(type=bpy.types.NodeTree, options={"HIDDEN"})
    ao_mode: EnumProperty(name="Occlusion Source", items=[
        ("DIFFUSE", "Diffuse Cavity", "Infer cavities from the image relief"),
        ("MESH", "Mesh Bake", "Bake geometric self-occlusion from the evaluated mesh in Cycles"),
        ("BLEND", "Mesh + Cavity", "Combine baked self-occlusion with small inferred cavities"),
    ], default="DIFFUSE", update=_queue_update)
    ao_strength: FloatProperty(name="Cavity Strength", default=.5, min=0, soft_max=1, update=_queue_update)
    ao_radius: FloatProperty(name="Spread (px)", default=12, min=0, soft_max=48, update=_queue_update)
    ao_depth: FloatProperty(name="Cavity Depth", min=0, soft_max=5, default=1, update=_queue_update)
    ao_angle: FloatProperty(name="Direction", subtype="ANGLE", update=_queue_update)
    ao_directional: FloatProperty(name="Directional Influence", min=0, max=1, subtype="FACTOR", update=_queue_update)
    ao_gamma: FloatProperty(name="AO Gamma", min=_POSITIVE_FLOAT, soft_min=.2, soft_max=4, default=1, update=_queue_update)
    ao_floor: FloatProperty(name="AO Minimum", min=0, max=1, subtype="FACTOR", update=_queue_update)
    mesh_ao_strength: FloatProperty(name="Mesh AO Strength", soft_min=0, soft_max=1, default=1, update=_queue_update)
    bake_distance: FloatProperty(name="Ray Distance", description="Maximum occlusion distance in scene units",
                                 default=.025, min=_POSITIVE_FLOAT, soft_min=.0001, soft_max=1, precision=4, subtype="DISTANCE", update=_queue_update)
    bake_samples: IntProperty(name="Bake Samples", default=24, min=1, soft_max=128, update=_queue_update)
    bake_margin: IntProperty(name="UV Margin (px)", default=16, min=0, soft_max=256, update=_queue_update)
    preview_mode: EnumProperty(name="Viewport Display", items=[
        ("MATERIAL", "Material", ""), ("NORMAL", "Normal", ""), ("ROUGHNESS", "Roughness", ""), ("AO", "Occlusion", ""),
        ("HEIGHT", "Height", ""),
        ("METALLIC", "Metallic", ""),
    ], default="MATERIAL", update=_apply_display_only)
    use_normal: BoolProperty(name="Use Normal", default=True, update=_apply_display_only)
    use_roughness: BoolProperty(name="Use Roughness", default=True, update=_apply_display_only)
    use_metallic: BoolProperty(name="Use Metallic", default=True, update=_apply_display_only)
    show_ao: BoolProperty(name="Show AO", default=False, update=_apply_display_only)
    ao_on_color: FloatProperty(name="AO on Color", description="Multiply an adjustable amount of AO into the viewport only",
                               default=1, min=0, max=1, subtype="FACTOR", update=_apply_display_only)
    folder: StringProperty(name="Relative Output Folder", default="textures")
    prefix: StringProperty(name="Filename Prefix")
    save_height: BoolProperty(name="Also Save Height")
    save_orm: BoolProperty(name="Also Save ORM")
    metallic_mode: EnumProperty(name="Metallic Source", items=[
        ("CONSTANT", "Uniform", "Use a uniform metallic value for the whole material"),
        ("MASK", "Mask Image", "Use an authored grayscale mask in the diffuse UV layout"),
        ("COLOR", "Diffuse Color", "Select exposed metal by color in the diffuse"),
    ], default="CONSTANT", update=_queue_update)
    metallic: FloatProperty(name="Metallic Value", default=0, min=0, max=1, subtype="FACTOR", update=_queue_update)
    metallic_input: PointerProperty(name="Metallic Mask Image", type=bpy.types.Image, update=_queue_update)
    metallic_color: FloatVectorProperty(name="Sample Color", subtype="COLOR", size=3, min=0, max=1,
                                        default=(.214, .214, .214), update=_queue_update)
    metallic_tolerance: FloatProperty(name="Tolerance", default=.08, min=0, soft_max=1, update=_queue_update)
    metallic_softness: FloatProperty(name="Softness", default=.06, min=0, soft_max=1, update=_queue_update)
    metallic_gamma: FloatProperty(name="Midtone Gamma", min=_POSITIVE_FLOAT, soft_min=.2, soft_max=4, default=1, update=_queue_update)
    metallic_low: FloatProperty(name="Output Min", min=0, max=1, subtype="FACTOR", update=_queue_update)
    metallic_high: FloatProperty(name="Output Max", min=0, max=1, default=1, subtype="FACTOR", update=_queue_update)
    metallic_invert: BoolProperty(name="Invert Mask", update=_queue_update)
    replace: BoolProperty(name="Replace Existing PNGs", default=False)
    apply_material: BoolProperty(name="Apply Saved Maps", default=True)
    status: StringProperty(options={"SKIP_SAVE"})
    painter_job: StringProperty(options={"HIDDEN"})
    painter_resolution: IntProperty(
        name="Painter Resolution", default=0, min=0, step=1,
        description="Power-of-two texture size in Painter; 0 uses the square Save Resolution",
    )


class RPGDM_OT_preview(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.preview"
    bl_label = "Generate Maps"
    bl_description = "Generate editable material map previews for the active material"

    def execute(self, context):
        try:
            settings = context.scene.rpg_diffuse_maps
            target = _target(context, settings)
            session = _preview_for(context)
            width, height = _preview_dimensions(target, settings)
            needs_bake = settings.ao_mode in {"MESH", "BLEND"} and (
                session is None or session.bake_settings != _bake_key(settings)
                or session.target.uv_name != target.uv_name or session.baked_ao is None
                or session.baked_ao.shape != (height, width)
            )
            _start_preview(context, settings, mesh_ao=needs_bake)
        except (ValueError, RuntimeError, OSError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class RPGDM_OT_bake_ao(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.bake_ao"
    bl_label = "Generate AO"
    bl_description = "Generate the selected occlusion map at preview resolution"

    def execute(self, context):
        try:
            settings = context.scene.rpg_diffuse_maps
            _start_preview(context, settings, mesh_ao=settings.ao_mode in {"MESH", "BLEND"})
        except (ValueError, RuntimeError, OSError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class RPGDM_OT_discard(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.discard"
    bl_label = "Restore Material"
    bl_description = "End the temporary preview and restore the original material"

    @classmethod
    def poll(cls, context):
        return _preview is not None or painter_bridge.original_material_for(context) is not None

    def execute(self, context):
        _discard()
        painter_bridge.restore()
        context.scene.rpg_diffuse_maps.status = ""
        return {"FINISHED"}


class RPGDM_OT_save(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.save"
    bl_label = "Save Maps"
    bl_description = "Generate full-size data PNGs in the asset folder"

    def execute(self, context):
        settings = context.scene.rpg_diffuse_maps
        try:
            target = _target(context, settings)
            folder, prefix = _destination(context, settings, target)
            roles = ["normal", "roughness", "ao", "metallic"]
            if settings.save_height:
                roles.append("height")
            if settings.save_orm:
                roles.append("orm")
            targets = {role: folder / f"{prefix}_{role}.png" for role in roles}
            if target.source.source == "FILE" and target.source.filepath:
                diffuse_path = Path(bpy.path.abspath(target.source.filepath, library=target.source.library)).resolve()
                if any(path.resolve() == diffuse_path for path in targets.values()):
                    raise ValueError("Choose a filename prefix that does not overwrite the diffuse input.")
            if not settings.replace:
                conflict = next((name for name, path in targets.items() if path.exists()), None)
                if conflict:
                    raise FileExistsError(f"{prefix}_{conflict}.png already exists. Change the prefix or enable replacement.")
            width, height = target.size
            pixels = read_diffuse(target.source, width, height)
            baked = None
            if settings.ao_mode in {"MESH", "BLEND"}:
                baked = bake_mesh_ao(context, target.obj, target.uv_name, width, height,
                                     distance=settings.bake_distance, samples=settings.bake_samples, margin=settings.bake_margin)
            raw_roles = [role for role in roles if role != "orm"]
            mask = _read_mask(target, settings, width, height)
            maps = _compute(settings, pixels, target.size, baked, mask=mask, roles=raw_roles)
            if settings.save_orm:
                maps["orm"] = pack_orm(maps["ao"], maps["roughness"], maps["metallic"])
            paths = publish_maps(folder, prefix, {role: maps[role] for role in roles}, replace=settings.replace)
        except (ValueError, RuntimeError, OSError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}

        if settings.apply_material:
            images = {}
            material = None
            try:
                for role, path in paths.items():
                    image = bpy.data.images.load(str(path), check_existing=False)
                    images[role] = image
                    image.colorspace_settings.name = "Non-Color"
                    image.filepath_raw = bpy.path.relpath(str(path))
                material = material_copy(target.material, target.uv_name, images, preview=False)
                _discard()
                painter_bridge.restore()
                slot = target.obj.material_slots[target.slot_index]
                slot.link = "OBJECT"
                slot.material = material
                if target.material.get("rpg_diffuse_maps_generated") and not target.material.users:
                    bpy.data.materials.remove(target.material)
                    material.name = material["rpg_diffuse_maps_base_name"] + " • Diffuse Maps"
                if context.area and context.area.type == "VIEW_3D" and context.space_data.shading.type == "SOLID":
                    context.space_data.shading.type = "MATERIAL"
            except (ValueError, RuntimeError, OSError) as error:
                if material is not None and not material.users:
                    bpy.data.materials.remove(material)
                remove_images(images)
                self.report({"WARNING"}, f"PNGs saved, but material attachment failed: {error}")
        settings.status = f"Saved {len(paths)} maps · {width} × {height}"
        self.report({"INFO"}, f"Saved {len(paths)} maps to {folder}")
        return {"FINISHED"}


class RPGDM_OT_view_map(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.view_map"
    bl_label = "Open Full Map"
    bl_description = "Open the selected map at output resolution with native zoom and pan"

    @classmethod
    def poll(cls, context):
        return _preview_for(context) is not None

    def execute(self, context):
        session = _preview_for(context)
        settings = session.scene.rpg_diffuse_maps
        role = settings.map_tab.lower()
        image = None
        try:
            target = _target(context, settings)
            width, height = target.size
            if target != session.target:
                _start_preview(context, settings)
                session = _preview_for(context)
            params = _params(settings, width, width)
            keys = _map_keys(settings, params, _metallic_params(settings))
            if session.viewer_role == role and session.viewer and tuple(session.viewer.size) == target.size:
                map_viewer.show_map(context, session.viewer)
                return {"FINISHED"}
            image = bpy.data.images.new(f"Diffuse Maps • {role.title()}", width, height, alpha=False)
            image.colorspace_settings.name = "Non-Color"
            ready = (session.full_keys.get(role) == keys[role]
                     and session.source_pixels.shape[1::-1] == target.size)
            if ready:
                data = session.full_raw[role]
                if role == "roughness":
                    data = finish_roughness(settings, data)
                elif role == "ao":
                    data = _finish_ao(settings, data, _baked_for(session, settings, data))
                write_preview_pixels(image, data, thumbnail=False)
            old_image = session.viewer
            if session.viewer_worker:
                session.viewer_worker.close()
                session.viewer_worker, session.viewer_request = None, None
            map_viewer.show_map(context, image)
            if old_image:
                remove_images({"viewer": old_image})
            session.viewer, session.viewer_role = image, role
            session.failed_configuration = None
            session.viewer_key = (keys[role], _roughness_key(settings) if role == "roughness" else None) if ready else None
        except (RuntimeError, ValueError, OSError) as error:
            if image is not None:
                remove_images({"viewer": image})
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class RPGDM_PT_panel(bpy.types.Panel):
    bl_label = "Diffuse Maps"
    bl_idname = "RPGDM_PT_panel"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Diffuse Maps"

    def draw(self, context):
        layout = self.layout
        settings = context.scene.rpg_diffuse_maps
        obj = context.object
        if not obj or obj.type != "MESH" or obj.mode != "OBJECT":
            layout.label(text="Select a mesh in Object Mode.", icon="INFO")
            return

        layout.use_property_split = True
        layout.use_property_decorate = False
        active = _preview_for(context)
        try:
            target = _target(context, settings)
            layout.label(text=target.source.name, icon="IMAGE_DATA")
            layout.label(text=f"UV · {target.uv_name}")
        except (ValueError, RuntimeError) as error:
            layout.label(text=str(error), icon="INFO")

        actions = layout.row(align=True)
        actions.operator("rpg_diffuse_maps.preview", icon="SHADING_TEXTURE")
        actions.operator("rpg_diffuse_maps.save", icon="FILE_TICK")
        if _preview:
            actions.operator("rpg_diffuse_maps.discard", text="", icon="LOOP_BACK")
        if settings.status:
            layout.label(text=settings.status)
        if active:
            layout.prop(settings, "preview_mode")
            if settings.preview_mode == "MATERIAL":
                comparison = layout.row(align=True)
                for name, label in (("use_normal", "Normal"), ("use_roughness", "Rough"),
                                    ("use_metallic", "Metallic"), ("show_ao", "AO")):
                    comparison.prop(settings, name, text=label, toggle=True)
        tabs = layout.row(align=True)
        tabs.prop(settings, "map_tab", expand=True)
        self.draw_thumbnails(layout, active, settings.map_tab)
        if settings.map_tab == "NORMAL":
            self.draw_normal(layout, settings)
        elif settings.map_tab == "ROUGHNESS":
            self.draw_roughness(layout, settings)
        elif settings.map_tab == "AO":
            self.draw_occlusion(layout, settings)
        elif settings.map_tab == "METALLIC":
            self.draw_metallic(layout, settings)
        else:
            self.draw_height(layout, settings)

        header, body = layout.panel("RPGDM_source", default_closed=True)
        header.label(text="Source and Preview")
        if body:
            body.prop(settings, "source_image", text="Diffuse Override")
            body.prop_search(settings, "uv_map", obj.data, "uv_layers", text="UV Override")
            body.prop(settings, "wrap")
            body.prop(settings, "preview_size")
            if settings.preview_size == "CUSTOM":
                body.prop(settings, "preview_pixels")
            if settings.preview_mode == "MATERIAL":
                body.prop(settings, "ao_on_color")

        header, body = layout.panel("RPGDM_outputs", default_closed=True)
        header.label(text="Output Settings")
        if body:
            body.prop(settings, "resolution")
            if settings.resolution == "CUSTOM":
                body.prop(settings, "output_pixels")
            for name in ("folder", "prefix", "save_height", "save_orm"):
                body.prop(settings, name)
            body.label(text="Normal format · OpenGL +Y")
            body.prop(settings, "apply_material")
            body.prop(settings, "replace")

        studio_lighting.draw_studio(layout, context)
        painter_bridge.draw(layout, context, settings)

    @staticmethod
    def draw_thumbnails(layout, active, selected):
        if not active:
            layout.label(text="Generate maps to see the atlas previews.", icon="IMAGE_DATA")
            return
        atlas = layout.box()
        row = atlas.row(align=True)
        for key in _ROLES:
            icon = thumbnail_id(active.images[key])
            cell = row.column(align=True)
            cell.alignment = "CENTER"
            if icon:
                cell.template_icon(icon_value=icon, scale=2.58)
            cell.label(text={"normal": "Normal", "roughness": "Rough", "ao": "AO", "height": "Height", "metallic": "Metal"}[key])
        icon = thumbnail_id(active.images[selected.lower()])
        if icon:
            large = atlas.row()
            large.alignment = "CENTER"
            large.template_icon(icon_value=icon, scale=8.15)
        atlas.operator("rpg_diffuse_maps.view_map", icon="FULLSCREEN_ENTER")

    def draw_normal(self, layout, settings):
        box = layout.box()
        for name in ("normal_strength", "normal_fine", "normal_medium", "normal_broad"):
            box.prop(settings, name)
        header, body = layout.panel("RPGDM_relief_filter", default_closed=True)
        header.label(text="Relief Filters")
        if body:
            for name in ("detail_scale", "normal_pinch", "normal_smooth", "normal_sharpen", "invert_height"):
                body.prop(settings, name)

    def draw_height(self, layout, settings):
        box = layout.box()
        for name in ("height_source", "height_bias", "height_contrast", "invert_height"):
            box.prop(settings, name)
        box.prop(settings, "save_height", text="Include in Save Maps")

    def draw_roughness(self, layout, settings):
        box = layout.box()
        for name in ("roughness_source", "roughness_base", "roughness_variation", "roughness_invert"):
            box.prop(settings, name)
        header, body = layout.panel("RPGDM_roughness_levels", default_closed=False)
        header.label(text="Roughness Levels")
        if body:
            for name in ("roughness_input_min", "roughness_gamma", "roughness_input_max",
                         "roughness_output_min", "roughness_output_max", "roughness_radius", "roughness_blur"):
                body.prop(settings, name)
        header, body = layout.panel("RPGDM_roughness_curve", default_closed=True)
        header.label(text="Roughness Curve")
        if body:
            body.prop(settings, "roughness_use_curve")
            node = roughness_curve(settings)
            if settings.roughness_use_curve and node:
                body.template_curve_mapping(node, "mapping", type="NONE")

    def draw_metallic(self, layout, settings):
        box = layout.box()
        box.prop(settings, "metallic_mode")
        if settings.metallic_mode == "CONSTANT":
            box.prop(settings, "metallic")
            return
        if settings.metallic_mode == "MASK":
            box.template_ID(settings, "metallic_input", open="image.open")
        else:
            for name in ("metallic_color", "metallic_tolerance", "metallic_softness"):
                box.prop(settings, name)
        for name in ("metallic_invert", "metallic_gamma", "metallic_low", "metallic_high"):
            box.prop(settings, name)

    def draw_occlusion(self, layout, settings):
        box = layout.box()
        box.prop(settings, "ao_mode", text="Source")
        label = {"DIFFUSE": "Generate Cavity", "MESH": "Bake Mesh AO", "BLEND": "Bake and Blend AO"}[settings.ao_mode]
        box.operator("rpg_diffuse_maps.bake_ao", text=label, icon="RENDER_STILL")
        if settings.ao_mode != "MESH":
            for name in ("ao_strength", "ao_radius", "ao_depth", "ao_directional"):
                box.prop(settings, name)
            if settings.ao_directional:
                box.prop(settings, "ao_angle")
        if settings.ao_mode != "DIFFUSE":
            for name in ("mesh_ao_strength", "bake_distance", "bake_samples", "bake_margin"):
                box.prop(settings, name)
        for name in ("ao_gamma", "ao_floor", "ao_on_color"):
            box.prop(settings, name)


@persistent
def _restore_before_save_or_load(_arg):
    _discard()
    painter_bridge.restore()
    scene = bpy.context.scene
    if scene:
        scene.rpg_diffuse_maps.status = ""


_CLASSES = (RPGDM_Settings, RPGDM_OT_preview, RPGDM_OT_bake_ao, RPGDM_OT_discard, RPGDM_OT_save, RPGDM_OT_view_map, RPGDM_PT_panel)


def register():
    for cls in _CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.Scene.rpg_diffuse_maps = PointerProperty(type=RPGDM_Settings)
    bpy.app.handlers.save_pre.append(_restore_before_save_or_load)
    bpy.app.handlers.load_pre.append(_restore_before_save_or_load)
    studio_lighting.register()
    painter_bridge.register()


def unregister():
    _discard()
    map_viewer.reset()
    painter_bridge.unregister()
    studio_lighting.unregister()
    if bpy.app.timers.is_registered(_update_timer):
        bpy.app.timers.unregister(_update_timer)
    bpy.app.handlers.save_pre.remove(_restore_before_save_or_load)
    bpy.app.handlers.load_pre.remove(_restore_before_save_or_load)
    del bpy.types.Scene.rpg_diffuse_maps
    for cls in reversed(_CLASSES):
        bpy.utils.unregister_class(cls)
