"""Bake geometric self-occlusion without modifying the source Blender scene."""

import math

import bpy
import numpy as np


def _bake_material(material, image, distance, samples):
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    emit = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(emit.outputs["Emission"], output.inputs["Surface"])
    if distance is not None:
        ao = tree.nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = distance
        ao.samples = samples
        ao.only_local = True
        tree.links.new(ao.outputs["AO"], emit.inputs["Color"])

    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    tree.nodes.active = texture
    texture.select = True


def bake_mesh_ao(context, obj, uv_name, width, height, *, distance, samples, margin):
    """Return Cycles self-occlusion for the active material slot, in Blender pixel order."""
    if obj is None or obj.type != "MESH" or obj.mode != "OBJECT":
        raise ValueError("Select a mesh in Object Mode to bake Ambient Occlusion.")
    if width < 1 or height < 1 or margin < 0:
        raise ValueError("AO dimensions must be positive and margin must be nonnegative.")
    if not math.isfinite(distance) or distance <= 0 or samples < 1:
        raise ValueError("AO distance and samples must be positive.")

    limit = bpy.types.ShaderNodeAmbientOcclusion.bl_rna.properties["samples"].hard_max
    if samples > limit:
        raise ValueError(f"Blender's Ambient Occlusion node supports up to {limit} samples per shader evaluation.")

    graph = context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(graph)
    transform = evaluated.matrix_world.copy()
    material_index = obj.active_material_index
    mesh = None
    scene = None
    copy = None
    materials = []
    images = []
    try:
        mesh = bpy.data.meshes.new_from_object(
            evaluated, preserve_all_data_layers=True, depsgraph=graph
        )
        uv = mesh.uv_layers.get(uv_name) if uv_name else mesh.uv_layers.active
        if uv is None:
            raise ValueError("The evaluated mesh needs the selected UV map to bake AO.")
        if not len(mesh.polygons):
            raise ValueError("The evaluated mesh has no faces to bake.")
        assignments = np.empty(len(mesh.polygons), dtype=np.int32)
        mesh.polygons.foreach_get("material_index", assignments)
        other = assignments != material_index
        if other.all():
            raise ValueError("The active material slot has no faces on the evaluated mesh.")
        bake_uv_name = uv.name

        scene = bpy.data.scenes.new("Diffuse Maps Temporary AO Bake")
        try:
            scene.render.engine = "CYCLES"
        except TypeError as error:
            raise RuntimeError("The Cycles render engine is required to bake mesh AO.") from error
        scene.cycles.device = "CPU"
        scene.cycles.samples = 1
        scene.cycles.seed = 0

        target = bpy.data.images.new(
            "Diffuse Maps Temporary AO", width, height, alpha=False, float_buffer=True
        )
        images.append(target)
        target.colorspace_settings.name = "Non-Color"
        target.generated_color = (1.0, 1.0, 1.0, 1.0)
        material = bpy.data.materials.new("Diffuse Maps Temporary AO Material")
        materials.append(material)
        _bake_material(material, target, distance, samples)
        mesh.materials.clear()
        mesh.materials.append(material)

        if other.any():
            # Cycles can bake to differently sized images per material. The small
            # second target leaves other slots in ray visibility without sharing
            # atlas texels with the active slot, even if they reuse its UVs.
            scratch = bpy.data.images.new("Diffuse Maps Temporary Other Slots", 16, 16)
            images.append(scratch)
            secondary = bpy.data.materials.new("Diffuse Maps Temporary Occluder Material")
            materials.append(secondary)
            _bake_material(secondary, scratch, None, samples)
            mesh.materials.append(secondary)
            mesh.polygons.foreach_set("material_index", other.astype(np.int32))

        copy = bpy.data.objects.new("Diffuse Maps Temporary AO Object", mesh)
        copy.matrix_world = transform
        scene.collection.objects.link(copy)
        layer = scene.view_layers[0]
        layer.update()
        copy.select_set(True, view_layer=layer)
        layer.objects.active = copy
        with context.temp_override(
            scene=scene,
            view_layer=layer,
            active_object=copy,
            object=copy,
            selected_objects=[copy],
            selected_editable_objects=[copy],
        ):
            result = bpy.ops.object.bake(
                type="EMIT",
                target="IMAGE_TEXTURES",
                use_clear=False,
                use_selected_to_active=False,
                margin=margin,
                margin_type="EXTEND",
                uv_layer=bake_uv_name,
            )
        if "FINISHED" not in result:
            raise RuntimeError("Cycles could not finish the Ambient Occlusion bake.")

        pixels = np.empty(len(target.pixels), dtype=np.float32)
        target.pixels.foreach_get(pixels)
        channels = pixels.size // (height * width)
        if channels < 1:
            raise RuntimeError("Cycles returned an empty Ambient Occlusion image.")
        occlusion = pixels.reshape((height, width, channels))[:, :, 0].copy()
        return np.clip(occlusion, 0.0, 1.0, out=occlusion)
    finally:
        if copy is not None:
            bpy.data.objects.remove(copy, do_unlink=True)
        if mesh is not None:
            bpy.data.meshes.remove(mesh)
        for material in materials:
            bpy.data.materials.remove(material)
        for image in images:
            bpy.data.images.remove(image)
        if scene is not None:
            bpy.data.scenes.remove(scene)
