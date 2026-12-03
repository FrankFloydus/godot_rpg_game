"""Verify the Blender side of the Painter bridge without a Painter installation."""

from pathlib import Path
import hashlib
import os
import shutil
import sys
import tempfile

import bpy
import numpy as np


root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / "dependencies" / "blender"))
import rpg_diffuse_maps as addon
from rpg_diffuse_maps import painter_bridge as bridge
from rpg_diffuse_maps import rpg_painter_protocol as protocol


addon.register()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
bpy.ops.mesh.primitive_cube_add()
obj = bpy.context.object
material = bpy.data.materials.new("Original material")
material.use_nodes = True
obj.data.materials.append(material)
tree = material.node_tree
shader = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")
diffuse = bpy.data.images.new("Original diffuse", 128, 128, alpha=True)
diffuse.use_fake_user = True
y, x = np.indices((128, 128), dtype=np.float32)
rgba = np.ones((128, 128, 4), dtype=np.float32)
rgba[..., 0] = .25 + .15 * np.sin(.23 * x)
rgba[..., 1] = .7 + .2 * np.cos(.28 * y)
rgba[..., 2] = .4
diffuse.pixels.foreach_set(rgba.ravel())
diffuse.update()
texture = tree.nodes.new("ShaderNodeTexImage")
texture.image = diffuse
tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])


def expect_ok(op):
    assert op() == {"FINISHED"}


def expect_error(op, message):
    try:
        assert op() == {"CANCELLED"}
    except RuntimeError as error:
        assert message in str(error), error


with tempfile.TemporaryDirectory(prefix="rpg-painter-bridge-test-") as directory:
    asset = Path(directory) / "asset"
    asset.mkdir()
    os.environ["RPG_PAINTER_BRIDGE_QUEUE"] = str(Path(directory) / "queue")
    blend = asset / "fixture.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    original_bytes = hashlib.sha256(blend.read_bytes()).digest()

    settings = bpy.context.scene.rpg_diffuse_maps
    settings.painter_resolution = 256
    settings.metallic = .42
    settings.prefix = "fixture"
    expect_ok(bpy.ops.rpg_diffuse_maps.preview)
    preview = obj.active_material
    expect_ok(bpy.ops.rpg_diffuse_maps.painter_send)
    assert obj.active_material == preview
    assert hashlib.sha256(blend.read_bytes()).digest() == original_bytes
    ticket, = protocol.pending_requests()
    request = protocol.read_request(ticket)
    manifest_path = Path(request["manifest"])
    manifest = protocol.read_manifest(manifest_path)
    assert manifest["job_id"] == settings.painter_job and manifest["resolution"] == 256
    protocol.write_status(ticket, "working", "Preparing fixture.")
    assert protocol.job_status(settings.painter_job)["state"] == "working"
    protocol.write_status(ticket, "ready", "Opened fixture.")
    assert not protocol.pending_requests()
    try:
        protocol.resolve_file(manifest_path, "../unrelated.png")
    except ValueError:
        pass
    else:
        raise AssertionError("Manifest path escaped the asset.")

    project = manifest_path.parent / manifest["project"]
    staging = project.parent / "returns" / protocol.new_job()
    staging.mkdir(parents=True)
    maps = {}
    for role, source in manifest["maps"].items():
        maps[role] = staging / f"painted_{role}.png"
        shutil.copyfile(protocol.resolve_file(manifest_path, source), maps[role])
    protocol.write_return(manifest_path, maps)
    expect_ok(bpy.ops.rpg_diffuse_maps.painter_preview)
    assert bridge.original_material_for(bpy.context)[0] == material
    assert addon._preview is None and obj.active_material.name.endswith("Painter Preview")
    expect_ok(bpy.ops.rpg_diffuse_maps.discard)
    assert obj.active_material == material and obj.material_slots[0].link == "DATA"

    uv = obj.data.uv_layers.active.data[0]
    old = uv.uv.copy()
    uv.uv.x += .03
    obj.data.update()
    expect_error(bpy.ops.rpg_diffuse_maps.painter_preview, "different mesh or UV revision")
    uv.uv = old
    obj.data.update()
    expect_ok(bpy.ops.rpg_diffuse_maps.painter_apply)
    painted = obj.active_material
    assert painted != material and painted[bridge._ORIGIN] == material
    assert bridge._for_painter(bpy.context, settings).size == (128, 128)
    assert hashlib.sha256(blend.read_bytes()).digest() == original_bytes
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    painted = bpy.context.object.active_material
    assert painted.name.endswith("Painter")
    marked = {node.image for node in painted.node_tree.nodes if node.type == "TEX_IMAGE" and node.image and "painted_" in node.image.name}
    assert len(marked) == 5 and all(img.filepath_raw.startswith("//") for img in marked)
    assert sum(img.colorspace_settings.name == "sRGB" for img in marked) == 1

print("Blender Painter Bridge regression passed")
