extends "res://shared/combat/enemies/ranged_enemy.gd"

const MagusBinding := preload("res://scenes/enemies/ossuary_magus/magus_ability_binding.gd")
const DEFAULT_FOCUS := preload("res://scenes/enemies/ossuary_magus/magus_cast_focus.tscn")
const Cues := preload("res://script/combat/ability_presentation_runtime.gd")
const BOLT := "ossuary_magus_bolt"
const METEOR := "ossuary_magus_meteor"
const BOLT_TINT := Color(0.82, 0.52, 1.14)
const METEOR_TINT := Color(1.0, 0.37, 0.14)

const DEFINITION := {
	"id": 55,
	"name": "Ossuary Magus",
	"level": 4,
	"additional_moves_level": 1,
	"family": "ossuary_magus",
	"weapon": "ritual staff",
	"skin": "bdad93",
	"cloth": "35252b",
	"accent": "9e7954",
	"height": 1.84,
	"width": 0.30,
	"scale": 1.0,
	"part": "bone_shard",
	"ranged": true,
}

var _storm: GroundBarrage
var _cast_skeleton: Skeleton3D
var _cast_hand := -1
var _staff_head := -1
var _cast_focus_scene: PackedScene
var _cast_light: Node3D
var _cast_glow: OmniLight3D
var _channel_anchor: Node3D
var _use_bound_strike_duration := false


func definition() -> Dictionary:
	return DEFINITION


func _ready() -> void:
	super._ready()
	var skeletons := $Model/Rig.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_cast_skeleton = skeletons[0] as Skeleton3D
		_cast_hand = _cast_skeleton.find_bone(&"CastHand")
		_staff_head = _cast_skeleton.find_bone(&"StaffHead")
	_channel_anchor = Node3D.new()
	_channel_anchor.name = "ChannelCueOrigin"
	_channel_anchor.top_level = true
	add_child(_channel_anchor)
	_prepare_cast_focus(null)


func _is_projectile_attack() -> bool:
	# Both moves use a ranged lane and the shared ranged attack budget.
	return _is_barrage(_cast_definition()) or super._is_projectile_attack()


func _predict_target() -> Vector3:
	return _player.global_position if _is_barrage(_cast_definition()) else super._predict_target()


func _attack_is_ready(move: String) -> bool:
	if is_instance_valid(_storm) and _is_barrage(_abilities_by_id.get(move)):
		return false
	return super._attack_is_ready(move)


func select_attack(ready_attacks: Array[String]) -> String:
	if is_inside_tree() and is_instance_valid(_target) and ready_attacks.has(BOLT) and _attack_profiles.has(METEOR):
		var meteor_range := float(_attack_profiles[METEOR]["start"])
		if _flat(_target.global_position - global_position).length_squared() > meteor_range * meteor_range:
			return BOLT
	return super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)


func _begin_attack(direction: Vector3) -> void:
	var ability := _cast_definition()
	var binding := _ability_animation_binding(ability) as MagusBinding
	_use_bound_strike_duration = binding != null and binding.use_release_clip_duration
	if _model.authored_motion:
		_strike_time = -1.0
	super._begin_attack(direction)
	if _uses_bolt_focus(ability, binding) and not Cues.replaces_visual(ability, AbilityCue.Event.WINDUP):
		_show_cast_light(false, binding)
		_update_cast_light(0.0, false, binding)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var ability: AbilityDefinition = _attack_ability.get("definition")
	if ability == null:
		return
	var binding := _ability_animation_binding(ability) as MagusBinding
	if is_instance_valid(_windup_presentation) and _attack_phase == AttackPhase.WINDUP:
		_windup_presentation.global_position = _ability_cue_origin(ability)
	if _attack_phase == AttackPhase.CHANNEL:
		_update_cast_light(1.0, true, binding)
	elif _attack_phase == AttackPhase.WINDUP and is_instance_valid(_cast_light) and _cast_light.visible:
		_update_cast_light(_windup_pose, false, binding)


func _prepare_cast_focus(binding: MagusBinding) -> void:
	var scene := binding.focus_scene if binding != null and binding.focus_scene != null else DEFAULT_FOCUS
	if scene == _cast_focus_scene:
		return
	var instance := scene.instantiate()
	if not instance is Node3D:
		instance.free()
		return
	if is_instance_valid(_cast_light):
		remove_child(_cast_light)
		_cast_light.queue_free()
	_cast_light = instance as Node3D
	_cast_light.name = "CastLight"
	_cast_light.top_level = true
	_cast_glow = _cast_light.get_node_or_null("CastGlow") as OmniLight3D
	if _cast_glow != null:
		_cast_glow.top_level = true
	add_child(_cast_light)
	_cast_focus_scene = scene
	_hide_cast_light()


func _show_cast_light(meteor: bool, binding: MagusBinding) -> void:
	_prepare_cast_focus(binding)
	if not is_instance_valid(_cast_light):
		return
	var tint := binding.energy_tint if binding != null else (METEOR_TINT if meteor else BOLT_TINT)
	if _cast_light is GeometryInstance3D:
		(_cast_light as GeometryInstance3D).set_instance_shader_parameter(&"bolt_tint", tint)
	if _cast_glow != null:
		var fallback_color := Color(1.0, 0.63, 0.35) if meteor else Color(0.72, 0.47, 1.0)
		_cast_glow.light_color = binding.glow_color if binding != null else fallback_color
		_cast_glow.show()
	_cast_light.show()


func _hide_cast_light() -> void:
	if is_instance_valid(_cast_light):
		_cast_light.hide()
	if is_instance_valid(_cast_glow):
		_cast_glow.hide()


func _update_cast_light(progress: float, meteor: bool, binding: MagusBinding) -> void:
	var index := _bound_bone(binding, meteor)
	var point := _cast_point(index, 0.88 if meteor else 0.66)
	if meteor:
		_channel_anchor.global_position = point
	if not is_instance_valid(_cast_light) or not _cast_light.visible:
		return
	_cast_light.global_position = point
	var size_at_release := binding.focus_size if binding != null else (0.31 if meteor else 0.14)
	_cast_light.scale = Vector3.ONE * lerpf(0.024, size_at_release, progress)
	if not is_instance_valid(_cast_glow):
		return
	var forward := -global_basis.z if meteor else _windup_toward
	var chest := global_position + Vector3.UP * _body_height * 0.82 + forward * 0.54
	var chest_weight := binding.glow_toward_chest if binding != null else (0.56 if meteor else 0.24)
	var glow_at_release := binding.glow_energy if binding != null else (2.45 if meteor else 1.85)
	_cast_glow.global_position = point.lerp(chest, chest_weight)
	_cast_glow.light_energy = lerpf(0.12, glow_at_release, smoothstep(0.0, 1.0, progress))


func _bound_bone(binding: EnemyAbilityBinding, channel: bool) -> int:
	if binding != null and is_instance_valid(_cast_skeleton):
		var bone_name := binding.channel_bone if channel and not binding.channel_bone.is_empty() else binding.cast_bone
		if not bone_name.is_empty():
			var bone := _cast_skeleton.find_bone(bone_name)
			if bone >= 0:
				return bone
	return _staff_head if channel else _cast_hand


func _cast_point(bone_index: int, relative_height: float) -> Vector3:
	if is_instance_valid(_cast_skeleton) and bone_index >= 0:
		_cast_skeleton.force_update_all_bone_transforms()
		return _cast_skeleton.to_global(_cast_skeleton.get_bone_global_pose(bone_index).origin)
	return global_position + Vector3.UP * _body_height * relative_height + _windup_toward * 0.32


func _release_attack() -> bool:
	if not _is_barrage(_cast_definition()):
		_hide_cast_light()
	return super._release_attack()


func _is_barrage(ability: AbilityDefinition) -> bool:
	return ability != null and ability.delivery_kind() == AbilityDelivery.Kind.GROUND_BARRAGE


func _uses_bolt_focus(ability: AbilityDefinition, binding: MagusBinding) -> bool:
	if ability == null or ability.delivery_kind() != AbilityDelivery.Kind.PROJECTILE:
		return false
	return binding != null or ability.id == StringName(BOLT)


func _ability_channel_anchor(_ability: AbilityDefinition) -> Node3D:
	return _channel_anchor


func _ability_cue_origin(ability: AbilityDefinition) -> Vector3:
	var channel := _is_barrage(ability)
	return _cast_point(_bound_bone(_ability_animation_binding(ability), channel), 0.88 if channel else 0.66)


func _release_ground_barrage(ability: AbilityDefinition) -> bool:
	var binding := _ability_animation_binding(ability) as MagusBinding
	var tracks := ability.delivery == null or ability.delivery.track_target_during_channel
	if tracks and binding != null and binding.track_target_during_channel and is_instance_valid(_player):
		var toward := _flat(_player.global_position - global_position).normalized()
		if toward != Vector3.ZERO:
			_windup_toward = toward
			_turn(toward, 1.0)
	_channel_anchor.global_position = _ability_cue_origin(ability)
	if not super._release_ground_barrage(ability):
		return false
	_storm = _active_barrage
	if not Cues.replaces_visual(ability, AbilityCue.Event.CHANNEL_LOOP):
		_show_cast_light(true, binding)
	_update_cast_light(1.0, true, binding)
	return true


func _finish_ground_barrage() -> void:
	_hide_cast_light()
	super._finish_ground_barrage()


func _strike_clip_duration() -> float:
	if _use_bound_strike_duration:
		var clip := _model.strike_clip()
		if clip != null and clip.length > 0.0:
			return clip.length
	return super._strike_clip_duration()


func _fire_volley() -> void:
	var ability := _cast_definition()
	var binding := _ability_animation_binding(ability) as MagusBinding
	if _uses_bolt_focus(ability, binding):
		# Commit runs before the normal model update. Sample the release pose for the socket.
		_model.animate(0.0, 0.0, 1.0, -1.0)
	super._fire_volley()


func _projectile_tint(ability: AbilityDefinition, attack_type: String) -> Color:
	var binding := _ability_animation_binding(ability) as MagusBinding
	if _uses_bolt_focus(ability, binding):
		return binding.energy_tint if binding != null else BOLT_TINT
	return super._projectile_tint(ability, attack_type)


func _reset_attack() -> void:
	_discard_storm()
	_hide_cast_light()
	super._reset_attack()


func _die(source: Node3D, direction := Vector3.ZERO, weapon_contact: Dictionary = {},
		overkill := 0.0, body_resistance := 1.0, hit_point := Vector3.INF) -> void:
	_discard_storm()
	super._die(source, direction, weapon_contact, overkill, body_resistance, hit_point)


func _exit_tree() -> void:
	_discard_storm()
	super._exit_tree()


func _discard_storm() -> void:
	if is_instance_valid(_storm) and _storm != _active_barrage:
		_storm.stop()
	_storm = null
	if is_instance_valid(_model):
		_model.stop_channel_animation()
