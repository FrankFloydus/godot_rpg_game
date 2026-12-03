"""Maintain lightweight sidebar previews for generated Blender data maps."""

import numpy as np


def _area_average(data, count, axis):
    """Average adjacent source texels into bins without enlarging the image."""
    length = data.shape[axis]
    if length == count:
        return data

    boundaries = np.linspace(0, length, count + 1, dtype=np.intp)
    widths = np.diff(boundaries).astype(np.float32)
    sums = np.add.reduceat(data, boundaries[:-1], axis=axis, dtype=np.float32)
    shape = [1] * data.ndim
    shape[axis] = count
    return sums / widths.reshape(shape)


def _resize(data, limit):
    height, width = data.shape[:2]
    factor = min(1.0, limit / max(width, height))
    target_width = max(1, round(width * factor))
    target_height = max(1, round(height * factor))
    return _area_average(_area_average(data, target_width, axis=1), target_height, axis=0)


def _thumbnail_pixels(compact):
    height, width = compact.shape[:2]
    if compact.ndim == 2:
        compact = compact[..., None]

    pixels = np.ones((height, width, 4), dtype=np.float32)
    pixels[..., :3] = np.clip(compact, 0.0, 1.0)
    return (width, height), pixels.ravel()


def update_thumbnail(image, data, limit=192):
    """Update an Image's native preview icon from bottom-up data-map pixels."""
    if limit < 1:
        raise ValueError("Thumbnail size must be positive.")
    if data.ndim not in {2, 3} or (data.ndim == 3 and data.shape[2] != 3):
        raise ValueError("A thumbnail needs grayscale or RGB pixels.")
    if not all(data.shape[:2]):
        raise ValueError("A thumbnail needs at least one pixel.")

    preview = image.preview_ensure()
    # Blender uses separate buffers for small icons and large preview draws.
    compact = _resize(data, limit)
    preview.image_size, large = _thumbnail_pixels(compact)
    preview.image_pixels_float = large
    preview.icon_size, small = _thumbnail_pixels(_resize(compact, 48))
    preview.icon_pixels_float = small


def thumbnail_id(image):
    """Return the custom icon ID if pixels have been set, or zero."""
    preview = image.preview if image is not None else None
    if preview is None or not preview.is_image_custom:
        return 0
    return preview.icon_id
