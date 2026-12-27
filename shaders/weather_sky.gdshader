// Sky3D's sky with Weather3D's clouds in place of its cumulus. WeatherClouds puts this on
// the sky's material while the weather runs. Everything but the clouds is Sky3D's own
// shader, included untouched, so its settings keep working.

shader_type sky;
render_mode use_debanding, use_half_res_pass;

// Sky3D's include ends in its own sky(), which this shader replaces. Rename it, and stand in
// for the built-ins only a real sky() may use, so the leftover function compiles unused.
#define sky sky3d_sky
#define COLOR col
#define ALPHA alpha
#define EYEDIR LIGHT0_DIRECTION
#include "res://addons/sky_3d/shaders/SkyRender.gdshaderinc"
#undef sky
#undef COLOR
#undef ALPHA
#undef EYEDIR

#include "weather_clouds.gdshaderinc"

group_uniforms ground;
uniform vec4 weather_ground_color: source_color = vec4(0.44, 0.47, 0.32, 1.0);
uniform float weather_ground_bounce = 0.0;
uniform float weather_skyline = 0.0;
// Sine of the angle the skyline reaches up to.
uniform float weather_skyline_top = 0.5;

// How sharply the ground takes over below the horizon, as in Sky3D's render_sky().
const float GROUND_EDGE = 100.0;
const float SUN_BEAM = 0.95;
const float MOON_BEAM = 0.05;

WeatherLight weather_light() {
	// Sky3D's own blend from day to night.
	float night = clamp_to_unit(0.60 - LIGHT0_DIRECTION.y);
	float day = smoothstep(-0.12, 0.25, LIGHT0_DIRECTION.y);
	bool is_sun_up = LIGHT0_DIRECTION.y > -0.08;
	WeatherLight light;
	light.direction = is_sun_up ? LIGHT0_DIRECTION : LIGHT1_DIRECTION;
	light.beam = is_sun_up
			? sun_light_color.rgb * SUN_BEAM * smoothstep(-0.08, 0.12, LIGHT0_DIRECTION.y)
			: clouds_night_color.rgb * MOON_BEAM * smoothstep(0.0, 0.2, LIGHT1_DIRECTION.y);
	light.ambient = day;
	light.night = clouds_night_color.rgb * night * (1.0 - day) * 0.35;
	return light;
}

// Light that falls on open, level ground and comes back up, by direction. The renderer's units:
// a lit surface shows its colour times the light's energy times the cosine of its angle.
vec3 ground_bounce(vec3 direction) {
	vec3 falling = LIGHT0_COLOR * LIGHT0_ENERGY * max(LIGHT0_DIRECTION.y, 0.0)
			+ LIGHT1_COLOR * LIGHT1_ENERGY * max(LIGHT1_DIRECTION.y, 0.0);
	float below = clamp_to_unit((horizon_offset - direction.y - atm_level_params.z) * GROUND_EDGE);
	return weather_ground_color.rgb * falling * weather_ground_bounce * below;
}

// Share of the sky that gets past the buildings, trees and hills around the scene, by direction.
// Below the horizon it holds back Sky3D's flat ground colour, which ground_bounce() stands in for.
float past_skyline(vec3 direction) {
	return 1.0 - weather_skyline * (1.0 - smoothstep(0.0, weather_skyline_top, direction.y));
}

void sky() {
	vec3 colour = vec3(0.0);
	float alpha = 1.0;
	if (AT_CUBEMAP_PASS) {
		// Reflections and ambient light.
		if (sky_enabled && !AT_QUARTER_RES_PASS && !AT_HALF_RES_PASS) {
			vec4 clouds = weather_render_clouds(EYEDIR, weather_light(), REFLECTION_STEPS);
			colour = render_sky(EYEDIR, EYEDIR, LIGHT0_DIRECTION, LIGHT1_DIRECTION, clouds);
			// Only here, so the sky and the ground past the edge of the world keep their look.
			colour = colour * past_skyline(EYEDIR) + ground_bounce(EYEDIR);
		}
	} else if (AT_HALF_RES_PASS) {
		// Nothing here may depend on the pixel, only on the direction: anything fixed to the
		// screen looks like patterned glass in front of the clouds when the camera turns.
		if (sky_enabled) {
			vec4 clouds = weather_render_clouds(EYEDIR, weather_light(), weather_steps);
			colour = clouds.rgb;
			alpha = clouds.a;
		}
	} else if (sky_enabled) {
		colour = render_sky(EYEDIR, EYEDIR, LIGHT0_DIRECTION, LIGHT1_DIRECTION, HALF_RES_COLOR);
	}
	COLOR = colour;
	ALPHA = alpha;
}
