"""Compose a packed review sheet without altering the source images."""

from math import ceil, sqrt

import bpy
import numpy as np


_TILE_LONG_EDGE = 512
_GUTTER = 12
_MATTE = 0.055
_RIBBON = 0.085
_LABEL_INK = 0.86
_LABEL_PADDING = 6
_DIGIT_SCALE = 4
_DIGIT_WIDTH = 3 * _DIGIT_SCALE
_DIGIT_GAP = _DIGIT_SCALE
_RIBBON_HEIGHT = 5 * _DIGIT_SCALE + 2 * _LABEL_PADDING
_DIGIT_ROWS = (
    (7, 5, 5, 5, 7),  # 0
    (2, 6, 2, 2, 7),  # 1
    (7, 1, 7, 4, 7),  # 2
    (7, 1, 7, 1, 7),  # 3
    (5, 5, 7, 1, 1),  # 4
    (7, 4, 7, 1, 7),  # 5
    (7, 4, 7, 5, 7),  # 6
    (7, 1, 2, 2, 2),  # 7
    (7, 5, 7, 5, 7),  # 8
    (7, 5, 7, 1, 7),  # 9
)


def _fit_size(width, height, limit):
    scale = min(1.0, limit / max(width, height))
    return max(1, round(width * scale)), max(1, round(height * scale))


def _resize(pixels, width, height):
    source_height, source_width, _ = pixels.shape
    if (source_width, source_height) == (width, height):
        return pixels

    x = np.clip((np.arange(width) + 0.5) * source_width / width - 0.5, 0, source_width - 1)
    y = np.clip((np.arange(height) + 0.5) * source_height / height - 0.5, 0, source_height - 1)
    left = x.astype(np.intp)
    lower = y.astype(np.intp)
    right = np.minimum(left + 1, source_width - 1)
    upper = np.minimum(lower + 1, source_height - 1)
    horizontal = (x - left).astype(np.float32)[None, :, None]
    vertical = (y - lower).astype(np.float32)[:, None, None]

    bottom_pixels = (
        pixels[lower[:, None], left] * (1 - horizontal)
        + pixels[lower[:, None], right] * horizontal
    )
    top_pixels = (
        pixels[upper[:, None], left] * (1 - horizontal)
        + pixels[upper[:, None], right] * horizontal
    )
    return bottom_pixels * (1 - vertical) + top_pixels * vertical


def _read_tile(image, width, height):
    source_width, source_height = image.size
    channels = image.channels
    if channels not in (1, 2, 3, 4):
        raise ValueError(f"{image.name} has an unsupported pixel format.")

    pixels = np.empty(source_width * source_height * channels, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    tile = _resize(pixels.reshape(source_height, source_width, channels), width, height)

    if channels < 3:
        color = np.repeat(tile[:, :, :1], 3, axis=2)
    else:
        color = tile[:, :, :3]

    alpha = None
    if channels in (2, 4) and image.alpha_mode not in {"NONE", "CHANNEL_PACKED"}:
        alpha = np.clip(tile[:, :, -1:], 0, 1)
        if image.alpha_mode == "PREMUL":
            color = np.divide(color, alpha, out=np.zeros_like(color), where=alpha > 0)

    color = np.clip(color, 0, 1)
    if image.is_float and image.colorspace_settings.name != "Non-Color":
        # Float PNGs and generated float buffers supply linear-light pixels.
        color = np.where(color <= 0.0031308, 12.92 * color, 1.055 * color ** (1 / 2.4) - 0.055)
    if alpha is not None:
        color = color * alpha + _MATTE * (1 - alpha)
    return color


def _draw_label(canvas, number, left, bottom, width):
    ribbon = canvas[bottom:bottom + _RIBBON_HEIGHT, left:left + width, :3]
    ribbon[:] = _RIBBON
    for column, digit in enumerate(str(number)):
        rows = np.array(_DIGIT_ROWS[int(digit)][::-1], dtype=np.uint8)
        pattern = (rows[:, None] & (4, 2, 1)) != 0
        glyph = np.repeat(np.repeat(pattern, _DIGIT_SCALE, axis=0), _DIGIT_SCALE, axis=1)
        offset = _LABEL_PADDING + column * (_DIGIT_WIDTH + _DIGIT_GAP)
        ink = ribbon[_LABEL_PADDING:_LABEL_PADDING + glyph.shape[0], offset:offset + _DIGIT_WIDTH]
        ink[glyph] = _LABEL_INK


def make_grid(images):
    """Pack a review sheet numbered left to right, then top to bottom."""
    sources = tuple(images)
    if not sources or any(not all(image.size) for image in sources):
        raise ValueError("A review grid requires readable candidate images.")

    sizes = [_fit_size(*image.size, _TILE_LONG_EDGE) for image in sources]
    label_width = len(str(len(sources))) * (_DIGIT_WIDTH + _DIGIT_GAP) - _DIGIT_GAP
    cell_width = max(max(width for width, _ in sizes), label_width + 2 * _LABEL_PADDING)
    tile_area_height = max(height for _, height in sizes)
    cell_height = tile_area_height + _RIBBON_HEIGHT
    columns = ceil(sqrt(len(sources)))
    rows = (len(sources) + columns - 1) // columns
    width = columns * cell_width + (columns + 1) * _GUTTER
    height = rows * cell_height + (rows + 1) * _GUTTER

    canvas = np.full((height, width, 4), _MATTE, dtype=np.float32)
    canvas[:, :, 3] = 1.0
    for index, (source, (tile_width, tile_height)) in enumerate(zip(sources, sizes)):
        row, column = divmod(index, columns)
        cell_left = _GUTTER + column * (cell_width + _GUTTER)
        # Blender stores the first pixel row at the bottom of the image.
        cell_bottom = _GUTTER + (rows - row - 1) * (cell_height + _GUTTER)
        left = cell_left + (cell_width - tile_width) // 2
        bottom = cell_bottom + (tile_area_height - tile_height) // 2
        _draw_label(canvas, index + 1, cell_left, cell_bottom + tile_area_height, cell_width)
        canvas[bottom:bottom + tile_height, left:left + tile_width, :3] = _read_tile(
            source, tile_width, tile_height
        )

    sheet = bpy.data.images.new("AI Pipeline Review Grid", width, height, alpha=True)
    try:
        sheet.colorspace_settings.name = "sRGB"
        sheet.pixels.foreach_set(canvas.ravel())
        sheet.update()
        sheet.pack()
        sheet.filepath_raw = "//ai-pipeline-review-grid.png"

        preview_width, preview_height = _fit_size(width, height, 192)
        preview = sheet.preview_ensure()
        preview.image_size = (preview_width, preview_height)
        preview.image_pixels_float = _resize(canvas, preview_width, preview_height).ravel()
    except Exception:
        bpy.data.images.remove(sheet)
        raise
    return sheet
