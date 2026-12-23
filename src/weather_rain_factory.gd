@tool
class_name WeatherRainFactory
extends RefCounted

## Builds the default rain nodes Weather3D adds the first time it enters a scene: falling
## streaks, splashes where they land and a heightfield that stops rain under roofs. They
## are ordinary nodes saved with the scene; restyle them in the inspector afterwards.
## Weather3D only moves them and sets how hard it rains.

const RAIN_NAME := "Rain"
const SPLASHES_NAME := "RainSplashes"
const COLLISION_NAME := "RainCollision"
const SOUND_NAME := "RainSound"

const DROP_COLOUR := Color(0.8, 0.84, 0.9, 0.6)
const DROP_SIZE := Vector2(0.022, 0.7)
const DROP_SPREAD_DEGREES := 2.0
const DROP_SPEED_VARIATION := 0.1
const DROPS_PER_SQUARE_METRE := 3.0
const SPLASH_AMOUNT_SHARE := 0.4
const SPLASH_SIZE := 0.07
const SPLASH_LIFETIME := 0.25
const SPLASH_SPEED := Vector2(0.6, 1.6)
const SPLASH_SPREAD_DEGREES := 70.0
const SPLASH_GRAVITY := Vector3(0.0, -9.8, 0.0)
const SPLASH_COLOUR := Color(0.85, 0.88, 0.92, 0.5)
## Extra height above and below the rain the collision heightfield covers, in metres.
const COLLISION_MARGIN := 10.0
## Streak texture: clear at both ends so drops fade in and out along their length.
const STREAK_OFFSETS := [0.0, 0.35, 1.0]
const STREAK_ALPHAS := [0.0, 1.0, 0.0]
const TEXTURE_SIZE := 64
const STREAK_TEXTURE_WIDTH := 8


static func build_rain(area: float, height: float, speed: float) -> GPUParticles3D:
	var rain := GPUParticles3D.new()
	rain.name = RAIN_NAME
	rain.amount = int(area * area * DROPS_PER_SQUARE_METRE)
	rain.lifetime = height / speed
	rain.preprocess = rain.lifetime
	rain.local_coords = false
	rain.visibility_aabb = AABB(Vector3(-area, -height, -area), Vector3(area * 2.0, height * 2.0, area * 2.0))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(area * 0.5, 0.5, area * 0.5)
	process.emission_shape_offset = Vector3(0.0, height, 0.0)
	process.direction = Vector3.DOWN
	process.spread = DROP_SPREAD_DEGREES
	process.initial_velocity_min = speed * (1.0 - DROP_SPEED_VARIATION)
	process.initial_velocity_max = speed * (1.0 + DROP_SPEED_VARIATION)
	process.gravity = Vector3.ZERO
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	process.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	process.sub_emitter_amount_at_collision = 1
	rain.process_material = process
	var quad := QuadMesh.new()
	quad.size = DROP_SIZE
	quad.material = _streak_material()
	rain.draw_pass_1 = quad
	return rain


static func build_splashes(drop_amount: int) -> GPUParticles3D:
	var splashes := GPUParticles3D.new()
	splashes.name = SPLASHES_NAME
	splashes.amount = maxi(1, int(drop_amount * SPLASH_AMOUNT_SHARE))
	splashes.lifetime = SPLASH_LIFETIME
	splashes.local_coords = false
	splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = SPLASH_SPREAD_DEGREES
	process.initial_velocity_min = SPLASH_SPEED.x
	process.initial_velocity_max = SPLASH_SPEED.y
	process.gravity = SPLASH_GRAVITY
	splashes.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(SPLASH_SIZE, SPLASH_SIZE)
	quad.material = _splash_material()
	splashes.draw_pass_1 = quad
	return splashes


static func build_collision(area: float, height: float) -> GPUParticlesCollisionHeightField3D:
	var collision := GPUParticlesCollisionHeightField3D.new()
	collision.name = COLLISION_NAME
	collision.size = Vector3(area, height + COLLISION_MARGIN * 2.0, area)
	collision.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	collision.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	collision.follow_camera_enabled = true
	return collision


static func build_sound() -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.name = SOUND_NAME
	return sound


static func _streak_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	material.billboard_keep_scale = true
	material.albedo_color = DROP_COLOUR
	material.albedo_texture = _streak_texture(GradientTexture2D.FILL_LINEAR, Vector2(0.5, 0.0), Vector2(0.5, 1.0))
	material.disable_receive_shadows = true
	return material


static func _splash_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_color = SPLASH_COLOUR
	var texture := GradientTexture2D.new()
	texture.width = TEXTURE_SIZE
	texture.height = TEXTURE_SIZE
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	texture.gradient = gradient
	material.albedo_texture = texture
	material.disable_receive_shadows = true
	return material


static func _streak_texture(fill: GradientTexture2D.Fill, from: Vector2, to: Vector2) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = STREAK_TEXTURE_WIDTH
	texture.height = TEXTURE_SIZE
	texture.fill = fill
	texture.fill_from = from
	texture.fill_to = to
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(STREAK_OFFSETS)
	var colours := PackedColorArray()
	for alpha: float in STREAK_ALPHAS:
		colours.append(Color(1.0, 1.0, 1.0, alpha))
	gradient.colors = colours
	texture.gradient = gradient
	return texture
