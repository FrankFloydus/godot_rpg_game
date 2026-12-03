"""Bake Cinderhold's fuel bed fire with Blender 4.2 Mantaflow.

Run blender -b --factory-startup -t 12 --python-exit-code 1 --python bake_torch_volume.py -- OUTPUT
The PNG holds linear reaction, heat, and soot fields, with Godot +Y rising
down the source image. Both the transient fluid cache and the scene are disposable.
"""

import argparse
import math
from pathlib import Path
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np


VOXELS = (72, 112, 72)  # Runtime X, Y, Z. The source grid is indexed Z, Y, X.
RUNTIME_SIZE = (0.40, 0.68, 0.40)  # Godot X, Y, Z.
DOMAIN_SIZE = (0.438, 0.438, 0.716)  # Blender X, Y, Z. Z is up.
FLOOR = -0.035
FPS = 24
FRAME_COLUMNS, FRAME_ROWS = 12, 8
SLICE_COLUMNS, SLICE_ROWS = 9, 8
FRAME_COUNT = FRAME_COLUMNS * FRAME_ROWS
STARTUP_FRAMES = 26
SEARCH_FRAMES = 8
OVERLAP = 7


def create_domain(cache_directory):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, FLOOR + DOMAIN_SIZE[2] * 0.5))
    domain = bpy.context.object
    domain.name = "Torch gas domain"
    domain.dimensions = DOMAIN_SIZE
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = domain.modifiers.new("Mantaflow gas", "FLUID")
    modifier.fluid_type = "DOMAIN"
    settings = modifier.domain_settings
    settings.domain_type = "GAS"
    settings.resolution_max = 132
    settings.use_adaptive_domain = False
    settings.cache_type = "REPLAY"
    settings.cache_directory = str(cache_directory)
    settings.cache_frame_end = STARTUP_FRAMES + FRAME_COUNT + SEARCH_FRAMES + OVERLAP
    settings.cache_data_format = "UNI"
    settings.use_collision_border_bottom = True
    settings.use_collision_border_top = False
    settings.use_collision_border_front = False
    settings.use_collision_border_back = False
    settings.use_collision_border_left = False
    settings.use_collision_border_right = False
    settings.burning_rate = 1.72
    settings.flame_ignition = 1.08
    settings.flame_max_temp = 1.94
    settings.flame_vorticity = 1.02
    settings.vorticity = 0.34
    settings.flame_smoke = 0.07
    settings.use_dissolve_smoke = True
    settings.dissolve_speed = 24
    return domain


def add_fuel():
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1, location=(0, 0, 0.024))
    source = bpy.context.object
    source.name = "Volatile fuel on coal"
    source.dimensions = (0.136, 0.120, 0.069)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = source.modifiers.new("Fire inflow", "FLUID")
    modifier.fluid_type = "FLOW"
    flow = modifier.flow_settings
    flow.flow_type = "BOTH"
    flow.flow_behavior = "INFLOW"
    flow.surface_distance = 0.55
    flow.density = 0.05
    flow.use_initial_velocity = True
    for frame in range(1, STARTUP_FRAMES + FRAME_COUNT + SEARCH_FRAMES + OVERLAP + 3, 2):
        time = frame / FPS
        swell = smoothstep(0.10, 0.92, 0.50 + 0.31 * math.sin(time * 5.4)
                           + 0.19 * math.cos(time * 9.7 - 1.4))
        flutter = math.sin(time * 18.1 + 0.9) * math.cos(time * 4.1 - 0.8)
        flow.fuel_amount = 0.99 + 0.41 * swell + 0.08 * flutter
        flow.temperature = 1.10 + 0.61 * swell + 0.08 * flutter
        flow.velocity_coord = (
            0.23 * math.sin(time * 6.7 + 0.4) + 0.10 * math.sin(time * 13.5),
            0.17 * math.cos(time * 5.3 + 0.8) + 0.10 * math.sin(time * 15.1 + 0.7),
            0.52 + 0.42 * swell + 0.09 * flutter,
        )
        flow.keyframe_insert("fuel_amount", frame=frame)
        flow.keyframe_insert("temperature", frame=frame)
        flow.keyframe_insert("velocity_coord", frame=frame)


def sample_grid(grid, dimensions):
    """Convert cell-centered Z-up Blender float data to runtime Z, Y, X."""
    bx, by, bz = dimensions
    field = np.asarray(grid[:], dtype=np.float32)
    field = field.reshape(bz, by, bx).transpose(1, 0, 2)
    layout = (
        (VOXELS[2], RUNTIME_SIZE[2], DOMAIN_SIZE[1]),
        (VOXELS[1], RUNTIME_SIZE[1], DOMAIN_SIZE[2]),
        (VOXELS[0], RUNTIME_SIZE[0], DOMAIN_SIZE[0]),
    )
    for axis, (target, runtime_extent, domain_extent) in enumerate(layout):
        limit = field.shape[axis]
        # Crop the open margin. The vertical axes share the fuel-floor datum,
        # and both horizontal axes share their central point.
        origin = 0.0 if axis == 1 else 0.5
        center = (np.arange(target) + 0.5) / target - origin
        domain_coordinate = center * runtime_extent / domain_extent + origin
        position = np.clip(domain_coordinate * limit - 0.5, 0, limit - 1)
        lower = position.astype(np.intp)
        upper = np.minimum(lower + 1, limit - 1)
        weight_shape = [1, 1, 1]
        weight_shape[axis] = target
        fraction = (position - lower).astype(np.float32).reshape(weight_shape)
        field = np.take(field, lower, axis=axis) * (1 - fraction) + np.take(field, upper, axis=axis) * fraction
    return field


def simulate(cache_directory):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_end = STARTUP_FRAMES + FRAME_COUNT + SEARCH_FRAMES + OVERLAP
    domain = create_domain(cache_directory)
    add_fuel()
    frames = []
    for frame in range(1, scene.frame_end + 1):
        scene.frame_set(frame)
        if frame <= STARTUP_FRAMES:
            continue
        depsgraph = bpy.context.evaluated_depsgraph_get()
        settings = domain.evaluated_get(depsgraph).modifiers[0].domain_settings
        dimensions = tuple(settings.domain_resolution)
        if not len(settings.flame_grid) or not all(dimensions):
            raise RuntimeError(f"No fire grid at frame {frame}. Check Blender's gas replay cache.")
        values = [
            sample_grid(settings.flame_grid, dimensions),
            sample_grid(settings.heat_grid, dimensions),
            sample_grid(settings.density_grid, dimensions),
        ]
        frames.append(np.stack(values, axis=-1))
        if frame == STARTUP_FRAMES + 1 or frame % 12 == 0:
            maxima = np.round(frames[-1].max(axis=(0, 1, 2)), 3)
            print(f"Baked {frame}/{scene.frame_end} at {dimensions}: max reaction, heat, soot {maxima}", flush=True)
    return np.stack(frames)


def smoothstep(low, high, value):
    unit = np.clip((value - low) / (high - low), 0, 1)
    return unit * unit * (3 - 2 * unit)


def make_loop(frames):
    # Choose the least visible seam from consecutive windows, then blend only
    # the seam. The rest preserves the simulation's uninterrupted travel.
    proxy = frames[:, ::2, ::2, ::2, 0]
    start = min(
        range(SEARCH_FRAMES),
        key=lambda index: np.mean(np.abs(
            proxy[index:index + OVERLAP]
            - proxy[index + FRAME_COUNT:index + FRAME_COUNT + OVERLAP]
        )),
    )
    run = frames[start + OVERLAP:start + OVERLAP + FRAME_COUNT].copy()
    for index in range(OVERLAP):
        weight = smoothstep(0, OVERLAP + 1, index + 1)
        run[-OVERLAP + index] = run[-OVERLAP + index] * (1 - weight) + frames[start + index] * weight
    return run


def encode_fields(frames):
    width, height, depth = VOXELS
    horizontals = np.linspace(-1, 1, width, dtype=np.float32)
    vertical = np.linspace(0, 1, height, dtype=np.float32)
    wall = 1 - smoothstep(0.89, 1.0, np.abs(horizontals))
    base = smoothstep(0, 0.070, vertical)
    ceiling = 1 - smoothstep(0.90, 1.0, vertical)
    window = wall.reshape(depth, 1, 1) * (base * ceiling).reshape(1, height, 1) * wall.reshape(1, 1, width)

    reaction = frames[..., 0]
    heat = frames[..., 1]
    soot = frames[..., 2]
    density = smoothstep(0.090, 1.07, reaction) * window
    temperature = np.clip((heat - 0.05) * 0.70, 0, 1)
    temperature *= 1 - smoothstep(0.35, 0.97, vertical).reshape(1, height, 1) * 0.30
    temperature *= smoothstep(0.04, 0.19, reaction)
    smoke = np.clip(soot * 0.38, 0, 1) * window
    return np.rint(np.stack((density, temperature, smoke), axis=-1) * 255).astype(np.uint8)


def save_atlas(frames, output):
    width, height, depth = VOXELS
    tile_width, tile_height = width + 2, height + 2
    slice_width, slice_height = tile_width * FRAME_COLUMNS, tile_height * FRAME_ROWS
    atlas = np.zeros((slice_height * SLICE_ROWS, slice_width * SLICE_COLUMNS, 3), dtype=np.uint8)
    for frame, fields in enumerate(frames):
        tile_x = frame % FRAME_COLUMNS * tile_width + 1
        tile_y = frame // FRAME_COLUMNS * tile_height + 1
        for z in range(depth):
            x = z % SLICE_COLUMNS * slice_width + tile_x
            y = z // SLICE_COLUMNS * slice_height + tile_y
            atlas[y:y + height, x:x + width] = fields[z]

    # RGB PNG without an sRGB or gamma tag. Mantaflow values are linear data.
    def chunk(header, data):
        return struct.pack(">I", len(data)) + header + data + struct.pack(">I", zlib.crc32(header + data))

    height, width, _ = atlas.shape
    rows = b"".join(b"\0" + row.tobytes() for row in atlas)
    output.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(rows, level=9))
        + chunk(b"IEND", b"")
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory for the packed volume PNG")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cinderhold-mantaflow-") as cache:
        baked = simulate(Path(cache))
    fields = encode_fields(make_loop(baked))
    if not fields[..., 0].any():
        raise RuntimeError("The simulation produced no visible fire.")
    save_atlas(fields, args.output / "cinderhold_flame_volume.png")
