@tool
class_name WeatherRain
extends Node3D

## The rain Weather3D shows: falling streaks around the camera, thinning out with distance, splashes
## where drops land, and the heightfield that keeps both out from under roofs. Weather3D builds it at run
## time and calls advance() every frame; the sizes and amounts come from its Rain settings.

const FALL_SHADER := preload("res://addons/weather_3d/shaders/rain_fall.gdshader")
const STREAK_SHADER := preload("res://addons/weather_3d/shaders/rain_streak.gdshader")
const LAND_SHADER := preload("res://addons/weather_3d/shaders/rain_land.gdshader")
const SPLASH_SHADER := preload("res://addons/weather_3d/shaders/rain_splash.gdshader")
const RAIN_PARAMETER := &"rain"
const FALL_PARAMETER := &"fall_velocity"
const BOX_PARAMETER := &"box_size"
## Drops never die, they wrap round. This is only how often Godot starts them over.
const DROP_LIFETIME := 600.0
const SPLASH_LIFETIME := 0.27
## The heightfield is drawn again each time the camera has moved this far (sideways, up), in metres.
const SHELTER_STEP := Vector2(8.0, 4.0)
## How far above and below the camera the heightfield reaches, in metres.
const SHELTER_REACH := 30.0
## Splashes start this far below the camera and are lifted onto the ground.
const LANDING_DEPTH := SHELTER_REACH - SHELTER_STEP.y
## Moves the heightfield by a hair, which makes Godot draw it again.
const SHELTER_NUDGE := 0.01
## A camera moving faster than this jumped, so its speed says nothing about the rain.
const MAX_CAMERA_SPEED := 150.0
## Seconds over which the camera's speed is evened out.
const SPEED_SMOOTHING := 0.15
## Metres the rain reaches behind the camera. The rest of it is ahead, where it can be seen.
const BEHIND := 6.0

## Share of the camera's own speed that slants the streaks.
var speed_slant := 0.6

var _area := 0.0
var _drops := GPUParticles3D.new()
var _landings := GPUParticles3D.new()
var _shelter := GPUParticlesCollisionHeightField3D.new()
var _fall := ShaderMaterial.new()
var _streak := ShaderMaterial.new()
var _land := ShaderMaterial.new()
var _splash := ShaderMaterial.new()
var _is_raining := false
var _camera_known := false
var _camera_last := Vector3.ZERO
var _camera_velocity := Vector3.ZERO


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_fall.shader = FALL_SHADER
	_streak.shader = STREAK_SHADER
	_land.shader = LAND_SHADER
	_splash.shader = SPLASH_SHADER

	_drops.name = "Drops"
	_drops.lifetime = DROP_LIFETIME
	_drops.explosiveness = 1.0
	_drops.process_material = _fall
	_drops.draw_pass_1 = _quad(_streak)

	_landings.name = "Landings"
	_landings.lifetime = SPLASH_LIFETIME
	_landings.process_material = _land
	_landings.draw_pass_1 = _quad(_splash)

	for particles: GPUParticles3D in [_drops, _landings]:
		particles.fixed_fps = 0
		particles.local_coords = false
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.visible = false
		add_child(particles)

	_shelter.name = "Shelter"
	_shelter.top_level = true
	_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	_shelter.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(_shelter)


## `area` and `height` are the box of falling drops, `splash_area` the square drops land in.
## `shelter_layers` are the render layers that stop rain.
func configure(area: float, height: float, drops: int, splash_area: float, splashes: int, shelter_layers: int, priority: int) -> void:
	_area = area
	var box := Vector3(area, height, area)
	_fall.set_shader_parameter(BOX_PARAMETER, box)
	_land.set_shader_parameter(&"area", splash_area)
	_land.set_shader_parameter(&"depth", LANDING_DEPTH)
	for material: ShaderMaterial in [_streak, _splash]:
		material.render_priority = priority
	_drops.amount = drops
	_landings.amount = splashes
	_drops.custom_aabb = _bounds(box)
	_landings.custom_aabb = _bounds(Vector3(splash_area, SHELTER_REACH * 2.0, splash_area))
	_shelter.size = Vector3(area + SHELTER_STEP.x, SHELTER_REACH * 2.0, area + SHELTER_STEP.x)
	_shelter.heightfield_mask = shelter_layers


## Rains with strength `rain` (0 to 1) around `camera`; drops fall with `velocity`.
func advance(delta: float, camera: Node3D, rain: float, velocity: Vector3) -> void:
	var raining := rain > 0.0 and camera != null
	if raining != _is_raining:
		_is_raining = raining
		_drops.visible = raining
		_landings.visible = raining
		_camera_known = false
		if raining:
			# What stands around may have changed since it last rained.
			_shelter.global_position += Vector3.UP * SHELTER_NUDGE
	if not raining:
		return
	var view := camera.get_global_transform_interpolated() if camera.is_inside_tree() else camera.transform
	_track(view.origin, delta)
	var ahead := -view.basis.z
	ahead.y = 0.0
	ahead = ahead.limit_length(1.0)
	_drops.global_position = view.origin
	_landings.global_position = view.origin
	_move_shelter(view.origin + ahead * maxf(_area * 0.5 - BEHIND, 0.0))
	for material: ShaderMaterial in [_fall, _land]:
		material.set_shader_parameter(RAIN_PARAMETER, rain)
		material.set_shader_parameter(&"ahead", ahead)
		material.set_shader_parameter(&"behind", BEHIND)
	for material: ShaderMaterial in [_fall, _streak]:
		material.set_shader_parameter(FALL_PARAMETER, velocity)
	_streak.set_shader_parameter(&"camera_velocity", _camera_velocity * speed_slant)


func _track(at: Vector3, delta: float) -> void:
	if not _camera_known:
		_camera_velocity = Vector3.ZERO
	elif delta > 0.0:
		var velocity := (at - _camera_last) / delta
		if velocity.length() < MAX_CAMERA_SPEED:
			_camera_velocity = _camera_velocity.lerp(velocity, 1.0 - exp(-delta / SPEED_SMOOTHING))
	_camera_last = at
	_camera_known = true


## Moves in steps, because each move draws everything around the camera into the heightfield.
func _move_shelter(at: Vector3) -> void:
	var stepped := at.snapped(Vector3(SHELTER_STEP.x, SHELTER_STEP.y, SHELTER_STEP.x))
	if stepped.distance_to(_shelter.global_position) > SHELTER_NUDGE * 2.0:
		_shelter.global_position = stepped


## Holds a box of `size` around the camera, whichever way it sits ahead.
func _bounds(size: Vector3) -> AABB:
	var furthest := maxf(size.x - BEHIND, size.x * 0.5)
	var reach := Vector3(furthest, size.y * 0.5, furthest)
	return AABB(-reach, reach * 2.0)


func _quad(material: ShaderMaterial) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	return mesh
