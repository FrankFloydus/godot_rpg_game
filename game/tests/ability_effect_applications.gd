extends SceneTree

const HitEffects := preload("res://script/combat/hit_effects.gd")
const Game := preload("res://scenes/game/main.tscn")
const Burn := preload("res://shared/combat/effects/burning.tres")
const Bleed := preload("res://shared/combat/effects/bleed.tres")
const Chill := preload("res://shared/combat/effects/chilled.tres")
const Dread := preload("res://shared/combat/effects/dread.tres")
const Rooted := preload("res://shared/combat/effects/rooted.tres")
const Shock := preload("res://shared/combat/effects/shocked.tres")
const Enrage := preload("res://shared/combat/effects/enrage.tres")

var _checks := 0
var _failed := 0
var _target := Target.new()
var _caster := Caster.new()


class Target extends Node3D:
	var active: Array[String] = []
	var hits: Array[Dictionary] = []

	func has_combat_effect(id: String) -> bool:
		return active.has(id)

	func receive_combat_effect(effect: EffectDefinition, duration: float, potency: float,
			_source: Node, context: Dictionary) -> bool:
		hits.append({"effect": effect, "duration": duration, "potency": potency, "context": context})
		return true


class Caster extends Node:
	var level := 1
	var granted_bleed := 0.0
	var bleed_damage := 0.0

	func combat_ability_level() -> int:
		return level

	func combat_bleed_chance() -> float:
		return granted_bleed

	func combat_bleed_damage_bonus() -> float:
		return bleed_damage


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_legacy_and_overrides()
	_check_damage_and_target_conditions()
	_check_specialized_payloads()
	_check_status_area()
	_check_serialization()
	await _check_live_player_hit()
	_target.free()
	_caster.free()
	print("Ability effect applications: %d checks, %d failures" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)


func _check_legacy_and_overrides() -> void:
	var ability := AbilityDefinition.new()
	ability.on_hit_effects = [Burn, Rooted]
	_apply(ability)
	_expect(_target.hits.size() == 2 and is_same(_target.hits[0].effect, Burn)
		and is_equal_approx(_target.hits[0].duration, Burn.duration)
		and is_equal_approx(_target.hits[0].potency, Burn.on_hit_potency(100.0)),
		"Legacy links retain their shared effect, duration, and potency")

	var app := _application(Burn)
	app.override_chance = true
	app.chance = 0.0
	ability.effect_applications = [app]
	_apply(ability)
	_expect(_target.hits.size() == 1 and _target.hits[0].effect.id == Rooted.id,
		"An explicit zero percent replaces and suppresses the corresponding legacy slot")
	app.chance = 100.0
	app.duration = 8.0
	app.strength_multiplier = 2.0
	_apply(ability)
	_expect(_target.hits.size() == 2 and _target.hits[0].effect.id == Burn.id
		and is_equal_approx(_target.hits[0].duration, 8.0)
		and is_equal_approx(_target.hits[0].potency, Burn.hit_damage_percent * 2.0 / 8.0)
		and _target.hits[0].context.get("potency_includes_level_gap", false),
		"Typed duration and strength replace legacy values while preserving slot order and damage context")
	_expect(Burn.duration != 8.0 and is_same(_target.hits[0].effect, Burn),
		"Per-ability DoT tuning leaves the canonical preset unmodified")
	var details := HitEffects.ability_effect_details(ability)
	_expect(details.size() == 2 and is_same(details[0].effect, Burn) and details[0].duration == 8.0
		and details[0].strength_multiplier == 2.0, "Ability summaries expose the resolved status overrides")

	ability.on_hit_effects = [Burn]
	app.strength_multiplier = 0.0
	_expect(not _apply(ability) and not HitEffects.has_innate_effect(ability),
		"Zero strength skips the typed slot and removes the innate effect from attack selection")


func _check_damage_and_target_conditions() -> void:
	var ability := AbilityDefinition.new()
	var app := _application(Rooted)
	ability.effect_applications = [app]
	app.target_condition = EffectApplication.TargetCondition.HAS_EFFECT
	_expect(not _apply(ability) and not app.validation_error().is_empty(), "Requires a linked condition effect")
	app.condition_effect = Chill
	_expect(not _apply(ability) and app.validation_error().is_empty(),
		"Valid condition does not apply while the linked target status is absent")
	_target.active = [String(Chill.id)]
	_expect(_apply(ability), "An existing target status admits the application")
	app.target_condition = EffectApplication.TargetCondition.MISSING_EFFECT
	_expect(not _apply(ability), "Missing Effect rejects a target that already has the status")
	_target.active.clear()
	_expect(_apply(ability, 0.0, 0.0), "Control-only contacts can apply a status")
	app.damaging_hit_only = true
	_expect(not _apply(ability, 0.0, 0.0), "Damaging Hit Only suppresses control-only contact")
	app.physical_only = true
	_expect(not _apply(ability, 0.0, 100.0), "Physical Only rejects a purely elemental hit")
	_expect(_apply(ability, 40.0, 100.0), "Physical Only accepts a hit with a Physical component")

	app = _application(Dread)
	ability.effect_applications = [app]
	_expect(not _apply(ability, 100.0, 100.0), "Shared preset's minimum caster level is enforced")
	_caster.level = Dread.minimum_on_hit_level()
	_expect(not _apply(ability, 0.0, 100.0), "Shared preset's Physical requirement is enforced")
	_expect(_apply(ability, 100.0, 100.0), "Eligible Physical hit applies the existing Dread subtype")
	_caster.level = 1


func _check_specialized_payloads() -> void:
	var ability := AbilityDefinition.new()
	var bleed_app := _application(Bleed)
	bleed_app.duration = 8.0
	bleed_app.strength_multiplier = 2.0
	ability.effect_applications = [bleed_app]
	_apply(ability, 45.0, 110.0, 80.0)
	_expect(_target.hits.size() == 1 and _target.hits[0].effect is BleedEffectDefinition
		and is_equal_approx(_target.hits[0].potency, 80.0 * Bleed.hit_damage_percent * 0.01 * 2.0 / 8.0)
		and not _target.hits[0].context.has("potency_includes_level_gap"),
		"Typed Bleed still derives damage from the original base Physical hit")

	var chill_app := _application(Chill)
	var shock_app := _application(Shock)
	var enrage_app := _application(Enrage)
	chill_app.strength_multiplier = 2.0
	shock_app.strength_multiplier = 2.0
	enrage_app.strength_multiplier = 2.0
	ability.effect_applications = [chill_app, shock_app, enrage_app]
	var base_chill := Chill.movement_speed_multiplier
	var base_shock := Shock.damage_taken_multiplier
	var base_enrage := Enrage.damage_bonus_percent
	_apply(ability)
	_expect(_target.hits.size() == 3 and _target.hits[0].effect is ChillEffectDefinition
		and _target.hits[1].effect is ShockEffectDefinition and _target.hits[2].effect is EnrageEffectDefinition,
		"Typed tuning keeps the concrete definitions consumed by actor status logic")
	_expect(is_equal_approx(_target.hits[0].effect.movement_speed_multiplier, 1.0 - 2.0 * (1.0 - base_chill))
		and is_equal_approx(_target.hits[1].effect.damage_taken_multiplier, 1.0 + 2.0 * (base_shock - 1.0))
		and is_equal_approx(_target.hits[2].effect.damage_bonus_percent, 2.0 * base_enrage)
		and is_equal_approx(Chill.movement_speed_multiplier, base_chill)
		and is_equal_approx(Shock.damage_taken_multiplier, base_shock)
		and is_equal_approx(Enrage.damage_bonus_percent, base_enrage),
		"Scaled actor-facing status values remain local to the application")

	ability.effect_applications.clear()
	_caster.granted_bleed = 100.0
	_caster.bleed_damage = 25.0
	_apply(ability, 100.0, 100.0, 80.0)
	_expect(_target.hits.size() == 1 and is_same(_target.hits[0].effect, Bleed)
		and is_equal_approx(_target.hits[0].potency, Bleed.damage_per_second(80.0, 25.0)),
		"Gear-granted Bleed persists when an ability lacks a Bleed link")
	_caster.granted_bleed = 0.0
	_caster.bleed_damage = 0.0


func _check_serialization() -> void:
	var ability := AbilityDefinition.new()
	var app := _application(Rooted)
	app.target_condition = EffectApplication.TargetCondition.HAS_EFFECT
	app.condition_effect = Chill
	app.minimum_caster_level = 2
	app.duration = 4.0
	ability.effect_applications = [app]
	var path := "user://ability_effect_fixture_%d.tres" % OS.get_process_id()
	var saved := ResourceSaver.save(ability, path)
	_expect(saved == OK, "Typed application saves with its owning ability")
	if saved != OK:
		return
	var copy := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	_target.active = [String(Chill.id)]
	_caster.level = 2
	_expect(copy != null and copy.effect_applications.size() == 1
		and copy.effect_applications[0].effect.resource_path == Rooted.resource_path
		and copy.effect_applications[0].condition_effect.resource_path == Chill.resource_path
		and _apply(copy, 0.0, 0.0) and is_equal_approx(_target.hits[0].duration, 4.0),
		"Reloaded ability keeps the canonical references and actual application behavior")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_status_area() -> void:
	var center := Target.new()
	var nearby := Target.new()
	var outside := Target.new()
	var other_team := Target.new()
	var targets := [center, nearby, outside, other_team]
	for target: Target in targets:
		root.add_child(target)
		target.add_to_group(&"companions" if target == other_team else &"enemies")
	nearby.position.x = 1.0
	outside.position.x = 3.0
	var effect := EffectDefinition.new()
	effect.id = &"test_fire_drain"
	effect.damage_type = "fire"
	var item := _application(effect)
	item.magnitude = 7.0
	item.duration = 4.0
	item.area = 2.0
	var ability := AbilityDefinition.new()
	ability.effect_applications = [item]
	var applied := HitEffects.apply_ability_on_hit(ability, center, 0.0, 0.0, _caster, {}, null)
	_expect(applied and center.hits.size() == 1 and nearby.hits.size() == 1
		and outside.hits.is_empty() and other_team.hits.is_empty(),
		"A status item's area reaches the nearby matching faction around the contact only")
	_expect(nearby.hits.size() == 1 and is_same(nearby.hits[0].effect, effect)
		and nearby.hits[0].potency == 7.0 and nearby.hits[0].duration == 4.0,
		"A new status with typed damage uses explicit per-second magnitude and the local duration")
	for target: Target in targets:
		target.free()


func _check_live_player_hit() -> void:
	var game := Game.instantiate()
	game.save_enabled = false
	root.add_child(game)
	game.title_screen.training_requested.emit()
	var player := game.player as CharacterBody3D
	player.stats.merge({"max_health": 1000.0, "armor": 0.0, "ward": 0.0,
		"fire_resist": 0.0, "dodge_chance": 0.0}, true)
	player.restore_full()
	var root_ability := AbilityDefinition.new()
	root_ability.id = &"typed_effect_fixture_root"
	root_ability.effect_applications = [_application(Rooted)]
	player.receive_enemy_hit(1.0, "fire", "", null, root_ability.combat_details())
	_expect(player._ailments.has("rooted"), "A live incoming hit applies an effect authored on the ability")

	var burn_ability := AbilityDefinition.new()
	burn_ability.id = &"typed_effect_fixture_burn"
	var app := _application(Burn)
	app.target_condition = EffectApplication.TargetCondition.HAS_EFFECT
	app.condition_effect = Rooted
	app.duration = 4.0
	app.strength_multiplier = 1.5
	burn_ability.effect_applications = [app]
	player.receive_enemy_hit(100.0, "fire", "", null, burn_ability.combat_details())
	var burn: Dictionary = player._ailments.get("burning", {})
	_expect(is_equal_approx(float(burn.get("remaining", 0.0)), 4.0)
		and is_equal_approx(float(burn.get("damage", 0.0)), Burn.hit_damage_percent * 1.5 / 4.0),
		"Live player status lookup, duration, and dealt hit damage feed the typed Burn application")

	var stun_effect := EffectDefinition.new()
	stun_effect.archetype = EffectDefinition.Archetype.STUN_BUILDUP
	var stun_item := _application(stun_effect)
	stun_item.magnitude = 1.0
	var stun_ability := AbilityDefinition.new()
	stun_ability.id = &"typed_effect_fixture_stun"
	stun_ability.uses_effect_items = true
	stun_ability.effect_applications = [stun_item]
	var control_life: float = player.life
	player.receive_enemy_hit(0.0, "physical", "", null, stun_ability.combat_details())
	player.receive_ground_damage(0.0, "physical", null,
		stun_ability.combat_details().merged({"primary_ground_hit": true}))
	_expect(player._stun.buildup == 2.0 and player.life == control_life,
		"A pure Stun Buildup row works through direct and ground contacts without dealing damage")
	game.free()
	await process_frame


func _application(effect: EffectDefinition) -> EffectApplication:
	var app := EffectApplication.new()
	app.effect = effect
	return app


func _apply(ability: AbilityDefinition, physical_damage := 100.0, total_damage := 100.0,
		base_physical_damage := 0.0) -> bool:
	_target.hits.clear()
	return HitEffects.apply_ability_on_hit(ability, _target, physical_damage, total_damage, _caster,
		{}, null, base_physical_damage)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
	print(("%s " % ["PASS" if condition else "FAIL"]) + label)
