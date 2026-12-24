@tool
@icon("res://addons/weather_3d/icons/weather_preset.svg")
class_name WeatherPreset
extends Resource

## One kind of weather: how cloudy, windy, misty, wet and thundery it is, and how often and
## how long the forecast picks it. Weather3D cross-fades between presets. Cloud coverage, wind,
## rain and lightning are absolute; light, cloud brightness and fog scale the values set on the
## sky, so a preset works with any Sky3D look. Save presets as .tres files and share them.

@export var display_name := "Clear"

@export_group("Clouds")
## Share of the sky covered by low, puffy cumulus clouds (Sky3D SkyDome.cumulus_coverage).
@export_range(0.0, 1.0, 0.005) var cumulus_coverage := 0.3
## Share of the sky covered by high, wispy cirrus clouds (SkyDome.cirrus_coverage).
@export_range(0.0, 3.0, 0.005) var cirrus_coverage := 0.3
## Brightness of the clouds compared with the sky's own setting. Low makes heavy, grey
## rain clouds.
@export_range(0.0, 2.0, 0.01) var cloud_brightness := 1.0

@export_group("Light")
## Sunlight compared with the sky's own setting.
@export_range(0.0, 2.0, 0.01) var sunlight := 1.0
## Sun shadow strength compared with the sky's own setting. Overcast light casts soft,
## faint shadows.
@export_range(0.0, 1.0, 0.01) var shadow_strength := 1.0

@export_group("Fog")
## Fog density compared with the sky's own setting.
@export_range(0.0, 50.0, 0.05, "or_greater") var fog := 1.0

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
	sunlight = lerpf(from.sunlight, to.sunlight, weight)
	shadow_strength = lerpf(from.shadow_strength, to.shadow_strength, weight)
	fog = lerpf(from.fog, to.fog, weight)
	wind_speed = lerpf(from.wind_speed, to.wind_speed, weight)
	wind_direction = lerp_angle(from.wind_direction, to.wind_direction, weight)
	rain = lerpf(from.rain, to.rain, weight)
	lightning = lerpf(from.lightning, to.lightning, weight)
