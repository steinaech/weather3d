@tool
@icon("res://addons/weather_3d/icons/weather_preset.svg")
class_name WeatherLightningSettings
extends Resource

## How lightning looks and thunder sounds, for every weather that has it. How often it
## strikes is each WeatherPreset's own Lightning setting. Weather3D uses the add-on's
## presets/lightning.tres until it is given one of these.

@export_group("Flash")
## Brightness of bolts, their glow and the light they throw, from 0 (nothing is seen, only
## thunder is heard) to 1. Give players who are sensitive to flashing light a way to lower it.
@export_range(0.0, 1.0, 0.05) var flash_strength := 1.0
## Energy of the light a strike throws on the world at full strength.
@export_range(0.0, 16.0, 0.1) var light_energy := 3.0
@export var colour := Color(0.78, 0.85, 1.0)
## Height of the glow a strike makes in the clouds, as a share of how far away it is.
@export_range(0.0, 4.0, 0.05) var glow_size := 2.0

@export_group("Bolt")
## Nearest and farthest a strike can be from the camera.
@export_range(100.0, 5000.0, 10.0, "suffix:m") var min_distance := 500.0
@export_range(100.0, 10000.0, 10.0, "suffix:m") var max_distance := 4000.0
## Share of strikes that show a bolt. The others only light up the clouds.
@export_range(0.0, 1.0, 0.05) var bolt_share := 0.65
## Height of the clouds bolts come out of.
@export_range(100.0, 3000.0, 10.0, "suffix:m") var cloud_height := 900.0
## Width of a bolt including its soft edge. Far bolts are widened to stay visible.
@export_range(0.5, 40.0, 0.5, "suffix:m") var bolt_width := 9.0
## How crooked bolts are: sideways kink as a share of each stretch's length.
@export_range(0.0, 0.5, 0.01) var jaggedness := 0.2
@export_range(0, 12, 1) var branches := 5

@export_group("Thunder")
## Strikes nearer than this crack; farther ones rumble.
@export_range(100.0, 10000.0, 10.0, "suffix:m") var close_distance := 1500.0
@export var close_sounds: Array[AudioStream] = []
@export var far_sounds: Array[AudioStream] = []
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var volume_db := 0.0
## How much quieter thunder is from the farthest strike than from the nearest.
@export_range(0.0, 40.0, 0.5, "suffix:dB") var distance_drop_db := 8.0
## Random pitch change either way, so a few sounds do for many strikes.
@export_range(0.0, 0.5, 0.01) var pitch_variation := 0.1
