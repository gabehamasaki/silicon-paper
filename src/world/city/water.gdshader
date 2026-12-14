shader_type spatial;
// Calm water seen from above: two drifting wave patterns and a few bright caps.

uniform vec3 deep_color : source_color = vec3(0.11, 0.36, 0.52);
uniform vec3 shallow_color : source_color = vec3(0.25, 0.62, 0.76);
uniform vec3 foam_color : source_color = vec3(0.86, 0.95, 0.98);

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

varying vec3 world_position;

// Whole numbers, so neighbours agree exactly about the corner they share.
float corner_value(ivec2 cell) {
	uint mixed = uint(cell.x) * 1597334677u ^ uint(cell.y) * 3812015801u;
	mixed = (mixed ^ (mixed >> 15u)) * 2246822519u;
	mixed = mixed ^ (mixed >> 13u);
	return float(mixed & 65535u) / 65535.0;
}

float wave_noise(vec2 place) {
	ivec2 cell = ivec2(floor(place));
	vec2 share = smoothstep(0.0, 1.0, fract(place));
	return mix(
		mix(corner_value(cell), corner_value(cell + ivec2(1, 0)), share.x),
		mix(corner_value(cell + ivec2(0, 1)), corner_value(cell + ivec2(1, 1)), share.x), share.y
	);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 place = world_position.xz;
	// Bending the pattern hides the grid the noise is made of.
	vec2 bend = vec2(
		wave_noise(place * 0.31 + vec2(TIME * 0.07, 3.7)), wave_noise(place.yx * 0.27 + vec2(9.2, -TIME * 0.06))
	) - 0.5;
	vec2 bent = TURN * (place + bend * 2.5);
	float broad = wave_noise(bent * 0.12 + vec2(TIME * 0.05, TIME * 0.03));
	float middle = wave_noise(TURN * bent * 0.42 + vec2(-TIME * 0.12, TIME * 0.08));
	float fine = wave_noise(bent * vec2(0.8, 1.5) + vec2(TIME * 0.2, TIME * 0.14));
	float height = broad * 0.4 + middle * 0.35 + fine * 0.25;
	// Thin bright lines where the surface passes one height.
	float caps = (1.0 - smoothstep(0.0, 0.016, abs(height - 0.6))) * smoothstep(0.5, 0.8, middle);
	ALBEDO = mix(mix(deep_color, shallow_color, smoothstep(0.2, 0.8, height)), foam_color, caps * 0.35);
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
}
