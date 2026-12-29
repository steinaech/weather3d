shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, shadows_disabled;

// A falling drop as a camera sees it: a thin streak along the way it moves past the lens while the
// shutter is open. A moving camera therefore sees rain slant towards it. Streaks are lit by what is
// around them, so rain is faint in the dark and sparkles in headlights and under street lamps.

uniform vec4 tint : source_color = vec4(0.82, 0.88, 0.95, 0.5);
// Metres.
uniform float drop_width = 0.006;
// Streaks are never drawn thinner than this many pixels; they fade instead, down to least_cover.
uniform float least_pixels = 1.5;
uniform float least_cover : hint_range(0.0, 1.0) = 0.5;
// Streaks grow longer beyond this many metres, so far rain still reads as rain and not as specks.
uniform float stretch_from = 12.0;
// Seconds the shutter is open, and the longest streak in metres.
uniform float exposure = 0.03;
uniform float longest = 0.9;
uniform float near_hide = 0.5;
uniform float near_fade = 2.5;
// Set by WeatherRain.
uniform vec3 fall_velocity = vec3(0.0, -12.0, 0.0);
uniform vec3 camera_velocity = vec3(0.0);

varying float strength;

void vertex() {
	vec3 head = MODEL_MATRIX[3].xyz;
	vec3 streak = (fall_velocity - camera_velocity) * exposure;
	float streak_length = max(length(streak), 0.001);
	vec3 along = streak / streak_length;
	streak_length = min(streak_length, longest) * mix(0.7, 1.2, INSTANCE_CUSTOM.y);
	vec3 to_camera = CAMERA_POSITION_WORLD - head;
	vec3 side = normalize(cross(along, to_camera));
	float width = drop_width * mix(0.6, 1.5, INSTANCE_CUSTOM.w);
	float away = length(to_camera);
	streak_length *= max(away / stretch_from, 1.0);
	float pixel = 2.0 * away / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float drawn = max(width, pixel * least_pixels);

	strength = max(width / drawn, least_cover) * smoothstep(near_hide, near_fade, away);
	strength *= INSTANCE_CUSTOM.x;

	float shown = step(0.001, INSTANCE_CUSTOM.x);
	vec3 world = head - along * streak_length * UV.y * shown + side * (UV.x - 0.5) * drawn * shown;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// Lit from above, whichever way the streak faces.
	NORMAL = VIEW_MATRIX[1].xyz;
}

void fragment() {
	float across = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.0);
	float ends = smoothstep(0.0, 0.15, UV.y) * (1.0 - smoothstep(0.35, 1.0, UV.y));
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
	ALPHA = tint.a * strength * across * ends;
}

void light() {
	// Water throws most light onwards, so rain is brightest in front of a lamp.
	float onwards = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 6.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.35 + 1.6 * onwards) / PI;
}
