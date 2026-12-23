@tool
@icon("res://addons/weather_3d/icons/weather_preset.svg")
class_name WeatherWetMaterial
extends Resource

## A material that gets wet in the rain: Weather3D lowers its roughness and darkens its
## colour as the world's wetness rises, and puts both back when it dries (and before the
## editor saves, so the dry values stay in the file).

@export var material: BaseMaterial3D
## Roughness when soaked, as a share of the dry roughness. Low makes puddle-like shine.
@export_range(0.0, 1.0, 0.01) var wet_roughness := 0.35
## How much darker the colour gets when soaked. Wet ground darkens as water fills its pores.
@export_range(0.0, 1.0, 0.01) var wet_darkening := 0.25

var _dry_roughness := -1.0
var _dry_albedo := Color.WHITE


## Shows the material at `wetness` (0 dry, 1 soaked).
func apply(wetness: float) -> void:
	if not material:
		return
	if _dry_roughness < 0.0:
		_dry_roughness = material.roughness
		_dry_albedo = material.albedo_color
	material.roughness = _dry_roughness * lerpf(1.0, wet_roughness, wetness)
	var shade := 1.0 - wet_darkening * wetness
	material.albedo_color = Color(_dry_albedo.r * shade, _dry_albedo.g * shade, _dry_albedo.b * shade, _dry_albedo.a)


## Puts the dry values back.
func restore() -> void:
	if not material or _dry_roughness < 0.0:
		return
	material.roughness = _dry_roughness
	material.albedo_color = _dry_albedo
	_dry_roughness = -1.0
