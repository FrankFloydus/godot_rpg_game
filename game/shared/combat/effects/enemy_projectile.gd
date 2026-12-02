extends Node3D

const Impacts := preload("res://shared/combat/effects/combat_impact.gd")
const ImpactSequence := preload("res://script/combat/ability_impact_sequence.gd")
const Presentation := preload("res://script/combat/ability_presentation_runtime.gd")
const Trajectory := preload("res://shared/combat/effects/projectile_trajectory.gd")
const MAGIC_STYLE := {"fire": 1, "cold": 2, "lightning": 3, "poison": 4}
const TRAIL_FADE_MARGIN := 0.04
const WORLD_LAYER := 1
const PLAYER_LAYER := 2
const ENEMY_LAYER := 4

var recycler := Callable()
var _direction := Vector3.ZERO
var _speed := 0.0
var _gravity := 0.0
var _flight_velocity := Vector3.ZERO
var _damage := 0.0
var _type := ""
var _status := ""
var _ability: Dictionary = {}
var _source: WeakRef
var _player: WeakRef
var _travel_left := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _trace := Callable()
var _trace_origin := Vector3.ZERO
var _trace_points := PackedVector3Array()
var _fade_remaining := 0.0
var _flight_scope: Node3D
var _custom_visual: Node3D
var _friendly := false
var _friendly_hit := Callable()

@onready var _arrow := get_node_or_null("Arrow") as Node3D
@onready var _shell_shard := get_node_or_null("ShellShard") as MeshInstance3D
@onready var _silk_needle := get_node_or_null("SilkNeedle") as MeshInstance3D
@onready var _bolt := get_node_or_null("Bolt") as Node3D
@onready var _core := get_node_or_null("Bolt/Core") as MeshInstance3D
@onready var _trail := get_node_or_null("Bolt/Trail") as GPUParticles3D


func _ready() -> void:
	set_physics_process(false)


func in_flight() -> bool:
	return _speed > 0.0


func launch(start: Vector3, target: Vector3, speed: float, damage: float, damage_type: String, status: String,
		source: Node3D, player: Node3D, color: Color, travel_limit := 20.0, ability: Dictionary = {},
		trace: Callable = Callable(), friendly_hit: Callable = Callable()) -> void:
	global_position = start
	show()
	set_physics_process(true)
	_trace_origin = start
	_trace = trace
	_direction = (target - start).normalized()
	if _direction == Vector3.ZERO:
		_direction = Vector3.FORWARD
	_speed = speed
	_flight_velocity = _direction * speed
	var definition := ability.get("definition") as AbilityDefinition
	_gravity = maxf(definition.delivery.projectile_gravity, 0.0) if definition != null and definition.delivery != null else 0.0
	if _gravity > 0.0 and trace.is_valid():
		_trace_points.append(start)
	_travel_left = maxf(0.0, travel_limit)
	_friendly_hit = friendly_hit
	_friendly = friendly_hit.is_valid()
	_ray.collision_mask = WORLD_LAYER | (ENEMY_LAYER if _friendly else PLAYER_LAYER)
	_ray.hit_from_inside = true
	_damage = damage
	_type = damage_type
	_status = status
	_ability = ability
	_source = weakref(source)
	_player = weakref(player)
	_face_flight()
	reset_physics_interpolation()
	var preset := definition.delivery.projectile if definition != null and definition.delivery != null else null
	var cue := preset.flight_cue if preset != null else null
	_build_model(color, definition, preset, cue)
	_flight_scope = Presentation.start_attached(definition, AbilityCue.Event.FLIGHT, self, Vector3.ZERO, true, cue)


func _physics_process(delta: float) -> void:
	if not in_flight():
		_fade_remaining -= delta
		if _fade_remaining <= 0.0:
			_return_or_free()
		return
	var distance := minf(_travel_left, _speed * delta)
	if distance <= 0.0:
		if _travel_left <= 0.0:
			_end_flight(global_position, false)
		return
	var old := global_position
	var next := old + _direction * distance
	var step_time := distance / _speed
	if _gravity > 0.0:
		next = Trajectory.position_at(old, _flight_velocity, _gravity, step_time)
	_ray.from = old
	_ray.to = next
	var collision := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not collision.is_empty():
		if _gravity > 0.0:
			var step_fraction := clampf(old.distance_to(collision.position) / maxf(old.distance_to(next), 0.00001), 0.0, 1.0)
			_direction = (_flight_velocity + Vector3.DOWN * (_gravity * step_time * step_fraction)).normalized()
		global_position = collision.position
		_end_flight(collision.position, _resolve_contact(collision))
		return
	global_position = next
	if _gravity > 0.0:
		_flight_velocity += Vector3.DOWN * (_gravity * step_time)
		if not _flight_velocity.is_zero_approx():
			_direction = _flight_velocity.normalized()
			_face_flight()
		if _trace.is_valid():
			_trace_points.append(next)
	_travel_left -= distance
	if _travel_left <= 0.0:
		_end_flight(global_position, false)


func _resolve_contact(collision: Dictionary) -> bool:
	var landed := false
	var source := _source.get_ref() as Node3D if _source != null else null
	var player := _player.get_ref() as Node3D if _player != null else null
	var definition := _ability.get("definition") as AbilityDefinition
	var encounter := get_parent() as Node3D
	var collider := collision.collider as Node3D
	if _friendly and is_instance_valid(collider) and collider.is_in_group(&"enemies"):
		if _friendly_hit.is_valid():
			landed = _friendly_hit.call(collider, collision.position, _direction) == true
	elif not _friendly and is_instance_valid(player) and collider == player and player.has_method("receive_enemy_hit"):
		landed = player.receive_enemy_hit(_damage, _type, _status, source, _ability) == true
		if landed and is_instance_valid(source) and source.has_method("on_projectile_hit"):
			source.on_projectile_hit()
	elif collider is StaticBody3D:
		if not Presentation.replaces_visual(definition, AbilityCue.Event.IMPACT):
			var surface := &"arrow" if _type == "physical" else StringName("arcane_" + _type)
			Impacts.contact(encounter, collision.position, collision.normal, surface)
		Presentation.play_at(definition, AbilityCue.Event.IMPACT, encounter, collision.position, collision.normal)
	if (_friendly or is_instance_valid(player)) and definition != null and definition.delivery != null:
		ImpactSequence.fire(definition.delivery.on_impact, encounter, collision.position,
			source, player, collider if landed else null, _damage, _type, _ability, _trace)
	return landed


func _end_flight(point: Vector3, hit: bool) -> void:
	if _trace.is_valid():
		var result := {"shape": "line", "origin": _trace_origin, "end": point, "hit": hit}
		if not _trace_points.is_empty():
			if _trace_points[-1] != point:
				_trace_points.append(point)
			result["points"] = _trace_points
		_trace.call(result)
	_retire_visual()


func _face_flight() -> void:
	var aim_up := Vector3.FORWARD if absf(_direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	look_at(global_position + _direction, aim_up)

func _build_model(color: Color, definition: AbilityDefinition, preset: AbilityProjectile, cue: AbilityCue) -> void:
	var appearance := _appearance(definition, preset)
	var uses_cue_visual := Presentation.replaces_visual(definition, AbilityCue.Event.FLIGHT, cue)
	if not uses_cue_visual and preset != null and preset.flight_visual != null \
			and preset.flight_visual.can_instantiate():
		var visual := preset.flight_visual.instantiate()
		if visual is Node3D:
			_custom_visual = visual
			_custom_visual.top_level = false
			add_child(_custom_visual)
		elif visual != null:
			visual.free()
	var uses_built_in := not uses_cue_visual and _custom_visual == null
	_set_visible(_arrow, uses_built_in and appearance == AbilityProjectile.Appearance.ARROW)
	_set_visible(_shell_shard, uses_built_in and appearance == AbilityProjectile.Appearance.SHELL_SHARD)
	_set_visible(_silk_needle, uses_built_in and appearance == AbilityProjectile.Appearance.SILK_NEEDLE)
	var show_bolt := uses_built_in and appearance == AbilityProjectile.Appearance.BOLT
	_set_visible(_bolt, show_bolt)
	_set_visible(_core, show_bolt)
	if _trail != null:
		_trail.emitting = show_bolt
	if not show_bolt:
		return
	var tint := preset.tint if preset != null and preset.override_tint else color
	var element: int = MAGIC_STYLE.get(_type, 0)
	if _core != null:
		_core.set_instance_shader_parameter(&"bolt_tint", tint)
		_core.set_instance_shader_parameter(&"element", element)
	if _trail != null:
		_trail.set_instance_shader_parameter(&"element", element)
		var particles := _trail.process_material as ParticleProcessMaterial
		if particles != null:
			particles.color = tint
		_trail.restart()


func _appearance(definition: AbilityDefinition, preset: AbilityProjectile) -> AbilityProjectile.Appearance:
	if preset != null and preset.appearance != AbilityProjectile.Appearance.DAMAGE_TYPE:
		return preset.appearance
	if definition != null:
		match StringName(definition.execution_profile.get("projectile_style", "")):
			&"shell_shard":
				return AbilityProjectile.Appearance.SHELL_SHARD
			&"silk_needle":
				return AbilityProjectile.Appearance.SILK_NEEDLE
	return AbilityProjectile.Appearance.ARROW if _type == "physical" else AbilityProjectile.Appearance.BOLT


func _set_visible(node: Node3D, shown: bool) -> void:
	if node != null:
		node.visible = shown


func _retire_visual() -> void:
	Presentation.stop(_flight_scope)
	_flight_scope = null
	if is_instance_valid(_custom_visual):
		_custom_visual.hide()
		_custom_visual.queue_free()
		_custom_visual = null
	_direction = Vector3.ZERO
	_speed = 0.0
	_gravity = 0.0
	_flight_velocity = Vector3.ZERO
	_travel_left = 0.0
	_damage = 0.0
	_type = ""
	_status = ""
	_ability = {}
	_source = null
	_player = null
	_trace = Callable()
	_friendly = false
	_friendly_hit = Callable()
	_trace_origin = Vector3.ZERO
	_trace_points = PackedVector3Array()
	_ray.from = Vector3.ZERO
	_ray.to = Vector3.ZERO
	_set_visible(_arrow, false)
	_set_visible(_shell_shard, false)
	_set_visible(_silk_needle, false)
	_set_visible(_core, false)
	if _trail != null and _trail.emitting:
		# The particles use world space. Keep them alive without the core until they dissipate.
		_trail.emitting = false
		_fade_remaining = _trail.lifetime + TRAIL_FADE_MARGIN
	else:
		_return_or_free()


func _return_or_free() -> void:
	_fade_remaining = 0.0
	hide()
	_set_visible(_bolt, false)
	set_physics_process(false)
	if recycler.is_valid():
		recycler.call(self)
	else:
		queue_free()
