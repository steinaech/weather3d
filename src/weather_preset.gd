@tool
@icon("res://addons/weather_3d/icons/weather_preset.svg")
class_name WeatherPreset
extends Resource

## One kind of weather: how cloudy, windy, misty, wet and thundery it is, and how often and
## how long the forecast picks it. Weather3D cross-fades between presets. Cloud coverage, wind,
## rain and lightning are absolute; light, cloud brightness, air and fog scale the values set on
## the sky, so a preset works with any Sky3D look. Save presets as .tres files and share them.

@export var display_name := "Clear"

@export_group("Clouds")
## Share of the sky covered by the main cloud layer. From about 0.9 it closes into one sheet.
@export_range(0.0, 1.0, 0.005) var cumulus_coverage := 0.3
## Share of the sky covered by high, wispy cirrus clouds (SkyDome.cirrus_coverage).
@export_range(0.0, 3.0, 0.005) var cirrus_coverage := 0.3
## Brightness of the clouds compared with the sky's own setting. Low makes heavy, grey
## rain clouds.
@export_range(0.0, 2.0, 0.01) var cloud_brightness := 1.0
## Height of the bottom of the clouds. Rain clouds hang lower than fair-weather ones.
@export_range(200.0, 4000.0, 10.0, "suffix:m") var cloud_base := 1200.0
## How deep the clouds are. Deeper clouds let less daylight through, so their undersides are
## darker.
@export_range(100.0, 6000.0, 10.0, "suffix:m") var cloud_thickness := 900.0
## Shape of the clouds: 0 is a smooth, flat sheet (stratus), 1 heaped and puffy (cumulus).
@export_range(0.0, 1.0, 0.01) var cloud_billow := 1.0
## How far heavy lumps sag below the bottom of the clouds, as a share of their thickness.
## This is what gives a closed sky its shape.
@export_range(0.0, 1.0, 0.01) var cloud_relief := 0.0

@export_group("Distant Storm")
## A thunderstorm standing on the horizon while the weather here goes on as set above. 0 none,
## 1 fully there. Lightning then strikes inside it instead of around the camera.
@export_range(0.0, 1.0, 0.01) var distant_storm := 0.0

@export_group("Light")
## Sunlight compared with the sky's own setting.
@export_range(0.0, 2.0, 0.01) var sunlight := 1.0
## Sun shadow strength compared with the sky's own setting. Overcast light casts soft,
## faint shadows.
@export_range(0.0, 1.0, 0.01) var shadow_strength := 1.0
## Brightness of the air (the sky behind the clouds, the horizon and the fog) compared with
## the sky's own setting.
@export_range(0.0, 2.0, 0.01) var sky_brightness := 1.0
## How much of the blue is taken out of the air: 0 leaves the sky's own colour, 1 is grey.
@export_range(0.0, 1.0, 0.01) var sky_greyness := 0.0

@export_group("Fog")
## Fog density compared with the sky's own setting.
@export_range(0.0, 50.0, 0.05, "or_greater") var fog := 1.0
## How far fog and haze climb up the sky, over the clouds. 1 is the sky's own setting, which
## veils the lower half of it; low values keep clouds clear down to the rooftops.
@export_range(0.05, 1.0, 0.01) var sky_haze := 0.35

@export_group("Wind")
@export_range(0.0, 40.0, 0.1, "or_greater", "suffix:m/s") var wind_speed := 2.0
## Where the wind comes from, as Sky3D measures it: 0 is north, 90 east.
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var wind_direction := 0.0

@export_group("Rain")
## 0 is dry, 1 is the heaviest rain Weather3D draws.
@export_range(0.0, 1.0, 0.01) var rain := 0.0

@export_group("Lightning")
## Lightning strikes per minute, on average. 0 for none. How strikes look and sound is
## Weather3D's Lightning setting.
@export_range(0.0, 30.0, 0.1, "suffix:/min") var lightning := 0.0

@export_group("Forecast")
## How often the forecast picks this preset compared with the others. 0 never.
@export_range(0.0, 10.0, 0.05) var chance := 1.0
## Shortest and longest time this weather lasts once it has arrived.
@export_range(1.0, 3600.0, 1.0, "or_greater", "suffix:s") var min_duration := 60.0
@export_range(1.0, 3600.0, 1.0, "or_greater", "suffix:s") var max_duration := 180.0


## Sets this preset to `from` blended toward `to` by `weight` (0 to 1). Weather3D keeps one
## preset like this as the weather of the moment.
func blend(from: WeatherPreset, to: WeatherPreset, weight: float) -> void:
	display_name = to.display_name if weight >= 0.5 else from.display_name
	cumulus_coverage = lerpf(from.cumulus_coverage, to.cumulus_coverage, weight)
	cirrus_coverage = lerpf(from.cirrus_coverage, to.cirrus_coverage, weight)
	cloud_brightness = lerpf(from.cloud_brightness, to.cloud_brightness, weight)
	cloud_base = lerpf(from.cloud_base, to.cloud_base, weight)
	cloud_thickness = lerpf(from.cloud_thickness, to.cloud_thickness, weight)
	cloud_billow = lerpf(from.cloud_billow, to.cloud_billow, weight)
	cloud_relief = lerpf(from.cloud_relief, to.cloud_relief, weight)
	distant_storm = lerpf(from.distant_storm, to.distant_storm, weight)
	sunlight = lerpf(from.sunlight, to.sunlight, weight)
	shadow_strength = lerpf(from.shadow_strength, to.shadow_strength, weight)
	sky_brightness = lerpf(from.sky_brightness, to.sky_brightness, weight)
	sky_greyness = lerpf(from.sky_greyness, to.sky_greyness, weight)
	fog = lerpf(from.fog, to.fog, weight)
	sky_haze = lerpf(from.sky_haze, to.sky_haze, weight)
	wind_speed = lerpf(from.wind_speed, to.wind_speed, weight)
	wind_direction = lerp_angle(from.wind_direction, to.wind_direction, weight)
	rain = lerpf(from.rain, to.rain, weight)
	lightning = lerpf(from.lightning, to.lightning, weight)
