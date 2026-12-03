shader_type spatial;

varying vec3 world_point;
varying vec3 coal_point;

float cell_hash(vec3 cell) {
	vec3 value = fract(cell * 0.1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

void vertex() {
	coal_point = VERTEX;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float carbon = cell_hash(floor(world_point * 435.0));
	float ash = cell_hash(floor(world_point * 85.0));
	ALBEDO = mix(vec3(0.026, 0.020, 0.018), vec3(0.083, 0.073, 0.064), carbon * ash);
	ROUGHNESS = 0.96;
	SPECULAR = 0.12;

	// Broad dull-red thermal areas keep the crack accents tied to the fuel mass.
	float sheltered = 1.0 - smoothstep(-0.030, 0.030, coal_point.y);
	float heat = 0.87 + 0.13 * sin(TIME * 3.2 + ash * 6.28);
	float glow = smoothstep(0.31, 0.89, ash) * sheltered * carbon;
	float irregularity = sin(world_point.z * 57.0) * 0.48 + sin(world_point.x * 91.0) * 0.32;
	float seam = abs(fract(dot(world_point, vec3(18.0, 27.0, 23.0)) + irregularity) - 0.5);
	float crack = (1.0 - smoothstep(0.014, 0.056, seam)) * smoothstep(0.27, 0.87, ash);
	EMISSION = vec3(0.072, 0.011, 0.0027) * heat * glow
		+ vec3(0.41, 0.070, 0.013) * heat * crack * sheltered;
}
