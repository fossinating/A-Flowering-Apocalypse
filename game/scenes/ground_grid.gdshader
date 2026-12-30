shader_type spatial;
// 1 m checks with a line every 10 m, so speed is easy to see.

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tile = floor(world.xz);
	float odd = mod(tile.x + tile.y, 2.0);
	vec3 grass = mix(vec3(0.20, 0.34, 0.15), vec3(0.24, 0.39, 0.18), odd);
	bool line = any(lessThan(mod(world.xz, 10.0), vec2(0.12)));
	ALBEDO = line ? vec3(0.5, 0.55, 0.4) : grass;
	ROUGHNESS = 1.0;
}
