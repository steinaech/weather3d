shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, shadows_disabled;

// The little crown a drop throws up where it lands: droplets flying out in arcs. Drawn on an
// upright quad that turns to the camera and stands on the surface.

uniform vec4 tint : source_color = vec4(0.85, 0.9, 0.96, 0.75);
// Metres across and up.
uniform float size = 0.16;
uniform vec2 fade = vec2(34.0, 54.0);
const int DROPLETS = 7;
const float DROPLET_RADIUS = 0.055;

varying float age;
varying float strength;
varying flat float variety;

float random(float value) {
	return fract(sin(value * 91.3458) * 47453.5453);
}

void vertex() {
	age = INSTANCE_CUSTOM.y;
	variety = INSTANCE_CUSTOM.z * 97.0 + INSTANCE_CUSTOM.w * 13.0;
	float shown = step(0.5, INSTANCE_CUSTOM.x) * step(age, 1.0);
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(cross(up, to_camera));
	float reach = size * mix(0.55, 1.3, INSTANCE_CUSTOM.w) * shown;
	vec3 world = foot + (side * (UV.x - 0.5) + up * (1.0 - UV.y)) * reach;
	strength = 1.0 - smoothstep(fade.x, fade.y, length(to_camera));
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = VIEW_MATRIX[1].xyz;
}

void fragment() {
	vec2 at = vec2(UV.x - 0.5, 1.0 - UV.y);
	// Never smaller than a pixel, or far splashes would flicker.
	float soft = max(DROPLET_RADIUS, length(fwidth(UV)) * 0.7);
	float water = 0.0;
	for (int index = 0; index < DROPLETS; index++) {
		float number = float(index) + variety;
		float outwards = (random(number) - 0.5) * 0.85;
		float upwards = mix(1.6, 3.2, random(number + 31.7));
		vec2 droplet = vec2(outwards * age, upwards * age * (1.0 - age));
		water = max(water, 1.0 - smoothstep(soft * 0.4, soft, distance(at, droplet)));
	}
	// The burst where the drop hits.
	float burst = (1.0 - smoothstep(0.0, 0.16, length(at * vec2(0.7, 1.4)))) * (1.0 - smoothstep(0.0, 0.35, age));
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
	ALPHA = tint.a * strength * max(water, burst) * (1.0 - age * age);
}

void light() {
	float onwards = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 6.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.35 + 1.6 * onwards) / PI;
}
