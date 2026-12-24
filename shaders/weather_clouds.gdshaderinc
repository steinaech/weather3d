// Weather3D's clouds: a layer overhead whose shape follows the weather, and a thunderstorm
// that can stand on the horizon. Both are raymarched through 3D noise and lit by the sun,
// the sky and lightning. Distances are metres around the camera; +Y is up.
//
// Included by weather_sky.gdshader, which supplies Sky3D's sun and night colours.

group_uniforms weather_layer;
uniform sampler3D weather_shape_noise : repeat_enable, filter_linear;
uniform sampler3D weather_billow_noise : repeat_enable, filter_linear;
// How far the wind has carried the clouds.
uniform vec2 weather_drift = vec2(0.0);
uniform float weather_coverage = 0.4;
uniform float weather_base = 1200.0;
uniform float weather_thickness = 900.0;
// 0 is a smooth sheet, 1 is heaped cauliflower clouds.
uniform float weather_billow = 1.0;
// How far lumps hang below the base, as a share of the thickness.
uniform float weather_relief = 0.0;
uniform float weather_brightness = 1.0;
// 0 rounds clouds into simple shapes, 1 breaks up their edges.
uniform float weather_detail = 1.0;
uniform int weather_steps = 64;

group_uniforms weather_distant_storm;
uniform float weather_storm = 0.0;
uniform vec2 weather_storm_position = vec2(0.0, -28000.0);

group_uniforms weather_flash;
uniform vec3 weather_flash_position = vec3(0.0);
uniform vec3 weather_flash_light = vec3(0.0);
uniform float weather_flash_radius = 2500.0;

const float PLANET_RADIUS = 6371000.0;
const float OPAQUE = 0.98;
// Sunlight fainter than this is not worth working out.
const float DARK = 0.01;
const int REFLECTION_STEPS = 16;
const int SUN_STEPS = 4;
// Rays look for a cloud in long strides, find its surface by halving the last one, then go on
// from there in short strides that grow. Sampling from the surface itself is what keeps the
// clouds free of contour lines.
const float SEARCH_SHARE = 0.5; // of the steps, if the ray meets nothing
const int SURFACE_STEPS = 5;
const float FIRST_STRIDE = 0.2; // in optical depth, at full density
const float STRIDE_GROWTH = 1.12;
// Strides are never shorter than this share of the distance, where it would not show.
const float STRIDE_PER_METRE = 0.004;
// Clear samples in a row before a ray goes back to searching.
const int CLEAR_STEPS = 4;

// Sizes one repeat of the noise covers.
const float MAP_SIZE = 21000.0;
const float SHAPE_SIZE = 9500.0;
const float BILLOW_SIZE = 4300.0;
const float DETAIL_SIZE = 1150.0;
const float WISP_SIZE = 310.0;
const float LUMP_SIZE = 8200.0;
const float SMALL_LUMP_SIZE = 3100.0;

// Fine detail fades out between these distances, where it is smaller than a pixel.
const float DETAIL_FADE_START = 12000.0;
const float DETAIL_FADE_END = 30000.0;
const float WISP_FADE_START = 3000.0;
const float WISP_FADE_END = 12000.0;

const float LAYER_EXTINCTION = 0.0075;
// How abruptly clouds end at their edges, heaped ones and flat ones.
const float HEAP_SHARPNESS = 3.0;
const float SHEET_SHARPNESS = 1.0;
// How deep fine detail bites into the clouds, and the light left where it does.
const float DETAIL_BITE = 0.6;
const float CREASE_LIGHT = 0.45;
const float WISP_SHARE = 0.4;
const float LAYER_HAZE_DISTANCE = 26000.0;
// How fast daylight from above dies inside the cloud, per metre.
const float LAYER_SKY_ABSORPTION = 0.0011;

const float SHEET_VISIBLE_DEPTH = 900.0;
// A closed sheet is this much thinner to look into, which softens its lumps.
const float SHEET_SOFTNESS = 0.6;
const float SHEET_SUN_DEPTH = 1200.0;
// How strongly hollows in the underside glow, for each unit of relief.
const float HOLLOW_LIGHT = 1.5;

const float STORM_BASE = 1000.0;
const float STORM_TOP = 10500.0;
const float STORM_REACH = 13500.0;
const float STORM_EXTINCTION = 0.0035;
const float STORM_BILLOW_SIZE = 15000.0;
const float STORM_DETAIL_SIZE = 5200.0;
const float STORM_WISP_SIZE = 1700.0;
const float STORM_RAIN_EXTINCTION = 0.0006;
const float STORM_RAIN_REACH = 9000.0;

// Sunlight on the storm compared with the clouds overhead.
const float STORM_SUN = 0.85;
// Light left in the creases between the storm's billows.
const float STORM_CREASE_LIGHT = 0.4;

const vec3 SKY_LIGHT = vec3(0.60, 0.70, 0.86);
const vec3 DEEP_CLOUD = vec3(0.155, 0.175, 0.21);
const vec3 STORM_SHADOW = vec3(0.05, 0.07, 0.105);
const vec3 STORM_RAIN = vec3(0.12, 0.16, 0.215);

struct WeatherLight {
	vec3 direction; // toward the sun, or the moon at night
	vec3 beam;      // light straight from it
	float ambient;  // brightness of the sky around, 0 to 1
	vec3 night;     // what is left when there is no daylight
};

float weather_remap(float value, float low, float high) {
	return clamp((value - low) / max(high - low, 0.0001), 0.0, 1.0);
}

// 0 for separate clouds, 1 once they have closed into one sheet.
float weather_sheet() {
	return smoothstep(0.75, 0.98, weather_coverage);
}

float weather_forward_scatter(float mu) {
	// Bright rims toward the light, even light elsewhere.
	const float G = 0.6;
	float rim = (1.0 - G * G) / pow(1.0 + G * G - 2.0 * G * mu, 1.5);
	return mix(0.85, rim, 0.18);
}

vec3 weather_flash_at(vec3 pos) {
	if (AT_CUBEMAP_PASS) {
		// The cubemap is spread over several frames, so a flash would linger in it.
		return vec3(0.0);
	}
	vec3 away = (pos - weather_flash_position) / weather_flash_radius;
	float squared = dot(away, away);
	return weather_flash_light / (1.0 + squared * squared);
}

// The layer overhead ---------------------------------------------------------------------

// The underside of the clouds: 0 where it is hollow, 1 where a heavy lump hangs down.
float weather_lump(vec2 field, float map) {
	float large = texture(weather_billow_noise, vec3(field.x, 900.0, field.y) / LUMP_SIZE).r;
	float small = texture(weather_billow_noise, vec3(field.x, 400.0, field.y) / SMALL_LUMP_SIZE).r;
	return smoothstep(0.32, 0.78, large * 0.5 + small * 0.25 + map * 0.25);
}

// Density at a point, the share of the daylight above that gets down to it, and how much
// light its creases hold back (1 is none).
// `along` is how far away it is; negative leaves the fine detail out.
float weather_layer_density(vec3 pos, float along, out float sky_share, out float crease) {
	crease = 1.0;
	vec3 field = vec3(pos.x - weather_drift.x, pos.y, pos.z - weather_drift.y);
	float map = texture(weather_shape_noise, vec3(field.xz / MAP_SIZE, 0.37).xzy).r;
	float height = (pos.y - weather_base) / weather_thickness;
	float lump = weather_relief > 0.0 ? weather_lump(field.xz, map) : 1.0;
	height -= weather_relief * (1.0 - lump);

	float sheet = weather_sheet();
	float cover = weather_remap(map, 0.80 - weather_coverage * 0.75, 1.02 - weather_coverage * 0.6);
	cover = max(cover, sheet);
	// Heaped clouds grow taller where there is more of them.
	float top = mix(1.0, mix(0.25, 1.0, cover), weather_billow * (1.0 - sheet));
	sky_share = exp(-max(top - height, 0.0) * weather_thickness * LAYER_SKY_ABSORPTION);
	// Daylight gets through where the clouds are hollow, however deep they are.
	float hollow = (1.0 - lump) * (1.0 - lump);
	sky_share = mix(sky_share, 1.0, hollow * min(weather_relief * HOLLOW_LIGHT, 1.0));
	if (height <= 0.0 || height >= top || cover <= 0.0) {
		return 0.0;
	}
	float profile = smoothstep(0.0, 0.10, height) * (1.0 - smoothstep(top * 0.55, top, height));
	float shape = texture(weather_shape_noise, field / SHAPE_SIZE).r;
	float billow = texture(weather_billow_noise, field / BILLOW_SIZE).r;
	shape = mix(shape, billow * 0.75 + shape * 0.25, weather_billow * 0.8);
	float density = weather_remap(shape * mix(1.0, 0.85, sheet) + cover * 0.55 + sheet * 0.35, 1.0 - profile * 0.35, 1.25) * profile;
	float fine = along < 0.0 ? 0.0 : 1.0 - smoothstep(DETAIL_FADE_START, DETAIL_FADE_END, along);
	if (fine > 0.0 && density > 0.0) {
		float detail = texture(weather_billow_noise, field / DETAIL_SIZE).r;
		float wisps = WISP_SHARE * (1.0 - smoothstep(WISP_FADE_START, WISP_FADE_END, along));
		if (wisps > 0.0) {
			detail = mix(detail, texture(weather_billow_noise, field / WISP_SIZE).r, wisps);
		}
		detail = smoothstep(0.2, 0.85, detail);
		float strength = fine * weather_detail * weather_billow * (1.0 - sheet * 0.25);
		density = weather_remap(density, (1.0 - detail) * DETAIL_BITE * strength, 1.0);
		crease = mix(1.0, mix(CREASE_LIGHT, 1.0, detail), strength);
	}
	density = min(density * mix(SHEET_SHARPNESS, HEAP_SHARPNESS, weather_billow * (1.0 - sheet)), 1.0);
	return density;
}

float weather_sun_through_layer(vec3 pos, vec3 toward) {
	float stride = weather_thickness * 0.16;
	float blocked = 0.0;
	float unused;
	for (int i = 0; i < SUN_STEPS; i++) {
		pos += toward * stride;
		blocked += weather_layer_density(pos, -1.0, unused, unused) * stride;
		stride *= 1.5;
	}
	float thickness = blocked * LAYER_EXTINCTION;
	// The second term stands in for light bouncing around inside the cloud.
	return max(exp(-thickness), 0.32 * exp(-thickness * 0.22));
}

// Distance along the ray to a height above the curved ground.
float weather_distance_to(float height, float rise) {
	float b = PLANET_RADIUS * rise;
	return -b + sqrt(b * b + 2.0 * PLANET_RADIUS * height + height * height);
}

vec3 weather_layer_point(vec3 dir, float along) {
	vec3 pos = dir * along;
	// Straight-line height plus the ground dropping away below the ray.
	pos.y += along * along * (1.0 - dir.y * dir.y) / (2.0 * PLANET_RADIUS);
	return pos;
}

vec4 weather_render_layer(vec3 dir, WeatherLight light, int steps) {
	float rise = max(dir.y, 0.0);
	float near = weather_distance_to(weather_base, rise);
	float sheet = weather_sheet();
	// A closed sheet is opaque a little above its underside, so nothing deeper is sampled.
	float depth = weather_thickness * (1.0 + weather_relief);
	depth = mix(depth, min(depth, weather_thickness * weather_relief + SHEET_VISIBLE_DEPTH), sheet);
	float far = weather_distance_to(weather_base + depth, rise);
	float haze = exp(-pow(near / LAYER_HAZE_DISTANCE, 2.0));
	far = min(far, near + weather_thickness * 7.0);

	float scatter = weather_forward_scatter(dot(dir, light.direction));
	// Little sun gets through a closed sheet, and less the deeper it is.
	float sun_share = mix(1.0, 0.3 * exp(-weather_thickness / SHEET_SUN_DEPTH), sheet);
	vec3 beam = light.beam * weather_brightness * scatter * sun_share;
	bool has_sun = max(beam.r, max(beam.g, beam.b)) > DARK;
	vec3 deep = DEEP_CLOUD * light.ambient * weather_brightness + light.night;
	vec3 open = SKY_LIGHT * light.ambient * weather_brightness + light.night;
	vec3 colour = vec3(0.0);
	float extinction = LAYER_EXTINCTION * mix(1.0, SHEET_SOFTNESS, sheet);
	float through = 1.0;
	if (haze > 0.004) {
		float search_stride = (far - near) / (float(steps) * SEARCH_SHARE);
		float first_stride = max(FIRST_STRIDE / extinction, near * STRIDE_PER_METRE);
		float stride = first_stride;
		float along = near;
		float clear_until = near;
		int clear_steps = CLEAR_STEPS;
		float sky_share;
		float crease;
		for (int i = 0; i < steps && along < far; i++) {
			if (clear_steps >= CLEAR_STEPS) {
				if (weather_layer_density(weather_layer_point(dir, along), -1.0, sky_share, crease) <= 0.0) {
					clear_until = along;
					along += search_stride;
					continue;
				}
				for (int j = 0; j < SURFACE_STEPS; j++) {
					float middle = mix(clear_until, along, 0.5);
					if (weather_layer_density(weather_layer_point(dir, middle), -1.0, sky_share, crease) > 0.0) {
						along = middle;
					} else {
						clear_until = middle;
					}
				}
				clear_steps = 0;
				stride = first_stride;
			}
			vec3 pos = weather_layer_point(dir, along + stride * 0.5);
			float density = weather_layer_density(pos, along, sky_share, crease);
			float covered = stride;
			along += stride;
			stride *= STRIDE_GROWTH;
			if (density <= 0.0) {
				clear_steps++;
				clear_until = along;
				continue;
			}
			clear_steps = 0;
			float absorbed = 1.0 - exp(-density * extinction * covered);
			vec3 lit = mix(deep, open, sky_share);
			if (has_sun) {
				lit += beam * weather_sun_through_layer(pos, light.direction);
			}
			lit *= crease;
			// Lumps nearer the ground stay darker, so a flash shows the shape of the clouds.
			lit += weather_flash_at(pos) * mix(0.3, 1.0, sky_share);
			colour += lit * absorbed * through;
			through *= 1.0 - absorbed;
			if (through < 1.0 - OPAQUE) {
				break;
			}
		}
	}
	float alpha = 1.0 - through;
	vec3 straight = alpha > 0.0 ? colour / alpha : open;
	// Far clouds melt into the haze; a closed sheet goes on to the horizon.
	vec3 distant = mix(deep, open, exp(-weather_thickness * 0.5 * LAYER_SKY_ABSORPTION)) + weather_flash_at(dir * near) * 0.6;
	straight = mix(straight, distant, (1.0 - haze) * sheet);
	alpha = mix(alpha * haze, 1.0, (1.0 - haze) * sheet);
	return vec4(straight, alpha * smoothstep(-0.01, 0.01, dir.y));
}

// A thunderstorm on the horizon ------------------------------------------------------------

// One tower: narrow in the middle, spreading into an anvil where it meets the stratosphere.
float weather_tower(vec2 from_centre, float height, float radius, float top) {
	float level = height / top;
	float width = radius * mix(1.0, 0.72, smoothstep(0.0, 0.55, level));
	width += radius * 1.7 * smoothstep(0.74, 0.93, level);
	float cap = 1.0 - smoothstep(0.90, 1.0, level);
	return (1.0 - length(from_centre) / width) * cap + min(cap - 1.0, 0.0);
}

// Density at a point, and how lit it is by the open sky: least in the creases.
float weather_storm_density(vec3 pos, bool fine, out float open_share) {
	open_share = 1.0;
	vec2 centre = pos.xz - weather_storm_position;
	vec2 out_dir = normalize(weather_storm_position);
	vec2 local = vec2(dot(centre, vec2(-out_dir.y, out_dir.x)), dot(centre, out_dir));
	float level = (pos.y - STORM_BASE) / (STORM_TOP - STORM_BASE);
	if (level <= 0.0 || level >= 1.0) {
		return 0.0;
	}
	float body = weather_tower(local, level, 4300.0, 1.0);
	body = max(body, weather_tower(local - vec2(5600.0, 900.0), level, 3300.0, 0.66));
	body = max(body, weather_tower(local - vec2(-6000.0, -700.0), level, 3000.0, 0.46));
	// The dark shelf they all rise from.
	body = max(body, (1.0 - length(local * vec2(1.0, 1.4)) / 11500.0) * 1.1 - smoothstep(0.10, 0.34, level) * 1.2);
	if (body < -0.45) {
		return 0.0;
	}
	float anvil = smoothstep(0.70, 0.88, level);
	float billow = texture(weather_billow_noise, pos / STORM_BILLOW_SIZE).r;
	body += (billow - mix(0.42, 0.55, smoothstep(0.1, 0.6, level))) * mix(0.85, 0.22, anvil);
	if (fine) {
		float detail = texture(weather_billow_noise, pos / STORM_DETAIL_SIZE).r;
		float wisps = texture(weather_billow_noise, pos / STORM_WISP_SIZE).r;
		detail = detail * 0.65 + wisps * 0.35;
		body += (detail - 0.5) * mix(0.45, 0.25, anvil) * weather_detail;
		float crease = smoothstep(0.2, 0.8, billow * 0.35 + detail * 0.65);
		open_share = mix(1.0, mix(STORM_CREASE_LIGHT, 1.0, crease), weather_detail * mix(1.0, 0.7, anvil));
	}
	return smoothstep(0.0, mix(0.10, 0.22, anvil), body) * smoothstep(0.0, 0.03, level) * mix(1.0, 0.45, anvil);
}

float weather_sun_through_storm(vec3 pos, vec3 toward) {
	float blocked = 0.0;
	float reach = 450.0;
	float unused;
	for (int i = 0; i < SUN_STEPS; i++) {
		blocked += weather_storm_density(pos + toward * reach, false, unused) * reach;
		reach *= 1.8;
	}
	float thickness = blocked * STORM_EXTINCTION;
	return max(exp(-thickness), 0.35 * exp(-thickness * 0.2));
}

// Whether there is any of the storm at a point: its clouds, or the rain below them.
bool weather_storm_reaches(vec3 pos) {
	if (pos.y <= STORM_BASE) {
		return length(pos.xz - weather_storm_position) < STORM_RAIN_REACH;
	}
	float unused;
	return weather_storm_density(pos, true, unused) > 0.0;
}

vec4 weather_render_storm(vec3 dir, WeatherLight light, int steps) {
	// The part of the ray inside the storm's upright cylinder.
	float flat_length = max(length(dir.xz), 0.0001);
	vec2 heading = dir.xz / flat_length;
	float middle = dot(weather_storm_position, heading);
	float miss = length(weather_storm_position - heading * middle);
	if (middle <= 0.0 || miss >= STORM_REACH || dir.y < 0.0) {
		return vec4(0.0);
	}
	float half_chord = sqrt(STORM_REACH * STORM_REACH - miss * miss);
	float near = max(middle - half_chord, 0.0) / flat_length;
	float far = min((middle + half_chord) / flat_length, STORM_TOP / max(dir.y, 0.0001));
	if (near >= far) {
		return vec4(0.0);
	}
	vec3 beam = light.beam * weather_forward_scatter(dot(dir, light.direction)) * STORM_SUN;
	bool has_sun = max(beam.r, max(beam.g, beam.b)) > DARK;
	float search_stride = (far - near) / (float(steps) * SEARCH_SHARE);
	float first_stride = max(FIRST_STRIDE / STORM_EXTINCTION, near * STRIDE_PER_METRE);
	float stride = first_stride;
	float along = near;
	float clear_until = near;
	int clear_steps = CLEAR_STEPS;
	vec3 colour = vec3(0.0);
	float through = 1.0;
	for (int i = 0; i < steps && along < far; i++) {
		if (clear_steps >= CLEAR_STEPS) {
			if (!weather_storm_reaches(dir * along)) {
				clear_until = along;
				along += search_stride;
				continue;
			}
			for (int j = 0; j < SURFACE_STEPS; j++) {
				float halfway = mix(clear_until, along, 0.5);
				if (weather_storm_reaches(dir * halfway)) {
					along = halfway;
				} else {
					clear_until = halfway;
				}
			}
			clear_steps = 0;
			stride = first_stride;
		}
		vec3 pos = dir * (along + stride * 0.5);
		float covered = stride;
		along += stride;
		stride *= STRIDE_GROWTH;
		float level = (pos.y - STORM_BASE) / (STORM_TOP - STORM_BASE);
		float extinction;
		vec3 lit;
		if (level <= 0.0) {
			// Rain hanging under the storm in grey streaks.
			vec2 centre = pos.xz - weather_storm_position;
			float streaks = texture(weather_shape_noise, vec3(centre.x, pos.y * 0.12, centre.y) / 7000.0).r;
			extinction = STORM_RAIN_EXTINCTION * (1.0 - smoothstep(3000.0, STORM_RAIN_REACH, length(centre))) * smoothstep(0.3, 0.7, streaks);
			lit = STORM_RAIN * light.ambient + light.night + weather_flash_at(pos) * 0.25;
		} else {
			float open_share;
			float density = weather_storm_density(pos, true, open_share);
			if (density <= 0.0) {
				clear_steps++;
				clear_until = along;
				continue;
			}
			clear_steps = 0;
			extinction = density * STORM_EXTINCTION;
			vec3 shade = mix(STORM_SHADOW, SKY_LIGHT * 0.7, smoothstep(0.15, 0.9, level));
			lit = shade * light.ambient + light.night;
			if (has_sun) {
				lit += beam * weather_sun_through_storm(pos, light.direction) * smoothstep(0.12, 0.8, level);
			}
			lit = lit * open_share + weather_flash_at(pos);
		}
		float absorbed = 1.0 - exp(-extinction * covered);
		colour += lit * absorbed * through;
		through *= 1.0 - absorbed;
		if (through < 1.0 - OPAQUE) {
			break;
		}
	}
	float alpha = 1.0 - through;
	vec3 straight = alpha > 0.0 ? colour / alpha : vec3(0.0);
	// The air in between washes it out toward the ground.
	float air = mix(0.88, 0.98, smoothstep(0.0, 0.25, dir.y));
	return vec4(straight, alpha * air * weather_storm);
}

// Both together: colour, and coverage in alpha.
vec4 weather_render_clouds(vec3 dir, WeatherLight light, int steps) {
	vec4 layer = vec4(0.0);
	if (weather_coverage > 0.0) {
		layer = weather_render_layer(dir, light, steps);
	}
	if (weather_storm <= 0.0 || layer.a >= OPAQUE) {
		return layer;
	}
	vec4 storm = weather_render_storm(dir, light, steps);
	float alpha = layer.a + storm.a * (1.0 - layer.a);
	vec3 colour = layer.rgb * layer.a + storm.rgb * storm.a * (1.0 - layer.a);
	return vec4(colour / max(alpha, 0.0001), alpha);
}
