@tool
class_name WeatherLightning
extends Node3D

## Lightning and thunder. Weather3D adds one of these and calls advance() every frame with
## how often lightning strikes; everything else happens here: when and where it strikes, the
## bolt, the glow in the clouds, the light on the world, and the thunder that follows after
## the time sound takes to arrive. Strikes come from their own random stream, so they never
## change the forecast.
##
## Strikes are at least MIN_STRIKE_GAP apart and flash at most twice, which keeps any one
## second below three flashes (WCAG 2.3.2).

## Lightning struck at `at`, `distance` metres away. Its thunder follows later.
signal struck(at: Vector3, distance: float)

const MIN_STRIKE_GAP := 1.5
const SECONDS_PER_MINUTE := 60.0
const SPEED_OF_SOUND := 343.0
## A strike's second, weaker flash.
const RETURN_STROKE_CHANCE := 0.5
const RETURN_STROKE_DELAY := 0.22
const RETURN_STROKE_STRENGTH := 0.6
## Seconds for a flash to fall to about a third.
const FLASH_DECAY := 0.12
const FLASH_LENGTH := 1.0
## Brightness of the farthest strike compared with the nearest.
const FAR_BRIGHTNESS := 0.35
## Thunder that can sound at once.
const THUNDER_VOICES := 4
## Above the audible range: the player's distance filter is off, the recordings have it.
const NO_FILTER_HZ := 20500.0
## Strikes beyond this share of the camera's far plane are drawn nearer and smaller, so they
## look the same and are not cut off.
const FAR_PLANE_SHARE := 0.8
const DEFAULT_FAR_PLANE := 4000.0
## Bolts start this far below the camera, so they reach the ground in valleys.
const FOOT_DROP := 80.0
## Smallest bolt width, as a share of its distance (a few pixels).
const MIN_WIDTH_SHARE := 0.008
## Drawn after transparent things such as Sky3D's fog, which would hide them.
const GLOW_PRIORITY := 126
const BOLT_PRIORITY := 127
const BOLT_BRIGHTNESS := 4.0
const GLOW_BRIGHTNESS := 1.6
## Each pass splits every stretch of a bolt in two.
const BOLT_PASSES := 7
const BRANCH_PASSES := 4
## Where along the bolt branches leave it (0 cloud, 1 ground), how long and wide they are
## compared with it, and how far they lean out compared with how far they drop.
const BRANCH_START := Vector2(0.1, 0.7)
const BRANCH_LENGTH := Vector2(0.12, 0.35)
const BRANCH_WIDTH := 0.45
const BRANCH_LEAN := Vector2(0.4, 1.1)
## How far sideways a bolt's top is from its foot, as a share of its height.
const BOLT_LEAN := 0.25
## Strikes in a storm on the horizon: how far they spread around its middle (radians, and as
## a share of its distance), how many show a bolt below the cloud, how bright that bolt is, and
## how much of the light reaches the world here.
const DISTANT_SPREAD := 0.22
const DISTANT_DEPTH := 0.12
const DISTANT_BOLT_SHARE := 0.35
const DISTANT_BRIGHTNESS := 0.7
const DISTANT_LIGHT := 0.08
const TEXTURE_SIZE := 64
const EDGE_TEXTURE_HEIGHT := 4
## The glow fades out smoothly from its middle and spreads sideways along the clouds.
const GLOW_OFFSETS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
const GLOW_ALPHAS: Array[float] = [1.0, 0.68, 0.32, 0.11, 0.025, 0.0]
const GLOW_SHAPE := Vector3(1.5, 1.0, 1.0)
## Across a bolt: a thin bright core in a faint, soft edge.
const EDGE_OFFSETS: Array[float] = [0.0, 0.4, 0.5, 0.6, 1.0]
const EDGE_ALPHAS: Array[float] = [0.0, 0.08, 1.0, 0.08, 0.0]

var settings := WeatherLightningSettings.new()
## Where a storm on the horizon stands, from the camera (x east, y south), and the share of
## strikes that happen there instead of around the camera.
var storm_position := Vector2.ZERO
var storm_share := 0.0
## True when the clouds themselves light up (WeatherClouds), so the glow drawn in front of
## them is not needed.
var clouds_light_up := false

## The strike under way: where it is from the camera (at the camera's height), whether it is in
## the storm on the horizon, how high up in the cloud it is (0 to 1), and how bright its flash
## is right now (0 when dark).
var strike_offset := Vector3.ZERO
var is_strike_distant := false
var strike_height := 0.0
var flash_level := 0.0

var _random := RandomNumberGenerator.new()
## Strikes still to build up before the next one; counts down with the strike rate.
var _charge := 0.0
var _requested := false
var _since_strike := MIN_STRIKE_GAP
var _has_return_stroke := false
var _brightness := 0.0
var _light_share := 1.0
## Thunder on its way: {wait, at, distance}.
var _coming_thunder: Array[Dictionary] = []
## Stands where the strike is, facing the camera.
var _strike: Node3D
var _bolt: MeshInstance3D
var _glow: MeshInstance3D
var _light: DirectionalLight3D
var _bolt_material: StandardMaterial3D
var _glow_material: StandardMaterial3D
var _voices: Array[AudioStreamPlayer3D] = []


func _init() -> void:
	top_level = true
	_build_visuals()
	for index in THUNDER_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		voice.attenuation_filter_cutoff_hz = NO_FILTER_HZ
		add_child(voice)
		_voices.append(voice)
	reseed(0)


## Restarts the strikes from `seed_value`.
func reseed(seed_value: int) -> void:
	_random.seed = seed_value
	_charge = _next_charge()


## Runs lightning for one frame, striking `strikes_per_minute` times a minute on average
## around `viewer` (the camera).
func advance(delta: float, strikes_per_minute: float, viewer: Node3D) -> void:
	_since_strike += delta
	_charge -= delta * strikes_per_minute / SECONDS_PER_MINUTE
	var due := _requested or (_charge <= 0.0 and strikes_per_minute > 0.0)
	if due and viewer and _since_strike >= MIN_STRIKE_GAP:
		_strike_around(viewer)
	_update_flash()
	_advance_thunder(delta)


## Strikes as soon as the gap since the last strike allows, whatever the weather.
func request_strike() -> void:
	_requested = true


## Drops everything under way: the flash, and thunder still coming or sounding.
func clear() -> void:
	_requested = false
	_coming_thunder.clear()
	_since_strike = MIN_STRIKE_GAP
	_update_flash()
	for voice in _voices:
		voice.stop()


## Strikes until the next one, exponentially distributed: strikes are independent.
func _next_charge() -> float:
	return -log(1.0 - _random.randf())


# --- Striking --------------------------------------------------------------------------

func _strike_around(viewer: Node3D) -> void:
	_requested = false
	_charge = _next_charge()
	_since_strike = 0.0
	_has_return_stroke = _random.randf() < RETURN_STROKE_CHANCE
	is_strike_distant = storm_share > 0.0 and _random.randf() < storm_share
	strike_height = _random.randf()
	var distance: float
	var toward: Vector3
	if is_strike_distant:
		distance = storm_position.length() * (1.0 + _random.randf_range(-DISTANT_DEPTH, DISTANT_DEPTH))
		toward = Vector3(storm_position.x, 0.0, storm_position.y).normalized()
		toward = toward.rotated(Vector3.UP, _random.randf_range(-DISTANT_SPREAD, DISTANT_SPREAD))
		_brightness = DISTANT_BRIGHTNESS
		_light_share = DISTANT_LIGHT
	else:
		var farthest := maxf(settings.min_distance, settings.max_distance)
		distance = _random.randf_range(settings.min_distance, farthest)
		toward = Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU)
		_brightness = lerpf(1.0, FAR_BRIGHTNESS, inverse_lerp(0.0, farthest, distance))
		_light_share = 1.0
	strike_offset = toward * distance
	var at := viewer.global_position + strike_offset
	_place_strike(viewer, toward, distance)
	_coming_thunder.append({wait = distance / SPEED_OF_SOUND, at = at, distance = distance})
	struck.emit(at, distance)


func _place_strike(viewer: Node3D, toward: Vector3, distance: float) -> void:
	var camera := viewer as Camera3D
	var reach := (camera.far if camera else DEFAULT_FAR_PLANE) * FAR_PLANE_SHARE
	var shrink := minf(1.0, reach / Vector2(distance, settings.cloud_height).length())
	var foot := toward * distance + Vector3.DOWN * FOOT_DROP
	var facing := Basis.looking_at(toward)
	_strike.global_transform = Transform3D(facing.scaled(Vector3.ONE * shrink), viewer.global_position + foot * shrink)
	var height := settings.cloud_height + FOOT_DROP
	_bolt.visible = _random.randf() < (DISTANT_BOLT_SHARE if is_strike_distant else settings.bolt_share)
	if _bolt.visible:
		_bolt.mesh = _bolt_mesh(height, maxf(settings.bolt_width, distance * MIN_WIDTH_SHARE))
	_glow.visible = not clouds_light_up
	_glow.position = Vector3.UP * height
	_glow.scale = GLOW_SHAPE * maxf(settings.glow_size * distance, 1.0)
	# The light shines from the clouds at the strike toward the camera.
	_light.global_basis = Basis.looking_at(-(toward * distance + Vector3.UP * settings.cloud_height))


func _update_flash() -> void:
	var flash := _flash_at(_since_strike)
	if _has_return_stroke:
		flash = maxf(flash, _flash_at(_since_strike - RETURN_STROKE_DELAY) * RETURN_STROKE_STRENGTH)
	flash *= _brightness * settings.flash_strength
	flash_level = flash
	var is_lit := flash > 0.0
	_strike.visible = is_lit
	_light.visible = is_lit
	if not is_lit:
		return
	_light.light_color = settings.colour
	_light.light_energy = settings.light_energy * flash * _light_share
	_bolt_material.albedo_color = _shade(BOLT_BRIGHTNESS * flash)
	_glow_material.albedo_color = _shade(GLOW_BRIGHTNESS * flash)


## Brightness of a flash `age` seconds after it lit.
func _flash_at(age: float) -> float:
	return exp(-age / FLASH_DECAY) if age >= 0.0 and age < FLASH_LENGTH else 0.0


func _shade(brightness: float) -> Color:
	var shade := settings.colour * brightness
	shade.a = 1.0
	return shade


# --- Thunder ---------------------------------------------------------------------------

func _advance_thunder(delta: float) -> void:
	for thunder in _coming_thunder:
		thunder.wait -= delta
	while not _coming_thunder.is_empty():
		var arrived := _coming_thunder.find_custom(func(thunder: Dictionary) -> bool: return thunder.wait <= 0.0)
		if arrived < 0:
			return
		var thunder: Dictionary = _coming_thunder.pop_at(arrived)
		_play_thunder(thunder.at, thunder.distance)


func _play_thunder(at: Vector3, distance: float) -> void:
	var sounds := settings.close_sounds if distance < settings.close_distance else settings.far_sounds
	if sounds.is_empty():
		return
	var voice := _free_voice()
	voice.stream = sounds[_random.randi_range(0, sounds.size() - 1)]
	voice.global_position = at
	var farness := clampf(inverse_lerp(settings.min_distance, maxf(settings.max_distance, settings.min_distance + 1.0), distance), 0.0, 1.0)
	voice.volume_db = settings.volume_db - settings.distance_drop_db * farness
	voice.pitch_scale = 1.0 + _random.randf_range(-settings.pitch_variation, settings.pitch_variation)
	voice.play()


## A voice that is not sounding, or else the one that has sounded longest.
func _free_voice() -> AudioStreamPlayer3D:
	var oldest := _voices[0]
	for voice in _voices:
		if not voice.playing:
			return voice
		if voice.get_playback_position() > oldest.get_playback_position():
			oldest = voice
	return oldest


# --- Building --------------------------------------------------------------------------

func _build_visuals() -> void:
	_strike = Node3D.new()
	add_child(_strike)
	_bolt_material = _glowing_material(_edge_texture(), BOLT_PRIORITY)
	_bolt = MeshInstance3D.new()
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.material_override = _bolt_material
	_strike.add_child(_bolt)
	_glow_material = _glowing_material(_glow_texture(), GLOW_PRIORITY)
	_glow = MeshInstance3D.new()
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.mesh = QuadMesh.new()
	_glow.material_override = _glow_material
	_strike.add_child(_glow)
	_light = DirectionalLight3D.new()
	_light.shadow_enabled = false
	# Lights the world only; a sky shader would draw it as another sun.
	_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_light)
	_strike.visible = false
	_light.visible = false


## Unshaded and added to what is behind it, so black is invisible.
func _glowing_material(texture: Texture2D, priority: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	material.albedo_texture = texture
	material.render_priority = priority
	return material


func _edge_texture() -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = TEXTURE_SIZE
	texture.height = EDGE_TEXTURE_HEIGHT
	texture.gradient = _fading_gradient(PackedFloat32Array(EDGE_OFFSETS), PackedFloat32Array(EDGE_ALPHAS))
	return texture


func _glow_texture() -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = TEXTURE_SIZE
	texture.height = TEXTURE_SIZE
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = _fading_gradient(PackedFloat32Array(GLOW_OFFSETS), PackedFloat32Array(GLOW_ALPHAS))
	return texture


func _fading_gradient(offsets: PackedFloat32Array, alphas: PackedFloat32Array) -> Gradient:
	var colours := PackedColorArray()
	for alpha in alphas:
		colours.append(Color(1.0, 1.0, 1.0, alpha))
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colours
	return gradient


## A crooked ribbon from the clouds to the ground with branches, flat in its own XY plane.
func _bolt_mesh(height: float, width: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector2(_random.randf_range(-BOLT_LEAN, BOLT_LEAN) * height, height)
	var trunk := _crooked_line(top, Vector2.ZERO, BOLT_PASSES)
	_add_ribbon(surface, trunk, width)
	for index in settings.branches:
		var start := trunk[int(_random.randf_range(BRANCH_START.x, BRANCH_START.y) * (trunk.size() - 1))]
		var drop := minf(_random.randf_range(BRANCH_LENGTH.x, BRANCH_LENGTH.y) * height, start.y)
		var side := 1.0 if _random.randf() < 0.5 else -1.0
		var tip := start + Vector2(side * _random.randf_range(BRANCH_LEAN.x, BRANCH_LEAN.y) * drop, -drop)
		_add_ribbon(surface, _crooked_line(start, tip, BRANCH_PASSES), width * BRANCH_WIDTH)
	return surface.commit()


## Splits a line in two over and over, pushing each new point sideways.
func _crooked_line(from: Vector2, to: Vector2, passes: int) -> PackedVector2Array:
	var points := PackedVector2Array([from, to])
	for step in passes:
		var finer := PackedVector2Array([points[0]])
		for index in range(1, points.size()):
			var stretch := points[index] - points[index - 1]
			var kink := _random.randf_range(-settings.jaggedness, settings.jaggedness)
			finer.append(points[index - 1] + stretch * 0.5 + stretch.orthogonal() * kink)
			finer.append(points[index])
		points = finer
	return points


func _add_ribbon(surface: SurfaceTool, points: PackedVector2Array, width: float) -> void:
	var last := points.size() - 1
	for index in last:
		var from := points[index]
		var to := points[index + 1]
		# Stretches share their corners, so the ribbon has no gaps where it bends.
		var from_side := (to - points[maxi(index - 1, 0)]).orthogonal().normalized() * width * 0.5
		var to_side := (points[mini(index + 2, last)] - from).orthogonal().normalized() * width * 0.5
		for corner: Array in [[from - from_side, 0.0], [from + from_side, 1.0], [to + to_side, 1.0],
				[from - from_side, 0.0], [to + to_side, 1.0], [to - to_side, 0.0]]:
			surface.set_uv(Vector2(corner[1], 0.5))
			surface.add_vertex(Vector3(corner[0].x, corner[0].y, 0.0))
