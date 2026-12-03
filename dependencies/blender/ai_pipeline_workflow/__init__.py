"""A native Blender node editor for an authenticated local Codex image job."""

bl_info = {
    "name": "AI Pipeline Workflow",
    "author": "godot_rpg_game",
    "version": (0, 3, 3),
    "blender": (4, 2, 0),
    "location": "Editor Type > AI Pipeline Workflow",
    "description": "Generate and revise images with Codex in a Blender node editor",
    "category": "Node",
}

from dataclasses import dataclass, field
from hashlib import file_digest
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from textwrap import wrap
from uuid import uuid4

import bpy
import nodeitems_utils
from bpy.app.handlers import persistent
from bpy.props import BoolProperty, CollectionProperty, EnumProperty, IntProperty, PointerProperty, StringProperty

from . import image_inputs, prompt_editor
from .candidate_grid import make_grid
from .codex_client import CodexImageJob, _MAX_TOOL_INPUT_IMAGES
from .project_context import build_context


_TREE_ID = "AIPW_NodeTree"
_NODE_ID = "AIPW_GenerateImage"
_SOCKET_ID = "AIPW_ImageSocket"
_CATEGORIES = "AIPW_NODE_MENU"
_WORKFLOWS = (
    ("CUSTOM", "Custom", "Use the prompt and connected images"),
    ("EQUIPMENT", "Equipment", "Use the project's equipment concept and material guidance"),
    ("PROP", "3D Prop", "Use the project's prop concept workflow"),
    ("CREATURE", "Creature", "Use the project's creature and anatomy guidance"),
    ("ENVIRONMENT", "Environment Asset", "Use the project's environment mesh and material guidance"),
    ("SURFACE", "Tileable Texture", "Generate a flat, top-down seamless material texture"),
)
_VIEWS = (
    ("AUTO", "Recommended", "Use the project's principal view, or retain the edit target's view"),
    ("FRONT", "Front", "One straight front orthographic image"),
    ("SIDE", "Side", "One true 90-degree side orthographic image"),
    ("BACK", "Back", "One straight rear orthographic image"),
    ("TOP", "Top", "One straight overhead orthographic image through the same asset pose"),
)


@dataclass
class ActiveGeneration:
    prompt: str
    workflow: str
    count: int
    scratch: TemporaryDirectory
    edit: Path | None
    references: tuple
    instructions: str
    reference_names: tuple
    images: list = field(default_factory=list)
    job: CodexImageJob | None = None
    reference_manifest: tuple = ()
    submitted_guidance: str = field(init=False, default="")

    def start_next(self):
        instructions = self.instructions
        if self.count > 1:
            candidate = len(self.images) + 1
            variation = (
                "Explore a distinct treatment of the requested change while preserving the original design."
                if self.edit else
                "Explore a distinct plausible design within the brief and preserve its material, required camera and background."
            )
            instructions += (
                f"\n\nIndependent candidate {candidate} of {self.count} for a review set. "
                f"Return one standalone image. {variation}"
            )
        self.job = CodexImageJob(
            self.prompt, edit_image=self.edit, references=self.references, workflow_context=instructions,
        )
        self.submitted_guidance = instructions

    def close(self):
        try:
            if self.job is not None:
                self.job.close()
        finally:
            self.scratch.cleanup()


_jobs = {}
_viewer = None


def _find_graph(graph_id):
    return next(
        (tree for tree in bpy.data.node_groups
         if tree.bl_idname == _TREE_ID and str(tree.session_uid) == graph_id),
        None,
    )


def _find_node(key):
    graph = _find_graph(key[0])
    if graph is None:
        return None
    return next(
        (node for node in graph.nodes if node.bl_idname == _NODE_ID and node.node_key == key[1]),
        None,
    )


def _key(node):
    return str(node.id_data.session_uid), node.node_key


def _refresh_editors():
    for manager in bpy.data.window_managers:
        for window in manager.windows:
            for area in window.screen.areas:
                if area.type == "NODE_EDITOR" and area.ui_type == _TREE_ID:
                    area.tag_redraw()


def _store_image(node, path, prompt, workflow="CUSTOM", *, reference_names=(),
                 submitted_guidance="", reference_manifest=()):
    # The runner owns a temporary copy. Pack the full PNG before it is cleaned up.
    img = bpy.data.images.load(str(path), check_existing=False)
    try:
        img.name = f"AI Pipeline • {node.name}"
        img.colorspace_settings.name = "sRGB"
        img["ai_pipeline_prompt"] = prompt
        img["ai_pipeline_workflow"] = workflow
        img["ai_pipeline_submitted_guidance"] = submitted_guidance
        img["ai_pipeline_reference_manifest"] = json.dumps(reference_manifest, ensure_ascii=False)
        if reference_names:
            img["ai_pipeline_reference_files"] = "\n".join(reference_names)
        img.pack()
        img.filepath_raw = f"//ai-pipeline-{uuid4().hex[:12]}.png"
        try:
            with bpy.context.temp_override(id=img):
                if bpy.ops.ed.lib_id_load_custom_preview.poll():
                    bpy.ops.ed.lib_id_load_custom_preview(filepath=str(path))
        except RuntimeError:
            # Loading into the native Image Editor still works without a thumbnail.
            pass
    except Exception:
        if not img.users:
            bpy.data.images.remove(img)
        raise
    return img


def _stop(key, message=None):
    running = _jobs.pop(key, None)
    if running is not None:
        try:
            running.close()
        finally:
            for image in running.images:
                if not image.users:
                    bpy.data.images.remove(image)
    if message:
        node = _find_node(key)
        if node is not None:
            node.status = message


def _choose_candidate(node, _context):
    if node.candidates:
        index = min(node.candidate_index, len(node.candidates))
        if index != node.candidate_index:
            node.candidate_index = index
            return
        node.outputs["Image"].image = node.candidates[index - 1].image


def _publish_candidates(node, images):
    grid = make_grid(images) if len(images) > 1 else None
    node.candidates.clear()
    for image in images:
        node.candidates.add().image = image
    node.candidate_index = 1
    node.outputs["Image"].image = images[0]
    node.outputs["Grid"].image = grid


def _poll_jobs():
    for key, running in list(_jobs.items()):
        node = _find_node(key)
        if node is None:
            _stop(key)
            continue
        try:
            path = running.job.poll()
            if path is None:
                status = running.job.status
                if running.count > 1:
                    status = f"{len(running.images) + 1}/{running.count} · {status}"
                if node.status != status:
                    node.status = status
                continue
            image = _store_image(
                node, path, running.prompt, running.workflow, reference_names=running.reference_names,
                submitted_guidance=running.submitted_guidance, reference_manifest=running.reference_manifest,
            )
            running.images.append(image)
            running.job.close()
            running.job = None
            if len(running.images) < running.count:
                running.start_next()
                continue
            _publish_candidates(node, running.images)
            width, height = image.size
            ready = (
                f"{running.count} candidates ready" if running.count > 1 else f"Ready · {width} × {height}"
            )
            _stop(key, ready)
        except (OSError, RuntimeError, ValueError, ReferenceError) as error:
            _stop(key, str(error))
    _refresh_editors()
    return .15 if _jobs else None


def _project_folder():
    addons = bpy.context.preferences.addons
    addon = addons.get(__package__)
    preferences = addon.preferences if addon is not None else None
    configured = preferences.project_folder.strip() if preferences is not None else ""
    if configured:
        folder = Path(bpy.path.abspath(configured)).expanduser().resolve()
        if not folder.is_dir():
            raise ValueError("Choose an existing Project Folder in AI Pipeline Workflow preferences.")
        return folder
    if bpy.data.filepath:
        folder = Path(bpy.data.filepath).resolve().parent
        for candidate in (folder, *folder.parents):
            if (candidate / "AGENTS.md").is_file() and (candidate / "docs").is_dir():
                return candidate
    raise ValueError("Set Project Folder in AI Pipeline Workflow preferences to use a project workflow.")


def _handpicked_references(node, target):
    seen = {target.as_pointer()} if target is not None else set()
    references = []
    for image, role in image_inputs.reference_images(node):
        key = image.as_pointer()
        if key not in seen:
            references.append((image, role))
            seen.add(key)
    return references


def _snapshot_record(path, name, role, purpose="reference"):
    with path.open("rb") as stream:
        checksum = file_digest(stream, "sha256").hexdigest()
    return {"name": name, "purpose": purpose, "role": role, "sha256": checksum}


def _start(node):
    key = _key(node)
    if key in _jobs:
        raise RuntimeError("This node already has a running generation.")
    prompt = prompt_editor.prompt_value(node)
    if not prompt.strip():
        raise ValueError("Enter a prompt before generating an image.")

    target = image_inputs.edit_image(node)
    references = _handpicked_references(node, target)
    capacity = _MAX_TOOL_INPUT_IMAGES - (target is not None)
    project_references = ()
    instructions = ""
    warnings = ()
    if node.workflow != "CUSTOM":
        subject = node.subject.strip() or next(line.strip() for line in prompt.splitlines() if line.strip())
        project = build_context(
            _project_folder(), kind=node.workflow, subject=subject, brief=prompt,
            material=node.material, view=node.view, editing=target is not None,
            auto_references=node.auto_references,
        )
        instructions = project.instructions
        project_references = tuple(project.references)
        warnings = project.warnings
        if node.workflow == "EQUIPMENT" and not (target or references or project_references):
            reason = " ".join(warnings)
            raise ValueError(f"{reason} Equipment needs a matching project PNG or an explicit image reference.".strip())

    # Snapshot all visible inputs once. Each generation uses the same source
    # artwork and project guidance even if the user edits them mid-batch.
    scratch = TemporaryDirectory(prefix="rpg-aipw-inputs-")
    try:
        folder = Path(scratch.name)
        edit = image_inputs.stage_image(target, folder / "edit.png") if target is not None else None
        staged = []
        manifest = []
        seen = set()
        if edit is not None:
            record = _snapshot_record(edit, target.name, "Edit target. Apply the requested change to this image.",
                                      purpose="edit-target")
            manifest.append(record)
            seen.add(record["sha256"])
        for index, (image, role) in enumerate(references, 1):
            path = image_inputs.stage_image(image, folder / f"reference-{index}.png")
            record = _snapshot_record(path, image.name, role)
            if record["sha256"] in seen:
                continue
            if len(staged) >= capacity:
                raise ValueError("Codex ImageGen accepts five input images including the edit target. Reduce the connected references.")
            staged.append((path, role))
            manifest.append(record)
            seen.add(record["sha256"])
        project_names = []
        omitted = []
        for index, (path, role) in enumerate(project_references, 1):
            copied = folder / f"project-{index}.png"
            shutil.copyfile(path, copied)
            record = _snapshot_record(copied, path.name, role)
            if record["sha256"] in seen:
                continue
            seen.add(record["sha256"])
            if len(staged) >= capacity:
                omitted.append(path.name)
                continue
            staged.append((copied, role))
            manifest.append(record)
            project_names.append(path.name)
        if omitted:
            warnings = (*warnings, f"ImageGen's input limit left out project references ({', '.join(omitted)}).")
        names = tuple(record["name"] for record in manifest)
        running = ActiveGeneration(prompt, node.workflow, node.count, scratch, edit, tuple(staged),
                                   instructions, names, reference_manifest=tuple(manifest))
        running.start_next()
    except Exception:
        scratch.cleanup()
        raise

    node.context_status = "\n".join((*warnings, *project_names))
    _jobs[key] = running
    node.status = running.job.status
    if not bpy.app.timers.is_registered(_poll_jobs):
        bpy.app.timers.register(_poll_jobs, first_interval=.05)


def _show_image(context, image):
    global _viewer
    if bpy.app.background or context.window is None or context.window_manager is None:
        raise RuntimeError("Open the image from an interactive Blender window.")
    windows = context.window_manager.windows
    window = next((candidate for candidate in windows if candidate.as_pointer() == _viewer), None)
    if window is None or len(window.screen.areas) != 1 or window.screen.areas[0].type != "IMAGE_EDITOR":
        original = {candidate.as_pointer() for candidate in windows}
        if "FINISHED" not in bpy.ops.wm.window_new():
            raise RuntimeError("Blender could not open an Image Editor window.")
        window = next((candidate for candidate in windows if candidate.as_pointer() not in original), None)
        if window is None or len(window.screen.areas) != 1:
            raise RuntimeError("Blender could not initialize the Image Editor window.")
        area = window.screen.areas[0]
        area.type = "IMAGE_EDITOR"
        _viewer = window.as_pointer()
    else:
        area = window.screen.areas[0]

    area.spaces.active.image = image
    area.tag_redraw()
    region = next((item for item in area.regions if item.type == "WINDOW"), None)
    if region is not None:
        with context.temp_override(window=window, area=area, region=region):
            if bpy.ops.image.view_all.poll():
                bpy.ops.image.view_all(fit_view=True)


class AIPW_Preferences(bpy.types.AddonPreferences):
    bl_idname = __package__

    project_folder: StringProperty(
        name="Project Folder", subtype="DIR_PATH",
        description="Folder containing AGENTS.md and docs for the production image workflows",
    )

    def draw(self, context):
        self.layout.prop(self, "project_folder")
        self.layout.label(text="Leave empty to find the project from the current Blender file.")


class AIPW_NodeTree(bpy.types.NodeTree):
    bl_idname = _TREE_ID
    bl_label = "AI Pipeline Workflow"
    bl_icon = "NODETREE"

    @classmethod
    def poll(cls, context):
        return True


class AIPW_ImageSocket(bpy.types.NodeSocket):
    bl_idname = _SOCKET_ID
    bl_label = "Image"
    image: PointerProperty(type=bpy.types.Image)

    def draw(self, context, layout, node, text):
        layout.label(text=text)

    @classmethod
    def draw_color_simple(cls):
        return .72, .44, .16, 1.0


def _button(layout, operator, node, icon, *, text=None):
    if text is None:
        button = layout.operator(operator, icon=icon)
    else:
        button = layout.operator(operator, text=text, icon=icon)
    button.graph_uid, button.node_key = _key(node)
    return button


def _ensure_generator_inputs(node):
    if node.inputs.get("Edit Image") is None:
        node.inputs.new(_SOCKET_ID, "Edit Image")
    if node.inputs.get("References") is None:
        node.inputs.new("AIPW_ImageArraySocket", "References")
    if node.outputs.get("Grid") is None:
        node.outputs.new(_SOCKET_ID, "Grid")


class AIPW_CandidateItem(bpy.types.PropertyGroup):
    image: PointerProperty(type=bpy.types.Image)


class AIPW_GenerateImage(bpy.types.Node):
    bl_idname = _NODE_ID
    bl_label = "Generate Image"
    bl_icon = "IMAGE_DATA"
    bl_width_default = 360

    # Kept for graphs made with version 0.1.0. Edit Prompt migrates it verbatim.
    prompt: StringProperty(name="Prompt", options={"HIDDEN"})
    prompt_text: PointerProperty(name="Prompt", type=bpy.types.Text)
    edit_image: PointerProperty(name="Pinned Edit Image", type=bpy.types.Image)
    workflow: EnumProperty(name="Workflow", items=_WORKFLOWS, default="CUSTOM")
    count: IntProperty(name="Count", default=1, min=1, description="Independent variants to generate in this batch")
    candidates: CollectionProperty(type=AIPW_CandidateItem)
    candidate_index: IntProperty(name="Choose Candidate", default=1, min=1, update=_choose_candidate)
    subject: StringProperty(name="Subject", description="Asset name or short subject for project reference selection")
    material: StringProperty(name="Material", description="Primary surface material used to select project references")
    auto_references: BoolProperty(
        name="Project References", default=True,
        description="Fill unused input slots with matching project images. Project art guidance still applies when disabled",
    )
    view: EnumProperty(name="View", items=_VIEWS, default="AUTO")
    node_key: StringProperty(options={"HIDDEN"})
    status: StringProperty(options={"HIDDEN", "SKIP_SAVE"})
    context_status: StringProperty(options={"HIDDEN", "SKIP_SAVE"})

    @classmethod
    def poll(cls, node_tree):
        return node_tree.bl_idname == _TREE_ID

    def init(self, context):
        self.node_key = uuid4().hex
        self.id_data.use_fake_user = True
        self.outputs.new(_SOCKET_ID, "Image")
        _ensure_generator_inputs(self)

    def copy(self, source):
        self.node_key = uuid4().hex
        self.status = ""
        self.context_status = ""
        prompt_editor.copy_prompt(self, source)

    def draw_buttons(self, context, layout):
        running = _key(self) in _jobs
        fields = layout.column()
        fields.enabled = not running
        row = fields.row(align=True)
        row.prop(self, "workflow")
        row.prop(self, "count")
        if self.workflow != "CUSTOM":
            fields.prop(self, "subject")
            fields.prop(self, "material")
            fields.prop(self, "auto_references")
            if self.workflow != "SURFACE":
                fields.prop(self, "view")

        prompt = fields.box()
        value = prompt_editor.prompt_value(self)
        if value:
            lines = []
            for line in value.splitlines():
                lines.extend(wrap(line, width=max(16, int(self.width / 8))) or [""])
                if len(lines) > 4:
                    break
            for line in lines[:4]:
                prompt.label(text=line)
            if len(lines) > 4:
                prompt.label(text="…")
        else:
            prompt.label(text="Enter an image prompt")
        _button(prompt, "aipw.edit_prompt", self, "TEXT")

        if self.edit_image is not None:
            fields.label(text=f"Pinned edit · {self.edit_image.name}", icon="IMAGE_DATA")
            _button(fields, "aipw.clear_edit_image", self, "X")
        if running:
            _button(layout, "aipw.cancel_image", self, "CANCEL")
        else:
            _button(layout, "aipw.generate_image", self, "PLAY")
        if self.status:
            layout.label(text=self.status)
        for entry in self.context_status.splitlines():
            layout.label(text=entry, icon="INFO")
        image = self.outputs["Image"].image
        grid_output = self.outputs.get("Grid")
        grid = grid_output.image if grid_output is not None else None
        if grid is not None:
            _button(layout, "aipw.view_image", self, "IMAGE_DATA", text="View Grid").show_grid = True
            layout.prop(self, "candidate_index")
        if image is not None:
            preview = (grid or image).preview
            if preview is not None and preview.icon_id:
                thumbnails = layout.row()
                thumbnails.alignment = "CENTER"
                thumbnails.template_icon(icon_value=preview.icon_id, scale=7)
            actions = layout.row(align=True)
            _button(actions, "aipw.view_image", self, "IMAGE_DATA")
            pin = actions.row(align=True)
            pin.enabled = not running and image != self.edit_image
            _button(pin, "aipw.use_as_input", self, "LOOP_BACK")


def _operator_node(operator):
    node = _find_node((operator.graph_uid, operator.node_key))
    if node is None:
        operator.report({"ERROR"}, "The AI Pipeline node is no longer available.")
    return node


class AIPW_OT_generate_image(bpy.types.Operator):
    bl_idname = "aipw.generate_image"
    bl_label = "Generate"
    bl_description = "Generate one image through the current local Codex login"

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})

    def execute(self, context):
        node = _operator_node(self)
        if node is None:
            return {"CANCELLED"}
        try:
            _start(node)
        except (OSError, RuntimeError, ValueError) as error:
            node.status = str(error)
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class AIPW_OT_cancel_image(bpy.types.Operator):
    bl_idname = "aipw.cancel_image"
    bl_label = "Cancel"
    bl_description = "Cancel the current generation for this node"

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})

    def execute(self, context):
        _stop((self.graph_uid, self.node_key), "Cancelled")
        _refresh_editors()
        return {"FINISHED"}


class AIPW_OT_view_image(bpy.types.Operator):
    bl_idname = "aipw.view_image"
    bl_label = "View Image"
    bl_description = "Open the full-resolution image in Blender's Image Editor"

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})
    show_grid: BoolProperty(options={"HIDDEN"})

    def execute(self, context):
        node = _operator_node(self)
        if node is None:
            return {"CANCELLED"}
        image = node.outputs["Grid" if self.show_grid else "Image"].image
        if image is None:
            self.report({"ERROR"}, "Generate an image first.")
            return {"CANCELLED"}
        try:
            _show_image(context, image)
        except RuntimeError as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class AIPW_OT_edit_prompt(bpy.types.Operator):
    bl_idname = "aipw.edit_prompt"
    bl_label = "Edit Prompt"
    bl_description = "Edit the node's multiline prompt in Blender's Text Editor"

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})

    def execute(self, context):
        node = _operator_node(self)
        if node is None:
            return {"CANCELLED"}
        try:
            prompt_editor.show_prompt(context, node)
        except (RuntimeError, ValueError) as error:
            self.report({"ERROR"}, str(error))
            return {"CANCELLED"}
        return {"FINISHED"}


class AIPW_OT_use_as_input(bpy.types.Operator):
    bl_idname = "aipw.use_as_input"
    bl_label = "Use as Input"
    bl_description = "Pin the last output as the next edit target and keep the external references"
    bl_options = {"UNDO"}

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})

    def execute(self, context):
        node = _operator_node(self)
        if node is None or node.outputs["Image"].image is None or _key(node) in _jobs:
            return {"CANCELLED"}
        node.edit_image = node.outputs["Image"].image
        node.status = "Edit target pinned"
        _refresh_editors()
        return {"FINISHED"}


class AIPW_OT_clear_edit_image(bpy.types.Operator):
    bl_idname = "aipw.clear_edit_image"
    bl_label = "Clear Pinned Image"
    bl_description = "Resume the connected Edit Image, or start a fresh generation if the input is empty"
    bl_options = {"UNDO"}

    graph_uid: StringProperty(options={"HIDDEN"})
    node_key: StringProperty(options={"HIDDEN"})

    def execute(self, context):
        node = _operator_node(self)
        if node is None or _key(node) in _jobs:
            return {"CANCELLED"}
        node.edit_image = None
        node.status = ""
        _refresh_editors()
        return {"FINISHED"}


class AIPW_Category(nodeitems_utils.NodeCategory):
    @classmethod
    def poll(cls, context):
        return getattr(context.space_data, "tree_type", None) == _TREE_ID


_CLASSES = (
    AIPW_Preferences, AIPW_NodeTree, AIPW_ImageSocket, AIPW_CandidateItem, *image_inputs.CLASSES, AIPW_GenerateImage,
    AIPW_OT_generate_image, AIPW_OT_cancel_image, AIPW_OT_view_image, AIPW_OT_edit_prompt,
    AIPW_OT_use_as_input, AIPW_OT_clear_edit_image,
)


@persistent
def _before_load(_argument):
    global _viewer
    for key in list(_jobs):
        _stop(key)
    _viewer = None
    prompt_editor.close_prompt_tracking()
    if bpy.app.timers.is_registered(_poll_jobs):
        bpy.app.timers.unregister(_poll_jobs)


@persistent
def _after_load(_argument):
    for tree in bpy.data.node_groups:
        if tree.bl_idname != _TREE_ID or tree.library:
            continue
        for node in tree.nodes:
            if node.bl_idname == _NODE_ID:
                _ensure_generator_inputs(node)


def _migrate_existing_nodes():
    _after_load(None)
    return None


def register():
    for cls in _CLASSES:
        bpy.utils.register_class(cls)
    nodeitems_utils.register_node_categories(_CATEGORIES, [
        AIPW_Category("AIPW_IMAGE", "Image", items=[
            nodeitems_utils.NodeItem(_NODE_ID), nodeitems_utils.NodeItem("AIPW_ImageReferences"),
        ]),
    ])
    bpy.app.handlers.load_pre.append(_before_load)
    bpy.app.handlers.load_post.append(_after_load)
    if hasattr(bpy.data, "node_groups"):
        _after_load(None)
    else:
        bpy.app.timers.register(_migrate_existing_nodes, first_interval=0.0)


def unregister():
    if bpy.app.timers.is_registered(_migrate_existing_nodes):
        bpy.app.timers.unregister(_migrate_existing_nodes)
    _before_load(None)
    bpy.app.handlers.load_pre.remove(_before_load)
    bpy.app.handlers.load_post.remove(_after_load)
    nodeitems_utils.unregister_node_categories(_CATEGORIES)
    for cls in reversed(_CLASSES):
        bpy.utils.unregister_class(cls)
