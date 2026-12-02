shader_type particles;
render_mode disable_force;

float random_value(float seed) {
	return fract(sin(seed * 52.9827) * 43758.5469);
}

void start() {
	float seed = float(NUMBER % 1024u) + float(RANDOM_SEED % 251u);
	float angle = random_value(seed + 1.0) * TAU;
	float reach = sqrt(random_value(seed + 2.0));
	vec2 radial = vec2(cos(angle), sin(angle));
	float depth = random_value(seed + 3.0) - 0.5;
	float fringe = step(0.58, random_value(seed + 5.0));
	TRANSFORM = mat4(1.0);
	vec2 origin_spread = mix(vec2(0.27, 0.15), vec2(0.46, 0.25), fringe);
	TRANSFORM[3].xyz = vec3(radial * origin_spread, depth * 0.19) * reach;
	float rise = mix(0.055, 0.14, random_value(seed + 6.0));
	float drift = mix(0.025, 0.09, random_value(seed + 7.0));
	VELOCITY = vec3(radial.x * drift, rise, depth * 0.035);
	float size = mix(0.25, 0.39, random_value(seed + 4.0)) + fringe * 0.065;
	CUSTOM = vec4(size, 0.0, seed, fringe);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
}
