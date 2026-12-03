"""Send Blender map revisions to Painter and review Painter exports in Blender."""

from dataclasses import dataclass, replace
from pathlib import Path
import tempfile
from types import SimpleNamespace

import bpy

from . import rpg_painter_protocol as protocol
from .map_io import filename_prefix, output_folder, publish_maps
from .material_nodes import (
    choose_uv, display_preview, material_copy, material_shader, output_dimensions, remove_images,
    source_texture,
)
from .painter_inputs import MATERIAL_NAME, export_mesh, mesh_signature, write_base_color


_BASE_OPTIONS = {
    "roughness_base": 0.0, "roughness_variation": 1.0, "roughness_invert": False,
    "roughness_input_min": 0.0, "roughness_input_max": 1.0, "roughness_gamma": 1.0,
    "roughness_output_min": 0.0, "roughness_output_max": 1.0,
    "roughness_use_curve": False, "curve_graph": None,
}
_ORIGIN = "rpg_painter_original_material"


@dataclass
class PainterPreview:
    target: object
    material: bpy.types.Material
    images: dict
    revision: str


_review = None


def original_material_for(context):
    """Expose the editable source while our temporary material occupies its slot."""
    review = _review
    obj = context.object
    if review and obj == review.target.obj and obj.active_material_index == review.target.slot_index:
        if obj.active_material == review.material:
            return review.target.material, review.target.link
    return None


def restore():
    global _review
    review, _review = _review, None
    if review is None:
        return
    target = review.target
    try:
        slot = target.obj.material_slots[target.slot_index]
        if slot.material == review.material:
            slot.link = target.link
            slot.material = target.material
    except (IndexError, ReferenceError):
        pass
    if not review.material.users:
        bpy.data.materials.remove(review.material)
    remove_images(review.images)


def _for_painter(context, settings):
    from . import _target

    target = _target(context, settings)
    source_material = target.material.get(_ORIGIN)
    if source_material is not None:
        source, node = source_texture(source_material, settings.source_image)
        resolution = str(settings.output_pixels) if settings.resolution == "CUSTOM" else settings.resolution
        target = replace(target, material=source_material, source=source,
                         uv_name=choose_uv(target.obj.data, node, settings.uv_map),
                         size=output_dimensions(source, resolution))
    return target


def _project_path(target, settings):
    filepath = bpy.data.filepath
    prefix = filename_prefix(
        target.source.filepath, filepath, target.material.name,
        multiple_materials=len(target.obj.material_slots) > 1, override=settings.prefix,
    )
    folder = output_folder(filepath, f"painter/{prefix}")
    return folder / f"{prefix}.spp"


def _painter_resolution(target, settings):
    if settings.painter_resolution:
        side = settings.painter_resolution
    elif target.size[0] == target.size[1]:
        side = target.size[0]
    else:
        raise ValueError("Choose a square Painter Resolution for this rectangular input.")
    if side & (side - 1):
        raise ValueError("Painter Resolution must be a power of two, such as 2048.")
    return side


def _export_inputs(context, settings):
    from . import _compute, _read_mask, read_diffuse
    from .mesh_ao import bake_mesh_ao

    target = _for_painter(context, settings)
    project = _project_path(target, settings)
    side = _painter_resolution(target, settings)
    root = project.parent
    inputs = protocol.resolve_file(project, "inputs")
    inputs.mkdir(parents=True, exist_ok=True)
    job = protocol.new_job()
    manifest = root / f"request-{job}.json"
    archived = inputs / job
    # Stage in the same folder so the final rename is atomic. Painter receives
    # the mailbox ticket only once all input files and the manifest exist.
    with tempfile.TemporaryDirectory(prefix=".prepare-", dir=inputs) as staging:
        scratch = Path(staging) / job
        scratch.mkdir()
        mesh = scratch / "mesh.fbx"
        signature = export_mesh(context, target, mesh)
        width = height = side
        diffuse = scratch / "base_color.png"
        write_base_color(target.source, diffuse, width, height)
        pixels = read_diffuse(target.source, width, height)
        baked = None
        if settings.ao_mode in {"MESH", "BLEND"}:
            margin = round(settings.bake_margin * side / target.size[0])
            baked = bake_mesh_ao(context, target.obj, target.uv_name, width, height,
                                distance=settings.bake_distance, samples=settings.bake_samples, margin=margin)
        mask = _read_mask(target, settings, width, height)
        roles = tuple(role for role in protocol.ROLES if role != "base_color")
        maps = _compute(settings, pixels, (width, height), baked, mask=mask, roles=roles)
        published = publish_maps(scratch, "base", maps)
        published["base_color"] = diffuse
        scratch.rename(archived)
    protocol.write_manifest(manifest, {
        "job_id": job, "resolution": side, "mesh_signature": signature,
        "mesh": f"inputs/{job}/{mesh.name}", "project": project.name, "material": MATERIAL_NAME,
        "maps": {role: f"inputs/{job}/{path.name}" for role, path in published.items()},
    })
    protocol.request_ticket(manifest)
    settings.painter_job = job
    return project


def _attach_base_color(material, uv_name, image):
    tree, _, shader = material_shader(material)
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    node.label = "Painter Base Color"
    node.location = (shader.location.x - 330, shader.location.y + 340)
    uv = tree.nodes.new("ShaderNodeUVMap")
    uv.uv_map = uv_name
    uv.location = (node.location.x - 200, node.location.y)
    tree.links.new(uv.outputs["UV"], node.inputs["Vector"])
    tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])


def _review_settings(settings):
    return SimpleNamespace(
        **_BASE_OPTIONS, preview_mode="MATERIAL", use_normal=settings.use_normal,
        use_roughness=settings.use_roughness, use_metallic=settings.use_metallic,
        show_ao=settings.show_ao, ao_on_color=settings.ao_on_color,
    )


def refresh_display(settings, context):
    if original_material_for(context):
        display_preview(_review.material, _review_settings(settings))


def _received_map_images(paths):
    images = {}
    try:
        for role, path in paths.items():
            img = bpy.data.images.load(str(path), check_existing=False)
            images[role] = img
            img.colorspace_settings.name = "sRGB" if role == "base_color" else "Non-Color"
            img.filepath_raw = bpy.path.relpath(str(path))
        sizes = {tuple(image.size) for image in images.values()}
        if len(sizes) != 1 or 0 in next(iter(sizes)):
            raise ValueError("Painter's returned maps must be readable and share one resolution.")
    except Exception:
        remove_images(images)
        raise
    return images


def _load_return(context, settings, *, apply):
    global _review
    from . import _discard, _target

    target = _target(context, settings)
    source = _for_painter(context, settings)
    project = _project_path(source, settings)
    try:
        result = protocol.read_return(project)
    except FileNotFoundError as error:
        raise ValueError("Choose Send Maps to Blender in the linked Painter project first.") from error
    if result["mesh_signature"] != mesh_signature(context, target):
        raise ValueError("The Painter export belongs to a different mesh or UV revision.")

    images = _received_map_images(result["maps"])
    staging, material = None, None
    try:
        staging = source.material.copy()
        _attach_base_color(staging, target.uv_name, images["base_color"])
        data = {role: image for role, image in images.items() if role != "base_color"}
        material = material_copy(staging, target.uv_name, data, preview=not apply)
        name = source.material.get("rpg_diffuse_maps_base_name", source.material.name)
        material.name = name + (" • Painter" if apply else " • Painter Preview")
        material["rpg_painter_revision"] = result["revision"]
        if apply:
            material[_ORIGIN] = source.material
        else:
            display_preview(material, _review_settings(settings))
        _discard()
        restore()
        slot = target.obj.material_slots[target.slot_index]
        slot.link = "OBJECT"
        slot.material = material
        if not apply:
            _review = PainterPreview(target, material, images, result["revision"])
        if context.area and context.area.type == "VIEW_3D":
            shading = context.space_data.shading
            if shading.type not in {"MATERIAL", "RENDERED"}:
                shading.type = "MATERIAL"
            context.area.tag_redraw()
    except Exception:
        if material is not None and not material.users:
            bpy.data.materials.remove(material)
        remove_images(images)
        raise
    finally:
        if staging is not None and not staging.users:
            bpy.data.materials.remove(staging)
        remove_images(images)
    return result["revision"]


class RPGDM_OT_painter_send(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.painter_send"
    bl_label = "Send to Substance Painter"
    bl_description = "Queue the active UV atlas, its mesh and its PBR maps for the Painter plug-in"

    def execute(self, context):
        settings = context.scene.rpg_diffuse_maps
        try:
            project = _export_inputs(context, settings)
        except (RuntimeError, ValueError, OSError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        self.report({"INFO"}, f"Queued {project.name} for Substance Painter.")
        return {"FINISHED"}


def _load_operator(operator, context, *, apply):
    try:
        revision = _load_return(context, context.scene.rpg_diffuse_maps, apply=apply)
    except (RuntimeError, ValueError, OSError) as error:
        operator.report({"ERROR"}, str(error))
        return {"CANCELLED"}
    info = "Applied. Save the Blender file to keep this material." if apply else "Loaded Painter maps as a temporary preview."
    operator.report({"INFO"}, f"{info} Revision {revision[:8]}.")
    return {"FINISHED"}


class RPGDM_OT_painter_preview(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.painter_preview"
    bl_label = "Load Painter Preview"
    bl_description = "Review the latest Painter export on the current mesh"

    def execute(self, context):
        return _load_operator(self, context, apply=False)


class RPGDM_OT_painter_apply(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.painter_apply"
    bl_label = "Apply Painter Maps"
    bl_description = "Assign the latest Painter maps to an object-local material"

    def execute(self, context):
        return _load_operator(self, context, apply=True)


class RPGDM_OT_painter_status(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.painter_status"
    bl_label = "Refresh Painter Status"

    def execute(self, context):
        settings = context.scene.rpg_diffuse_maps
        try:
            status = protocol.job_status(settings.painter_job)
        except (RuntimeError, OSError, ValueError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        self.report({"ERROR"} if status["state"] == "error" else {"INFO"}, status["message"])
        if context.area:
            context.area.tag_redraw()
        return {"FINISHED"}


def draw(layout, context, settings):
    header, body = layout.panel("RPGDM_painter_bridge", default_closed=True)
    header.label(text="Painter Bridge")
    if body is None:
        return
    body.prop(settings, "painter_resolution")
    body.operator(RPGDM_OT_painter_send.bl_idname, icon="EXPORT")
    if settings.painter_job:
        try:
            status = protocol.job_status(settings.painter_job)
            body.label(text=status["message"], icon="ERROR" if status["state"] == "error" else "INFO")
        except (OSError, ValueError):
            body.label(text="Painter status is unavailable.", icon="INFO")
        body.operator(RPGDM_OT_painter_status.bl_idname, icon="FILE_REFRESH")
    body.operator(RPGDM_OT_painter_preview.bl_idname, icon="MATERIAL")
    body.operator(RPGDM_OT_painter_apply.bl_idname, icon="CHECKMARK")
    if original_material_for(context):
        toggles = body.row(align=True)
        for option, name in (("use_normal", "Normal"), ("use_roughness", "Rough"),
                             ("use_metallic", "Metallic"), ("show_ao", "AO")):
            toggles.prop(settings, option, text=name, toggle=True)
        if settings.show_ao:
            body.prop(settings, "ao_on_color")
        body.operator("rpg_diffuse_maps.discard", icon="LOOP_BACK")


_CLASSES = (RPGDM_OT_painter_send, RPGDM_OT_painter_preview, RPGDM_OT_painter_apply, RPGDM_OT_painter_status)


def register():
    for cls in _CLASSES:
        bpy.utils.register_class(cls)


def unregister():
    restore()
    for cls in reversed(_CLASSES):
        bpy.utils.unregister_class(cls)
