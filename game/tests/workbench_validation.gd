extends SceneTree
## Verifies shared-delivery and Magic Effect save validation and authored ability controls.

const Validation := preload("res://addons/rpg_workbench/workbench_validation.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const MAGUS := "res://scenes/enemies/boneworn/magus"
const ABILITY_PATH := MAGUS + "/life_drain.tres"
const DELIVERY_PATH := MAGUS + "/life_drain_delivery.tres"
const PROJECTILE_PATH := MAGUS + "/necrotic_bolt_projectile.tres"

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_shared_delivery()
	_check_shared_magic_effect()
	_check_magic_effect_usage_contexts()
	_check_block_controls()
	await _check_brutal_kill_hit_stop_control()
	print("Workbench validation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_shared_delivery() -> void:
	var ability_hash := FileAccess.get_sha256(ABILITY_PATH)
	var delivery_hash := FileAccess.get_sha256(DELIVERY_PATH)
	var owner := load(ABILITY_PATH) as AbilityDefinition
	var draft := ResourceLoader.load(DELIVERY_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDelivery
	_check(owner.validation_error().is_empty() and draft != owner.delivery,
		"Life Drain is valid and shares a separate delivery draft")
	draft.beam_duration += 0.75
	_check(Validation.check(DELIVERY_PATH, draft, null).is_empty(),
		"Compatible beam tuning can be saved")
	draft.kind = AbilityDelivery.Kind.PROJECTILE
	draft.projectile = load(PROJECTILE_PATH) as AbilityProjectile
	draft.projectile_speed = 14.0
	_check(draft.validation_error().is_empty(), "The proposed projectile is valid on its own")
	var error := Validation.check(DELIVERY_PATH, draft, null)
	_check(error.contains("Life Drain") and error.contains("Select a delivery that supports channeling."),
		"The saved channel ability blocks publication of an incompatible projectile")
	_check(owner.validation_error().is_empty() and owner.delivery.kind == AbilityDelivery.Kind.TARGET_BEAM,
		"The validation probe preserves the live cached ability and its delivery")
	_check(ability_hash == FileAccess.get_sha256(ABILITY_PATH)
		and delivery_hash == FileAccess.get_sha256(DELIVERY_PATH),
		"Validation does not modify either authored file")


func _check_shared_magic_effect() -> void:
	var path := "res://shared/combat/effects/chilled.tres"
	var source_hash := FileAccess.get_sha256(path)
	var cached := load(path) as EffectDefinition
	var draft := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EffectDefinition
	draft.display_name += " draft"
	draft.duration += 1.0
	_check(Validation.check(path, draft, null).is_empty(), "Ordinary shared Magic Effect tuning can be saved")
	draft.archetype = EffectDefinition.Archetype.DAMAGE
	var error := Validation.check(path, draft, null)
	_check(error.contains("Rime Seal Bolt") and error.contains("Effect Item 2"),
		"A compatible standalone archetype cannot invalidate a saved ability's Status row")
	_check(cached.archetype == EffectDefinition.Archetype.STATUS and FileAccess.get_sha256(path) == source_hash,
		"Shared effect validation leaves the live reference and authored file intact")
	var damage_path := "res://shared/combat/effects/physical_damage.tres"
	var damage_draft := ResourceLoader.load(damage_path, "", ResourceLoader.CACHE_MODE_IGNORE) as EffectDefinition
	damage_draft.damage_type = "cold"
	_check(Validation.check(damage_path, damage_draft, null).is_empty(),
		"A type change is allowed when each saved Damage owner remains consistent")


func _check_magic_effect_usage_contexts() -> void:
	var folder := "res://shared/combat/_validation_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _check(DirAccess.make_dir_absolute(folder) == OK, "Creates an isolated saved-record directory"):
		return
	var status_path := folder.path_join("status.tres")
	var damage_path := folder.path_join("damage.tres")
	var impact_path := folder.path_join("impact.tres")
	var ability_path := folder.path_join("ability.tres")
	var card_path := folder.path_join("card.tres")
	var status := _test_effect(&"test_shared_status", EffectDefinition.Archetype.STATUS)
	var damage := _test_effect(&"test_shared_damage", EffectDefinition.Archetype.DAMAGE, "fire")
	_check(ResourceSaver.save(status, status_path) == OK and ResourceSaver.save(damage, damage_path) == OK,
		"Saves two shared effects")
	status = load(status_path) as EffectDefinition
	damage = load(damage_path) as EffectDefinition
	var impact := AbilityImpactAction.new()
	var other_damage := _test_effect(&"other_fire", EffectDefinition.Archetype.DAMAGE, "fire")
	impact.effects = [_test_effect_item(status), _test_effect_item(damage), _test_effect_item(other_damage)]
	impact.effects[0].duration = 3.0
	_check(ResourceSaver.save(impact, impact_path) == OK, "Saves a linked impact action")
	impact = load(impact_path) as AbilityImpactAction
	var ability := AbilityDefinition.new()
	ability.id = &"validation_ability"
	ability.display_name = "Validation ability"
	ability.delivery = AbilityDelivery.new()
	ability.delivery.kind = AbilityDelivery.Kind.PROJECTILE
	ability.delivery.projectile = load(PROJECTILE_PATH) as AbilityProjectile
	ability.delivery.on_impact = [impact]
	ability.effect_applications = [null, _test_effect_item(damage), _test_effect_item(other_damage)]
	_check(ResourceSaver.save(ability, ability_path) == OK, "Saves an ability with an unrelated invalid row")
	var card := CardDefinition.new()
	card.id = &"validation_card"
	card.display_name = "Validation card"
	card.effect_applications = [null, _test_effect_item(_test_effect(&"other_status", EffectDefinition.Archetype.STATUS))]
	card.effect_applications[1].target_condition = EffectApplication.TargetCondition.HAS_EFFECT
	card.effect_applications[1].condition_effect = status
	_check(ResourceSaver.save(card, card_path) == OK, "Saves a card with a linked target condition")
	var status_draft := status.duplicate(false) as EffectDefinition
	status_draft.archetype = EffectDefinition.Archetype.DAMAGE
	status_draft.damage_type = "fire"
	var error := Validation.check(status_path, status_draft, null)
	_check(error.contains("Validation ability · Impact 1") and error.contains("Validation card · Effect Item 2"),
		"Saved nested impact duration and target conditions reject an incompatible Damage replacement")
	var damage_draft := damage.duplicate(false) as EffectDefinition
	damage_draft.damage_type = "cold"
	error = Validation.check(damage_path, damage_draft, null)
	_check(error.contains("Validation ability · An ability's Damage effect items must use one damage type.")
		and error.contains("Impact 1 · An impact action's Damage effect items must use one damage type."),
		"Unrelated validation errors do not hide new mixed-type conflicts in either owner")
	for path: String in [card_path, ability_path, impact_path, damage_path, status_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)


func _test_effect(id: StringName, archetype: EffectDefinition.Archetype, type := "") -> EffectDefinition:
	var effect := EffectDefinition.new()
	effect.id = id
	effect.display_name = String(id).capitalize()
	effect.archetype = archetype
	effect.damage_type = type
	return effect


func _test_effect_item(effect: EffectDefinition) -> EffectApplication:
	var item := EffectApplication.new()
	item.effect = effect
	item.magnitude = 0.75
	return item


func _check_block_controls() -> void:
	var ability := AbilityDefinition.new()
	ability.id = &"test_block_policy"
	ability.display_name = "Block policy fixture"
	_check(ability.is_blockable(true) and not ability.is_blockable(false) and ability.block_stamina_cost == -1.0,
		"A fresh ability inherits eligibility and the ordinary Stamina formula")
	var path := "user://ability_block_%d_%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _check(ResourceSaver.save(ability, path) == OK, "Creates an isolated ability source"):
		return
	var draft := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
	var edited := PackedStringArray()
	var form := ResourceForm.new()
	form.property_edited.connect(func(property: String) -> void: edited.append(property))
	root.add_child(form)
	form.build(draft, Callable())
	var policy := _control(form, "OptionButton", "block_policy") as OptionButton
	var stamina := _control(form, "SpinBox", "block_stamina_cost") as SpinBox
	if _check(policy != null and stamina != null, "Workbench exposes a numeric policy selector and Stamina override"):
		_check(policy.get_item_metadata(policy.selected) == AbilityDefinition.BlockPolicy.INHERIT
			and stamina.value == -1.0 and stamina.tooltip_text.contains("shield"),
			"The controls show the inherited defaults and explain the shield adjustment")
		policy.select(AbilityDefinition.BlockPolicy.UNBLOCKABLE)
		policy.item_selected.emit(policy.selected)
		_check(not draft.is_blockable(true), "Unblockable bypasses the inherited block eligibility")
		policy.select(AbilityDefinition.BlockPolicy.BLOCKABLE)
		policy.item_selected.emit(policy.selected)
		stamina.value = 0.0
		_check(draft.is_blockable(false) and draft.block_stamina_cost == 0.0
			and Validation.check(path, draft, null).is_empty(), "A forced blockable attack can be guarded for free")
		stamina.value = 4.25
		_check(edited.has("block_policy") and edited.has("block_stamina_cost")
			and Validation.check(path, draft, null).is_empty() and ResourceSaver.save(draft, path) == OK,
			"The policy and fractional Stamina changes reach the editable draft and save")
		var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AbilityDefinition
		_check(saved != null and saved.block_policy == AbilityDefinition.BlockPolicy.BLOCKABLE
			and is_equal_approx(saved.block_stamina_cost, 4.25), "Reload retains the policy enum and fixed Stamina cost")
	draft.block_stamina_cost = -0.5
	_check(not Validation.check(path, draft, null).is_empty(), "Fractional negative Stamina overrides are rejected")
	draft.block_stamina_cost = INF
	_check(not Validation.check(path, draft, null).is_empty(), "Nonfinite Stamina overrides are rejected")
	form.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_brutal_kill_hit_stop_control() -> void:
	var source := Catalog.weapon_tab_source("res://scenes/items/weapon_families/mace_1h/mace_1h.tscn", "Hit stop")
	var source_hash := FileAccess.get_sha256(source)
	var draft := ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not _check(source == Catalog.WEAPON_HIT_STOP and draft != null, "The weapon Hit stop tab opens the runtime catalogue"):
		return
	var profile := WeaponHitStopProfile.new()
	profile.light_kill_seconds = 0.125
	profile.charged_kill_seconds = 0.175
	_check(profile.brutal_kill_seconds == -1.0 and is_equal_approx(profile.duration(false, true, true), 0.125)
		and is_equal_approx(profile.duration(true, true, true), 0.175), "An old profile inherits ordinary kill durations by attack weight")
	var form := ResourceForm.new()
	root.add_child(form)
	form.build(profile, func() -> void: draft.set_profile("mace_1h", profile))
	var field := _control(form, "SpinBox", &"brutal_kill_seconds") as SpinBox
	var path := "user://weapon_hit_stop_%d_%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
	if _check(field != null and field.value == -1.0 and field.tooltip_text.contains("head burst"),
			"Workbench exposes the family’s Brutal Kill duration with an explanatory tooltip"):
		field.value = 0.0
		_check(draft.duration("mace_1h", true, true, true) == 0.0
			and is_equal_approx(draft.duration("mace_1h", true, true), 0.175),
			"A zero value disables the Brutal Kill stop and keeps ordinary charged kills")
		field.value = 0.085
		_check(Validation.check(source, draft, null).is_empty() and ResourceSaver.save(draft, path) == OK,
			"Workbench validates and saves the fractional duration in the family profile")
		var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		_check(saved != null and is_equal_approx(saved.duration("mace_1h", false, true, true), 0.085)
			and is_equal_approx(saved.duration("mace_1h", true, true, true), 0.085)
			and FileAccess.get_sha256(source) == source_hash, "Reload keeps the override for both weights in isolated data")
		if saved != null and OS.has_feature("editor"):
			var running := ResourceLoader.load(path)
			running.refresh_saved_profiles()
			field.value = 0.339
			_check(is_equal_approx(running.duration("mace_1h", true, true, true), 0.085),
				"An unsaved Workbench draft keeps the running game's prior duration")
			_check(ResourceSaver.save(draft, path) == OK, "Saves the edited duration without refreshing the running cache")
			await physics_frame
			running.refresh_saved_profiles()
			_check(is_equal_approx(running.duration("mace_1h", true, true, true), 0.339),
				"The running game adopts the saved duration without restarting")
	draft.set_profile("mace_1h", profile)
	for value: float in [-0.5, INF]:
		profile.brutal_kill_seconds = value
		_check(not Validation.check(source, draft, null).is_empty(), "Workbench rejects the invalid Brutal Kill duration %s" % value)
	form.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _control(form: Control, type: String, property: StringName) -> Control:
	for control: Control in form.find_children("*", type, true, false):
		if control.get_meta(&"workbench_property", "") == property:
			return control
	return null


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition
