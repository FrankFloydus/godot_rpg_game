"""Integration fixture for the map add-on. Run with Blender 4.2 in background."""

import math
from pathlib import Path
import sys
import tempfile
from time import monotonic, sleep

import bpy
import numpy as np


root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "dependencies" / "blender"))
import rpg_diffuse_maps as addon

addon.register()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
bpy.ops.mesh.primitive_cube_add()
obj = bpy.context.object
original = bpy.data.materials.new("Smoke Material")
original.use_nodes = True
obj.data.materials.append(original)
shader = next(node for node in original.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
image = bpy.data.images.new("Smoke Diffuse", 128, 64, alpha=False)
image.colorspace_settings.name = "sRGB"
y, x = np.indices((64, 128), dtype=np.float32)
rgba = np.ones((64, 128, 4), dtype=np.float32)
rgba[..., :3] = (0.25 + 0.1 * np.sin(.23 * x) + 0.07 * np.cos(.28 * y))[..., None]
image.pixels.foreach_set(rgba.ravel())
image.update()
texture = original.node_tree.nodes.new("ShaderNodeTexImage")
texture.image = image
original.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
for socket, node_type in (
    ("Normal", "ShaderNodeBump"),
    ("Roughness", "ShaderNodeValue"),
    ("Metallic", "ShaderNodeValue"),
):
    node = original.node_tree.nodes.new(node_type)
    original.node_tree.links.new(node.outputs[0], shader.inputs[socket])
shared = obj.copy()
shared.data = obj.data
bpy.context.scene.collection.objects.link(shared)


def rgba_bytes(image):
    data = np.empty(len(image.pixels), np.float32)
    image.pixels.foreach_get(data)
    return data.reshape((image.size[1], image.size[0], -1))


def perform(operator):
    result = operator()
    assert result == {"FINISHED"}, result


def wait_preview(condition, *, dragging=False):
    deadline = monotonic() + 30
    while monotonic() < deadline:
        addon._last_edit = monotonic() if dragging else 0
        addon._update_timer()
        if condition():
            return addon._preview
        sleep(.02)
    raise AssertionError(f"Timed out waiting for map preview. {bpy.context.scene.rpg_diffuse_maps.status}")


def current_keys(settings, session):
    width = session.source_pixels.shape[1]
    params = addon._params(settings, width, session.target.size[0])
    return addon._map_keys(settings, params, addon._metallic_params(settings))


def ready_maps(settings):
    return wait_preview(lambda: addon._preview.full_keys == current_keys(settings, addon._preview))


def source_node(shader, name):
    return shader.inputs[name].links[0].from_node


def thumbnail_values(image):
    thumbnail = image.preview
    width, height = thumbnail.image_size
    return np.array(thumbnail.image_pixels_float, dtype=np.float32).reshape((height, width, 4))[..., 0]


with tempfile.TemporaryDirectory(prefix="rpg-blender-maps-test-") as directory:
    asset = Path(directory) / "smoke.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(asset))
    settings = bpy.context.scene.rpg_diffuse_maps
    settings.prefix = "smoke"
    perform(bpy.ops.rpg_diffuse_maps.preview)
    preview = obj.active_material
    assert preview != original and shared.active_material == original
    session = ready_maps(settings)
    first = session.full_raw["normal"].copy()
    settings.normal_medium = 12.0
    assert settings.normal_medium == 12.0
    stronger = ready_maps(settings).full_raw["normal"]
    assert np.abs(stronger - first).max() > .03
    assert np.abs(stronger[..., :2] - .5).mean() > 2 * np.abs(first[..., :2] - .5).mean()
    assert np.all((0 <= stronger) & (stronger <= 1))
    np.testing.assert_allclose(np.linalg.norm(stronger * 2 - 1, axis=-1), 1, atol=1e-6)
    assert obj.active_material == preview
    assert settings.preview_size == "OUTPUT"
    for role in ("normal", "roughness", "ao", "height", "metallic"):
        thumbnail = session.images[role].preview
        assert thumbnail.is_image_custom and tuple(thumbnail.image_size) == (128, 64)

    preview_shader = next(node for node in preview.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    normal_decoder = source_node(preview_shader, "Normal")
    assert normal_decoder.type == "NORMAL_MAP"
    assert source_node(normal_decoder, "Color").image == session.images["normal"]
    assert source_node(preview_shader, "Metallic").image == session.images["metallic"]
    for channel in ("Normal", "Roughness", "Metallic"):
        generated = source_node(preview_shader, channel)
        prop = "use_" + channel.lower()
        setattr(settings, prop, False)
        assert source_node(preview_shader, channel).name == source_node(shader, channel).name
        setattr(settings, prop, True)
        assert source_node(preview_shader, channel) == generated

    roughness = session.images["roughness"]
    old_upload = rgba_bytes(roughness).copy()
    raw_roughness = session.full_raw["roughness"]
    old_finished = addon.finish_roughness(settings, raw_roughness)
    settings.roughness_use_curve = True
    rough_curve = addon.roughness_curve(settings)
    rough_curve.mapping.curves[0].points.new(.55, .22)
    rough_curve.mapping.update()
    ready_maps(settings)
    curved = addon.finish_roughness(settings, raw_roughness)
    assert np.abs(old_finished - curved).max() > .1
    np.testing.assert_array_equal(old_upload, rgba_bytes(roughness))
    np.testing.assert_allclose(curved, thumbnail_values(roughness), atol=1 / 255)
    rough_clamp = source_node(preview_shader, "Roughness")
    curve_stage = source_node(rough_clamp, "Value")
    assert curve_stage.type == "GROUP" and curve_stage.node_tree == settings.curve_graph
    settings.roughness_output_max = .45
    ready_maps(settings)
    assert math.isclose(rough_clamp.inputs["Max"].default_value, .45, abs_tol=1e-6)
    assert addon.finish_roughness(settings, raw_roughness).max() <= .45
    np.testing.assert_array_equal(old_upload, rgba_bytes(roughness))
    np.testing.assert_allclose(addon.finish_roughness(settings, raw_roughness), thumbnail_values(roughness), atol=1 / 255)
    settings.preview_mode = "HEIGHT"
    settings.preview_mode = "AO"
    settings.preview_mode = "MATERIAL"
    settings.ao_on_color = .33
    settings.show_ao = True
    assert source_node(preview_shader, "Base Color").type == "MIX_RGB"
    settings.show_ao = False
    assert source_node(preview_shader, "Base Color").image == image
    settings.ao_on_color = 0
    perform(bpy.ops.rpg_diffuse_maps.discard)
    assert obj.active_material == original and shared.active_material == original
    assert obj.material_slots[0].link == "DATA"

    # During a drag, apply changed proxy pixels first. Switch to full-size pixels on settle.
    settings.resolution = "CUSTOM"
    settings.output_pixels = 768
    perform(bpy.ops.rpg_diffuse_maps.preview)
    session = ready_maps(settings)
    full_image = session.images["normal"]
    assert tuple(full_image.size) == (768, 384)
    original_strength = settings.normal_strength
    settings.normal_strength = 1.8
    keys = current_keys(settings, session)
    wait_preview(lambda: session.proxy_keys.get("normal") == keys["normal"], dragging=True)
    assert session.images["normal"] == session.proxy_images["normal"]
    assert tuple(session.images["normal"].size) == (384, 192)
    assert session.full_keys["normal"] != keys["normal"]
    settings.normal_strength = original_strength
    wait_preview(lambda: session.images["normal"] == full_image, dragging=True)
    settings.normal_strength = 1.8
    wait_preview(lambda: session.images["normal"] == session.proxy_images["normal"], dragging=True)
    assert ready_maps(settings).images["normal"] == full_image
    perform(bpy.ops.rpg_diffuse_maps.discard)
    settings.resolution = "SOURCE"

    # A normal .blend save must restore the original material before storing the scene.
    perform(bpy.ops.rpg_diffuse_maps.preview)
    bpy.ops.wm.save_as_mainfile(filepath=str(asset))
    assert obj.active_material == original and addon._preview is None

    settings.ao_mode = "MESH"
    settings.bake_samples = 4
    settings.bake_distance = 1.0
    perform(bpy.ops.rpg_diffuse_maps.bake_ao)
    assert settings.ao_mode == "MESH" and addon._preview.baked_ao.shape == (64, 128)
    assert bpy.context.scene.render.engine != "CYCLES"
    settings.save_height = True
    settings.save_orm = True
    assert not hasattr(settings, "normal_format")
    settings.roughness_output_max = 1.5
    assert settings.roughness_output_max == 1
    settings.roughness_output_max = .45
    settings.metallic = 1.5
    assert settings.metallic == 1
    mask = bpy.data.images.new("Smoke Metallic Mask", 128, 64, alpha=False, float_buffer=True)
    mask.colorspace_settings.name = "Non-Color"
    mask_pixels = np.ones_like(rgba)
    mask_pixels[..., :3] = (x > 64)[..., None]
    mask.pixels.foreach_set(mask_pixels.ravel())
    mask.update()
    settings.metallic_input = mask
    settings.metallic_mode = "MASK"
    computed_maps = ready_maps(settings).full_raw
    expected_normal = computed_maps["normal"].copy()
    expected_roughness = addon.finish_roughness(settings, computed_maps["roughness"])
    perform(bpy.ops.rpg_diffuse_maps.save)
    final = obj.active_material
    assert final != original and shared.active_material == original and addon._preview is None
    final_shader = next(node for node in final.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    assert final_shader.inputs["Roughness"].is_linked
    assert final_shader.inputs["Metallic"].is_linked
    assert source_node(final_shader, "Base Color").image == image
    outputs = {}
    files = {}
    for name in ("normal", "roughness", "ao", "metallic", "orm", "height"):
        png = asset.parent / "textures" / f"smoke_{name}.png"
        assert png.is_file()
        files[name] = png.read_bytes()
        stored = next(node.image for node in final.node_tree.nodes if node.get("rpg_diffuse_maps_node") == name)
        assert tuple(stored.size) == (128, 64)
        assert stored.filepath.startswith("//") and stored.colorspace_settings.name == "Non-Color"
        outputs[name] = rgba_bytes(stored)
    normal_process = source_node(final_shader, "Normal")
    assert normal_process.type == "NORMAL_MAP"
    assert source_node(normal_process, "Color").type == "TEX_IMAGE"
    np.testing.assert_allclose(outputs["normal"][..., :3], expected_normal, atol=.5 / 255 + 1e-6)
    np.testing.assert_allclose(outputs["roughness"][..., 0], expected_roughness, atol=.5 / 255 + 1e-6)
    assert np.array_equal(outputs["orm"][..., 0], outputs["ao"][..., 0])
    assert np.array_equal(outputs["orm"][..., 1], outputs["roughness"][..., 0])
    assert np.array_equal(outputs["orm"][..., 2], outputs["metallic"][..., 0])
    np.testing.assert_array_equal(outputs["metallic"][..., 0], mask_pixels[..., 0])
    try:
        result = bpy.ops.rpg_diffuse_maps.save()
    except RuntimeError as error:
        assert "already exists" in str(error)
    else:
        assert result == {"CANCELLED"}
    assert all((asset.parent / "textures" / f"smoke_{name}.png").read_bytes() == payload for name, payload in files.items())
    settings.replace = True
    perform(bpy.ops.rpg_diffuse_maps.save)
    assert all((asset.parent / "textures" / f"smoke_{name}.png").read_bytes() == payload for name, payload in files.items())
    bpy.ops.wm.save_as_mainfile(filepath=str(asset))
    bpy.ops.wm.open_mainfile(filepath=str(asset))
    assert bpy.context.object.active_material.node_tree.nodes["Principled BSDF"].inputs["Normal"].is_linked
    assert not any("Preview" in material.name for material in bpy.data.materials)
    assert addon.roughness_curve(bpy.context.scene.rpg_diffuse_maps) is not None
    print("RPG Diffuse Maps integration passed")
