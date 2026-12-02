extends MeshInstance3D
## A stationary strip of spilt wax. The cast's warning and residue share one footprint.

const GroundCast := preload("res://script/combat/ground_cast.gd")
const VISUAL_FLOOR_LIFT := 0.069
const FADE_SECONDS := 0.43

var _caster: Node3D
var _recipient: Node3D
var _origin: Vector3
var _direction: Vector3
var _footprint: Dictionary
var _ability: Dictionary
var _damage := 0.0
var _duration := 0.0
var _tick_interval := 0.0
var _tick_multiplier := 0.0
var _age := 0.0
var _next_tick := 0.0


func _ready() -> void:
	set_physics_process(false)


func ignite(caster: Node3D, player: Node3D, origin: Vector3, direction: Vector3, reach: float,
		width: float, damage: float, profile: Dictionary, ability: Dictionary, trace: Callable) -> void:
	_caster = caster
	_recipient = player
	_origin = origin
	_direction = direction
	_footprint = {"shape": "lane", "reach": reach, "width": width}
	_ability = ability.duplicate()
	_damage = damage
	_duration = maxf(0.0, float(profile["pool_seconds"]))
	_tick_interval = maxf(0.1, float(profile["tick_interval"]))
	_tick_multiplier = maxf(0.0, float(profile["tick_multiplier"]))
	_next_tick = _tick_interval
	global_position = origin + direction * reach * 0.5 + Vector3.UP * VISUAL_FLOOR_LIFT
	global_rotation = Vector3(0.0, atan2(-direction.x, -direction.z), 0.0)
	scale = Vector3(width, 1.0, reach * 0.5)
	set_instance_shader_parameter("strength", 1.0)
	var hit := _apply_contact(_damage)
	if trace.is_valid():
		trace.call({"shape": "lane", "origin": origin + Vector3.UP * VISUAL_FLOOR_LIFT,
			"direction": direction, "reach": reach, "width": width, "hit": hit})
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_recipient):
		queue_free()
		return
	if _recipient.get("gameplay_enabled") == false:
		return
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	if _age >= _next_tick:
		_apply_contact(_damage * _tick_multiplier)
		_next_tick += _tick_interval
	set_instance_shader_parameter("strength", smoothstep(0.0, FADE_SECONDS, _duration - _age))


func _apply_contact(damage: float) -> bool:
	if not is_instance_valid(_recipient) or not _recipient.has_method("receive_ground_damage"):
		return false
	if _recipient.get("gameplay_enabled") == false or _recipient.get("combat_enabled") == false:
		return false
	if not GroundCast.target_in_footprint(self, _recipient, _footprint, _origin, _direction):
		return false
	# Shutting a door after the spill must also cut off contact on the other side.
	var flat := _recipient.global_position - _origin
	flat.y = 0.0
	var distance := flat.length()
	if distance > 0.01 and GroundCast.open_length(self, _origin, flat / distance, distance, 0.0, 0.20) < distance:
		return false
	var source := _caster if is_instance_valid(_caster) else null
	return _recipient.receive_ground_damage(damage, "fire", source, _ability) == true