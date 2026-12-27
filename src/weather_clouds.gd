@tool
class_name WeatherClouds
extends RefCounted

## Weather3D's own clouds on a Sky3D sky. Puts a sky shader on the sky's material that keeps
## everything Sky3D draws except its cumulus clouds, and passes it the weather: the layer
## overhead, a thunderstorm on the horizon, and lightning lighting both up from inside.
## Weather3D owns one and calls it; release() puts Sky3D's shader back.
##
## Needs Sky3D and the Forward+ or Mobile renderer. Without them it does nothing, and the sky
## keeps its own clouds.

const SKY_SHADER := "res://addons/weather_3d/shaders/weather_sky.gdshader"
const SKY3D_INCLUDE := "res://addons/sky_3d/shaders/SkyRender.gdshaderinc"
const SHAPE_NOISE := "res://addons/weather_3d/resources/cloud_shape_noise.tres"
const BILLOW_NOISE := "res://addons/weather_3d/resources/cloud_billow_noise.tres"
const COMPATIBILITY_RENDERER := "gl_compatibility"
## Wind at cloud height compared with the wind at the ground.
const WIND_ALOFT := 3.0
## Lightning glows this far into the layer overhead, as a share of its thickness.
const FLASH_DEPTH := 0.3
const FLASH_RADIUS := 2600.0
const FLASH_BRIGHTNESS := 1.3
## The same inside the storm on the horizon: heights it strikes between, in metres.
const STORM_FLASH_HEIGHT := Vector2(1800.0, 7500.0)
const STORM_FLASH_RADIUS := 3400.0
const STORM_FLASH_BRIGHTNESS := 1.8

const DRIFT := &"weather_drift"
const FLASH_LIGHT := &"weather_flash_light"
const FLASH_POSITION := &"weather_flash_position"
const FLASH_REACH := &"weather_flash_radius"

var _material: ShaderMaterial
var _sky_shader: Shader
var _shader: Shader
var _drift := Vector2.ZERO
var _base := 0.0
var _thickness := 0.0
var _was_flashing := false
## Every parameter as last set: skips setting it again unchanged (each change redraws the sky),
## and lets release() take them all off.
var _parameters: Dictionary[StringName, Variant] = {}


func is_active() -> bool:
	return _material != null


## Shows `weather` in the clouds of `sky` (a Sky3D). `storm_position` is where the storm on
## the horizon stands, from the camera: x east, y south.
func apply(sky: Node, weather: WeatherPreset, storm_position: Vector2, detail: float, steps: int) -> void:
	if not _take_over(sky):
		return
	_base = weather.cloud_base
	_thickness = weather.cloud_thickness
	_set_parameter(&"weather_coverage", weather.cumulus_coverage)
	_set_parameter(&"weather_base", weather.cloud_base)
	_set_parameter(&"weather_thickness", weather.cloud_thickness)
	_set_parameter(&"weather_billow", weather.cloud_billow)
	_set_parameter(&"weather_relief", weather.cloud_relief)
	_set_parameter(&"weather_brightness", weather.cloud_brightness)
	_set_parameter(&"weather_storm", weather.distant_storm)
	_set_parameter(&"weather_storm_position", storm_position)
	_set_parameter(&"weather_detail", detail)
	_set_parameter(&"weather_steps", steps)


## Lights the scene from below with the sun and moonlight that `color` ground sends back up.
## The shader follows both lights by itself. Call after apply().
func light_from_ground(color: Color, strength: float) -> void:
	if not is_active():
		return
	_set_parameter(&"weather_ground_color", color)
	_set_parameter(&"weather_ground_bounce", strength)


## Holds back the ambient light and reflections of the sky below `height` radians, by `amount`
## (0 none, 1 all of it at the horizon). Call after apply().
func block_low_sky(amount: float, height: float) -> void:
	if not is_active():
		return
	_set_parameter(&"weather_skyline", amount)
	_set_parameter(&"weather_skyline_top", sin(height))


## Moves the clouds with the wind for one frame.
func advance(delta: float, wind: Vector2) -> void:
	_drift += wind * WIND_ALOFT * delta
	if is_active():
		_set_parameter(DRIFT, _drift)


## Lights the clouds up around a strike. `strength` is 0 for no flash.
func flash(lightning: WeatherLightning, colour: Color, strength: float) -> void:
	if not is_active() or (strength <= 0.0 and not _was_flashing):
		return
	_was_flashing = strength > 0.0
	var light := Vector3(colour.r, colour.g, colour.b) * strength
	var at := lightning.strike_offset
	if lightning.is_strike_distant:
		at.y = lerpf(STORM_FLASH_HEIGHT.x, STORM_FLASH_HEIGHT.y, lightning.strike_height)
		_set_parameter(FLASH_LIGHT, light * STORM_FLASH_BRIGHTNESS)
		_set_parameter(FLASH_REACH, STORM_FLASH_RADIUS)
	else:
		at.y = _base + _thickness * FLASH_DEPTH
		_set_parameter(FLASH_LIGHT, light * FLASH_BRIGHTNESS)
		_set_parameter(FLASH_REACH, FLASH_RADIUS)
	_set_parameter(FLASH_POSITION, at)


## Puts Sky3D's own shader back.
func release() -> void:
	if not _material:
		return
	for parameter in _parameters:
		_material.set_shader_parameter(parameter, null)
	_parameters.clear()
	if _material.shader == _shader:
		_material.shader = _sky_shader
	_material = null
	_was_flashing = false


## Puts the cloud shader on the sky's material. Sky3D puts its own back when some of its
## settings change, so this is checked at every update.
func _take_over(sky: Node) -> bool:
	var world := sky as WorldEnvironment
	if not world or not world.environment or not world.environment.sky:
		return false
	var material := world.environment.sky.sky_material as ShaderMaterial
	if not material or not material.shader:
		return false
	if material == _material and material.shader == _shader:
		return true
	if RenderingServer.get_current_rendering_method() == COMPATIBILITY_RENDERER or not ResourceLoader.exists(SKY3D_INCLUDE):
		return false
	if material != _material:
		release()
	if not _shader:
		_shader = load(SKY_SHADER)
	_material = material
	_sky_shader = material.shader
	material.shader = _shader
	_set_parameter(&"weather_shape_noise", load(SHAPE_NOISE))
	_set_parameter(&"weather_billow_noise", load(BILLOW_NOISE))
	return true


func _set_parameter(parameter: StringName, value: Variant) -> void:
	if parameter in _parameters and _parameters[parameter] == value:
		return
	_parameters[parameter] = value
	_material.set_shader_parameter(parameter, value)
