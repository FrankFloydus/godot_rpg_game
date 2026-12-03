"""Three-point material review lighting, fitted to the active mesh."""

from math import isfinite

import bpy
from bpy.props import EnumProperty, PointerProperty
from mathutils import Matrix, Quaternion, Vector


_OWNER = "rpgdm_studio_owner"
_ROLE = "rpgdm_studio_role"
_TARGET = "rpgdm_studio_target"
_CENTER = "rpgdm_studio_center"
_SPAN = "rpgdm_studio_span"
_ORIENTATION = "rpgdm_studio_orientation"

# Position and aim are in mesh spans. Power is calibrated for a 30 cm mesh.
_LIGHTS = {
    "KEY": ("Key", (1.35, -1.62, 1.37), (0.03, -0.08, 0.24), (0.84, 1.15), 11.5),
    "FILL": ("Fill", (-1.26, -1.28, 0.46), (0.0, -0.12, -0.16), (1.40, 1.02), 3.0),
    "RIM": ("Rim", (1.29, 1.62, 0.76), (0.12, 0.22, 0.11), (0.32, 1.06), 10.5),
}
_ROLES = tuple((role, values[0], f"Adjust the {values[0].lower()} light") for role, values in _LIGHTS.items())
_LEGACY_ROLES = {
    "Key • Raking Softbox": "KEY",
    "Fill • Soft Bounce": "FILL",
    "Rim • Stripbox": "RIM",
}


def _eligible_mesh(context):
    obj = context.object
    if obj is not None and obj.type == "MESH" and obj.mode == "OBJECT" and obj.select_get():
        return obj
    return None


def _mesh_frame(context, obj):
    evaluated = obj.evaluated_get(context.evaluated_depsgraph_get())
    if not evaluated.data.vertices:
        raise ValueError(f"{obj.name} has no evaluated mesh geometry.")
    matrix = evaluated.matrix_world
    corners = [matrix @ Vector(corner) for corner in evaluated.bound_box]
    if not all(isfinite(value) for corner in corners for value in corner):
        raise ValueError(f"{obj.name} has invalid mesh bounds.")
    lower = Vector(tuple(min(corner[index] for corner in corners) for index in range(3)))
    upper = Vector(tuple(max(corner[index] for corner in corners) for index in range(3)))
    span = max(upper - lower)
    if span <= 1e-6:
        raise ValueError(f"{obj.name} has no usable mesh bounds.")
    return (lower + upper) * 0.5, span, matrix.to_quaternion()


def _studio(scene):
    return next(
        (collection for collection in scene.collection.children if collection.get(_OWNER) == scene),
        None,
    )


def _light(collection, role):
    return next((
        obj for obj in collection.objects
        if obj.get(_ROLE) == role and obj.type == "LIGHT" and obj.data.type == "AREA"
    ), None)


def _record_fit(collection, obj, center, span, orientation):
    collection[_TARGET] = obj
    collection[_CENTER] = tuple(center)
    collection[_SPAN] = span
    collection[_ORIENTATION] = tuple(orientation)


def _adopt_helmet_studio(scene, obj, frame):
    if obj.name != "Spartan Iron Helmet" or scene.name != "Boneworn helmet authoring":
        return None
    candidates = [
        collection for collection in scene.collection.children
        if collection.get("helmet_studio_light_rig") and not collection.get(_OWNER)
    ]
    if len(candidates) != 1:
        return None
    collection = candidates[0]
    roles = {light.get("studio_role"): light for light in collection.objects}
    if collection.children or len(collection.objects) != 3 or roles.keys() != _LEGACY_ROLES.keys():
        return None
    if any(light.type != "LIGHT" or light.data.type != "AREA" for light in roles.values()):
        return None
    collection[_OWNER] = scene
    for legacy_role, light in roles.items():
        light[_ROLE] = _LEGACY_ROLES[legacy_role]
    _record_fit(collection, obj, *frame)
    return collection


def _create_studio(scene):
    collection = bpy.data.collections.new("Studio Lighting")
    collection[_OWNER] = scene
    scene.collection.children.link(collection)
    return collection


def _aim_light(light, target):
    matrix = light.matrix_world.copy()
    direction = target - matrix.translation
    if direction.length_squared <= 1e-12:
        raise ValueError("Move the light away from the target before aiming it.")
    light.matrix_world = Matrix.LocRotScale(
        matrix.translation, direction.to_track_quat("-Z", "Y"), matrix.to_scale()
    )


def _create_light(collection, role, center, span, orientation):
    name, offset, aim, size, power = _LIGHTS[role]
    data = bpy.data.lights.new(f"Studio {name}", "AREA")
    data.shape = "RECTANGLE"
    data.size, data.size_y = (dimension * span for dimension in size)
    data.energy = power * (span / 0.30) ** 2

    light = bpy.data.objects.new(data.name, data)
    light[_ROLE] = role
    collection.objects.link(light)
    position = center + orientation @ (Vector(offset) * span)
    direction = center + orientation @ (Vector(aim) * span) - position
    light.matrix_world = Matrix.LocRotScale(position, direction.to_track_quat("-Z", "Y"), None)


def _refit_light(light, old_frame, new_frame):
    old_center, old_span, old_orientation = old_frame
    center, span, orientation = new_frame
    ratio = span / old_span
    delta = orientation @ old_orientation.inverted()
    matrix = light.matrix_world.copy()
    position = center + delta @ ((matrix.translation - old_center) * ratio)
    light.matrix_world = Matrix.LocRotScale(position, delta @ matrix.to_quaternion(), matrix.to_scale())
    light.data.energy *= ratio ** 2
    light.data.size *= ratio
    if light.data.shape in {"RECTANGLE", "ELLIPSE"}:
        light.data.size_y *= ratio


def _enable_preview_lights(context):
    if context.scene.world is None:
        world = bpy.data.worlds.new("Studio Neutral World")
        world.use_nodes = True
        background = world.node_tree.nodes.get("Background")
        background.inputs["Color"].default_value = (0.18, 0.18, 0.18, 1.0)
        background.inputs["Strength"].default_value = 0.35
        context.scene.world = world

    if context.area is not None and context.area.type == "VIEW_3D":
        area = context.area
    elif context.screen is not None:
        area = next((candidate for candidate in context.screen.areas if candidate.type == "VIEW_3D"), None)
    else:
        area = None
    if area is not None:
        shading = area.spaces.active.shading
        if shading.type == "RENDERED":
            shading.use_scene_lights_render = True
            shading.use_scene_world_render = True
        else:
            shading.type = "MATERIAL"
            shading.use_scene_lights = True
            shading.use_scene_world = True
        area.tag_redraw()


def fit_studio(context):
    """Fit the scene's three studio lights, retaining any artist adjustments."""
    obj = _eligible_mesh(context)
    if obj is None:
        raise ValueError("Select an active mesh in Object Mode.")
    frame = _mesh_frame(context, obj)
    scene = context.scene
    collection = _studio(scene)
    if collection is None:
        collection = _adopt_helmet_studio(scene, obj, frame)
    if collection is None:
        collection = _create_studio(scene)

    old_span = collection.get(_SPAN)
    if old_span is not None:
        old_frame = Vector(collection[_CENTER]), old_span, Quaternion(collection[_ORIENTATION])
    else:
        old_frame = None

    for role in _LIGHTS:
        light = _light(collection, role)
        if light is None:
            _create_light(collection, role, *frame)
        elif old_frame is not None:
            _refit_light(light, old_frame, frame)
    _record_fit(collection, obj, *frame)
    _enable_preview_lights(context)
    context.view_layer.update()
    return collection


class RPGDM_STUDIO_PG_settings(bpy.types.PropertyGroup):
    light_role: EnumProperty(name="Light", items=_ROLES)


class RPGDM_OT_studio_setup(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.studio_setup"
    bl_label = "Fit Studio to Mesh"
    bl_description = "Place or refit the Key, Fill and Rim lights around the active mesh"
    bl_options = {"REGISTER", "UNDO"}

    @classmethod
    def poll(cls, context):
        if _eligible_mesh(context) is None:
            cls.poll_message_set("Select an active mesh in Object Mode")
            return False
        return True

    def execute(self, context):
        try:
            fit_studio(context)
        except ValueError as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        return {"FINISHED"}


class RPGDM_OT_studio_toggle(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.studio_toggle"
    bl_label = "Toggle Studio Light"
    bl_description = "Enable or disable this studio light for viewport preview and rendering"
    bl_options = {"UNDO"}

    role: EnumProperty(name="Light", items=_ROLES)

    def execute(self, context):
        collection = _studio(context.scene)
        light = _light(collection, self.role) if collection is not None else None
        if light is None:
            return {"CANCELLED"}
        disable = not light.hide_viewport
        light.hide_viewport = disable
        light.hide_render = disable
        return {"FINISHED"}


class RPGDM_OT_studio_aim(bpy.types.Operator):
    bl_idname = "rpg_diffuse_maps.studio_aim"
    bl_label = "Aim at Target"
    bl_description = "Turn this studio light towards the center of the fitted mesh"
    bl_options = {"UNDO"}

    role: EnumProperty(name="Light", items=_ROLES)

    def execute(self, context):
        collection = _studio(context.scene)
        light = _light(collection, self.role) if collection is not None else None
        target = collection.get(_TARGET) if collection is not None else None
        if light is None or target is None or context.scene.objects.get(target.name) != target:
            self.report({"ERROR"}, "Fit the studio to a mesh before aiming the light.")
            return {"CANCELLED"}
        try:
            center, _, _ = _mesh_frame(context, target)
            _aim_light(light, center)
        except ValueError as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        return {"FINISHED"}


def draw_studio(layout, context):
    header, body = layout.panel("RPGDM_studio", default_closed=True)
    header.label(text="Studio Lighting", icon="LIGHT")
    if body is None:
        return

    scene = context.scene
    collection = _studio(scene)
    if collection is None:
        body.operator("rpg_diffuse_maps.studio_setup", text="Add Studio Lighting", icon="LIGHT_AREA")
        return

    target = collection.get(_TARGET)
    if target is not None:
        body.label(text=f"Target · {target.name}", icon="OBJECT_DATA")
    body.operator("rpg_diffuse_maps.studio_setup", icon="LIGHT_AREA")

    settings = scene.rpg_diffuse_studio
    body.prop(settings, "light_role", expand=True)
    light = _light(collection, settings.light_role)
    if light is None:
        body.label(text="Fit the studio to restore this light.", icon="INFO")
        return

    enable_icon = "CHECKBOX_DEHLT" if light.hide_viewport else "CHECKBOX_HLT"
    toggle = body.operator("rpg_diffuse_maps.studio_toggle", text="Enabled", icon=enable_icon)
    toggle.role = settings.light_role
    body.use_property_split = True
    body.use_property_decorate = False
    data = light.data
    body.prop(data, "energy", text="Power")
    body.prop(data, "color")
    body.prop(data, "size", text="Size X" if data.shape in {"RECTANGLE", "ELLIPSE"} else "Size")
    if data.shape in {"RECTANGLE", "ELLIPSE"}:
        body.prop(data, "size_y", text="Size Y")
    body.prop(data, "spread")
    body.prop(data, "diffuse_factor", text="Diffuse")
    body.prop(data, "specular_factor", text="Specular")
    body.prop(data, "use_shadow", text="Shadows")
    body.prop(light, "location", text="Position")
    rotation_property = {
        "QUATERNION": "rotation_quaternion",
        "AXIS_ANGLE": "rotation_axis_angle",
    }.get(light.rotation_mode, "rotation_euler")
    body.prop(light, rotation_property, text="Rotation")
    aim = body.operator("rpg_diffuse_maps.studio_aim", icon="TRACKING")
    aim.role = settings.light_role


_CLASSES = (
    RPGDM_STUDIO_PG_settings,
    RPGDM_OT_studio_setup,
    RPGDM_OT_studio_toggle,
    RPGDM_OT_studio_aim,
)


def register():
    for cls in _CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.Scene.rpg_diffuse_studio = PointerProperty(type=RPGDM_STUDIO_PG_settings)


def unregister():
    del bpy.types.Scene.rpg_diffuse_studio
    for cls in reversed(_CLASSES):
        bpy.utils.unregister_class(cls)
