"""Material and image handling for the diffuse map authoring add-on."""

import bpy
import numpy as np

from .curve_controls import roughness_curve, roughness_parameters
from .map_thumbnails import update_thumbnail


_TAG = "rpg_diffuse_maps_node"
_PREVIEW = "rpg_diffuse_maps_preview_node"
_SHADER = "rpg_diffuse_maps_preview_shader"
_SURFACE = "rpg_diffuse_maps_preview_output"
_OUTPUT = {
    "normal": "Normal",
    "roughness": "Roughness",
    "ao": "Occlusion",
    "height": "Height",
    "metallic": "Metallic",
    "orm": "ORM",
}
_MATERIAL_INPUTS = {"normal": "Normal", "roughness": "Roughness", "metallic": "Metallic"}


def material_shader(material):
    if not material or not material.use_nodes or not material.node_tree:
        raise ValueError("Select a material with a Principled BSDF.")
    tree = material.node_tree
    output = next((node for node in tree.nodes if node.type == "OUTPUT_MATERIAL" and node.is_active_output), None)
    if output:
        shader = input_node(output.inputs["Surface"])
        if shader and shader.type == "BSDF_PRINCIPLED":
            return tree, output, shader
    raise ValueError("Connect a Principled BSDF directly to the material output.")


def input_socket(socket):
    seen = set()
    while socket.is_linked:
        upstream = socket.links[0].from_socket
        node = upstream.node
        if node.type != "REROUTE":
            return upstream
        if node in seen:
            break
        seen.add(node)
        socket = node.inputs[0]
    return None


def input_node(socket):
    upstream = input_socket(socket)
    return upstream.node if upstream else None


def source_texture(material, image_override):
    _, _, shader = material_shader(material)
    linked = input_node(shader.inputs["Base Color"])
    texture = linked if linked and linked.type == "TEX_IMAGE" else None
    if image_override:
        return image_override, texture if texture and texture.image == image_override else None
    if texture and texture.image:
        return texture.image, texture
    raise ValueError("Choose a diffuse image or connect its Image Texture to Base Color.")


def choose_uv(mesh, texture, override):
    if not mesh.uv_layers:
        raise ValueError("The mesh needs a UV map.")
    active_uv = next((layer.name for layer in mesh.uv_layers if layer.active_render), mesh.uv_layers[0].name)
    uv_name = None
    if texture:
        uv_name = active_uv
        if texture.projection != "FLAT":
            raise ValueError("Use the image of a flat UV atlas for tangent-space maps.")
        vector = input_socket(texture.inputs["Vector"])
        if vector:
            if vector.node.type == "UVMAP":
                uv_name = vector.node.uv_map or active_uv
            elif vector.node.type != "TEX_COORD" or vector.name != "UV":
                raise ValueError("Connect the diffuse using a UV Map node or an unmodified UV output.")
    if override and uv_name and override != uv_name:
        raise ValueError("The chosen UV map must match the diffuse Image Texture.")
    name = override or uv_name or active_uv
    if not mesh.uv_layers.get(name):
        raise ValueError(f'The mesh has no UV map named "{name}".')
    return name


def image_dimensions(image):
    if image.source not in {"FILE", "GENERATED"} or image.is_multiview:
        raise ValueError("Choose a single diffuse image. UDIM tiles and image sequences are not supported.")
    width, height = image.size
    if not width or not height:
        raise ValueError("Blender could not load the diffuse image.")
    return width, height


def output_dimensions(image, size):
    width, height = image_dimensions(image)
    if size != "SOURCE":
        factor = int(size) / max(width, height)
        width = max(1, round(width * factor))
        height = max(1, round(height * factor))
    return width, height


def limit_dimensions(width, height, limit):
    if max(width, height) <= limit:
        return width, height
    factor = limit / max(width, height)
    return max(1, round(width * factor)), max(1, round(height * factor))


def _resize_axis(values, count, axis):
    if values.shape[axis] == count:
        return values
    source = np.moveaxis(values, axis, 0)
    position = (np.arange(count, dtype=np.float32) + 0.5) * (len(source) / count) - 0.5
    position = np.clip(position, 0, len(source) - 1)
    left = position.astype(np.intp)
    right = np.minimum(left + 1, len(source) - 1)
    weight = (position - left.astype(np.float32))[:, None, None]
    samples = source[left] * (1.0 - weight) + source[right] * weight
    return np.moveaxis(samples, 0, axis)


def read_diffuse(image, width, height):
    source_width, source_height = image_dimensions(image)
    channels = len(image.pixels) // (source_width * source_height)
    if channels not in (1, 2, 3, 4):
        raise ValueError("Blender did not provide readable image pixels.")
    space = image.colorspace_settings.name
    if space not in {"sRGB", "Linear Rec.709", "Non-Color"}:
        raise ValueError("Use a diffuse in sRGB or Linear Rec.709.")
    buffer = np.empty(source_width * source_height * channels, np.float32)
    image.pixels.foreach_get(buffer)
    rgb = buffer.reshape(source_height, source_width, channels)[..., :3 if channels >= 3 else 1]
    rgb = _resize_axis(_resize_axis(rgb, width, 1), height, 0)
    if space == "Linear Rec.709":
        np.clip(rgb, 0.0, 1.0, out=rgb)
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - 0.055)
    if rgb.shape[-1] == 1:
        rgb = np.repeat(rgb, 3, axis=-1)
    return np.ascontiguousarray(rgb, dtype=np.float32)


def write_preview_pixels(image, data, *, thumbnail=True):
    height, width = data.shape[:2]
    rgba = np.ones((height, width, 4), dtype=np.float32)
    rgba[..., :3] = data if data.ndim == 3 else data[..., None]
    image.pixels.foreach_set(rgba.ravel())
    image.update()
    if thumbnail:
        update_thumbnail(image, data)


def make_preview_images(maps, *, thumbnail=True):
    images = {}
    try:
        for role, data in maps.items():
            height, width = data.shape[:2]
            image = bpy.data.images.new(
                "Diffuse Maps Preview • " + _OUTPUT[role], width, height, alpha=False,
                float_buffer=role == "roughness",
            )
            images[role] = image
            image.colorspace_settings.name = "Non-Color"
            write_preview_pixels(image, data, thumbnail=thumbnail)
    except Exception:
        remove_images(images)
        raise
    return images


def remove_images(images):
    for image in images.values():
        if not image.users:
            bpy.data.images.remove(image)


def _wire(tree, socket, source):
    direct = socket.links[0].from_socket if socket.is_linked else None
    if direct == source:
        return
    if source is None:
        tree.links.remove(socket.links[0])
    else:
        tree.links.new(source, socket)


def _set_default(socket, value):
    value = float(np.float32(value))
    if socket.default_value != value:
        socket.default_value = value


def _add_normal_map(tree, add, uv_name, encoded):
    normal = add("ShaderNodeNormalMap", "normal_map", "Tangent Normal • OpenGL +Y", (-270, -390))
    normal.uv_map = uv_name
    tree.links.new(encoded, normal.inputs["Color"])
    return normal.outputs["Normal"]


def _add_preview_roughness(tree, add, raw):
    # These are the non-spatial stages of the exported roughness response.
    # Keep the raw response and its filtering in the image so slider edits
    # need only update uniform values on the same material graph.
    levels = add("ShaderNodeMapRange", "roughness_levels", "Roughness Input Levels", (-730, -800))
    response = add("ShaderNodeMath", "roughness_response", "Roughness Invert", (-530, -800))
    gamma = add("ShaderNodeMath", "roughness_gamma", "Roughness Midtone Gamma", (-340, -800))
    adjust = add("ShaderNodeMath", "roughness_adjust", "Roughness Base + Variation", (-150, -800))
    output = add("ShaderNodeMapRange", "roughness_output", "Roughness Output Range", (50, -800))
    curve = add("ShaderNodeGroup", "roughness_curve", "Roughness Curve", (240, -800))
    clamp = add("ShaderNodeClamp", "roughness_final", "Roughness Output Clamp", (425, -800))
    levels.clamp = True
    response.operation = "MULTIPLY_ADD"
    gamma.operation = "POWER"
    adjust.operation = "MULTIPLY_ADD"
    adjust.use_clamp = True
    output.clamp = True
    tree.links.new(raw, levels.inputs["Value"])
    tree.links.new(levels.outputs["Result"], response.inputs[0])
    tree.links.new(response.outputs[0], gamma.inputs[0])
    tree.links.new(gamma.outputs[0], adjust.inputs[0])
    tree.links.new(adjust.outputs[0], output.inputs["Value"])
    tree.links.new(output.outputs["Result"], clamp.inputs["Value"])


def _preserve_inputs(tree, add, shader, output):
    sockets = dict(_MATERIAL_INPUTS, base_color="Base Color")
    for role, name in sockets.items():
        socket = shader.inputs[name]
        if socket.is_linked:
            anchor = add("NodeReroute", "original_" + role, "Original " + name, (270, 160))
            tree.links.new(socket.links[0].from_socket, anchor.inputs[0])
    surface = output.inputs["Surface"].links[0].from_socket
    anchor = add("NodeReroute", "original_surface", "Original Surface", (270, 220))
    tree.links.new(surface, anchor.inputs[0])


def material_copy(material, uv_name, images, *, preview):
    result = material.copy()
    result.use_fake_user = False
    base_name = material.get("rpg_diffuse_maps_base_name", material.name)
    result["rpg_diffuse_maps_base_name"] = base_name
    result["rpg_diffuse_maps_generated"] = not preview
    result.name = base_name + (" • Diffuse Maps Preview" if preview else " • Diffuse Maps")
    try:
        tree, output, shader = material_shader(result)
        if not preview:
            replacements = set(images)
            if "normal" in images:
                replacements.update((
                    "normal_map", "normal_separate", "normal_combine", "normal_flip", "Tangent Normal • OpenGL +Y",
                    "DirectX Normal Channels", "Normalize to OpenGL +Y", "Invert Green",
                ))
            for node in list(tree.nodes):
                if node.get(_TAG) in replacements:
                    tree.nodes.remove(node)

        def add(shader_type, key, label, offset):
            node = tree.nodes.new(shader_type)
            node[_PREVIEW if preview else _TAG] = key
            node.label = label
            node.location = (shader.location.x + offset[0], shader.location.y + offset[1])
            return node

        uv = None if preview else next((
            node for node in tree.nodes
            if node.get(_TAG) in {"uv", "Diffuse Maps UV"} and node.type == "UVMAP" and node.uv_map == uv_name
        ), None)
        if uv is None:
            uv = add("ShaderNodeUVMap", "uv", "Diffuse Maps UV", (-830, -320))
            uv.uv_map = uv_name
        for index, (role, image) in enumerate(images.items()):
            tex = add("ShaderNodeTexImage", role, _OUTPUT[role], (-570, -370 - index * 285))
            tex.image = image
            tree.links.new(uv.outputs["UV"], tex.inputs["Vector"])
            value = tex.outputs["Color"]
            if role == "normal":
                value = _add_normal_map(tree, add, uv_name, value)
            if preview and role == "roughness":
                _add_preview_roughness(tree, add, value)
            elif not preview and role in _MATERIAL_INPUTS:
                _wire(tree, shader.inputs[_MATERIAL_INPUTS[role]], value)
        if preview:
            result[_SHADER] = shader.name
            result[_SURFACE] = output.name
            _preserve_inputs(tree, add, shader, output)
            add("ShaderNodeEmission", "map_preview", "Map Preview", (0, -690))
            mix = add("ShaderNodeMixRGB", "ao_preview", "AO on Color • Preview Only", (-270, -755))
            mix.blend_type = "MULTIPLY"
            base_color = shader.inputs["Base Color"]
            if base_color.is_linked:
                tree.links.new(base_color.links[0].from_socket, mix.inputs[1])
            else:
                mix.inputs[1].default_value = base_color.default_value
            if "ao" in images:
                texture = next(node for node in tree.nodes if node.get(_PREVIEW) == "ao")
                tree.links.new(texture.outputs["Color"], mix.inputs[2])
    except Exception:
        bpy.data.materials.remove(result)
        raise
    return result


def _preview_nodes(tree):
    return {node.get(_PREVIEW): node for node in tree.nodes if node.get(_PREVIEW)}


def set_preview_image(material, role, image):
    node = next((node for node in material.node_tree.nodes if node.get(_PREVIEW) == role), None)
    if node is None or node.type != "TEX_IMAGE":
        raise ValueError(f"No {role} image node exists in the preview material.")
    if node.image != image:
        node.image = image


def _update_roughness(tree, nodes, settings):
    low, high, out_low, out_high, exponent = roughness_parameters(settings)
    levels = nodes["roughness_levels"]
    _set_default(levels.inputs["From Min"], low)
    _set_default(levels.inputs["From Max"], high)
    response = nodes["roughness_response"]
    _set_default(response.inputs[1], -1.0 if settings.roughness_invert else 1.0)
    _set_default(response.inputs[2], 1.0 if settings.roughness_invert else 0.0)
    _set_default(nodes["roughness_gamma"].inputs[1], exponent)
    adjust = nodes["roughness_adjust"]
    _set_default(adjust.inputs[1], settings.roughness_variation)
    _set_default(adjust.inputs[2], settings.roughness_base)
    output = nodes["roughness_output"]
    _set_default(output.inputs["To Min"], out_low)
    _set_default(output.inputs["To Max"], out_high)
    value = output.outputs["Result"]
    if settings.roughness_use_curve and roughness_curve(settings, create=True):
        curve = nodes["roughness_curve"]
        if curve.node_tree != settings.curve_graph:
            curve.node_tree = settings.curve_graph
        _wire(tree, curve.inputs["Value"], value)
        value = curve.outputs["Value"]
    clamp = nodes["roughness_final"]
    _wire(tree, clamp.inputs["Value"], value)
    _set_default(clamp.inputs["Min"], out_low)
    _set_default(clamp.inputs["Max"], out_high)


def _original_input(nodes, role):
    anchor = nodes.get("original_" + role)
    return anchor.inputs[0].links[0].from_socket if anchor and anchor.inputs[0].is_linked else None


def display_preview(material, settings):
    tree, output, shader = material_shader_for_preview(material)
    nodes = _preview_nodes(tree)
    sources = {}
    if "normal_map" in nodes:
        sources["normal"] = nodes["normal_map"].outputs["Normal"]
    if "roughness_final" in nodes:
        _update_roughness(tree, nodes, settings)
        sources["roughness"] = nodes["roughness_final"].outputs["Result"]
    if "metallic" in nodes:
        sources["metallic"] = nodes["metallic"].outputs["Color"]
    for role, name in _MATERIAL_INPUTS.items():
        value = sources.get(role) if getattr(settings, "use_" + role) else None
        _wire(tree, shader.inputs[name], value if value is not None else _original_input(nodes, role))

    mode = settings.preview_mode.lower()
    color = _original_input(nodes, "base_color")
    if mode == "material" and "ao" in nodes and settings.show_ao and settings.ao_on_color > 0:
        mix = nodes["ao_preview"]
        _set_default(mix.inputs[0], settings.ao_on_color)
        color = mix.outputs[0]
    _wire(tree, shader.inputs["Base Color"], color)

    surface = _original_input(nodes, "surface")
    if mode in nodes and nodes[mode].type == "TEX_IMAGE":
        emission = nodes["map_preview"]
        value = sources["roughness"] if mode == "roughness" else nodes[mode].outputs["Color"]
        _wire(tree, emission.inputs["Color"], value)
        surface = emission.outputs[0]
    _wire(tree, output.inputs["Surface"], surface)


def material_shader_for_preview(material):
    tree = material.node_tree
    shader = tree.nodes.get(material.get(_SHADER, ""))
    output = tree.nodes.get(material.get(_SURFACE, ""))
    if shader is None or output is None:
        raise RuntimeError("The preview shader is unavailable.")
    return tree, output, shader
