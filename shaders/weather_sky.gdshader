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

void sky() {
	vec3 colour = vec3(0.0);
	float alpha = 1.0;
	if (AT_CUBEMAP_PASS) {
		// Reflections and ambient light.
		if (sky_enabled && !AT_QUARTER_RES_PASS && !AT_HALF_RES_PASS) {
			vec4 clouds = weather_render_clouds(EYEDIR, weather_light(), REFLECTION_STEPS);
			colour = render_sky(EYEDIR, EYEDIR, LIGHT0_DIRECTION, LIGHT1_DIRECTION, clouds);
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
