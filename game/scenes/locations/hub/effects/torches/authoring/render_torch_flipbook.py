"""Orthographically project the original Cinderhold gas cache into a particle flipbook.

The input is the compact 72x112x72 linear RGB volume PNG from bake_torch_volume.py.
The output uses 96 frames at 24 Hz, laid out row-major as 8x12 tiles. Each 272x440
tile contains a 240x408 image and a 16 px transparent gutter. The camera looks
along -Z and the frame spans 0.40x0.68 meters, beginning 0.035 m below the fuel.

PNG RGB is premultiplied scene-linear radiance divided by RADIANCE_SCALE, encoded
with the sRGB transfer. Alpha is linear opacity. On decode, convert RGB back to
linear and recover its original range before filtering or compositing.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin


VOXELS = (72, 112, 72)
SOURCE_FRAME_LAYOUT = (12, 8)
SOURCE_SLICE_LAYOUT = (9, 8)
COLUMNS, ROWS = 8, 12
CONTENT = (240, 408)
GUTTER = 16
RADIANCE_SCALE = 3.0
FUEL_FLOOR = -0.035
HEIGHT = 0.68
DEPTH_STEP = 0.40 / VOXELS[2]
EXTINCTION = 29.0


def load_fields(path):
    with Image.open(path) as image:
        width, height, depth = VOXELS
        columns, rows = SOURCE_FRAME_LAYOUT
        slices_x, slices_y = SOURCE_SLICE_LAYOUT
        expected = ((width + 2) * columns * slices_x, (height + 2) * rows * slices_y)
        if image.mode != "RGB" or image.size != expected:
            raise ValueError(f"Expected {expected} RGB volume atlas, got {image.size} {image.mode}")
        source = np.asarray(image).reshape(slices_y, rows, height + 2, slices_x, columns, width + 2, 3)
    content = source[:, :, 1:-1, :, :, 1:-1]
    return content.transpose(1, 4, 0, 3, 2, 5, 6).reshape(rows * columns, depth, height, width, 3)


def smoothstep(low, high, value):
    factor = np.clip((value - low) / (high - low), 0.0, 1.0)
    return factor * factor * (3.0 - 2.0 * factor)


def upscale(field):
    # Interpolate the actual field before its opacity and radiance are evaluated.
    # A bicubic footprint resolves curved silhouettes without a voxel step.
    return np.asarray(
        Image.fromarray(field).resize(CONTENT, Image.Resampling.BICUBIC),
        dtype=np.float32,
    )


def mix(first, second, factor):
    return first + (second - first) * factor[..., None]


def thermal_activity(fields):
    """Track the burning mass above the base so the white body expands with it."""
    heights = FUEL_FLOOR + (np.arange(VOXELS[1]) + 0.5) * HEIGHT / VOXELS[1]
    samples = fields[:, :, (heights > 0.085) & (heights < 0.36)]
    hot_mass = np.count_nonzero((samples[..., 0] >= 120) & (samples[..., 1] >= 124), axis=(1, 2, 3))
    smoothed = (np.roll(hot_mass, 1) + 2.0 * hot_mass + np.roll(hot_mass, -1)) / 4.0
    low, high = np.quantile(smoothed, (0.10, 0.90))
    return smoothstep(low, max(low + 1.0, high), smoothed).astype(np.float32)


def render_frame(fields, activity):
    fields = fields.astype(np.float32) / 255.0
    reaction = fields[..., 0]
    support = np.flatnonzero(reaction.max(axis=(0, 2)) >= 0.15)
    if not len(support):
        return Image.new("RGBA", CONTENT)
    top = max(0.19, FUEL_FLOOR + (support[-1] + 0.5) * HEIGHT / VOXELS[1])
    target_height = FUEL_FLOOR + (np.arange(CONTENT[1], dtype=np.float32) + 0.5) * HEIGHT / CONTENT[1]
    height = target_height[:, None]
    relative_height = np.maximum(height / top, 0.0)
    crown = smoothstep(0.40, 0.94, relative_height)
    blue_foot = 1.0 - smoothstep(0.022, 0.081, height)

    transmission = np.ones(CONTENT[::-1], dtype=np.float32)
    radiance = np.zeros((*CONTENT[::-1], 3), dtype=np.float32)
    rust = np.array((1.22, 0.14, 0.017), dtype=np.float32)
    orange = np.array((2.40, 0.58, 0.055), dtype=np.float32)
    gold = np.array((2.84, 1.62, 0.38), dtype=np.float32)
    hot_white = np.array((2.98, 2.88, 2.71), dtype=np.float32)
    violet = np.array((0.69, 0.49, 1.98), dtype=np.float32)
    violet_white = np.array((1.99, 1.79, 2.89), dtype=np.float32)

    for slab in fields[::-1]:
        if slab[..., 0].max() < 0.098:
            continue
        flame = upscale(slab[..., 0])
        heat = upscale(slab[..., 1])
        density = smoothstep(0.100, 0.430, flame)
        opacity = -np.expm1(-density * (EXTINCTION * DEPTH_STEP))
        weight = transmission * opacity
        orange_weight = smoothstep(0.105, 0.35, heat)
        gold_weight = smoothstep(0.24, 0.54, heat) * (1.0 - crown * 0.77)
        white_weight = smoothstep(0.422 - 0.072 * activity, 0.583 - 0.102 * activity, heat)
        white_weight *= smoothstep(0.22, 0.70, flame) * (1.0 - crown ** 1.4) * (0.45 + 0.55 * activity)
        warm = mix(mix(rust, orange, orange_weight), gold, gold_weight)
        warm = mix(warm, hot_white, white_weight)
        cool = mix(violet, violet_white, white_weight)
        spectrum = mix(warm, cool, blue_foot)
        radiance += weight[..., None] * spectrum
        transmission *= 1.0 - opacity

    # Write associated radiance through sRGB only after linear accumulation.
    # This leaves a clean zero-alpha bilinear border and preserves hot detail.
    scaled = np.clip(radiance / RADIANCE_SCALE, 0.0, 1.0)
    rgb = np.where(scaled <= 0.0031308, 12.92 * scaled, 1.055 * scaled ** (1.0 / 2.4) - 0.055)
    rgba = np.rint(np.dstack((rgb, 1.0 - transmission)) * 255).astype(np.uint8)
    rgba[rgba[..., 3] == 0] = 0
    return Image.fromarray(rgba[::-1])


def render_atlas(fields, output, frame_count, workers):
    tile_width, tile_height = (dimension + 2 * GUTTER for dimension in CONTENT)
    atlas = Image.new("RGBA", (COLUMNS * tile_width, ROWS * tile_height))
    activity = thermal_activity(fields[:frame_count])
    with ThreadPoolExecutor(max_workers=workers) as pool:
        for index, frame in enumerate(pool.map(render_frame, fields[:frame_count], activity)):
            atlas.paste(frame, (index % COLUMNS * tile_width + GUTTER, index // COLUMNS * tile_height + GUTTER))
            if index == 0 or (index + 1) % 12 == 0:
                print(f"Projected {index+1}/{frame_count} frames", flush=True)
    metadata = PngImagePlugin.PngInfo()
    metadata.add(b"sRGB", b"\0")
    atlas.save(output, pnginfo=metadata, compress_level=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("volume", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--frame-count", type=int, default=COLUMNS * ROWS)
    parser.add_argument("--workers", type=int, default=8)
    args = parser.parse_args()
    render_atlas(load_fields(args.volume), args.output, args.frame_count, args.workers)
