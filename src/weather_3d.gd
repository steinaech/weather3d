@tool
@icon("res://addons/weather_3d/icons/weather_3d.svg")
class_name Weather3D
extends Node3D

## Weather for a 3D scene: clouds, sunlight, fog and wind on a Sky3D sky, rain that falls
## around the camera and stops under roofs, lightning with thunder, and a world that gets wet
## and dries again.
##
## Add a Weather3D node next to your Sky3D (and Terrain3D) and point Sky Path and Terrain
## Path at them. It adds its rain nodes as children the first time (restyle them in the
## inspector). Pick the starting weather in Preset and list the presets the forecast may
## move between. It drives these Sky3D settings, so set them through presets rather than on
## the sky: cumulus and cirrus coverage, wind speed and direction (absolute), and sun energy,
## sun shadow opacity, cloud intensity, fog density and falloff, the glow around the sun
## (atm_sun_mie_intensity) and the air's brightness and colour (atm_sun_intensity,
## atm_day_tint, atm_horizon_light_tint), all scaled from the values on the sky. It also draws
## the clouds, in place of Sky3D's cumulus (see Detailed Clouds).
##
## Wetness lowers the roughness and darkens the colour of the Wet Materials and of every
## Terrain3D texture. It runs in game; in the editor only while Editor Preview is on, and
## the sky, materials and terrain are put back before every save.

## A new weather started moving in.
signal weather_changed(preset: WeatherPreset)
## Rain strength changed (0 dry to 1 heaviest).
signal rain_changed(intensity: float)
## The world got wetter or drier (0 dry to 1 soaked).
signal wetness_changed(wetness: float)
## Wind changed: speed in m/s and where it comes from (radians, 0 north, Sky3D's convention).
signal wind_changed(speed: float, direction: float)
## Lightning struck `distance` metres from the camera. Its thunder follows when sound would.
signal lightning_struck(at: Vector3, distance: float)

const TERRAIN_CLASS := &"Terrain3D"
## Global shader parameters set when they exist (the plugin adds them to Project Settings),
## for custom shaders that want to react to the weather.
const WETNESS_GLOBAL := &"weather_wetness"
const RAIN_GLOBAL := &"weather_rain"
const SHADER_GLOBALS_PREFIX := "shader_globals/"
## Sky3D and SkyDome properties driven by the weather.
const SKY_DOME := &"sky"
const SKY_SUN_ENERGY := &"sun_energy"
const SKY_SHADOW_OPACITY := &"sun_shadow_opacity"
const SKY_CLOUD_INTENSITY := &"cloud_intensity"
const SKY_WIND_SPEED := &"wind_speed"
const SKY_WIND_DIRECTION := &"wind_direction"
const DOME_CUMULUS := &"cumulus_coverage"
const DOME_CIRRUS := &"cirrus_coverage"
const DOME_FOG := &"fog_density"
const DOME_FOG_FALLOFF := &"fog_falloff"
const DOME_SUN_GLOW := &"atm_sun_mie_intensity"
const DOME_AIR_BRIGHTNESS := &"atm_sun_intensity"
const DOME_AIR_COLOUR := &"atm_day_tint"
const DOME_HORIZON_COLOUR := &"atm_horizon_light_tint"
## The tint that turns Sky3D's blue air grey.
const GREY_AIR := Color(0.91, 0.865, 0.88)
const SKY_PROPERTIES: Array[StringName] = [SKY_SUN_ENERGY, SKY_SHADOW_OPACITY, SKY_CLOUD_INTENSITY, SKY_WIND_SPEED, SKY_WIND_DIRECTION]
const DOME_PROPERTIES: Array[StringName] = [DOME_CUMULUS, DOME_CIRRUS, DOME_FOG, DOME_FOG_FALLOFF, DOME_SUN_GLOW, DOME_AIR_BRIGHTNESS, DOME_AIR_COLOUR, DOME_HORIZON_COLOUR]
## Rain below this does not wet anything.
const WETTING_RAIN := 0.02
## Smallest change worth a signal.
const SIGNAL_STEP := 0.01
## A camera moving faster than this jumped; its speed is not used for leading the rain.
const MAX_FOLLOW_SPEED := 150.0
## Spread of drop speeds around the falling speed.
const DROP_SPEED_VARIATION := 0.1
const SILENT_DB := -80.0
## Keeps the storm on the horizon out of the forecast's random stream.
const STORM_SEED_SALT := 7919
## Used while Rain Sound and Lightning are empty. Loaded when needed, so this script does not
## depend on the sounds having been imported.
const DEFAULT_RAIN_SOUND := "res://addons/weather_3d/sounds/rain_loop.ogg"
const DEFAULT_LIGHTNING := "res://addons/weather_3d/presets/lightning.tres"

## Turns all weather effects on or off.
@export var weather_enabled := true:
	set(value):
		weather_enabled = value
		_refresh_running()

@export_group("Weather")
## The weather to move to. In the editor this is the starting weather; change it in game (or
## call set_weather) to bring in other weather.
@export var preset: WeatherPreset:
	set(value):
		preset = value
		if is_node_ready() and value:
			set_weather(value)
## Seconds one weather takes to turn into the next.
@export_range(0.0, 600.0, 0.5, "or_greater", "suffix:s") var transition_time := 30.0
## The weather right now (blended while changing).
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var current_weather := "":
	get:
		return _current.display_name
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var rain_intensity := 0.0:
	get:
		return _current.rain
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var wetness := 0.0:
	get:
		return _wetness

@export_group("Forecast")
## Moves to another preset from Forecast when the current weather has lasted its time.
@export var auto_forecast := true
## Presets the forecast picks from, weighted by each preset's Chance.
@export var forecast: Array[WeatherPreset] = []
## Seed for the forecast, so a run's weather can be replayed. See reseed().
@export var random_seed := 0:
	set(value):
		random_seed = value
		_random.seed = value
		if _lightning:
			_lightning.reseed(value)
		_place_storm()

@export_group("Links")
## The Sky3D node whose clouds, light, fog and wind follow the weather. Optional.
@export_node_path("WorldEnvironment") var sky_path: NodePath
## The Terrain3D node whose textures get wet. Optional.
@export_node_path("Node3D") var terrain_path: NodePath
## Rain falls around this node. Empty: the active camera (the editor camera when previewing).
@export_node_path("Node3D") var follow_path: NodePath

@export_group("Clouds")
## Draws Weather3D's own clouds instead of Sky3D's: they keep their shape when the sky closes
## over, reach the horizon and light up with lightning. Needs Forward+ or Mobile.
@export var detailed_clouds := true:
	set(value):
		detailed_clouds = value
		if not value:
			_clouds.release()
		if is_node_ready():
			_push_world()
## How ragged clouds are. Low values make simple, rounded clouds for a plainer look.
@export_range(0.0, 1.0, 0.01) var cloud_detail := 1.0
## Samples through the clouds for each pixel. More is smoother and slower.
@export_range(16, 128, 1) var cloud_steps := 64
## How far away a preset's Distant Storm stands. Its direction is random, from the seed.
@export_range(16000.0, 40000.0, 100.0, "suffix:m") var distant_storm_distance := 28000.0:
	set(value):
		distant_storm_distance = value
		_place_storm()

@export_group("Ground Bounce")
## Sunlight and moonlight the ground sends back up into the scene's ambient light and
## reflections. It follows the sun's height, colour and the weather, and costs next to nothing.
## 1 is open ground in full sun; lower it for ground that is partly in shadow. 0 is off.
## Needs Detailed Clouds.
@export_range(0.0, 2.0, 0.01) var ground_bounce := 0.75:
	set(value):
		ground_bounce = value
		if is_node_ready():
			_push_world()
## Average colour of the ground around the scene.
@export_color_no_alpha var ground_color := Color(0.44, 0.47, 0.32):
	set(value):
		ground_color = value
		if is_node_ready():
			_push_world()

@export_group("Skyline")
## How much of the low sky's light the surroundings block. Without it, and without SDFGI, walls
## in shade are lit by the whole sky and roads and glass reflect it, which looks washed out.
## The sky you see does not change. Leave at 0 with SDFGI, which does this properly. Use it with
## Ground Bounce, or the undersides of things go almost black.
## Needs Detailed Clouds.
@export_range(0.0, 1.0, 0.01) var skyline := 0.0:
	set(value):
		skyline = value
		if is_node_ready():
			_push_world()
## How high up the surroundings reach. The sky fades in from the horizon to here.
@export_range(1.0, 90.0, 0.5, "radians_as_degrees") var skyline_height := deg_to_rad(40.0):
	set(value):
		skyline_height = value
		if is_node_ready():
			_push_world()

@export_group("Rain")
## Width of the square of rain around the camera.
@export_range(10.0, 200.0, 1.0, "suffix:m") var rain_area := 60.0:
	set(value):
		rain_area = value
		_configure_rain()
## Height above the camera rain starts falling from.
@export_range(5.0, 60.0, 0.5, "suffix:m") var rain_height := 18.0:
	set(value):
		rain_height = value
		_configure_rain()
@export_range(1.0, 40.0, 0.5, "suffix:m/s") var drop_speed := 16.0:
	set(value):
		drop_speed = value
		_configure_rain()
## How far the wind slants falling rain: drift speed per m/s of wind.
@export_range(0.0, 2.0, 0.01) var wind_slant := 0.5
## Rain is dropped this many seconds ahead of a moving camera, so a fast car drives into
## the rain instead of out of it.
@export_range(0.0, 2.0, 0.05, "suffix:s") var lead_time := 0.5
## Looping rain sound, played louder the harder it rains. Empty: the add-on's own.
@export var rain_sound: AudioStream:
	set(value):
		rain_sound = value
		if _sound:
			_sound.stream = _rain_stream()
## Rain sound volume at the heaviest rain.
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var rain_volume_db := -6.0

@export_group("Lightning")
## How lightning looks and thunder sounds. Empty: the add-on's presets/lightning.tres. How
## often it strikes is each preset's own Lightning setting.
@export var lightning: WeatherLightningSettings:
	set(value):
		lightning = value
		if _lightning:
			_lightning.settings = _lightning_settings()

@export_group("Wetness")
## Seconds of the heaviest rain to soak a dry world. Lighter rain takes longer.
@export_range(1.0, 600.0, 1.0, "or_greater", "suffix:s") var wetting_time := 40.0
## Seconds for a soaked world to dry once the rain stops.
@export_range(1.0, 1800.0, 1.0, "or_greater", "suffix:s") var drying_time := 120.0
## Materials that shine and darken when wet, such as roads and pavements.
@export var wet_materials: Array[WeatherWetMaterial] = []
## Change to every Terrain3D texture's Roughness when soaked (Terrain3D's offset, -1 to 1).
@export_range(-1.0, 0.0, 0.01) var terrain_wet_roughness := -0.4
## How much darker Terrain3D textures get when soaked.
@export_range(0.0, 1.0, 0.01) var terrain_wet_darkening := 0.25

@export_group("Updates")
## Seconds between pushes to the sky, materials and terrain. Each sky update re-renders the
## sky's lighting; rain and wetness themselves run every frame.
@export_range(0.016, 2.0, 0.005, "suffix:s") var update_interval := 0.1

@export_group("Editor")
## Runs the weather in the editor so you can see it. Everything it changes on the sky,
## materials and terrain is put back before saving.
@export var editor_preview := false:
	set(value):
		editor_preview = value
		_refresh_running()

var _current := WeatherPreset.new()
var _from := WeatherPreset.new()
var _target: WeatherPreset
var _transition := 1.0
var _transition_length := 0.0
var _time_left := 0.0
var _wetness := 0.0
var _random := RandomNumberGenerator.new()
var _update_timer := 0.0
var _follow_last := Vector3.ZERO
var _follow_known := false
var _rain: GPUParticles3D
var _splashes: GPUParticles3D
var _collision: GPUParticlesCollisionHeightField3D
var _sound: AudioStreamPlayer
var _lightning: WeatherLightning
var _clouds := WeatherClouds.new()
## Where a storm on the horizon stands, from the camera: x east, y south.
var _storm_position := Vector2.ZERO
## Values the weather overrides, as they were before it touched them, so they can go back.
var _captured := false
var _sky_dry: Dictionary[StringName, Variant] = {}
var _dome_dry: Dictionary[StringName, Variant] = {}
var _terrain_dry: Array = []
var _signalled_rain := -1.0
var _signalled_wetness := -1.0
var _signalled_wind := Vector2(-1.0, 0.0)


func _ready() -> void:
	_random.seed = random_seed
	_place_storm()
	_build_children()
	var start := preset if preset else WeatherPreset.new()
	_current.blend(start, start, 1.0)
	_from.blend(start, start, 1.0)
	_target = start
	_time_left = _duration_of(start)
	_configure_rain()
	_refresh_running()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_EDITOR_PRE_SAVE:
			_release_world()
		NOTIFICATION_EDITOR_POST_SAVE:
			if _is_running():
				_push_world()
		NOTIFICATION_EXIT_TREE:
			_release_world()


func _process(delta: float) -> void:
	_advance_forecast(delta)
	_advance_transition(delta)
	_advance_wetness(delta)
	_follow(delta)
	_update_rain()
	_advance_lightning(delta)
	_clouds.advance(delta, _wind_toward() * _current.wind_speed)
	_update_timer -= delta
	if _update_timer <= 0.0:
		_update_timer = update_interval
		_push_world()


## Starts moving to `new_preset` over `seconds` (Transition Time when negative; 0 changes at
## once and sets the wetness to match).
func set_weather(new_preset: WeatherPreset, seconds := -1.0) -> void:
	if not new_preset:
		return
	_from.blend(_current, _current, 1.0)
	_target = new_preset
	_transition_length = transition_time if seconds < 0.0 else seconds
	_transition = 0.0
	_time_left = _duration_of(new_preset) + _transition_length
	if is_zero_approx(_transition_length):
		_transition = 1.0
		_wetness = 1.0 if new_preset.rain > WETTING_RAIN else 0.0
		refresh()
	weather_changed.emit(new_preset)


## Restarts the forecast from `seed_value` (for example, one seed per game day). With
## change_now the forecast picks a weather at once, already settled.
func reseed(seed_value: int, change_now := true) -> void:
	random_seed = seed_value
	if change_now and not forecast.is_empty():
		set_weather(_pick_forecast(), 0.0)


func get_current() -> WeatherPreset:
	return _current


## Applies the weather to the world now instead of at the next update. Call it after editing
## the preset in force, or after changing the weather while the game is paused.
func refresh() -> void:
	if not _target:
		return
	_current.blend(_from, _target, smoothstep(0.0, 1.0, _transition))
	_signal_changes()
	_advance_wetness(0.0)
	_update_rain()
	_push_world()


## Sets how wet the world is, 0 dry to 1 soaked. It goes on wetting or drying from there.
func set_wetness(value: float) -> void:
	_wetness = clampf(value, 0.0, 1.0)
	refresh()


## Strikes lightning now, in any weather (at most one strike per 1.5 seconds).
func strike_lightning() -> void:
	if _lightning:
		_lightning.request_strike()


# --- Simulation ------------------------------------------------------------------------

func _advance_forecast(delta: float) -> void:
	if not auto_forecast or forecast.is_empty():
		return
	_time_left -= delta
	if _time_left <= 0.0:
		set_weather(_pick_forecast())


func _pick_forecast() -> WeatherPreset:
	var total := 0.0
	for option in forecast:
		if option and option != _target:
			total += option.chance
	if total <= 0.0:
		return _target if _target else forecast[0]
	var roll := _random.randf() * total
	for option in forecast:
		if not option or option == _target:
			continue
		roll -= option.chance
		if roll <= 0.0:
			return option
	return forecast[forecast.size() - 1]


func _duration_of(option: WeatherPreset) -> float:
	return _random.randf_range(option.min_duration, maxf(option.min_duration, option.max_duration))


func _advance_transition(delta: float) -> void:
	if _transition < 1.0:
		_transition = 1.0 if _transition_length <= 0.0 else minf(1.0, _transition + delta / _transition_length)
		_current.blend(_from, _target, smoothstep(0.0, 1.0, _transition))
	_signal_changes()


func _signal_changes() -> void:
	if absf(_current.rain - _signalled_rain) >= SIGNAL_STEP or (_current.rain == 0.0 and _signalled_rain != 0.0):
		_signalled_rain = _current.rain
		rain_changed.emit(_current.rain)
	var wind := Vector2(_current.wind_speed, _current.wind_direction)
	if wind.distance_to(_signalled_wind) >= SIGNAL_STEP:
		_signalled_wind = wind
		wind_changed.emit(wind.x, wind.y)


func _advance_wetness(delta: float) -> void:
	if _current.rain > WETTING_RAIN:
		_wetness = move_toward(_wetness, 1.0, delta * _current.rain / wetting_time)
	else:
		_wetness = move_toward(_wetness, 0.0, delta / drying_time)
	var settled := _wetness == 0.0 or _wetness == 1.0
	if absf(_wetness - _signalled_wetness) >= SIGNAL_STEP or (settled and _wetness != _signalled_wetness):
		_signalled_wetness = _wetness
		wetness_changed.emit(_wetness)


func _advance_lightning(delta: float) -> void:
	_lightning.storm_position = _storm_position
	_lightning.storm_share = _current.distant_storm
	_lightning.clouds_light_up = _clouds.is_active()
	_lightning.advance(delta, _current.lightning, _follow_target())
	_clouds.flash(_lightning, _lightning.settings.colour, _lightning.flash_level)


func _place_storm() -> void:
	var stream := RandomNumberGenerator.new()
	stream.seed = random_seed + STORM_SEED_SALT
	_storm_position = Vector2.from_angle(stream.randf() * TAU) * distant_storm_distance


## Where the wind blows to: x east, y south. Wind direction is where it comes from.
func _wind_toward() -> Vector2:
	return Vector2(-sin(_current.wind_direction), cos(_current.wind_direction))


## Horizontal drift of falling rain from the wind.
func _rain_drift() -> Vector3:
	var toward := _wind_toward()
	return Vector3(toward.x, 0.0, toward.y) * _current.wind_speed * wind_slant


# --- Rain ------------------------------------------------------------------------------

func _build_children() -> void:
	_rain = get_node_or_null(WeatherRainFactory.RAIN_NAME) as GPUParticles3D
	if not _rain:
		_rain = _adopt(WeatherRainFactory.build_rain(rain_area, rain_height, drop_speed))
	_splashes = get_node_or_null(WeatherRainFactory.SPLASHES_NAME) as GPUParticles3D
	if not _splashes:
		_splashes = _adopt(WeatherRainFactory.build_splashes(_rain.amount))
	_collision = get_node_or_null(WeatherRainFactory.COLLISION_NAME) as GPUParticlesCollisionHeightField3D
	if not _collision:
		_collision = _adopt(WeatherRainFactory.build_collision(rain_area, rain_height))
	_sound = get_node_or_null(WeatherRainFactory.SOUND_NAME) as AudioStreamPlayer
	if not _sound:
		_sound = _adopt(WeatherRainFactory.build_sound())
	_rain.sub_emitter = _rain.get_path_to(_splashes)
	_rain.top_level = true
	_sound.stream = _rain_stream()
	if not _lightning:
		_lightning = WeatherLightning.new()
		_lightning.settings = _lightning_settings()
		_lightning.reseed(random_seed)
		_lightning.struck.connect(lightning_struck.emit)
		add_child(_lightning, false, INTERNAL_MODE_BACK)


func _rain_stream() -> AudioStream:
	return rain_sound if rain_sound else load(DEFAULT_RAIN_SOUND) as AudioStream


func _lightning_settings() -> WeatherLightningSettings:
	return lightning if lightning else load(DEFAULT_LIGHTNING) as WeatherLightningSettings


## Adds a built child and, in the editor, saves it with the scene (as Sky3D does).
func _adopt(child: Node) -> Node:
	add_child(child, true)
	if Engine.is_editor_hint() and is_inside_tree():
		child.owner = get_tree().edited_scene_root
	return child


func _configure_rain() -> void:
	if not _rain:
		return
	_rain.lifetime = rain_height / drop_speed
	_rain.visibility_aabb = AABB(Vector3(-rain_area, -rain_height, -rain_area), Vector3(rain_area * 2.0, rain_height * 2.0, rain_area * 2.0))
	var process := _rain.process_material as ParticleProcessMaterial
	if process:
		process.emission_box_extents = Vector3(rain_area * 0.5, process.emission_box_extents.y, rain_area * 0.5)
		process.emission_shape_offset = Vector3(0.0, rain_height, 0.0)
	if _collision:
		_collision.size = Vector3(rain_area, rain_height + WeatherRainFactory.COLLISION_MARGIN * 2.0, rain_area)


func _follow(delta: float) -> void:
	var target := _follow_target()
	if not target or not _rain:
		return
	var target_position := target.global_position
	var velocity := Vector3.ZERO
	if _follow_known and delta > 0.0:
		velocity = (target_position - _follow_last) / delta
		if velocity.length() > MAX_FOLLOW_SPEED:
			velocity = Vector3.ZERO
	_follow_last = target_position
	_follow_known = true
	var lead := Vector3(velocity.x, 0.0, velocity.z) * lead_time
	# Start drops upwind so they land around the camera after drifting.
	var upwind := -_rain_drift() * _rain.lifetime * 0.5
	_rain.global_transform = Transform3D(Basis.IDENTITY, target_position + lead + upwind)


func _follow_target() -> Node3D:
	if not follow_path.is_empty():
		return get_node_or_null(follow_path) as Node3D
	if Engine.is_editor_hint():
		var editor := Engine.get_singleton(&"EditorInterface")
		var viewport: SubViewport = editor.get_editor_viewport_3d(0) if editor else null
		return viewport.get_camera_3d() if viewport else null
	return get_viewport().get_camera_3d()


func _update_rain() -> void:
	if not _rain:
		return
	var rain := _current.rain
	var raining := _is_running() and rain > 0.0
	_rain.emitting = raining
	_rain.amount_ratio = rain
	var process := _rain.process_material as ParticleProcessMaterial
	if process:
		var velocity := Vector3.DOWN * drop_speed + _rain_drift()
		var speed := velocity.length()
		process.direction = velocity / speed
		process.initial_velocity_min = speed * (1.0 - DROP_SPEED_VARIATION)
		process.initial_velocity_max = speed * (1.0 + DROP_SPEED_VARIATION)
	if _sound and _sound.stream:
		_sound.volume_db = rain_volume_db + linear_to_db(rain) if raining else SILENT_DB
		if raining and not _sound.playing:
			_sound.play()
		elif not raining and _sound.playing:
			_sound.stop()


# --- World: sky, materials, terrain ----------------------------------------------------

func _is_running() -> bool:
	return weather_enabled and is_inside_tree() and (editor_preview or not Engine.is_editor_hint())


func _refresh_running() -> void:
	if not is_node_ready():
		return
	var running := _is_running()
	set_process(running)
	if running:
		_push_world()
	else:
		_release_world()
		_lightning.clear()
	_update_rain()


func _sky() -> Node:
	return get_node_or_null(sky_path) if not sky_path.is_empty() else null


func _dome() -> Object:
	var sky := _sky()
	return sky.get(SKY_DOME) as Object if sky else null


func _terrain_textures() -> Array:
	var textures := []
	var terrain := get_node_or_null(terrain_path) if not terrain_path.is_empty() else null
	if not terrain or not terrain.is_class(TERRAIN_CLASS):
		return textures
	var assets: Object = terrain.get(&"assets")
	if not assets:
		return textures
	for index in assets.call(&"get_texture_count"):
		var texture: Object = assets.call(&"get_texture_asset", index)
		if texture:
			textures.append(texture)
	return textures


## Records the values the weather is about to override.
func _capture_world() -> void:
	if _captured:
		return
	_captured = true
	_sky_dry.clear()
	_dome_dry.clear()
	_terrain_dry.clear()
	var sky := _sky()
	if sky:
		for property in SKY_PROPERTIES:
			_sky_dry[property] = sky.get(property)
	var dome := _dome()
	if dome:
		for property in DOME_PROPERTIES:
			_dome_dry[property] = dome.get(property)
	for texture: Object in _terrain_textures():
		_terrain_dry.append([texture, texture.get(&"roughness"), texture.get(&"albedo_color")])


func _push_world() -> void:
	if not _is_running():
		return
	_capture_world()
	var sky := _sky()
	if sky and not _sky_dry.is_empty():
		sky.set(SKY_SUN_ENERGY, _sky_dry[SKY_SUN_ENERGY] * _current.sunlight)
		sky.set(SKY_SHADOW_OPACITY, _sky_dry[SKY_SHADOW_OPACITY] * _current.shadow_strength)
		sky.set(SKY_CLOUD_INTENSITY, _sky_dry[SKY_CLOUD_INTENSITY] * _current.cloud_brightness)
		sky.set(SKY_WIND_SPEED, _current.wind_speed)
		sky.set(SKY_WIND_DIRECTION, _current.wind_direction)
	var dome := _dome()
	if dome and not _dome_dry.is_empty():
		dome.set(DOME_CUMULUS, _current.cumulus_coverage)
		dome.set(DOME_CIRRUS, _current.cirrus_coverage)
		dome.set(DOME_FOG, _dome_dry[DOME_FOG] * _current.fog)
		dome.set(DOME_FOG_FALLOFF, _dome_dry[DOME_FOG_FALLOFF] / _current.sky_haze)
		# Sky3D draws this glow over the clouds, so it has to fade with the sun behind them.
		dome.set(DOME_SUN_GLOW, _dome_dry[DOME_SUN_GLOW] * _current.sunlight)
		dome.set(DOME_AIR_BRIGHTNESS, _dome_dry[DOME_AIR_BRIGHTNESS] * _current.sky_brightness)
		for property: StringName in [DOME_AIR_COLOUR, DOME_HORIZON_COLOUR]:
			var air: Color = _dome_dry[property]
			dome.set(property, air.lerp(GREY_AIR, _current.sky_greyness))
	if detailed_clouds:
		_clouds.apply(sky, _current, _storm_position, cloud_detail, cloud_steps)
		_clouds.light_from_ground(ground_color, ground_bounce)
		_clouds.block_low_sky(skyline, skyline_height)
	for wet in wet_materials:
		if wet:
			wet.apply(_wetness)
	for entry: Array in _terrain_dry:
		var dry_albedo: Color = entry[2]
		var shade := 1.0 - terrain_wet_darkening * _wetness
		entry[0].set(&"roughness", clampf(entry[1] + terrain_wet_roughness * _wetness, -1.0, 1.0))
		entry[0].set(&"albedo_color", Color(dry_albedo.r * shade, dry_albedo.g * shade, dry_albedo.b * shade, dry_albedo.a))
	_set_global(WETNESS_GLOBAL, _wetness)
	_set_global(RAIN_GLOBAL, _current.rain)


## Puts back everything the weather changed.
func _release_world() -> void:
	if not _captured:
		return
	_captured = false
	_clouds.release()
	var sky := _sky()
	if sky:
		for property: StringName in _sky_dry:
			sky.set(property, _sky_dry[property])
	var dome := _dome()
	if dome:
		for property: StringName in _dome_dry:
			dome.set(property, _dome_dry[property])
	for wet in wet_materials:
		if wet:
			wet.restore()
	for entry: Array in _terrain_dry:
		entry[0].set(&"roughness", entry[1])
		entry[0].set(&"albedo_color", entry[2])
	_set_global(WETNESS_GLOBAL, 0.0)
	_set_global(RAIN_GLOBAL, 0.0)


func _set_global(parameter: StringName, value: float) -> void:
	if ProjectSettings.has_setting(SHADER_GLOBALS_PREFIX + parameter):
		RenderingServer.global_shader_parameter_set(parameter, value)
