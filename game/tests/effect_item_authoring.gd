extends SceneTree
## Exercises the same authored Effect Items through Workbench, cards and ability delivery.

const Game := preload("res://scenes/game/main.tscn")
const Cards := preload("res://script/catalogs/card_catalog.gd")
const CombatActor := preload("res://tests/fixtures/combat_actor.gd")
const Items := preload("res://script/items/items.gd")
const Chill := preload("res://shared/combat/effects/chilled.tres")
const RimeBolt := preload("res://shared/combat/abilities/rime_seal_bolt.tres")
const Workbench := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const Validation := preload("res://addons/rpg_workbench/workbench_validation.gd")
const RIME_CARD := "rime_seal"
const CASTER_FEET := Vector3(0, 0.06, 3.2)
const TARGET_FEET := Vector3(0, 0.06, 0.0)
const FIXTURE_DAMAGE := 25.0

var _game: Node3D
var _player: CharacterBody3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var card := Cards.record(RIME_CARD) as CardDefinition
	if _check(card != null, "The runtime card catalogue discovers the typed Rime Seal"):
		_check_shared_effect(card)
		await _check_workbench(card)
		_game = Game.instantiate()
		_game.save_enabled = false
		_game.save_directory = "user://test_runs/effect_items_%d" % OS.get_process_id()
		_game.preferences_path = _game.save_directory.path_join("settings.cfg")
		root.add_child(_game)
		_game.title_screen.training_requested.emit()
		await _ticks(5)
		_player = _game.player
		await _play_rime_card(card)
		await _cast_rime_bolt()
		await _check_flat_projectile()
		_game.free()
		await process_frame
	print("Effect Item authoring: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _check_shared_effect(card: CardDefinition) -> void:
	if not _check(card.validation_error().is_empty() and RimeBolt.validation_error().is_empty()
			and not card.effect_applications.is_empty() and not RimeBolt.effect_applications.is_empty(),
			"The demo Card and Ability are both valid authored records with Effect Items"):
		return
	var card_row := card.effect_applications[0]
	var bolt_row: EffectApplication
	for application: EffectApplication in RimeBolt.effect_applications:
		if is_same(application.effect, Chill):
			bolt_row = application
			break
	if not _check(is_same(card_row.effect, Chill) and bolt_row != null and not is_same(card_row, bolt_row),
			"The Card and Ability hold separate Effect Items pointing to the exact same Chilled resource"):
		return
	_check(is_equal_approx(card_row.magnitude, 0.32) and is_equal_approx(bolt_row.magnitude, 0.32)
		and card_row.duration == 4.0 and bolt_row.duration == 4.0 and card_row.area == 4.0 and bolt_row.area == 0.0,
		"Both uses author the same potency and lifetime, with the area owned by the Card")
	var sources := Workbench.related_records(Chill.resource_path)
	for owner: Resource in [card, RimeBolt]:
		_check(sources.any(func(record: Dictionary) -> bool:
			return record.path == owner.resource_path and record.name == owner.display_name),
			"Chilled Used by lists %s with its exact source" % owner.display_name)


func _check_workbench(card: CardDefinition) -> void:
	var source := card.resource_path
	var original_hash := FileAccess.get_sha256(source)
	var draft := ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE) as CardDefinition
	var changes := PackedFloat32Array()
	var opened := PackedStringArray()
	var form := ResourceForm.new()
	root.add_child(form)
	form.build(draft, func() -> void: changes.append(draft.effect_applications[0].duration),
		func(path: String, _title := "", _context := "", _prefix := "") -> void: opened.append(path))
	await process_frame
	var open_effect := form.find_child("OpenEffect", true, false) as Button
	var duration := _property_control(form, &"duration")
	if _check(open_effect != null and duration != null and not duration.tooltip_text.is_empty(),
			"The actual Effect Items form exposes the shared source and a described Duration field"):
		open_effect.pressed.emit()
		_check(opened.has(Chill.resource_path), "Open Effect follows the linked Chilled resource")
		duration.value = 6.25
		_check(not changes.is_empty() and draft.effect_applications[0].duration == 6.25
			and card.effect_applications[0].duration == 4.0,
			"An Effect Item edit stays in the owning Card draft")
		await _check_effect_picker(form, draft)
		var path := "user://effect_items_%d_%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
		if _check(Validation.check(path, draft, null).is_empty() and ResourceSaver.save(draft, path) == OK,
				"The Workbench save flow validates and serializes the isolated Card draft"):
			var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CardDefinition
			_check(saved != null and saved.id == card.id and saved.effect_applications[0].duration == 6.25
				and is_same(saved.effect_applications[0].effect, Chill) and FileAccess.get_sha256(source) == original_hash,
				"Reload retains the Effect Item edit and exact shared link while the authored Card stays unchanged")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	form.free()


func _check_effect_picker(form: Control, draft: CardDefinition) -> void:
	var add := form.find_child("AddEffect", true, false) as Button
	if not _check(add != null and not add.disabled, "The Card form exposes Add effect"):
		return
	add.pressed.emit()
	await process_frame
	var query := form.find_child("Query", true, false) as LineEdit
	var results := form.find_child("Results", true, false) as Tree
	if not _check(query != null and results != null, "Add effect opens the real searchable Magic Effects catalogue"):
		return
	query.text = "Burning"
	query.text_changed.emit(query.text)
	var choice := results.get_selected()
	if not _check(choice != null and choice.get_text(1) == "burning", "The picker finds Burning by name"):
		return
	results.item_activated.emit()
	await process_frame
	await process_frame
	if _check(draft.effect_applications.size() == 2 and draft.effect_applications[1].effect.id == &"burning",
			"Selecting Burning adds a second local row with its shared Magic Effect"):
		(form.find_child("MoveUp", true, false) as Button).pressed.emit()
		_check(draft.effect_applications[0].effect.id == &"burning", "Move Up changes the order of Effect Items")
		(form.find_child("RemoveEffect", true, false) as Button).pressed.emit()
		_check(draft.effect_applications.size() == 1 and is_same(draft.effect_applications[0].effect, Chill),
			"Removing the selected item preserves the original Chilled link")


func _play_rime_card(card: CardDefinition) -> void:
	var near := _spawn_target(TARGET_FEET)
	var far := _spawn_target(Vector3(5.5, 0.06, 3.2))
	_player.place_at(CASTER_FEET)
	_check(card.training_only and not _game.card_deck.unlock(RIME_CARD)
		and _game._training_card_deck.owned.has(RIME_CARD), "Rime Seal is available to practice and excluded from campaign unlocks")
	if _check(_game._training_card_deck.equip(0, RIME_CARD), "The Training Ground can equip the Card in its practice deck"):
		_input_key(KEY_Q, true)
		await _ticks(1)
		_input_key(KEY_Q, false)
		if _check(_game._card_hand_open and not _game.card_screen._hand.is_empty()
				and _game.card_screen._hand[0].accessibility_name == card.display_name,
				"Q opens the actual practice hand with Rime Seal"):
			_game.card_screen._hand[0].pressed.emit()
			await _ticks(3)
			_check(_matches_rime(near) and is_equal_approx(near.health, 100.0)
				and not far.has_combat_effect(String(Chill.id)),
				"The played Card chills only the enemy in range without dealing damage")
			_check(not _game._remaining_cards().has(RIME_CARD), "The real practice cast consumes its hand slot")
			# The target fixture keeps its AI and physics frozen.
			for tick in 241:
				near._update_statuses(1.0 / 60.0)
			_check(not near.has_combat_effect(String(Chill.id)) and is_equal_approx(near.health, 100.0),
				"Chilled expires without periodic damage after the card cast")
	near.queue_free()
	far.queue_free()
	await _ticks(2)


func _cast_rime_bolt() -> void:
	_player.update_equipment({"main_hand": Items.training_weapon_preview("pale_vesper_staff")})
	var target := _spawn_target(TARGET_FEET)
	await _cast_at(target, RimeBolt, 10.0)
	_check(target.health < 100.0 and _matches_rime(target),
		"A real staff hit from Rime Seal Bolt damages and applies the same Chill potency and duration")
	target.queue_free()
	await _ticks(2)


func _check_flat_projectile() -> void:
	var effect := EffectDefinition.new()
	effect.id = &"fixture_flat_fire"
	effect.display_name = "Fixture Flat Fire"
	effect.archetype = EffectDefinition.Archetype.DAMAGE
	effect.damage_type = "fire"
	var damage := EffectApplication.new()
	damage.effect = effect
	damage.magnitude = FIXTURE_DAMAGE
	var projectile := AbilityDefinition.new()
	projectile.id = &"fixture_flat_projectile"
	projectile.display_name = "Fixture Flat Projectile"
	projectile.uses_effect_items = true
	projectile.delivery = AbilityDelivery.new()
	projectile.delivery.kind = AbilityDelivery.Kind.PROJECTILE
	projectile.delivery.start_range = 10.0
	projectile.delivery.reach = 10.0
	projectile.delivery.projectile_speed = 15.0
	projectile.effect_applications = [damage]
	_check(projectile.validation_error().is_empty(), "A flat damage Effect Item validates on a projectile delivery")
	for base_damage: float in [2.0, 80.0]:
		var target := _spawn_target(TARGET_FEET)
		await _cast_at(target, projectile, base_damage)
		_check(is_equal_approx(target.health, 100.0 - FIXTURE_DAMAGE),
			"An actual projectile deals %.0f flat Fire with %.0f weapon damage (%.1f Life left)"
			% [FIXTURE_DAMAGE, base_damage, target.health])
		target.queue_free()
		await _ticks(2)


func _spawn_target(point: Vector3) -> CharacterBody3D:
	var actor := CombatActor.mount(_game._training_actors, _player, point)
	actor.max_health = 100.0
	actor.health = 100.0
	return actor


func _cast_at(target: CharacterBody3D, ability: AbilityDefinition, weapon_damage: float) -> void:
	_player.place_at(CASTER_FEET)
	_player.restore_full()
	_player.light_ability_override = ability
	_player.stats.merge({"damage_min": weapon_damage, "damage_max": weapon_damage, "crit_chance": 0.0,
		"fire_damage": 0.0, "cold_damage": 0.0, "lightning_damage": 0.0, "poison_damage": 0.0}, true)
	var point: Vector3 = target.aim_point()
	var origin: Vector3 = _player.get_aim_transform().origin
	var toward := origin.direction_to(point)
	_player.place_at(CASTER_FEET, atan2(-toward.x, -toward.z), asin(toward.y))
	await _ticks(2)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		Input.parse_input_event(click)
		Input.flush_buffered_events()
	for frame in 120:
		await _ticks(1)
		if target.health < 100.0 or target.has_combat_effect(String(Chill.id)):
			break


func _matches_rime(target: CharacterBody3D) -> bool:
	var status: Dictionary = target._statuses.get(String(Chill.id), {})
	var applied := status.get("effect") as ChillEffectDefinition
	return applied != null and applied.id == Chill.id and status.duration == 4.0 \
		and is_equal_approx(float(status.potency), 0.32) and is_equal_approx(applied.movement_speed_multiplier, 0.68)


func _property_control(form: Control, property: StringName) -> SpinBox:
	for control: SpinBox in form.find_children("*", "SpinBox", true, false):
		if control.get_meta(&"workbench_property", "") == property:
			return control
	return null


func _input_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	_failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + label)
	return condition
