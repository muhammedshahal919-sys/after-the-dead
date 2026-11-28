shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 world_position;

float cell_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz * 0.72;
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float tile = cell_hash(cell);
	float edge = min(min(local.x, 1.0 - local.x), min(local.y, 1.0 - local.y));
	float seam = 1.0 - smoothstep(0.018, 0.075, edge);
	float grain = cell_hash(floor(world_position.xz * 9.0)) * 0.10;
	vec3 stone_a = vec3(0.20, 0.19, 0.19);
	vec3 stone_b = vec3(0.31, 0.27, 0.24);
	vec3 stone = mix(stone_a, stone_b, tile * 0.78 + grain);
	stone = mix(stone, vec3(0.065, 0.07, 0.085), seam * 0.5);
	ALBEDO = stone;
	ROUGHNESS = 0.94;
	METALLIC = 0.015;
}
