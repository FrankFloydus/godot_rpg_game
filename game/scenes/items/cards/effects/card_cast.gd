extends RefCounted

const Hits := preload("res://script/combat/hit_effects.gd")
const PULSE := preload("res://scenes/items/cards/effects/card_pulse.tscn")
const Archetype := EffectDefinition.Archetype
const COLORS := {
	"fire": Color("#ffaa66"), "cold": Color("#aadbf3"),
	"physical": Color("#cb8a80"), "lightning": Color("#d9c3ff"),
}


static func play(card: CardDefinition, player: CharacterBody3D, actors: Node3D, selected: Node3D = null) -> void:
	if card == null:
		return
	var ability := {"id": String(card.id), "name": card.display_name, "description": card.description,
		"effect_area_resolved": true}
	player.combat_event.emit({
		"kind": &"cast_end", "side": &"player", "actor": "Player", "ability_id": card.id,
		"ability": card.display_name, "description": card.description, "detail": "Card played",
	})
	var hits: Dictionary[Node3D, Dictionary] = {}
	var radius := 0.0
	var tint := Color("#d4ab71")
	var source := player.global_position + Vector3.UP
	for application in card.effect_applications:
		if application == null or application.effect == null:
			continue
		var effect := application.effect
		if effect.archetype in [Archetype.DAMAGE, Archetype.STUN_BUILDUP] \
				or (effect.archetype == Archetype.STATUS and not effect.beneficial):
			var targets := _enemy_targets(application.area, player, actors, source, selected)
			for target in targets:
				_apply_hostile(application, target, player, source, ability, hits)
			if application.area > radius:
				radius = application.area
				tint = COLORS.get(effect.damage_type, Color.WHITE)
		else:
			_apply_self(application, card, player, actors, ability)
			if effect.archetype == Archetype.SUMMON_ACTORS and radius < 1.65:
				radius = 1.65
				tint = Color("#dcc395")
	_pulse(actors, player.global_position, radius if radius > 0.0 else 1.25, tint)
	if not hits.is_empty():
		player.present_card_impact()


static func _enemy_targets(radius: float, player: CharacterBody3D, actors: Node3D,
		source: Vector3, selected: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var space := player.get_world_3d().direct_space_state
	for enemy: Node3D in player.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() \
				or not actors.is_ancestor_of(enemy) or enemy.health <= 0.0:
			continue
		var target: Vector3 = enemy.aim_point()
		if (radius > 0.0 and source.distance_squared_to(target) > radius * radius) \
				or (radius <= 0.0 and enemy != selected):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(source, target, 1)).is_empty():
			result.append(enemy)
	return result


static func _apply_hostile(application: EffectApplication, target: Node3D, player: CharacterBody3D,
		source: Vector3, ability: Dictionary, hits: Dictionary[Node3D, Dictionary]) -> void:
	var effect := application.effect
	var recent: Dictionary = hits.get(target, {})
	var physical := float(recent.get("physical", 0.0))
	var dealt := float(recent.get("dealt", 0.0))
	if effect.archetype == Archetype.STATUS:
		Hits.apply_on_hit([application], target, physical, dealt, player, ability, player._rng)
		return
	if not Hits.application_applies(application, target, physical, dealt, player, player._rng):
		return
	if effect.archetype == Archetype.STUN_BUILDUP:
		target.receive_stun_impact(application.resolved_magnitude(), player, ability)
		return
	var stats: Dictionary = player.stats
	var average := (float(stats.damage_min) + float(stats.damage_max)) * 0.5
	var amount := application.resolved_damage(0.0, average)
	if amount <= 0.0:
		return
	var point: Vector3 = target.aim_point()
	var contact := {}
	if application.lethal_impact != null:
		var outward := target.global_position - player.global_position
		outward.y = 0.0
		if outward.is_zero_approx():
			outward = -player.global_basis.z
		contact = {"lethal_impact": application.lethal_impact, "corpse_launch_direction": outward}
	var result: Dictionary = target.take_hit(
		{effect.damage_type: amount}, player, point, source.direction_to(point), contact)
	if float(result.dealt) > 0.0:
		hits[target] = result
		player.report_enemy_hit(target, point, result, ability, false, target.level_damage_factor(player) <= 0.5)


static func _apply_self(application: EffectApplication, card: CardDefinition, player: CharacterBody3D,
		actors: Node3D, ability: Dictionary) -> void:
	var effect := application.effect
	if effect.archetype == Archetype.STATUS:
		Hits.apply_on_hit([application], player, 0.0, 0.0, player, ability, player._rng)
		return
	if not Hits.application_applies(application, player, 0.0, 0.0, player, player._rng):
		return
	var magnitude := application.resolved_magnitude()
	match effect.archetype:
		Archetype.RESTORE_LIFE:
			player.heal(float(player.stats.max_health) * magnitude)
		Archetype.RESTORE_STAMINA:
			if magnitude > 0.0:
				player.restore_stamina(player.stamina + player.max_stamina() * magnitude)
		Archetype.WEAPON_DAMAGE_BONUS, Archetype.DAMAGE_REDUCTION:
			player.card_effects.apply(application, card)
		Archetype.SUMMON_ACTORS:
			_summon(effect, player, actors, int(magnitude), application.resolved_duration())


static func _summon(effect: EffectDefinition, player: CharacterBody3D, actors: Node3D,
		count: int, duration: float) -> void:
	if effect.summon_scene == null or count <= 0 or duration <= 0.0:
		return
	var summoned := effect.summon_scene.instantiate()
	if not _supports_summon(summoned):
		push_warning("Incompatible summon scene for Magic Effect %s." % effect.id)
		if summoned != null:
			summoned.free()
		return
	for child in actors.get_children():
		if child.get_meta(&"summon_effect_id", &"") == effect.id and child.is_active_for(player):
			child.dismiss()
			actors.remove_child(child)
	summoned.set_meta(&"summon_effect_id", effect.id)
	actors.add_child(summoned)
	summoned.summon(player, actors, count, duration)


static func _supports_summon(node: Node) -> bool:
	return (node is Node3D and node.has_method("summon")
		and node.has_method("is_active_for") and node.has_method("dismiss"))


static func _pulse(parent: Node3D, point: Vector3, radius: float, tint: Color) -> void:
	var visual := PULSE.instantiate() as MeshInstance3D
	parent.add_child(visual)
	visual.global_position = point + Vector3.UP * 0.035
	visual.scale = Vector3(radius, 1.0, radius)
	visual.set_instance_shader_parameter(&"tint", tint)
	if radius > 2.0:
		var cinders := visual.get_node("Cinders") as GPUParticles3D
		cinders.process_material.set_shader_parameter(&"pigment", tint)
		cinders.emitting = true
	var tween := visual.create_tween()
	tween.tween_method(func(fraction: float) -> void:
		visual.set_instance_shader_parameter(&"age", fraction), 0.0, 1.0, 0.66)
	tween.tween_callback(visual.queue_free)
