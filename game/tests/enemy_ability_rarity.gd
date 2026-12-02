extends SceneTree
## Checks the authored rarity controls and the loadout used at enemy spawn.

const Enemy := preload("res://shared/combat/enemies/enemy.gd")
const Magus := preload("res://scenes/enemies/boneworn/magus/boneworn_magus_enemy.tscn")
const Drain := preload("res://scenes/enemies/boneworn/magus/life_drain.tres")
const DrainBinding := preload("res://scenes/enemies/boneworn/magus/life_drain_binding.tres")
const CombatActor := preload("res://tests/fixtures/combat_actor.gd")
const EnemyRecord := preload("res://addons/rpg_workbench/workbench_enemy_record.tscn")
const EnemyLinks := preload("res://addons/rpg_workbench/workbench_enemy_links.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const Validation := preload("res://addons/rpg_workbench/workbench_validation.gd")
const Rarity := EnemyAbilityBinding.Rarity
const EXAMPLE_ABILITY := "res://shared/combat/abilities/rime_seal_bolt.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_binding_form()
	_check_spawn()
	_check_passive()
	print("Enemy ability rarity: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_binding_form() -> void:
	var table := EnemyRecord.instantiate()
	var opened: Array[String] = []
	var draft := EnemyLinks.from_scene(Magus) as EnemyLinks
	var changes: Array[String] = []
	var saved_flags := DrainBinding.available_rarities
	var saved_windup := DrainBinding.windup_clip
	var saved_socket := DrainBinding.channel_bone
	table.configure(Magus, func(path: String, _title: String) -> void: opened.append(path),
		draft, func() -> void: changes.append("actor"))
	root.add_child(table)
	for row in table.get_node("%AbilityRows").get_children():
		if row.get_node("%AbilityName").text == Drain.display_name:
			row.get_node("%EditAbility").pressed.emit()
			row.get_node("%Magic").button_pressed = true
			row.get_node("%Normal").button_pressed = false
			row.get_node("%Rare").button_pressed = false
			var windup := row.get_node("%WindupClip") as OptionButton
			var socket := row.get_node("%ChannelBone") as OptionButton
			var windup_choice := _select_option(windup, &"Idle")
			var bone_choice := _select_option(socket, &"head.x")
			_check(windup_choice and bone_choice and not windup.tooltip_text.is_empty()
				and not socket.tooltip_text.is_empty(), "Actor choices are described and come from the live rig and clips")
			break
	_check(opened == [Drain.resource_path], "Edit opens the same canonical Life Drain record as the global browser")
	var local := draft.binding_for(Drain)
	_check(local != null and local != DrainBinding and not changes.is_empty()
		and local.available_rarities == Rarity.MAGIC and local.windup_clip == &"Idle" and local.channel_bone == &"head.x"
		and DrainBinding.available_rarities == saved_flags and DrainBinding.windup_clip == saved_windup
		and DrainBinding.channel_bone == saved_socket,
		"Inline rarity, clip and socket changes affect only the actor draft")
	var attached := _check_add_existing(table, draft)
	table.free()
	if attached:
		_check_scene_save(draft)

	var binding := EnemyAbilityBinding.new()
	binding.ability = Drain
	var rarity_changes: Array[int] = []
	var form := ResourceForm.new()
	root.add_child(form)
	form.build(binding, func() -> void: rarity_changes.append(binding.available_rarities))
	var checks: Dictionary[String, CheckBox] = {}
	for field in form.find_children("*", "CheckBox", true, false):
		checks[field.text] = field
	if _check(checks.has_all(["Normal", "Magic", "Rare"]), "The binding editor exposes all three rarity checkboxes"):
		_check(checks.Normal.button_pressed and checks.Magic.button_pressed and checks.Rare.button_pressed,
			"A binding with no saved rarity override enables all rarities")
		checks.Normal.button_pressed = false
		_check(rarity_changes == [Rarity.MAGIC | Rarity.RARE], "Clearing Normal leaves Magic and Rare in the draft")
		checks.Rare.button_pressed = false
		_check(rarity_changes[-1] == Rarity.MAGIC, "Clearing Rare leaves only Magic")
	form.free()
	var fixture_path := "user://ability_rarity_%d_%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(Validation.check(fixture_path, binding, null).is_empty()
		and ResourceSaver.save(binding, fixture_path) == OK, "Workbench validation accepts and serializes the constrained binding")
	var saved := ResourceLoader.load(fixture_path, "", ResourceLoader.CACHE_MODE_IGNORE) as EnemyAbilityBinding
	_check(saved != null and saved.available_rarities == Rarity.MAGIC and saved.ability.id == Drain.id,
		"Reload preserves the selected rarity and the original ability reference")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))
	binding.available_rarities = 8
	_check(not Validation.check(fixture_path, binding, null).is_empty(), "The Workbench rejects an unsupported rarity flag")


func _select_option(menu: OptionButton, value: StringName) -> bool:
	for index in menu.item_count:
		if menu.get_item_metadata(index) == value:
			menu.select(index)
			menu.item_selected.emit(index)
			return true
	return false


func _check_add_existing(table: Control, draft: EnemyLinks) -> bool:
	table.get_node("%AddAbility").pressed.emit()
	var search := table.get_node("%AbilitySearch") as LineEdit
	var choices := table.get_node("%AbilityPickerList") as ItemList
	search.text = "rime_seal_bolt"
	search.text_changed.emit(search.text)
	if not _check(choices.item_count == 1 and choices.get_item_metadata(0) == EXAMPLE_ABILITY,
			"Add existing searches eligible abilities by stable ID"):
		return false
	choices.select(0)
	table.get_node("%AbilityPicker").confirmed.emit()
	return _check(not draft.can_attach(load(EXAMPLE_ABILITY)) and draft.loadout[-1].resource_path == EXAMPLE_ABILITY,
		"Confirming a catalogue row stages its shared ability reference once")


func _check_scene_save(draft: EnemyLinks) -> void:
	var template := Magus.resource_path
	var original_hash := FileAccess.get_sha256(template)
	var path := "res://.godot/ability_assignment_%d_%d.tscn" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _check(DirAccess.copy_absolute(template, path) == OK, "Isolated scene begins with the live actor structure"):
		return
	var uid := ResourceUID.create_id()
	ResourceUID.add_id(uid, path)
	if not _check(ResourceSaver.set_uid(path, uid) == OK and draft.save_scene(path).is_empty(),
			"Save writes the actor assignment and binding together"):
		ResourceUID.remove_id(uid)
		DirAccess.remove_absolute(path)
		return
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var reloaded := EnemyLinks.from_scene(saved) as EnemyLinks
	var local := reloaded.binding_for(Drain)
	_check(local != null and not reloaded.loadout.is_empty() and reloaded.loadout[-1].resource_path == EXAMPLE_ABILITY
		and local.available_rarities == Rarity.MAGIC
		and local.windup_clip == &"Idle" and local.channel_bone == &"head.x",
		"Readback retains the existing shared reference and all actor-side settings")
	var header := FileAccess.open(path, FileAccess.READ).get_line()
	_check(header.contains(ResourceUID.id_to_text(uid)), "Save preserves the isolated scene UID on disk")
	_check(saved.get_state().get_node_count() == Magus.get_state().get_node_count(),
		"Save preserves the original actor node structure")
	_check(FileAccess.get_sha256(template) == original_hash, "The live actor scene stays unchanged")
	var ability := load(EXAMPLE_ABILITY) as AbilityDefinition
	reloaded.remove_ability(ability)
	var removed := reloaded.save_scene(path).is_empty()
	var updated := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	_check(removed and updated != null and EnemyLinks.from_scene(updated).can_attach(ability)
		and ResourceLoader.exists(EXAMPLE_ABILITY), "Remove saves only the actor assignment")
	ResourceUID.remove_id(uid)
	DirAccess.remove_absolute(path)


func _check_spawn() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9452
	var drain_id := String(Drain.id)
	for mask in EnemyAbilityBinding.ALL_RARITIES + 1:
		var binding := DrainBinding.duplicate() as EnemyAbilityBinding
		binding.available_rarities = mask
		for rank: String in EnemyAbilityBinding.RARITY_FLAGS:
			var magus := Magus.instantiate() as Enemy
			magus.ability_bindings = [binding]
			magus.setup(null, 1, rank, rng)
			var allowed := (mask & int(EnemyAbilityBinding.RARITY_FLAGS[rank])) != 0
			_check(magus._patterns.has(drain_id) == allowed and magus._attack_is_ready(drain_id) == allowed,
				"%s Magus registers Life Drain only when its rarity is enabled, mask %d" % [rank, mask])
			_check(magus._patterns.has("boneworn_magus_bolt") and magus._patterns.has("boneworn_magus_bolt_arc"),
				"The other moves retain default availability without a binding")
			magus.free()
	var unrestricted := Magus.instantiate() as Enemy
	unrestricted.ability_bindings = []
	unrestricted.setup(null, 1, "normal", rng)
	_check(unrestricted._attack_is_ready(drain_id), "Another owner can use the same shared ability with no rarity restriction")
	unrestricted.free()


func _check_passive() -> void:
	var guard := CombatActor.attack(AbilityDelivery.Kind.THORNBACK_GUARD)
	guard.delivery.guard_first_delay = 0.0
	var binding := EnemyAbilityBinding.new()
	binding.ability = guard
	binding.available_rarities = Rarity.RARE
	var rng := RandomNumberGenerator.new()
	rng.seed = 1592
	for rank in ["normal", "rare"]:
		var actor := CombatActor.new_actor() as Enemy
		actor.ability_loadout = [guard]
		actor.ability_bindings = [binding]
		actor.setup(null, 1, rank, rng)
		_check(actor._has_thornback_guard == (rank == "rare"), "Passive guard respects the %s rarity gate" % rank)
		actor.free()


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition
