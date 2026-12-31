shader_type spatial;
// The biome's colour (the vertex colour), broken up into patches so that you can
// see yourself move over it.

varying vec3 world;

float random(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fine = random(floor(world.xz * 2.0));
	float coarse = random(floor(world.xz / 2.0) + 50.0);
	float near = 1.0 - smoothstep(20.0, 70.0, length(VERTEX)); // no shimmer far off
	float shade = 1.0 + (fine - 0.5) * 0.22 * near + (coarse - 0.5) * 0.12;
	vec3 colour = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) { // the Compatibility renderer wants it as it is
		colour = pow(colour, vec3(2.2));
	}
	ALBEDO = colour * shade;
	ROUGHNESS = 1.0;
}
