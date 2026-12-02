shader_type particles;
render_mode disable_force, disable_velocity;

uniform float segment_length = 4.0;

// Each axial position owns a core particle and two outer filaments.
// The emitter must contain 64 positions * 3 layers.
const uint LAYER_COUNT = 3u;
const float POSITION_COUNT = 64.0;

void anchor_particle(uint index, out mat4 transform, out vec4 payload) {
	float span = max(segment_length, 0.001);
	float distance_along = (float(index / LAYER_COUNT) + 0.5) * span / POSITION_COUNT;
	transform = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, -distance_along, 1.0));
	payload = vec4(distance_along, span, float(index % LAYER_COUNT), 0.0);
}

void start() {
	anchor_particle(INDEX, TRANSFORM, CUSTOM);
}

void process() {
	anchor_particle(INDEX, TRANSFORM, CUSTOM);
}
