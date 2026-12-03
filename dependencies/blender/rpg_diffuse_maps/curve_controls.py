"""Native Blender curve and export finishing for the roughness map."""

import bpy
import numpy as np

from .map_math import adjust_roughness_levels, roughness_gamma_exponent


_CURVE_NAME = "Roughness Curve"
_SOCKET_NAME = "Value"
_CURVE_SUBDIVISIONS = 4096
_ROUGHNESS_ROWS = 128


def _curve_interface(tree):
    for direction in ("INPUT", "OUTPUT"):
        existing = any(
            item.item_type == "SOCKET" and item.name == _SOCKET_NAME and item.in_out == direction
            for item in tree.interface.items_tree
        )
        if not existing:
            socket = tree.interface.new_socket(name=_SOCKET_NAME, in_out=direction, socket_type="NodeSocketFloat")
            if direction == "INPUT":
                socket.min_value = 0.0
                socket.max_value = 1.0

    entry = next((node for node in tree.nodes if node.bl_idname == "NodeGroupInput"), None)
    if entry is None:
        entry = tree.nodes.new("NodeGroupInput")
        entry.location = (-245, 0)
    exit_node = next((node for node in tree.nodes if node.bl_idname == "NodeGroupOutput"), None)
    if exit_node is None:
        exit_node = tree.nodes.new("NodeGroupOutput")
        exit_node.location = (315, 0)
    return entry.outputs[_SOCKET_NAME], exit_node.inputs[_SOCKET_NAME]


def _ensure_link(tree, source, target):
    if not any(link.from_socket == source for link in target.links):
        tree.links.new(source, target)


def roughness_curve(settings, *, create=False):
    """Get the existing editable curve and connect its material group when needed."""
    tree = settings.curve_graph
    if tree is None:
        if not create:
            return None
        tree = bpy.data.node_groups.new("Diffuse Maps Curves", "ShaderNodeTree")
        settings.curve_graph = tree
    curve = tree.nodes.get(_CURVE_NAME)
    if create:
        if curve is None:
            curve = tree.nodes.new("ShaderNodeFloatCurve")
            curve.name = _CURVE_NAME
            curve.label = _CURVE_NAME
            curve.width = 245
            curve.mapping.use_clip = True
        source, target = _curve_interface(tree)
        _ensure_link(tree, source, curve.inputs["Value"])
        _ensure_link(tree, curve.outputs[0], target)
    return curve


def curve_signature(settings):
    node = roughness_curve(settings)
    if not (node and settings.roughness_use_curve):
        return None
    mapping = node.mapping
    curve = mapping.curves[0]
    return (
        mapping.extend, mapping.use_clip, mapping.clip_min_x, mapping.clip_max_x,
        mapping.clip_min_y, mapping.clip_max_y,
        tuple((point.location.x, point.location.y, point.handle_type) for point in curve.points),
    )


def apply_roughness_curve(settings, values):
    """Evaluate the same native curve used by the preview, in place."""
    node = roughness_curve(settings)
    if not (node and settings.roughness_use_curve):
        return values
    mapping = node.mapping
    curve = mapping.curves[0]
    lut = np.fromiter(
        (mapping.evaluate(curve, index / _CURVE_SUBDIVISIONS) for index in range(_CURVE_SUBDIVISIONS + 1)),
        dtype=np.float32,
        count=_CURVE_SUBDIVISIONS + 1,
    )
    for row in range(0, values.shape[0], _ROUGHNESS_ROWS):
        part = values[row:row + _ROUGHNESS_ROWS]
        location = np.clip(part, 0.0, 1.0)
        location *= _CURVE_SUBDIVISIONS
        left = np.minimum(location.astype(np.intp), _CURVE_SUBDIVISIONS - 1)
        location -= left
        low = lut[left]
        part[:] = low + (lut[left + 1] - low) * location
    np.clip(values, 0.0, 1.0, out=values)
    return values


def roughness_parameters(settings):
    """Return the scalar endpoints and exponent shared by shader and export."""
    high = min(max(settings.roughness_output_max, 0.0), 1.0)
    low = min(max(settings.roughness_output_min, 0.0), high)
    return (
        settings.roughness_input_min,
        settings.roughness_input_max,
        low,
        high,
        roughness_gamma_exponent(settings.roughness_gamma),
    )


def finish_roughness(settings, data):
    """Apply the preview's scalar material controls and leave raw data reusable."""
    values = np.array(data, dtype=np.float32, copy=True)
    if values.ndim != 2 or not all(values.shape) or not np.isfinite(values).all():
        raise ValueError("Roughness source must be a non-empty scalar image with finite values")

    input_min, input_max, low, high, exponent = roughness_parameters(settings)
    adjust_roughness_levels(
        values,
        base=settings.roughness_base,
        variation=settings.roughness_variation,
        invert=settings.roughness_invert,
        input_min=input_min,
        input_max=input_max,
        output_min=low,
        output_max=high,
        exponent=exponent,
    )
    apply_roughness_curve(settings, values)
    np.clip(values, low, high, out=values)
    return values
