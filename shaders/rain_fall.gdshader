shader_type particles;
// WeatherRain moves and hides the drops itself, so Godot's own motion stays out of it.
render_mode disable_force, disable_velocity;

// Raindrops around the camera, which the emitter sits on. Each drop keeps to a box of its own size, from
// a small one to box_size, and comes back in on the other side when it leaves it. So rain fills the
// view whichever way the camera looks and however fast it moves, and thins out with distance. Drops under a
// roof or in the ground are hidden: the collision heightfield counts everything below the highest
// surface as inside it.
// CUSTOM: x is how clearly the drop shows, y its speed, z its place in the queue as rain gets harder, w its size.

uniform vec3 box_size = vec3(68.0, 40.0, 68.0);
// The smallest box, as a share of box_size. Smaller packs more of the rain close to the camera.
uniform float nearest_box : hint_range(0.05, 1.0) = 0.25;
// Where the camera looks, level and at most 1 long, and how many metres each box reaches behind it.
uniform vec3 ahead;
uniform float behind = 6.0;
// Drops fade in over this share of the way from their box's edge to its middle, but no more metres than
// widest_fade.
uniform float edge_fade : hint_range(0.01, 1.0) = 0.3;
uniform float widest_fade = 4.0;
uniform vec3 fall_velocity = vec3(0.0, -12.0, 0.0);
uniform float speed_variation : hint_range(0.0, 1.0) = 0.15;
uniform float rain : hint_range(0.0, 1.0) = 1.0;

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

// The drop's own box, as a share of box_size.
float box_share(uint number) {
	uint state = number * 7919u + 17u;
	// The root gives large boxes more of the drops, as they have far more room to fill.
	return mix(nearest_box, 1.0, sqrt(random(state)));
}

// From the camera to the middle of a box this wide.
vec3 lead(float width) {
	return ahead * max(width * 0.5 - behind, 0.0);
}

void start() {
	uint state = NUMBER + RANDOM_SEED;
	float share = box_share(NUMBER);
	vec3 place = vec3(random(state), random(state), random(state)) - 0.5;
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + lead(box_size.x * share) + place * box_size * share;
	CUSTOM = vec4(0.0, random(state), random(state), random(state));
}

void process() {
	float share = box_share(NUMBER);
	vec3 box = box_size * share;
	vec3 centre = EMISSION_TRANSFORM[3].xyz + lead(box.x);
	vec3 moved = TRANSFORM[3].xyz + fall_velocity * mix(1.0 - speed_variation, 1.0 + speed_variation, CUSTOM.y) * DELTA;
	vec3 wrapped = mod(moved - centre + box * 0.5, box) - box * 0.5 + centre;
	// What it hits in its new place is only known next frame.
	bool jumped = distance(wrapped, moved) > 0.5;
	TRANSFORM[3].xyz = wrapped;
	vec3 inside = (box * 0.5 - abs(wrapped - centre)) / min(box * 0.5 * edge_fade, vec3(widest_fade));
	float clearness = smoothstep(0.0, 1.0, min(inside.x, min(inside.y, inside.z)));
	CUSTOM.x = CUSTOM.z < rain && !COLLIDED && !jumped ? clearness : 0.0;
}
