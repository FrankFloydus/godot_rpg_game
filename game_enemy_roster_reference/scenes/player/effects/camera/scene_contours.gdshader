shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float outline_width : hint_range(0.0, 8.0, 0.25) = 1.25;
uniform float outline_threshold : hint_range(0.01, 0.45, 0.005) = 0.075;
uniform float outline_strength : hint_range(0.0, 1.0, 0.01) = 0.86;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float outline_fade_start : hint_range(0.0, 150.0, 0.5) = 14.0;
uniform float outline_fade_end : hint_range(0.0, 150.0, 0.5) = 30.0;

void vertex() {
    // Clip-space near plane for a full-screen quad in reversed Z.
    POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float outward_step(vec2 uv, vec2 offset, float center_depth) {
    // Ignore this axis when one of the opposite samples falls off-screen.
    if (any(greaterThanEqual(abs(uv - 0.5) + offset, vec2(0.5)))) {
        return 0.0;
    }

    float before = textureLod(scene_depth, uv - offset, 0.0).r;
    float after = textureLod(scene_depth, uv + offset, 0.0).r;

    // In reverse Z the near surface has the larger value. Hardware depth on
    // a plane varies linearly across screen pixels. Subtract the slope on
    // the opposite side to reject grazing floors and favor foreground ink.
    float outward = center_depth - min(before, after);
    float inward = max(max(before, after) - center_depth, 0.0);
    return max(outward - 1.15 * inward, 0.0);
}

float ring_coverage(vec2 uv, vec2 radius, float center_depth, float depth_scale, float threshold) {
    float horizontal = outward_step(uv, vec2(radius.x, 0.0), center_depth);
    float vertical = outward_step(uv, vec2(0.0, radius.y), center_depth);
    float edge = max(horizontal, vertical) / depth_scale;
    return smoothstep(threshold, threshold * 1.75, edge);
}

void fragment() {
    float center_depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
    if (center_depth <= 0.0 || outline_width <= 0.0 || outline_strength <= 0.0) {
        discard;
    }

    float distance_coverage = 1.0;
    if (outline_fade_end > 0.0) {
        float clip_depth = center_depth;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
        clip_depth = center_depth * 2.0 - 1.0;
#endif
        vec4 view_position = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, clip_depth, 1.0);
        float view_depth = -view_position.z / view_position.w;
        if (view_depth >= outline_fade_end) {
            discard;
        }
        float fade_start = min(outline_fade_start, max(outline_fade_end - 0.01, 0.0));
        distance_coverage = 1.0 - smoothstep(fade_start, outline_fade_end, view_depth);
    }

    // Add back the finite far-plane offset so the step test is approximately
    // relative to the foreground distance throughout the perspective range.
    float perspective = abs(INV_PROJECTION_MATRIX[2].w);
    float far_offset = perspective > 0.00001
        ? abs(INV_PROJECTION_MATRIX[3].w) / perspective
        : 0.0;
    float depth_scale = max(center_depth + far_offset, 0.00001);
    float threshold = max(outline_threshold * 0.22, 0.0022);
    vec2 texel = 1.0 / vec2(textureSize(scene_depth, 0));
    float radius = max(floor(outline_width), 1.0);
    float coverage = ring_coverage(SCREEN_UV, texel * radius, center_depth, depth_scale, threshold);

    // Blend adjacent sample radii so fractional widths have antialiased
    // coverage and do not jump as the slider crosses integer pixel sizes.
    float fraction = fract(outline_width);
    if (outline_width > 1.0 && fraction > 0.0 && coverage < 0.999) {
        float outer = ring_coverage(SCREEN_UV, texel * (radius + 1.0), center_depth, depth_scale, threshold);
        coverage = mix(coverage, max(coverage, outer), fraction);
    }
    ALBEDO = outline_color.rgb;
    ALPHA = coverage * min(outline_width, 1.0) * outline_strength * outline_color.a * distance_coverage;
}
