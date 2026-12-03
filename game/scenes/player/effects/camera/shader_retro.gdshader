shader_type canvas_item;
render_mode unshaded;

// Basic Effect Parameters
group_uniforms Basic;
uniform bool pixelization = true;
uniform float pixel_size : hint_range(1.0, 1920.0, 1.0) = 768.0;
uniform bool posterization = true;
uniform int color_depth : hint_range(1, 12) = 5;
uniform bool preserve_posterization_detail = true;
uniform bool soften_posterization_transitions = false;

group_uniforms ColorMerge;
uniform bool merge_similar_colors = false;
uniform float color_merge_strength : hint_range(0.0, 1.0, 0.01) = 0.65;

// Color Palette Settings
group_uniforms Palette;
uniform bool use_custom_palette = false;
uniform sampler2D color_palette;
uniform int palette_size : hint_range(1, 256) = 256;
uniform int palette_columns : hint_range(1, 256) = 16;
uniform bool use_single_row = false;
uniform int palette_row : hint_range(0, 15) = 0;
uniform float merge_threshold : hint_range(0.0, 1.0) = 0.0;

// Hue Shift Controls
group_uniforms HueShift;
uniform float hue_shift_range : hint_range(0.0, 1.0) = 0.2;
uniform float contrast_threshold : hint_range(0.0, 1.0) = 0.5;

// Dithering Effect
group_uniforms Dithering;
uniform bool dithering = true;
uniform float dither_strength : hint_range(0.0, 1.0, 0.001) = 0.01;

// Soft tonal shaping and the live controls shared with the 3D contour shader.
group_uniforms Cartoon;
uniform bool cartoonization = false;
uniform int cartoon_bands : hint_range(2, 12, 1) = 6;
uniform float cartoon_strength : hint_range(0.0, 1.0, 0.01) = 0.70;
uniform float outline_width : hint_range(0.0, 8.0, 0.25) = 1.25;
uniform float outline_threshold : hint_range(0.01, 0.45, 0.005) = 0.075;
uniform float outline_strength : hint_range(0.0, 1.0, 0.01) = 0.86;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float outline_fade_start : hint_range(0.0, 150.0, 0.5) = 14.0;
uniform float outline_fade_end : hint_range(0.0, 150.0, 0.5) = 30.0;

// Jitter Effect
group_uniforms Jitter;
uniform float jitter_intensity : hint_range(0.0, 1.0) = 0.1;

// Vignette Effect
group_uniforms Vignette;
uniform bool vignette = true;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.346;
uniform float vignette_opacity : hint_range(0.0, 1.0) = 0.917;

// Chromatic Aberration
group_uniforms ChromaticAberration;
uniform float aberration_strength : hint_range(0.0, 5.0) = 0.25;

group_uniforms;
// Set by CameraFeedback to the actual scaled 3D raster. Zero selects the canvas fallback.
instance uniform vec2 retro_native_grid = vec2(0.0);
uniform sampler2D retro_rank : repeat_enable, filter_nearest;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D SMOOTH_SCREEN_TEXTURE : hint_screen_texture, repeat_disable, filter_linear_mipmap;

const vec3 LUMINANCE_WEIGHTS = vec3(0.2126, 0.7152, 0.0722);
const vec2 NEIGHBOR_DIRECTIONS[4] = {vec2(-1.0, 0.0), vec2(1.0, 0.0), vec2(0.0, -1.0), vec2(0.0, 1.0)};

vec3 rgb_to_hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 grade_cartoon(vec3 color) {
    float original = sqrt(max(dot(color, LUMINANCE_WEIGHTS), 0.0));
    if (original <= 0.00001 || original >= 1.05) {
        return color;
    }

    float tone_weight = smoothstep(0.015, 0.11, original) *
        (1.0 - smoothstep(0.74, 1.05, original));
    float bands = float(cartoon_bands - 1);
    float tone = sqrt(original) * bands;
    float shade = (floor(tone) + smoothstep(0.20, 0.80, fract(tone))) / bands;
    float grade = mix(original, shade * shade, 0.22 * cartoon_strength * tone_weight);
    float scale = grade / original;
    return color * (scale * scale);
}

float linear_to_display(float linear_luma) {
    if (linear_luma <= 0.0031308) {
        return linear_luma * 12.92;
    }
    return 1.055 * pow(linear_luma, 1.0 / 2.4) - 0.055;
}

float display_to_linear(float display_luma) {
    if (display_luma <= 0.04045) {
        return display_luma / 12.92;
    }
    return pow((display_luma + 0.055) / 1.055, 2.4);
}

vec4 sample_scene(vec2 uv, vec2 footprint, float cell_span) {
    if (cell_span <= 1.0) {
        return texture(SCREEN_TEXTURE, uv);
    }
    if (cell_span <= 2.0) {
        return textureLod(SMOOTH_SCREEN_TEXTURE, uv, 0.0);
    }

    // Filter the source of each fallback cell before nearest-neighbor expansion.
    float mip = max(0.0, log2(cell_span * 0.5));
    vec2 diagonal = vec2(footprint.x, -footprint.y);
    return 0.25 * (
        textureLod(SMOOTH_SCREEN_TEXTURE, uv - footprint, mip) + textureLod(SMOOTH_SCREEN_TEXTURE, uv + footprint, mip) +
        textureLod(SMOOTH_SCREEN_TEXTURE, uv - diagonal, mip) + textureLod(SMOOTH_SCREEN_TEXTURE, uv + diagonal, mip)
    );
}

vec4 local_color_adjustments(vec3 source, vec2 cell, vec2 grid, vec2 footprint,
        float cell_span, float band_width, bool keep_detail, bool merge_colors,
        bool measure_variation, out float local_variation) {
    local_variation = 0.0;
    float center_luma = dot(source, LUMINANCE_WEIGHTS);
    if (center_luma <= 0.00001 || max(source.r, max(source.g, source.b)) >= 1.0) {
        return vec4(0.0);
    }

    vec2 texel = 1.0 / grid;
    vec2 first = texel * 0.5;
    vec2 last = 1.0 - first;
    vec2 uv = (cell + 0.5) * texel;
    float display_luma = linear_to_display(center_luma);
    float edge_range = clamp(2.0 * band_width, 0.025, 0.085);
    // Approximate small linear differences using the slope of sRGB at this brightness.
    float display_scale = center_luma <= 0.0031308 ? 12.92 : (display_luma + 0.055) / (2.4 * center_luma);
    vec3 center_chroma = source - vec3(center_luma);
    float center_chroma_length = length(center_chroma);
    float detail_sum = 0.0;
    float detail_weight = 1.0;
    vec3 chroma_sum = vec3(0.0);
    float chroma_weight = 0.55;

    // Merge at a broader scale that stays visible with pixelization on or off.
    float merge_radius = max(4.0, round(grid.y * 0.024));
    int tap_count = merge_colors ? 12 : (keep_detail ? 8 : 4);
    for (int i = 0; i < tap_count; i++) {
        float radius = i < 4 ? 1.0 : (i < 8 ? 2.0 : merge_radius);
        float proximity = i < 4 ? 1.0 : 0.55;
        vec2 tap = clamp(uv + NEIGHBOR_DIRECTIONS[i % 4] * texel * radius, first, last);
        vec3 neighbor = sample_scene(tap, footprint, cell_span).rgb;
        float neighbor_luma = dot(neighbor, LUMINANCE_WEIGHTS);
        if (measure_variation && i < 4) {
            // Protect local changes in hue as well as brightness.
            vec3 delta = abs(neighbor - source);
            float channel_delta = max(max(delta.r, delta.g), delta.b);
            local_variation = max(local_variation, channel_delta * display_scale);
        }
        if (keep_detail && i < 8) {
            float delta = linear_to_display(neighbor_luma) - display_luma;
            float weight = proximity * (1.0 - smoothstep(edge_range * 0.4, edge_range, abs(delta)));
            detail_sum -= delta * weight;
            detail_weight += weight;
        }
        if (merge_colors) {
            float luma_delta = neighbor_luma - center_luma;
            vec3 neighbor_chroma = neighbor - vec3(neighbor_luma);
            vec3 chroma_delta = neighbor_chroma - center_chroma;
            float neighbor_chroma_length = length(neighbor_chroma);
            float tone_match = 1.0 - smoothstep(0.025, 0.115, abs(luma_delta) * display_scale);
            float color_match = 1.0 - smoothstep(0.045, 0.220, length(chroma_delta) * display_scale);
            float hue_alignment = dot(center_chroma, neighbor_chroma) /
                max(center_chroma_length * neighbor_chroma_length, 0.000001);
            float chromatic = smoothstep(0.015, 0.055,
                max(center_chroma_length, neighbor_chroma_length) * display_scale);
            float hue_match = mix(1.0, smoothstep(0.38, 0.82, hue_alignment), chromatic);
            float weight = (i < 8 ? proximity : 1.25) * tone_match * color_match * hue_match;
            chroma_sum += chroma_delta * weight;
            chroma_weight += weight;
        }
    }

    float detail = detail_sum / detail_weight;
    float visible_detail = smoothstep(0.0025, 0.006, abs(detail));
    float limit = band_width * 0.58;
    return vec4(chroma_sum / chroma_weight, visible_detail * clamp(1.3 * detail, -limit, limit));
}

vec3 apply_color_merge(vec3 color, vec3 chroma_delta) {
    float luma = dot(color, LUMINANCE_WEIGHTS);
    if (luma <= 0.00001) {
        return color;
    }
    vec3 merged = max(color + color_merge_strength * chroma_delta, vec3(0.0));
    // Restore the original luminance if the color correction hit the RGB floor.
    return merged * (luma / max(dot(merged, LUMINANCE_WEIGHTS), 0.00001));
}

vec3 quantize_luminance(vec3 color, vec2 cell, float intervals, float detail,
        bool use_dither, float transition_half_width) {
    float original = dot(color, LUMINANCE_WEIGHTS);
    float peak = max(color.r, max(color.g, color.b));
    if (original <= 0.00001 || peak >= 1.0) {
        return color;
    }

    float display_luma = linear_to_display(original);
    float threshold = 0.5;
    if (use_dither) {
        ivec2 tile_size = textureSize(retro_rank, 0);
        if (tile_size.x > 1) {
            ivec2 texel = ivec2(cell) % tile_size;
            float rank = (texelFetch(retro_rank, texel, 0).r * 255.0 + 0.5) / 256.0;
            threshold = mix(0.5, rank, dither_strength);
        }
    }
    float band = display_luma * intervals;
    float position = fract(band);
    float next_level = step(threshold, position);
    if (transition_half_width > 0.0) {
        // High dither strengths can move the threshold close to a band endpoint.
        // Reach both original levels before the fractional band position wraps.
        float half_width = min(transition_half_width, min(threshold, 1.0 - threshold));
        if (half_width > 0.0) {
            next_level = smoothstep(threshold - half_width, threshold + half_width, position);
        }
    }
    float stepped = clamp((floor(band) + next_level) / intervals + detail, 0.0, 1.0);
    // Retain the darkest lighting detail and roll into the original emissive highlights.
    float weight = smoothstep(0.0, 0.035, display_luma) * (1.0 - smoothstep(0.82, 1.0, peak));
    float luma = mix(original, display_to_linear(stepped), weight);
    return color * (luma / original);
}

vec3 apply_hue_shift(vec3 color) {
    vec3 hsv = rgb_to_hsv(color);
    float contrast_factor = (hsv.z - contrast_threshold) / 0.5;
    float hue_shift = contrast_factor * hue_shift_range;
    hsv.x = fract(hsv.x + hue_shift);
    return hsv_to_rgb(hsv);
}

vec3 apply_custom_palette(vec3 color) {
    vec3 closest_color = color;
    float min_distance = 1.0e10;

    for (int i = 0; i < palette_size; i++) {
        int x = i % palette_columns;
        int y = use_single_row ? palette_row : i / palette_columns;
        vec2 uv = (vec2(float(x), float(y)) + 0.5) / vec2(float(palette_columns), use_single_row ? 16.0 : ceil(float(palette_size) / float(palette_columns)));
        vec3 palette_color = texture(color_palette, uv).rgb;
        float distance = length(color - palette_color);

        if (distance < min_distance) {
            min_distance = distance;
            closest_color = palette_color;
        }
    }

    if (merge_threshold > 0.0) {
        vec3 merged_color = vec3(0.0);
        float total_weight = 0.0;

        for (int i = 0; i < palette_size; i++) {
            int x = i % palette_columns;
            int y = use_single_row ? palette_row : i / palette_columns;
            vec2 uv = (vec2(float(x), float(y)) + 0.5) / vec2(float(palette_columns), use_single_row ? 16.0 : ceil(float(palette_size) / float(palette_columns)));
            vec3 palette_color = texture(color_palette, uv).rgb;
            float distance = length(closest_color - palette_color);
            float influence = 1.0 - smoothstep(0.0, merge_threshold, sqrt(distance));

            if (influence > 0.0) {
                merged_color += palette_color * influence;
                total_weight += influence;
            }
        }

        if (total_weight > 0.0) {
            return merged_color / total_weight;
        }
    }

    return closest_color;
}

void vertex() {
    // Apply jitter in vertex shader
    VERTEX += vec2(
        sin(TIME * 2.0 + UV.y * 4.0) * 0.5 +
        sin(TIME * 0.8 + UV.x * 2.0) * 0.3,
        cos(TIME * 1.2 + UV.x * 3.0) * 0.4 +
        cos(TIME * 2.4 + UV.y * 2.5) * 0.4
    ) * jitter_intensity;
}

void fragment() {
    vec2 raster_size = round(1.0 / SCREEN_PIXEL_SIZE);
    vec2 grid = raster_size;
    vec2 cell = floor(SCREEN_UV * raster_size);
    vec2 sample_uv = SCREEN_UV;
    vec2 footprint = vec2(0.0);
    float cell_span = 1.0;
    if (pixelization) {
        if (retro_native_grid.x > 0.0) {
            grid = retro_native_grid;
            cell = floor(SCREEN_UV * grid);
        } else {
            float columns = clamp(round(pixel_size), 1.0, raster_size.x);
            float rows = max(1.0, round(raster_size.y * columns / raster_size.x));
            grid = vec2(columns, rows);
            cell = floor(SCREEN_UV * grid);
            sample_uv = (cell + 0.5) / grid;
            footprint = 0.25 / grid;
            vec2 span = raster_size / grid;
            cell_span = max(span.x, span.y);
        }
    }

    // Apply chromatic aberration
    vec4 source = sample_scene(sample_uv, footprint, cell_span);
    vec4 color = source;
    if (aberration_strength > 0.0) {
        vec2 offset = (sample_uv - 0.5) * 2.0 * aberration_strength / 100.0;
        color.r = sample_scene(sample_uv - offset, footprint, cell_span).r;
        color.b = sample_scene(sample_uv + offset, footprint, cell_span).b;
        color.a = 1.0;
    }

    bool band_luminance = posterization && !use_custom_palette;
    bool use_dither = dithering && dither_strength > 0.0;
    bool keep_detail = band_luminance && preserve_posterization_detail;
    bool soften_transitions = band_luminance && soften_posterization_transitions;
    bool merge_colors = merge_similar_colors && color_merge_strength > 0.0;
    // Seven bits gives standalone dithering a fine, roughly two-code step on an 8-bit display.
    float intervals = band_luminance ? exp2(float(color_depth)) - 1.0 : 127.0;
    float detail = 0.0;
    float local_variation = 0.0;
    if (keep_detail || merge_colors || soften_transitions) {
        vec4 adjustment = local_color_adjustments(source.rgb, cell, grid, footprint, cell_span,
            1.0 / intervals, keep_detail, merge_colors, soften_transitions, local_variation);
        detail = adjustment.a;
        if (merge_colors) {
            color.rgb = apply_color_merge(color.rgb, adjustment.rgb);
        }
    }
    if (cartoonization && cartoon_strength > 0.0) {
        color.rgb = grade_cartoon(color.rgb);
    }
    if (band_luminance || use_dither) {
        float transition_half_width = 0.0;
        if (soften_transitions) {
            transition_half_width = 0.25 * (1.0 - smoothstep(0.006, 0.030, local_variation));
        }
        color.rgb = quantize_luminance(color.rgb, cell, intervals, detail, use_dither,
            transition_half_width);
    }
    if (posterization && use_custom_palette) {
        color.rgb = apply_custom_palette(color.rgb);
    }

    if (hue_shift_range > 0.0) {
        color.rgb = apply_hue_shift(color.rgb);
    }

    // Apply vignette last
    if (vignette && vignette_opacity > 0.0) {
        vec2 edge = SCREEN_UV * (1.0 - SCREEN_UV);
        float shade = pow(clamp(16.0 * edge.x * edge.y, 0.0, 1.0), vignette_intensity);
        color.rgb *= mix(1.0, shade, vignette_opacity);
    }

    COLOR = color;
}
