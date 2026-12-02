shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform bool trail = false;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
	if (trail) {
		float age = clamp(VERTEX.y / 1.05 + 0.5, 0.0, 1.0);
		VERTEX.x += sin(age * 5.0 + TIME * 11.0) * age * 0.06;
		VERTEX.z += cos(age * 7.0 - TIME * 9.0) * age * 0.04;
	} else {
		vec3 rock = normalize(VERTEX);
		float bulge = sin(rock.x * 11.0 - rock.z * 7.0)
			* cos(rock.y * 8.0 + rock.z * 5.0);
		VERTEX *= 0.93 + 0.20 * bulge;
		VERTEX.x *= 1.10;
	}
}

void fragment() {
	if (trail) {
		float age = clamp(local_point.y / 1.05 + 0.5, 0.0, 1.0);
		float strength = pow(1.0 - age, 1.85);
		float silhouette = smoothstep(0.06, 0.77, dot(normalize(NORMAL), VIEW));
		float strands = 0.55 + 0.43 * sin(UV.x * TAU * 6.0 + age * 9.0 + TIME * 14.0);
		vec3 fire = mix(vec3(0.68, 0.11, 0.021), vec3(1.0, 0.57, 0.22), strength);
		ALBEDO = fire;
		EMISSION = fire * strength * 0.75;
		ALPHA = strength * silhouette * (0.32 + 0.44 * strands);
	} else {
		vec3 rock = normalize(local_point);
		float grain = sin(dot(rock, vec3(25.0, 46.0, 32.0)))
			* cos(dot(rock, vec3(41.0, 31.0, 24.0)));
		float fault = abs(sin(dot(rock, vec3(8.7, 12.6, 10.1))
			+ sin(dot(rock, vec3(7.5, -12.0, 5.1))) * 0.88 + grain * 0.27));
		float fracture = (1.0 - smoothstep(0.045, 0.26, fault))
			* smoothstep(-0.54, 0.25, sin(dot(rock, vec3(13.0, -9.0, 7.0))));
		float glow = max(fracture, 0.34 * (1.0 - smoothstep(0.03, 0.54, fault)));
		vec3 ash = mix(vec3(0.042, 0.029, 0.031), vec3(0.21, 0.105, 0.064), grain * 0.30 + 0.32);
		vec3 ember = mix(vec3(0.81, 0.16, 0.026), vec3(1.0, 0.69, 0.32), fracture);
		ALBEDO = mix(ash, ember, glow);
		EMISSION = ember * glow * 1.22;
		ALPHA = 1.0;
	}
}
