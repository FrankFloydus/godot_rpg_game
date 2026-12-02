shader_type spatial;

#include "res://addons/godot-dismemberment/effects/projection/blood_projected_decals.gdshaderinc"

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stone_roughness_amount : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform vec4 stone_tint : source_color = vec4(1.0);
uniform float stone_metallic : hint_range(0.0, 1.0);
uniform float world_texture_scale : hint_range(0.0, 2.0);
uniform bool use_vertex_tint = false;
uniform bool world_aligned_stone = false;

group_uniforms Normal;
uniform sampler2D stone_normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stone_normal_strength : hint_range(0.0, 2.0, 0.01) = 1.0;
group_uniforms;

varying vec3 receiver_position;
varying mat3 receiver_normal_to_view;
varying vec2 world_floor_position;

void vertex() {
    receiver_position = VERTEX;
    receiver_normal_to_view = MODELVIEW_NORMAL_MATRIX;
    world_floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec3 stone_apply_normal(vec3 base_normal, vec3 view_position, vec2 tile_uv) {
    vec2 uv_dx = dFdx(tile_uv);
    vec2 uv_dy = dFdy(tile_uv);
    vec3 position_dx = dFdx(view_position);
    vec3 position_dy = dFdy(view_position);
    vec2 normal_xy = texture(stone_normal_map, tile_uv).rg * 2.0 - 1.0;

    // The fallback flat normal uses 8-bit channels, so 0.5 is quantized.
    if (max(abs(normal_xy.x), abs(normal_xy.y)) <= 0.004) {
        return base_normal;
    }

    // Projected UVs can collapse on surfaces perpendicular to the XZ plane.
    float uv_det = uv_dx.x * uv_dy.y - uv_dx.y * uv_dy.x;
    if (abs(uv_det) <= 0.00001 * length(uv_dx) * length(uv_dy)) {
        return base_normal;
    }

    vec3 normal = normalize(base_normal);
    vec3 tangent = (position_dx * uv_dy.y - position_dy * uv_dx.y) * sign(uv_det);
    vec3 along_v = (position_dy * uv_dx.x - position_dx * uv_dy.x) * sign(uv_det);
    tangent -= normal * dot(normal, tangent);
    if (dot(tangent, tangent) == 0.0) {
        return base_normal;
    }
    tangent = normalize(tangent);

    // The green channel of an OpenGL-style normal points toward decreasing V.
    vec3 bitangent = cross(normal, tangent);
    if (dot(bitangent, along_v) > 0.0) {
        bitangent = -bitangent;
    }

    float normal_z = sqrt(max(0.0, 1.0 - dot(normal_xy, normal_xy)));
    vec3 detail = tangent * normal_xy.x + bitangent * normal_xy.y;
    return normalize(normal * normal_z + detail * stone_normal_strength);
}

void fragment() {
    vec2 tile_uv = UV;
    if (world_texture_scale > 0.0) {
        vec2 stone_position = world_aligned_stone
            ? world_floor_position
            : receiver_position.xz * vec2(1.0, -1.0);
        tile_uv = stone_position * world_texture_scale;
    }

    ALBEDO = texture(stone_albedo, tile_uv).rgb * stone_tint.rgb;
    if (use_vertex_tint) {
        ALBEDO *= COLOR.rgb;
    }

    ROUGHNESS = texture(stone_roughness, tile_uv).r * stone_roughness_amount;
    METALLIC = stone_metallic;
    SPECULAR = 0.5;

    if (stone_normal_strength > 0.0) {
        NORMAL = stone_apply_normal(NORMAL, VERTEX, tile_uv);
    }

    blood_apply_projected_decals(receiver_position, receiver_normal_to_view,
        ALBEDO, NORMAL, ROUGHNESS, METALLIC, SPECULAR, AO);
}