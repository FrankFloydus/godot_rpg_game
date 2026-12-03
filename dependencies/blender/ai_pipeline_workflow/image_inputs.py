"""Ordered graph references and non-destructive Blender image staging."""

from pathlib import Path
import shutil
from uuid import uuid4

import bpy
from bpy.props import CollectionProperty, EnumProperty, IntProperty, PointerProperty, StringProperty


_TREE_ID = "AIPW_NodeTree"
_ARRAY_SOCKET_ID = "AIPW_ImageArraySocket"
_REFERENCES_NODE_ID = "AIPW_ImageReferences"
_PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def _linked_output(node, name):
    socket = node.inputs.get(name)
    seen = set()
    while socket is not None and socket.as_pointer() not in seen:
        seen.add(socket.as_pointer())
        link = next((item for item in socket.links if item.is_valid and not item.is_muted), None)
        if link is None:
            return None
        if link.from_node.bl_idname != "NodeReroute":
            return link.from_socket
        socket = link.from_node.inputs[0]
    return None


def edit_image(node):
    """Use the explicitly pinned revision, then the connected image if available."""
    if node.edit_image is not None:
        return node.edit_image
    output = _linked_output(node, "Edit Image")
    return getattr(output, "image", None)


def reference_images(node):
    """Resolve assigned reference images in graph order, including through reroutes."""
    output = _linked_output(node, "References")
    if output is None or output.node.bl_idname != _REFERENCES_NODE_ID:
        return ()
    return tuple(
        (item.image, item.role.strip() or f"Visual reference ({item.image.name})")
        for item in output.node.items
        if item.image is not None
    )


def _copy_png(image, destination):
    if image.is_dirty or image.source != "FILE":
        return False
    if image.packed_file is not None:
        payload = image.packed_file.data
        if payload.startswith(_PNG_SIGNATURE):
            with destination.open("xb") as stream:
                stream.write(payload)
            return True
        return False
    if not image.filepath:
        return False
    source = Path(bpy.path.abspath(image.filepath, library=image.library))
    if not source.is_file():
        return False
    with source.open("rb") as stream:
        if stream.read(len(_PNG_SIGNATURE)) != _PNG_SIGNATURE:
            return False
        stream.seek(0)
        with destination.open("xb") as target:
            shutil.copyfileobj(stream, target)
    return True


def stage_image(image, destination_path):
    """Snapshot a Blender image as PNG without changing it or its original file."""
    destination = Path(destination_path)
    if image.source not in {"FILE", "GENERATED"} or image.is_multiview:
        raise ValueError(f"Choose a single still image for ImageGen instead of {image.name}.")
    if _copy_png(image, destination):
        return destination
    if not all(image.size) or not len(image.pixels):
        raise ValueError(f"Blender could not read the image {image.name}.")
    if destination.exists():
        raise FileExistsError(destination)

    # Native save_render writes a copy. Use an isolated standard display transform
    # so the user's active scene exposure and creative look do not alter the input.
    scene = bpy.data.scenes.new("AI Pipeline Image Snapshot")
    try:
        scene.display_settings.display_device = "sRGB"
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "None"
        scene.render.image_settings.file_format = "PNG"
        has_alpha = image.channels in {2, 4} and image.alpha_mode != "NONE"
        scene.render.image_settings.color_mode = "RGBA" if has_alpha else "RGB"
        scene.render.image_settings.color_depth = "16" if image.is_float else "8"
        image.save_render(filepath=str(destination), scene=scene)
    finally:
        bpy.data.scenes.remove(scene)
    return destination


class AIPW_ImageReferenceItem(bpy.types.PropertyGroup):
    image: PointerProperty(type=bpy.types.Image)
    role: StringProperty(name="Role", description="Describe what this reference governs, such as material or fit")


class AIPW_ImageArraySocket(bpy.types.NodeSocket):
    bl_idname = _ARRAY_SOCKET_ID
    bl_label = "Image References"

    def draw(self, context, layout, node, text):
        layout.label(text=text)

    @classmethod
    def draw_color_simple(cls):
        return .43, .64, .31, 1.0


class AIPW_OT_reference_slots(bpy.types.Operator):
    bl_idname = "aipw.reference_slots"
    bl_label = "Change Image References"
    bl_options = {"INTERNAL", "UNDO"}

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})
    index: IntProperty(default=-1, options={"HIDDEN"})
    action: EnumProperty(items=[("ADD", "Add", ""), ("REMOVE", "Remove", ""),
                                ("UP", "Move Up", ""), ("DOWN", "Move Down", "")])

    def execute(self, context):
        graph = next((tree for tree in bpy.data.node_groups
                      if tree.bl_idname == _TREE_ID and str(tree.session_uid) == self.graph_uid), None)
        node = next((item for item in graph.nodes
                     if item.bl_idname == _REFERENCES_NODE_ID and item.node_key == self.node_key), None) if graph else None
        if node is None:
            self.report({"ERROR"}, "The Image References node is no longer available.")
            return {"CANCELLED"}
        if self.action == "ADD":
            node.items.add()
        elif not 0 <= self.index < len(node.items):
            return {"CANCELLED"}
        elif self.action == "REMOVE":
            node.items.remove(self.index)
        else:
            offset = -1 if self.action == "UP" else 1
            destination = self.index + offset
            if not 0 <= destination < len(node.items):
                return {"CANCELLED"}
            node.items.move(self.index, destination)
        return {"FINISHED"}


class AIPW_ImageReferences(bpy.types.Node):
    bl_idname = _REFERENCES_NODE_ID
    bl_label = "Image References"
    bl_icon = "IMAGE_DATA"
    bl_width_default = 330

    node_key: StringProperty(options={"HIDDEN"})
    items: CollectionProperty(type=AIPW_ImageReferenceItem)

    @classmethod
    def poll(cls, node_tree):
        return node_tree.bl_idname == _TREE_ID

    def init(self, context):
        self.node_key = uuid4().hex
        self.id_data.use_fake_user = True
        self.outputs.new(_ARRAY_SOCKET_ID, "References")
        self.items.add()

    def copy(self, source):
        self.node_key = uuid4().hex

    def _slot_button(self, layout, action, icon, *, index=-1, text=""):
        button = layout.operator(AIPW_OT_reference_slots.bl_idname, text=text, icon=icon)
        button.graph_uid = str(self.id_data.session_uid)
        button.node_key = self.node_key
        button.action = action
        button.index = index

    def draw_buttons(self, context, layout):
        for index, item in enumerate(self.items):
            card = layout.box()
            row = card.row(align=True)
            row.template_ID(item, "image", open="image.open")
            self._slot_button(row, "REMOVE", "X", index=index)
            row = card.row(align=True)
            row.prop(item, "role", text="Role", placeholder="Material, fit, style…")
            if len(self.items) > 1:
                up = row.row(align=True)
                up.enabled = index > 0
                self._slot_button(up, "UP", "TRIA_UP", index=index)
                down = row.row(align=True)
                down.enabled = index + 1 < len(self.items)
                self._slot_button(down, "DOWN", "TRIA_DOWN", index=index)
        self._slot_button(layout, "ADD", "ADD", text="Add Reference")


CLASSES = (AIPW_ImageReferenceItem, AIPW_ImageArraySocket, AIPW_OT_reference_slots, AIPW_ImageReferences)
