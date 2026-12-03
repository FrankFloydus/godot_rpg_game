"""Create an artist-directed metalness map from a constant, mask or picked color."""

import math

import numpy as np


_WORKING_ROWS = 128
_FLOAT_MAX = float(np.finfo(np.float32).max)
# Björn Ottosson's Oklab matrices for sRGB, using D65.
# https://bottosson.github.io/posts/oklab/#converting-from-linear-srgb-to-oklab
_RGB_TO_LMS = np.array([
    [0.4122214708, 0.5363325363, 0.0514459929],
    [0.2119034982, 0.6806995451, 0.1073969566],
    [0.0883024619, 0.2817188376, 0.6299787005],
], dtype=np.float32)
_LMS_TO_OKLAB = np.array([
    [0.2104542553, 0.7936177850, -0.0040720468],
    [1.9779984951, -2.4285922050, 0.4505937099],
    [0.0259040371, 0.7827717662, -0.8086757660],
], dtype=np.float32)


def _finite(name, value, *, nonnegative=False, positive=False):
    value = float(value)
    if not math.isfinite(value) or abs(value) > _FLOAT_MAX:
        raise ValueError(f"{name} must be a finite floating-point value")
    if positive and value <= 0.0:
        raise ValueError(f"{name} must be positive")
    if nonnegative and value < 0.0:
        raise ValueError(f"{name} must be nonnegative")
    return value


def _unit_value(name, value):
    return min(max(_finite(name, value), 0.0), 1.0)


def _oklab(rgb):
    rgb = np.clip(rgb, 0.0, 1.0)
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    lms = linear @ _RGB_TO_LMS.T
    np.cbrt(lms, out=lms)
    return lms @ _LMS_TO_OKLAB.T


def _color_selection(rgb, picked_color, tolerance, softness):
    selected = np.empty(rgb.shape[:2], dtype=np.float32)
    target = _oklab(picked_color)
    for start in range(0, rgb.shape[0], _WORKING_ROWS):
        stop = min(start + _WORKING_ROWS, rgb.shape[0])
        source = rgb[start:stop]
        if not np.isfinite(source).all():
            raise ValueError("Diffuse pixels must contain finite values")
        if tolerance == 0.0 and softness == 0.0:
            selected[start:stop] = np.all(np.clip(source, 0.0, 1.0) == picked_color, axis=-1)
            continue
        difference = _oklab(source)
        difference -= target
        # A moderate lightness weight allows variations within shadowed metal.
        difference[..., 0] *= 0.65
        np.square(difference, out=difference)
        distance = np.sum(difference, axis=-1)
        np.sqrt(distance, out=distance)
        if softness >= 1.0 / _FLOAT_MAX:
            distance -= tolerance
            np.clip(distance, 0.0, softness, out=distance)
            distance /= softness
            selected[start:stop] = 1.0 - distance * distance * (3.0 - 2.0 * distance)
        else:
            selected[start:stop] = distance <= tolerance
    return selected


def generate_metallic(
    rgb,
    *,
    mode,
    value=0.0,
    mask=None,
    color=(0.5, 0.5, 0.5),
    tolerance=0.08,
    softness=0.06,
    gamma=1.0,
    low=0.0,
    high=1.0,
    invert=False,
):
    """Return a float32 constant or a metalness data raster in [0, 1].

    MASK expects a data-space H × W mask at the diffuse evaluation resolution.
    COLOR compares display-encoded sRGB pixels to an artist-picked sRGB color
    in Oklab. Tolerance specifies the fully selected radius and softness is
    the feather width outside that radius. This is a color selection and an
    artist still decides which regions are metal.
    """
    if mode == "CONSTANT":
        return np.float32(_unit_value("Metalness", value))
    if mode not in {"MASK", "COLOR"}:
        raise ValueError("Metalness source must be CONSTANT, MASK or COLOR")

    rgb = np.asarray(rgb, dtype=np.float32)
    if rgb.ndim != 3 or rgb.shape[2] != 3 or not all(rgb.shape[:2]):
        raise ValueError("Expected a non-empty H × W × 3 diffuse")
    gamma = _finite("Metalness gamma", gamma, positive=True)
    high = _unit_value("Metalness maximum", high)
    low = min(_unit_value("Metalness minimum", low), high)

    if mode == "MASK":
        if mask is None:
            raise ValueError("Select an image for the metalness mask")
        mask = np.asarray(mask, dtype=np.float32)
        if mask.shape != rgb.shape[:2] or not np.isfinite(mask).all():
            raise ValueError("Metalness mask must match the diffuse dimensions and contain finite values")
        selected = np.clip(mask, 0.0, 1.0)
    else:
        color = np.asarray(color, dtype=np.float32)
        if color.shape != (3,) or not np.isfinite(color).all() or np.any((color < 0.0) | (color > 1.0)):
            raise ValueError("Pick a display-encoded sRGB color in [0, 1]")
        tolerance = _finite("Metalness color tolerance", tolerance, nonnegative=True)
        softness = _finite("Metalness feather", softness, nonnegative=True)
        selected = _color_selection(rgb, color, tolerance, softness)

    if invert:
        np.subtract(1.0, selected, out=selected)
    if gamma != 1.0:
        exponent = _FLOAT_MAX if gamma <= 1.0 / _FLOAT_MAX else 1.0 / gamma
        np.power(selected, exponent, out=selected)
    selected *= high - low
    selected += low
    np.clip(selected, low, high, out=selected)
    return selected
