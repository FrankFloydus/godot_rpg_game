"""Deterministic material estimates from a single sRGB image.

The diffuse provides a height proxy and local texture contrast. Neither
quantity can distinguish authored pigment from reflected light or geometry.
Blender's geometry bake is the separate source of geometric occlusion.
"""

import math

import numpy as np


_WORKING_ROWS = 128
_FLOAT_MAX = float(np.finfo(np.float32).max)
_LUMA = (0.2126, 0.7152, 0.0722)
_HEIGHT_CHANNELS = {"RED": 0, "GREEN": 1, "BLUE": 2}
_MAP_ROLES = frozenset({"height", "normal", "roughness", "ao"})
# At Strength 1, a full grayscale height range spans 1/96 of the UV domain.
# This is a practical starting amplitude for painted relief, in UV units.
_NORMAL_HEIGHT_AT_STRENGTH_ONE = 1.0 / 96.0


def _source_layers(rgb, height_source, needs_luminance):
    """Measure perceptual luminance and optionally a separate relief channel."""
    rows, columns, _ = rgb.shape
    uses_luminance = needs_luminance or height_source == "LUMA"
    luminance = np.zeros((rows, columns), dtype=np.float32) if uses_luminance else None
    relief = luminance if height_source == "LUMA" else None
    if height_source and height_source != "LUMA":
        relief = np.empty((rows, columns), dtype=np.float32)
    selected_channel = _HEIGHT_CHANNELS.get(height_source)
    channels = range(3) if uses_luminance else (() if selected_channel is None else (selected_channel,))
    for start in range(0, rows, _WORKING_ROWS):
        stop = min(start + _WORKING_ROWS, rows)
        source = rgb[start:stop]
        if not np.isfinite(source).all():
            raise ValueError("Diffuse pixels must contain finite values")
        encoded = np.clip(source, 0.0, 1.0)
        if height_source == "SATURATION":
            peak = encoded.max(axis=-1)
            spread = peak - encoded.min(axis=-1)
            relief[start:stop] = spread / np.maximum(peak, 1e-8)
        destination = luminance[start:stop] if uses_luminance else None
        for channel in channels:
            signal = encoded[..., channel]
            linear = np.where(
                signal <= 0.04045,
                signal / 12.92,
                ((signal + 0.055) / 1.055) ** 2.4,
            )
            if destination is not None:
                destination += linear * _LUMA[channel]
            if channel == selected_channel:
                np.sqrt(linear, out=relief[start:stop])
    if uses_luminance:
        np.sqrt(luminance, out=luminance)
    return luminance, relief


def _box_rows(rows, radius, wrap):
    """Average any-radius windows with prefix sums and fixed per-strip storage."""
    result = np.empty_like(rows)
    width = rows.shape[1]
    whole = int(radius)
    fraction = radius - whole
    sample_count = 2 * whole + 1
    positions = np.arange(width)
    if wrap:
        cycles, remainder = divmod(sample_count, width)
        first = (positions - whole % width) % width
        last = first + remainder
        extra_cycles = (last // width).astype(np.float64) + float(cycles)
        last %= width
    else:
        reach = min(whole, width)
        first = np.maximum(positions - reach, 0)
        last = np.minimum(positions + reach + 1, width)
        repeat_left = np.maximum(float(whole) - positions, 0.0)
        repeat_right = np.maximum(float(whole) - (width - 1 - positions), 0.0)
    if fraction:
        outside_left = _neighbor(positions, -whole - 1, width, wrap)
        outside_right = _neighbor(positions, whole + 1, width, wrap)

    # Float64 accumulation retains subtle contrast in long rows.
    denominator = float(sample_count) + 2.0 * fraction
    for start in range(0, rows.shape[0], _WORKING_ROWS):
        stop = min(start + _WORKING_ROWS, rows.shape[0])
        strip = rows[start:stop]
        sums = np.empty((stop - start, width + 1), dtype=np.float64)
        sums[:, 0] = 0.0
        np.cumsum(strip, axis=1, dtype=np.float64, out=sums[:, 1:])
        total = sums[:, last] - sums[:, first]
        if wrap:
            total += sums[:, -1:] * extra_cycles
        else:
            total += strip[:, :1] * repeat_left
            total += strip[:, -1:] * repeat_right
        if fraction:
            total += fraction * (strip[:, outside_left] + strip[:, outside_right])
        result[start:stop] = total / denominator
    return result


def _box_mean(image, radius, wrap):
    if radius == 0:
        return image.copy()
    horizontal = _box_rows(image, radius, wrap)
    return np.ascontiguousarray(_box_rows(horizontal.T, radius, wrap).T)


def _neighbor(indices, shift, count, wrap):
    if wrap:
        return (indices + shift % count) % count
    shift = min(max(shift, -count), count)
    return np.clip(indices + shift, 0, count - 1)


def _normal_from_height(height, strength, wrap):
    rows, columns = height.shape
    result = np.empty((rows, columns, 3), dtype=np.float32)
    col = np.arange(columns)
    left = _neighbor(col, -1, columns, wrap)
    right = _neighbor(col, 1, columns, wrap)

    # Each central difference covers two texels. Convert its interval to UV
    # units so the same slope keeps its normal when the raster resolution changes.
    # Blender supplies rows from the bottom up, which increases in +V.
    amplitude = abs(strength) * _NORMAL_HEIGHT_AT_STRENGTH_ONE
    sign = math.copysign(1.0, strength)
    unit = min(amplitude, 1.0)
    # Reciprocal form avoids overflowing at very large relief strengths.
    vertical = 1.0 / amplitude if amplitude > 1.0 else 1.0
    scale_u = sign * 0.5 * unit * columns
    scale_v = sign * 0.5 * unit * rows
    for start in range(0, rows, _WORKING_ROWS):
        stop = min(start + _WORKING_ROWS, rows)
        row = np.arange(start, stop)
        below = _neighbor(row, -1, rows, wrap)
        above = _neighbor(row, 1, rows, wrap)
        strip = height[start:stop]
        x = (strip[:, left] - strip[:, right]) * scale_u
        y = (height[below] - height[above]) * scale_v
        length = np.hypot(np.hypot(x, y), vertical)
        valid = length > 0.0
        np.divide(x, length, out=x, where=valid)
        np.divide(y, length, out=y, where=valid)
        z = np.ones_like(length)
        np.divide(vertical, length, out=z, where=valid)
        result[start:stop, :, 0] = 0.5 + 0.5 * x
        result[start:stop, :, 1] = 0.5 + 0.5 * y
        result[start:stop, :, 2] = 0.5 + 0.5 * z
    return result


def _height_map(source, radius, fine, medium, broad, pinch, smooth, sharpen, contrast, bias, invert, wrap):
    """Recombine fine, medium and broad bands into one editable relief."""
    narrow = _box_mean(source, radius, wrap)
    extended_range = max(abs(value) for value in (fine, medium, broad, pinch, sharpen, contrast, bias)) > 1e6
    if extended_range:
        narrow = narrow.astype(np.float64)
    wide = _box_mean(narrow, max(4.0, 4.0 * radius), wrap)
    if fine != medium:
        middle = _box_mean(narrow, max(2.0, 2.0 * radius), wrap)
        middle *= medium - fine
    else:
        middle = None
    # Bands are narrow - middle, middle - wide and wide - midgray.
    narrow *= fine
    if middle is not None:
        narrow += middle
        del middle
    wide *= broad - medium
    narrow += wide
    del wide
    narrow -= 0.5 * broad

    if smooth:
        narrow = _box_mean(narrow, smooth, wrap)
    if sharpen:
        softened = _box_mean(narrow, 1.0, wrap)
        softened *= sharpen
        narrow *= 1.0 + sharpen
        narrow -= softened

    narrow *= -contrast if invert else contrast
    if pinch:
        for start in range(0, narrow.shape[0], _WORKING_ROWS):
            patch = narrow[start:start + _WORKING_ROWS]
            magnitude = abs(pinch)
            factor = (1.0 + magnitude) / (1.0 + 2.0 * magnitude * np.abs(patch))
            if pinch > 0.0:
                patch *= factor
            else:
                patch /= factor
    narrow += 0.5 + bias
    np.clip(narrow, 0.0, 1.0, out=narrow)
    return narrow.astype(np.float32, copy=False)


def _roughness_signal(luminance, source, radius, blur, wrap):
    """Build the spatial source sampled by both the viewport and export."""
    if source == "LUMINANCE":
        raw = luminance.copy()
    else:
        # Remove slowly changing color, then average the remaining texture energy.
        local = _box_mean(luminance, radius, wrap)
        np.subtract(luminance, local, out=local)
        np.abs(local, out=local)
        raw = _box_mean(local, radius, wrap)
        del local
        for start in range(0, raw.shape[0], _WORKING_ROWS):
            patch = raw[start:start + _WORKING_ROWS]
            patch /= patch + 0.035
            if source == "MIXED":
                patch += luminance[start:start + _WORKING_ROWS]
                patch *= 0.5
    return _box_mean(raw, blur, wrap) if blur else raw


def adjust_roughness_levels(values, *, base, variation, invert, input_min, input_max, output_min, output_max, exponent):
    """Apply the scalar roughness transfer in place, before the optional Blender curve."""
    span = input_max - input_min
    extended_range = (
        max(abs(value) for value in (base, variation, input_min, input_max)) > 1e6
        or 0.0 < abs(span) < np.finfo(np.float32).tiny
    )
    for start in range(0, values.shape[0], _WORKING_ROWS):
        patch = values[start:start + _WORKING_ROWS]
        working = patch.astype(np.float64) if extended_range else patch
        if span:
            np.clip(working, min(input_min, input_max), max(input_min, input_max), out=working)
            working -= input_min
            working /= span
        else:
            working.fill(0.0)
        if invert:
            np.subtract(1.0, working, out=working)
        if exponent != 1.0:
            np.power(working, exponent, out=working)
        working *= variation
        working += base
        np.clip(working, 0.0, 1.0, out=working)
        patch[:] = working * (output_max - output_min) + output_min
    return values


def _add_directional_cavity(cavity, height, radius, angle, amount, wrap):
    """Sample three distances on a UV-space ray and keep the largest rise."""
    rows, columns = height.shape
    ray_u = math.cos(angle)
    ray_v = math.sin(angle)
    x = np.arange(columns)
    taps = []
    for fraction in (1.0 / 3.0, 2.0 / 3.0, 1.0):
        offset_x = radius * fraction * ray_u
        offset_y = radius * fraction * ray_v
        u = math.floor(offset_x)
        v = math.floor(offset_y)
        left = _neighbor(x, u, columns, wrap)
        right = _neighbor(x, u + 1, columns, wrap)
        taps.append((left, right, v, offset_x - u, offset_y - v))

    for start in range(0, rows, _WORKING_ROWS):
        stop = min(start + _WORKING_ROWS, rows)
        y = np.arange(start, stop)
        center = height[start:stop]
        rise = np.zeros_like(center)
        for left, right, v, fraction_u, fraction_v in taps:
            low = _neighbor(y, v, rows, wrap)
            high = _neighbor(y, v + 1, rows, wrap)
            bottom = height[np.ix_(low, left)] * (1.0 - fraction_u)
            bottom += height[np.ix_(low, right)] * fraction_u
            top = height[np.ix_(high, left)] * (1.0 - fraction_u)
            top += height[np.ix_(high, right)] * fraction_u
            bottom *= 1.0 - fraction_v
            bottom += top * fraction_v
            bottom -= center
            np.maximum(rise, bottom, out=rise)
        cavity[start:stop] *= 1.0 - amount
        cavity[start:stop] += amount * rise


def _occlusion_map(height, strength, radius, depth, angle, directional, gamma, floor, wrap):
    if not strength or not radius:
        return np.ones(height.shape, dtype=np.float32)
    if directional == 1.0:
        ao = np.zeros_like(height)
    else:
        ao = _box_mean(height, radius, wrap)
        ao -= height
        np.maximum(ao, 0.0, out=ao)
    if directional:
        _add_directional_cavity(ao, height, radius, angle, directional, wrap)
    for start in range(0, ao.shape[0], _WORKING_ROWS):
        patch = ao[start:start + _WORKING_ROWS]
        # Clip before gamma since stronger cavity response can reach full occlusion.
        response = patch.astype(np.float64) * depth
        patch[:] = np.clip(1.0 - strength * response / (response + 0.06), 0.0, 1.0)
        np.power(patch, _gamma_exponent(gamma), out=patch)
        np.maximum(patch, floor, out=patch)
    return ao


def _finite_parameter(name, value, *, minimum=None, positive=False):
    value = float(value)
    if not math.isfinite(value) or abs(value) > _FLOAT_MAX:
        raise ValueError(f"{name} must be a finite floating-point value")
    if positive and value <= 0.0:
        raise ValueError(f"{name} must be positive")
    if minimum is not None and value < minimum:
        raise ValueError(f"{name} must be at least {minimum}")
    return value


def _unit_parameter(name, value):
    return min(max(_finite_parameter(name, value), 0.0), 1.0)


def _gamma_exponent(gamma):
    return _FLOAT_MAX if gamma <= 1.0 / _FLOAT_MAX else 1.0 / gamma


def roughness_gamma_exponent(gamma):
    """Use a positive gamma and the same finite float exponent as Blender."""
    return _gamma_exponent(_finite_parameter("Roughness gamma", gamma, positive=True))


def generate_maps(
    rgb,
    *,
    normal_strength=1.0,
    detail_scale=0.85,
    invert_height=False,
    roughness_base=0.58,
    roughness_variation=0.25,
    ao_strength=0.50,
    ao_radius=12.0,
    wrap=False,
    height_source="LUMA",
    height_bias=0.0,
    height_contrast=1.0,
    normal_fine=1.0,
    normal_medium=1.0,
    normal_broad=0.08,
    normal_pinch=0.0,
    normal_smooth=0.0,
    normal_sharpen=0.0,
    roughness_source="DETAIL",
    roughness_invert=False,
    roughness_radius=3.0,
    roughness_input_min=0.0,
    roughness_input_max=1.0,
    roughness_output_min=0.0,
    roughness_output_max=1.0,
    roughness_gamma=1.0,
    roughness_blur=0.0,
    ao_depth=1.0,
    ao_angle=0.0,
    ao_directional=0.0,
    ao_gamma=1.0,
    ao_floor=0.0,
    roles=None,
    roughness_raw=False,
):
    """Return height, normal, roughness and AO estimates as float32 arrays.

    Input is non-empty H × W × 3 display-encoded sRGB, in Blender's row
    order. All output channels are in [0, 1]. The RGB normal uses tangent
    space +Y and differentiates the same grayscale height returned here.
    Strength 1 maps a unit of grayscale height to 1/96 of a UV unit.
    Directional diffuse AO measures a rise along a UV-space ray. Zero
    radians points to +U, and pi / 2 points to +V.

    Filter radii refer to pixels of the evaluated image. Clamp sampling
    repeats edge texels at the canvas boundary. Tile Wrap samples the
    opposite edge. The diffuse's gutters control chart boundaries within
    an atlas because image inference has no UV geometry.

    Roles can be a map name or iterable of names. None returns all maps.
    Height is computed internally when normal or AO needs it. Request raw
    roughness to defer the scalar levels and optional curve to the consumer.
    """
    rgb = np.asarray(rgb, dtype=np.float32)
    if rgb.ndim != 3 or rgb.shape[2] != 3 or not all(rgb.shape[:2]):
        raise ValueError("Expected a non-empty H × W × 3 sRGB image")
    requested = _MAP_ROLES if roles is None else {roles} if isinstance(roles, str) else set(roles)
    if requested.difference(_MAP_ROLES):
        raise ValueError("Requested maps must be height, normal, roughness or ao")
    if not requested:
        return {}

    needs_relief = bool(requested.intersection(("height", "normal", "ao")))
    needs_roughness = "roughness" in requested

    if needs_relief:
        if height_source not in {"LUMA", "RED", "GREEN", "BLUE", "SATURATION"}:
            raise ValueError("Unknown height source channel")
        detail_scale = _finite_parameter("Detail radius", detail_scale, minimum=0.0)
        height_bias = _finite_parameter("Height bias", height_bias)
        height_contrast = _finite_parameter("Height contrast", height_contrast)
        normal_fine = _finite_parameter("Fine relief", normal_fine)
        normal_medium = _finite_parameter("Medium relief", normal_medium)
        normal_broad = _finite_parameter("Broad relief", normal_broad)
        normal_pinch = _finite_parameter("Relief pinch", normal_pinch)
        normal_smooth = _finite_parameter("Relief smoothing radius", normal_smooth, minimum=0.0)
        normal_sharpen = _finite_parameter("Relief sharpening", normal_sharpen)
    if "normal" in requested:
        normal_strength = _finite_parameter("Normal strength", normal_strength)
    if needs_roughness:
        if roughness_source not in {"DETAIL", "LUMINANCE", "MIXED"}:
            raise ValueError("Unknown roughness source")
        roughness_radius = _finite_parameter("Roughness radius", roughness_radius, minimum=0.0)
        roughness_blur = _finite_parameter("Roughness blur radius", roughness_blur, minimum=0.0)
        if not roughness_raw:
            roughness_base = _finite_parameter("Roughness base", roughness_base)
            roughness_variation = _finite_parameter("Roughness variation", roughness_variation)
            roughness_input_min = _finite_parameter("Roughness input black", roughness_input_min)
            roughness_input_max = _finite_parameter("Roughness input white", roughness_input_max)
            roughness_output_min = _unit_parameter("Roughness output minimum", roughness_output_min)
            roughness_output_max = _unit_parameter("Roughness output maximum", roughness_output_max)
            roughness_output_min = min(roughness_output_min, roughness_output_max)
            roughness_exponent = roughness_gamma_exponent(roughness_gamma)
    if "ao" in requested:
        ao_strength = _finite_parameter("AO strength", ao_strength, minimum=0.0)
        ao_radius = _finite_parameter("AO radius", ao_radius, minimum=0.0)
        ao_depth = _finite_parameter("AO depth", ao_depth, minimum=0.0)
        ao_directional = _unit_parameter("AO direction mix", ao_directional)
        ao_gamma = _finite_parameter("AO gamma", ao_gamma, positive=True)
        ao_floor = _unit_parameter("AO floor", ao_floor)
        ao_angle = _finite_parameter("AO angle", ao_angle)

    luminance, relief = _source_layers(rgb, height_source if needs_relief else None, needs_roughness)
    result = {}
    if needs_roughness:
        roughness = _roughness_signal(luminance, roughness_source, roughness_radius, roughness_blur, wrap)
        if not roughness_raw:
            adjust_roughness_levels(
                roughness, base=roughness_base, variation=roughness_variation, invert=roughness_invert,
                input_min=roughness_input_min, input_max=roughness_input_max, output_min=roughness_output_min,
                output_max=roughness_output_max, exponent=roughness_exponent,
            )
        result["roughness"] = roughness
    del luminance
    if needs_relief:
        height = _height_map(
            relief, detail_scale, normal_fine, normal_medium, normal_broad, normal_pinch,
            normal_smooth, normal_sharpen, height_contrast, height_bias, invert_height, wrap,
        )
        del relief
    if "height" in requested:
        result["height"] = height
    if "ao" in requested:
        result["ao"] = _occlusion_map(height, ao_strength, ao_radius, ao_depth, ao_angle,
                                      ao_directional, ao_gamma, ao_floor, wrap)
    if "normal" in requested:
        result["normal"] = _normal_from_height(height, normal_strength, wrap)
    return result
