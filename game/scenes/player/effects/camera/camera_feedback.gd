extends CanvasLayer
## Bridges Crimson Carnage's camera effects to Godot_RPG_Game's live player.

enum ShakePriority { WEAPON = 1, WEAPON_STOP, BLOCK, DAMAGE, GUARD_BREAK }

const WeaponHitShake := preload("res://data/presentation/weapon_hit_shake.gd")
const DEFAULT_WEAPON_HIT_SHAKE := preload("res://shared/equipment/weapon_hit_shake.tres")
const SCREEN_BLOOD_RULES := preload("res://scenes/player/effects/camera/screen_blood_rules.tres")
const GUARD_IMPACT_FLASH := preload("res://scenes/player/effects/camera/guard_impact_flash.tscn")
const SceneContourShader := preload("res://scenes/player/effects/camera/scene_contours.gdshader")
const PIXELIZATION_STATE := &"_camera_feedback_pixelization"
const NATIVE_GRID := &"retro_native_grid"
const RETRO_RANK_TEXTURE := "res://scenes/player/effects/camera/retro_blue_noise.png"
const MIN_3D_SCALE := 0.1
const SCENE_EFFECTS: Array[StringName] = [
	&"pixelization", &"dithering", &"posterization", &"vignette",
]
const CONTOUR_PARAMETERS: Array[StringName] = [
	&"outline_width", &"outline_threshold", &"outline_strength", &"outline_color",
	&"outline_fade_start", &"outline_fade_end",
]

@onready var _scene_effects: Control = $SceneEffects
@onready var _scene_filter: ColorRect = $SceneEffects/Filter
@onready var _scene_material: ShaderMaterial = _scene_filter.material
@onready var _scene_contours: MeshInstance3D = $SceneContours
@onready var _contour_material: ShaderMaterial = _scene_contours.material_override
@onready var _lens := $LensBlood
@onready var _vignette := $DamageVignette
@onready var _indicator := $DamageIndicator
var _player: CharacterBody3D
var _camera: FirstPersonCameraEffects
var weapon_hit_shake: WeaponHitShake = DEFAULT_WEAPON_HIT_SHAKE
var _impact_lean := 0.0
var _combat_was_live := false
var _death_splatter_delay := 0.0
var _guard_flash: ColorRect
var _guard_flash_material: ShaderMaterial
var _guard_flash_tween: Tween
var _retro_shader: Shader
var _has_native_grid := false
var _pixelization_viewport: Viewport
var _native_grid := Vector2.ZERO


func _enter_tree() -> void:
	# Live shader tuning also works while the game is paused.
	get_tree().process_frame.connect(_update_scene_effects)


func _exit_tree() -> void:
	get_tree().process_frame.disconnect(_update_scene_effects)
	_release_native_pixelization()


func _ready() -> void:
	_guard_flash = GUARD_IMPACT_FLASH.instantiate() as ColorRect
	_guard_flash_material = _guard_flash.material
	add_child(_guard_flash)
	if _contour_material.shader == null:
		_contour_material.shader = SceneContourShader
	_contour_material.render_priority = -127


func bind_player(player: CharacterBody3D, camera: FirstPersonCameraEffects) -> void:
	_player = player
	_camera = camera
	_indicator.observer = player
	_indicator.view = camera
	player.vitals_changed.connect(_refresh_health)
	_refresh_health()
	_update_scene_effects()


func present_hit(life_lost: float, ward_lost: float, source: Vector3, blood: bool,
		direct_hit := false, hard_hit := false) -> void:
	if not is_instance_valid(_player) or life_lost + ward_lost <= 0.0:
		return
	if life_lost > 0.0:
		_vignette.pulse()
	if source.is_finite():
		_indicator.show_hit(source)
	if direct_hit and source.is_finite():
		var lateral := _player.global_basis.x.dot((source - _player.global_position).normalized())
		_impact_lean = clampf(_impact_lean + lateral * (0.018 + 0.005 * life_lost), -0.065, 0.065)
	if SCREEN_BLOOD_RULES.received_hits and blood and life_lost > 0.0:
		_lens.play_splatter()
	if direct_hit:
		var fraction := (life_lost + ward_lost * 0.55) / maxf(1.0, float(_player.stats.max_health))
		if hard_hit or fraction >= 0.075:
			var force := lerpf(0.38, 1.0, smoothstep(0.075, 0.40, fraction))
			if hard_hit:
				force = maxf(0.82, force)
			var side := _impact_side(source)
			_camera.kick_combat_view(Vector3(1.80, side * 1.35, -side * 1.80) * force,
				lerpf(0.15, 0.24, force), ShakePriority.DAMAGE)


func present_nearby_enemy_death(point: Vector3) -> void:
	if not SCREEN_BLOOD_RULES.nearby_deaths or _death_splatter_delay > 0.0 \
			or not is_instance_valid(_camera) or not point.is_finite():
		return
	var radius: float = SCREEN_BLOOD_RULES.nearby_death_distance
	if _camera.get_camera_transform().origin.distance_squared_to(point) >= radius * radius:
		return
	if SCREEN_BLOOD_RULES.visible_deaths_only and not _camera.is_position_in_frustum(point):
		return
	_death_splatter_delay = SCREEN_BLOOD_RULES.nearby_death_interval
	_lens.play_splatter()


func present_guard_impact(source: Vector3, fraction: float, broken: bool, damage_type := "") -> void:
	if get_viewport().get_camera_3d() == _camera:
		if _guard_flash_tween != null:
			_guard_flash_tween.kill()
		_guard_flash_material.set_shader_parameter(&"tint", Color(0.42, 0.95, 0.57) if damage_type == "poison"
			else Color(1.0, 0.77, 0.44))
		_set_guard_flash_progress(0.0)
		_guard_flash.show()
		_guard_flash_tween = create_tween()
		_guard_flash_tween.tween_method(_set_guard_flash_progress, 0.0, 1.0, 0.17)
		_guard_flash_tween.tween_callback(_guard_flash.hide)
	var side := _impact_side(source)
	if broken:
		_camera.kick_combat_view(Vector3(2.10, side * 0.80, -side * 1.65), 0.24,
			ShakePriority.GUARD_BREAK)
	else:
		var force := lerpf(0.36, 0.85, smoothstep(0.18, 0.62, fraction))
		_camera.kick_combat_view(Vector3(0.82, side * 0.52, -side * 0.95) * force, 0.14,
			ShakePriority.BLOCK)


func _set_guard_flash_progress(progress: float) -> void:
	_guard_flash_material.set_shader_parameter(&"progress", progress)


func present_weapon_impact(point: Vector3, travel: Vector3, weapon_type: String, charged: bool,
		hits: int, critical: bool, clip: StringName = &"") -> void:
	_present_weapon_shake(point, travel, Vector3.ZERO, weapon_type, &"body", charged,
		ShakePriority.WEAPON, hits, critical, clip)


func present_surface_impact(point: Vector3, weapon_type: String, kind: StringName, charged: bool,
		clip: StringName = &"") -> void:
	_present_weapon_shake(point, Vector3.ZERO, Vector3.ZERO, weapon_type, kind, charged,
		ShakePriority.WEAPON, 1, false, clip)


func present_mace_contact(point: Vector3, travel: Vector3, normal: Vector3,
		kind: StringName, charged: bool, clip: StringName = &"") -> void:
	present_melee_contact(point, travel, normal, "mace_2h", kind, charged, clip, kind != &"breakable")


func present_melee_contact(point: Vector3, travel: Vector3, normal: Vector3, weapon_type: String,
		kind: StringName, charged: bool, clip: StringName, stopped: bool) -> void:
	var priority := ShakePriority.WEAPON_STOP if stopped else ShakePriority.WEAPON
	_present_weapon_shake(point, travel, normal, weapon_type, kind, charged, priority, 1, false, clip)


func _present_weapon_shake(point: Vector3, travel: Vector3, normal: Vector3, weapon_type: String,
		kind: StringName, charged: bool, priority: int, hits: int, critical: bool, clip: StringName) -> void:
	var aim := _camera.aim_transform()
	var direction := travel.normalized() if travel.is_finite() else Vector3.ZERO
	var to_point := aim.origin.direction_to(point) if point.is_finite() else Vector3.ZERO
	if direction.is_zero_approx():
		direction = -aim.basis.z if to_point.is_zero_approx() else to_point
	var world_to_aim := aim.basis.inverse()
	var point_side := clampf(aim.basis.x.dot(to_point), -1.0, 1.0)
	var kick := weapon_hit_shake.kick_degrees(weapon_type, kind, charged, world_to_aim * direction,
		world_to_aim * normal, point_side, hits, critical, clip)
	var peak := Vector3(kick.x, kick.y, kick.z)
	if not peak.is_zero_approx():
		_camera.kick_combat_view(peak, kick.w, priority, WeaponHitShake.pulse_for(weapon_type, kind, clip))


func present_card_impact() -> void:
	_camera.kick_combat_view(Vector3(-1.48, 0.0, 0.38), 0.19, ShakePriority.BLOCK)


func _impact_side(source: Vector3) -> float:
	if not source.is_finite():
		return 0.0
	var aim := _camera.aim_transform()
	return clampf(aim.basis.x.dot(aim.origin.direction_to(source)), -1.0, 1.0)


func reset_transients() -> void:
	_lens.clear_splatter()
	_indicator.clear_hits()
	_vignette.clear_hit()
	if _guard_flash_tween != null:
		_guard_flash_tween.kill()
	_guard_flash.hide()
	_refresh_health()
	_impact_lean = 0.0
	_death_splatter_delay = 0.0
	if is_instance_valid(_camera):
		_camera.clear_combat_shake()


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var live: bool = _player.combat_enabled
	if _combat_was_live and not live:
		reset_transients()
	_combat_was_live = live
	_death_splatter_delay = maxf(0.0, _death_splatter_delay - delta)
	var actual := _player.get_real_velocity() if _player.gameplay_enabled else Vector3.ZERO
	var body_basis := _player.global_basis
	var forward_speed := -actual.dot(body_basis.z)
	var lateral_speed := actual.dot(body_basis.x)
	var tilt_fraction := clampf(lateral_speed / _camera.full_tilt_speed, -1.0, 1.0)
	var roll := -deg_to_rad(_camera.maximum_tilt) * tilt_fraction
	_impact_lean = move_toward(_impact_lean, 0.0, delta * 0.32)
	_camera.advance_view_roll(roll, _impact_lean, delta)
	_camera.advance_movement_fov(forward_speed / maxf(0.1, _player.base_move_speed), delta)


func _update_scene_effects() -> void:
	# Multiple players can coexist in a viewport during an expedition.
	var viewport := get_viewport()
	if viewport == null or not is_instance_valid(_camera) or viewport.get_camera_3d() != _camera:
		_release_native_pixelization()
		_scene_effects.hide()
		_scene_contours.hide()
		_guard_flash.hide()
		return
	# Shader uniform edits do not emit Resource.changed, so read the authoring material each frame.
	_update_retro_shader()
	_update_native_pixelization(viewport)
	var cartoon: bool = _scene_material.get_shader_parameter(&"cartoonization") == true
	var merge_colors: bool = _scene_material.get_shader_parameter(&"merge_similar_colors") == true \
		and float(_scene_parameter(&"color_merge_strength")) > 0.0
	var grade_scene := merge_colors or (cartoon and float(_scene_parameter(&"cartoon_strength")) > 0.0)
	for effect in SCENE_EFFECTS:
		if _scene_material.get_shader_parameter(effect) == true:
			grade_scene = true
			break
	_scene_effects.visible = grade_scene
	_update_scene_contours(cartoon)


func _update_retro_shader() -> void:
	var shader := _scene_material.shader
	if shader == _retro_shader:
		return
	_release_native_pixelization()
	_retro_shader = shader
	_has_native_grid = shader != null and RenderingServer.shader_get_parameter_default(
		shader.get_rid(), NATIVE_GRID) is Vector2
	if _has_native_grid and ResourceLoader.exists(RETRO_RANK_TEXTURE, "Texture2D"):
		shader.set_default_texture_parameter(&"retro_rank", load(RETRO_RANK_TEXTURE) as Texture2D)


func _update_native_pixelization(viewport: Viewport) -> void:
	if not _has_native_grid or _scene_material.get_shader_parameter(&"pixelization") != true \
			or RenderingServer.get_current_rendering_method() != "forward_plus":
		_release_native_pixelization()
		return
	# Under Canvas Items stretch the visible rect is in layout units.
	var raster := (viewport.get_visible_rect().size * viewport.get_stretch_transform().get_scale()).round()
	var width := minf(roundf(float(_scene_parameter(&"pixel_size"))), raster.x)
	if raster.x < 1.0 or raster.y < 1.0 or width < raster.x * MIN_3D_SCALE:
		_release_native_pixelization()
		return

	var state: Dictionary = viewport.get_meta(PIXELIZATION_STATE, {})
	if state.is_empty():
		state = {"mode": viewport.scaling_3d_mode, "scale": viewport.scaling_3d_scale}
		viewport.set_meta(PIXELIZATION_STATE, state)
	state["owner"] = get_instance_id()
	_pixelization_viewport = viewport
	# Godot truncates the internal extent. A fraction of a texel protects integer widths from float rounding.
	var scale := minf((width + 0.01) / raster.x, 1.0)
	if scale > 0.9999:
		scale = 1.0
	if absf(viewport.scaling_3d_scale - scale) > 0.0000001:
		viewport.scaling_3d_scale = scale
	if viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_NEAREST:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	var grid := (raster * viewport.scaling_3d_scale).floor().clamp(Vector2.ONE, Vector2(16384, 16384))
	if grid != _native_grid:
		_scene_filter.set_instance_shader_parameter(NATIVE_GRID, grid)
		_native_grid = grid


func _release_native_pixelization() -> void:
	if is_instance_valid(_pixelization_viewport):
		var viewport := _pixelization_viewport
		var state: Dictionary = viewport.get_meta(PIXELIZATION_STATE, {})
		if state.get("owner") == get_instance_id():
			viewport.scaling_3d_mode = state["mode"]
			viewport.scaling_3d_scale = state["scale"]
			viewport.remove_meta(PIXELIZATION_STATE)
	_pixelization_viewport = null
	if _native_grid != Vector2.ZERO:
		_scene_filter.set_instance_shader_parameter(NATIVE_GRID, Vector2.ZERO)
		_native_grid = Vector2.ZERO


func _update_scene_contours(cartoon: bool) -> void:
	if not cartoon or float(_scene_parameter(&"outline_width")) <= 0.0 \
			or float(_scene_parameter(&"outline_strength")) <= 0.0:
		_scene_contours.hide()
		return
	for parameter in CONTOUR_PARAMETERS:
		var value: Variant = _scene_parameter(parameter)
		if _contour_material.get_shader_parameter(parameter) != value:
			_contour_material.set_shader_parameter(parameter, value)
	_scene_contours.show()


func _scene_parameter(parameter: StringName) -> Variant:
	var value: Variant = _scene_material.get_shader_parameter(parameter)
	return value if value != null else RenderingServer.shader_get_parameter_default(
		_scene_material.shader.get_rid(), parameter)


func _refresh_health() -> void:
	if not is_instance_valid(_player):
		return
	var max_health := maxf(1.0, float(_player.stats.get("max_health", 1.0)))
	var health := clampf(_player.life / max_health, 0.0, 1.0)
	_vignette.set_health_fraction(health if _player.combat_enabled and health > 0.0 else 1.0)
