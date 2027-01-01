shader_type spatial;
// The biome's colour (the vertex colour), broken up into patches so that you can
// see yourself move over it, with the roads on top. UV is how many metres it is to
// the middle of the nearest kept road (x) and overgrown one (y).

uniform vec3 road_colour;
uniform vec3 overgrown_colour;
uniform float half_width;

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
	float ragged = (coarse - 0.5) * 1.5;
	float weeds = step(0.45, random(floor(world.xz) + 9.0)); // grass over the rest
	colour = mix(colour, overgrown_colour, weeds * (1.0 - smoothstep(-0.3, 0.3, UV.y + ragged - half_width)));
	colour = mix(colour, road_colour, 1.0 - smoothstep(-0.2, 0.2, UV.x + ragged * 0.3 - half_width));
	if (!OUTPUT_IS_SRGB) { // the Compatibility renderer wants it as it is
		colour = pow(colour, vec3(2.2));
	}
	ALBEDO = colour * shade;
	ROUGHNESS = 1.0;
}
