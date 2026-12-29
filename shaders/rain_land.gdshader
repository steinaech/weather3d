shader_type particles;
render_mode disable_force, disable_velocity;

// Where raindrops land: each particle picks a spot around the camera, which the
// emitter sits on, more often close by than far off. It is lifted from below onto
// the highest surface there, which the collision heightfield knows. Roofs keep what is under them dry.
// CUSTOM: x is 1 once it has landed (-1 if it can't), y its age from 0 to 1, z its place in the
// queue as rain gets harder, w its size.

uniform float area = 60.0;
// The smallest square spots are picked from, as a share of area.
uniform float nearest_area : hint_range(0.05, 1.0) = 0.25;
// Where the camera looks, level and at most 1 long, and how many metres each square reaches behind it.
uniform vec3 ahead;
uniform float behind = 6.0;
// Metres below the emitter to start from. Must be inside the heightfield.
uniform float depth = 25.0;
uniform float rain : hint_range(0.0, 1.0) = 1.0;
// Surfaces steeper than this (1 is level) get no splashes.
uniform float least_level : hint_range(0.0, 1.0) = 0.6;

uint scramble(uint value) {
	value = (value ^ 61u) ^ (value >> 16u);
	value *= 9u;
	value ^= value >> 4u;
	value *= 0x27d4eb2du;
	return value ^ (value >> 15u);
}

float random(inout uint state) {
	state = scramble(state);
	return float(state) / 4294967295.0;
}

void start() {
	uint state = RANDOM_SEED + NUMBER * 7919u;
	vec2 place = vec2(random(state), random(state)) - 0.5;
	float width = area * mix(nearest_area, 1.0, random(state));
	vec3 lead = ahead * max(width * 0.5 - behind, 0.0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + lead + vec3(place.x, 0.0, place.y) * width - vec3(0.0, depth, 0.0);
	CUSTOM = vec4(0.0, 0.0, random(state), random(state));
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	if (CUSTOM.x == 0.0 && COLLIDED) {
		// Godot gives a heightfield's normal pointing down, and its depth negative to match.
		vec3 up = COLLISION_NORMAL * sign(COLLISION_NORMAL.y);
		if (up.y < least_level || CUSTOM.z > rain) {
			CUSTOM.x = -1.0;
		} else {
			TRANSFORM[3].y += COLLISION_DEPTH / COLLISION_NORMAL.y;
			vec3 side = normalize(cross(up, vec3(0.0, 0.0, 1.0)));
			TRANSFORM[0].xyz = side;
			TRANSFORM[1].xyz = up;
			TRANSFORM[2].xyz = cross(side, up);
			CUSTOM.x = 1.0;
		}
	}
}
