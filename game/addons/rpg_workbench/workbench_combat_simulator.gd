@tool
extends VBoxContainer

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const EnemyRecord := preload("res://addons/rpg_workbench/workbench_enemy_record.gd")
const Simulator := preload("res://addons/rpg_workbench/workbench_combat_simulator_model.gd")
const EnemyStats := preload("res://script/combat/enemy_stat_resolver.gd")
const PROGRESSION := "res://shared/catalogs/campaign/player_progression_records.tres"
const ENEMY_SCALING := "res://shared/catalogs/combat/enemy_scaling.tres"
const ACTIONS := ["No action", "Direct damage", "Damage over time"]
const COLUMNS := ["Time", "Event", "Raw", "Mitig.", "Resist.", "Final", "Life"]
const COLUMN_WIDTHS := [66, 104, 62, 70, 65, 62, 66]
const MAX_ACTION_PAIRS := 8

@onready var _scenario: GridContainer = %Scenario
@onready var _stats: GridContainer = %Stats
@onready var _actions: GridContainer = %Actions
@onready var _summary: Label = %Summary
@onready var _warnings: Label = %Warnings
@onready var _timeline: Tree = %Timeline
@onready var _detail: Label = %Detail

var _drafts: Dictionary
var _enemies: Array[Dictionary] = []
var _global_abilities: Array[AbilityDefinition] = []
var _enemy_scene: PackedScene
var _enemy_index: OptionButton
var _rarity: OptionButton
var _armor_affix: CheckButton
var _distance: SpinBox
var _duration: SpinBox
var _seed: SpinBox
var _attribute: OptionButton
var _fighters: Array[Dictionary] = [{}, {}]
var _action_editors: Array[Dictionary] = [{}, {}]
var _extra_actions: Array[Dictionary] = []
var _enemy_loadout: Array = []
var _has_run := false
var _records_loaded := false


func configure(drafts: Dictionary = {}) -> void:
	_drafts = drafts.duplicate()
	if is_node_ready():
		_read_records()


func _ready() -> void:
	_enemy_index = _option(_scenario, "Enemy", "Choose the enemy scene used to supply base Life, attack damage, and its typed ability loadout.", [])
	_enemy_index.name = "EnemySelector"
	_rarity = _option(_scenario, "Enemy rarity", "Sets the enemy's runtime Life and attack damage multipliers when defaults are applied.", ["Normal", "Magic", "Rare"])
	_armor_affix = CheckButton.new()
	_label(_scenario, "Armored affix", "Apply the enemy Armored affix's 30% reduction to Physical hits.")
	_armor_affix.tooltip_text = "Apply the enemy Armored affix's 30% reduction to Physical hits."
	_armor_affix.toggled.connect(_mark_stale)
	_scenario.add_child(_armor_affix)
	_distance = _scenario_number("Projectile distance", "Meters from release to the target. Straight flight time is distance divided by authored speed.", 4.0, 0.0, 100.0, 0.1, " m")
	_duration = _scenario_number("Simulate through", "Stop the timeline at this time. Impacts and ticks past this time do not resolve.", 12.0, 0.01, 120.0, 0.01, " s")
	_seed = _scenario_number("Random seed", "Seed for authored effect chance rolls. Reuse it to compare the same exchange.", 1.0, 0.0, 2147483647.0, 1.0)
	_build_stats()
	_build_actions(_actions, _action_editors)
	for column in COLUMNS.size():
		_timeline.set_column_title(column, COLUMNS[column])
		_timeline.set_column_expand(column, column == 1)
		_timeline.set_column_custom_minimum_width(column, COLUMN_WIDTHS[column])
		_timeline.set_column_clip_content(column, true)
		if column > 1:
			_timeline.set_column_title_alignment(column, HORIZONTAL_ALIGNMENT_RIGHT)
	_timeline.item_selected.connect(_inspect_event)
	_enemy_index.item_selected.connect(_select_enemy)
	_rarity.item_selected.connect(func(_selected: int) -> void: _apply_enemy_defaults())
	%Reset.pressed.connect(_reset_combatants)
	%Run.pressed.connect(_run)
	%AddActions.pressed.connect(_add_actions)
	_read_initial_records.call_deferred()


func _read_initial_records() -> void:
	if not _records_loaded:
		_read_records()


func _build_stats() -> void:
	_headers(_stats)
	_stat("level", "Level", "Used for runtime player–enemy level-gap damage scaling. Reapply defaults after choosing levels.", 1.0, 1.0, 100.0, 1.0)
	_stat("life", "Starting Life", "Life available at the start. Reapplying defaults uses player Life by Level and the enemy's scene, level, and rarity.", 24.0, 1.0, 1000000.0, 0.01)
	_stat("ward", "Starting Ward", "Ward absorbs resolved damage before Life. The enemy value is a simulator override.", 0.0, 0.0, 100000.0, 0.01)
	_stat("base_damage", "Base hit damage", "Noncritical damage before an authored move's ability and attribute multipliers. Direct damage and custom DoT use their own amounts.", 8.0, 0.0, 100000.0, 0.01)
	_stat("outgoing_percent", "Outgoing modifier", "Additional percent modifier on direct and periodic outgoing damage. Authored on-hit effects inherit any change to the hit.", 0.0, -100.0, 1000.0, 0.1, " %")
	_stat("armor", "Armor", "Apply the game's Armor formula to Physical hits. Zero gives no Armor reduction. The enemy value is a simulator override.", 0.0, 0.0, 100000.0, 0.1)
	for element: String in Simulator.ELEMENTS.slice(1):
		_stat(element + "_resist", element.capitalize() + " resistance", "Percentage reduction to %s damage. Negative values increase damage. Enemy resistance is a simulator override." % element, 0.0, -100.0, 75.0, 0.1, " %")
	_stat("physical_dot_reduction", "Physical DoT reduction", "Percentage reduction applied to authored Bleed ticks.", 0.0, 0.0, 75.0, 0.1, " %")
	for key: String in ["strength", "dexterity", "intelligence"]:
		_stat(key, key.capitalize(), "Player attribute points used by authored abilities whose scaling attribute is %s." % key.capitalize(), 0.0, 0.0, 1000.0, 1.0, "", false)
	_attribute = _option(_stats, "Default attribute", "Use this attribute for authored player abilities set to Default. Explicit ability attributes take precedence.", ["Strength", "Dexterity", "Intelligence"])
	_attribute.item_selected.connect(_mark_stale)
	_stats.add_child(Control.new())


func _build_actions(grid: GridContainer, editors: Array[Dictionary], extra := false) -> void:
	_headers(grid)
	var help := "Select no action, enter a custom hit or a custom DoT, or choose a saved typed ability."
	_label(grid, "Action", help)
	for side in 2:
		var selector := _add_option(grid, help, [])
		if not extra:
			selector.name = "PlayerAction" if side == 0 else "EnemyAction"
		selector.item_selected.connect(_action_changed.bind(editors[side]))
		editors[side]["selection"] = selector
	_action_stat(grid, editors, "start", "Start time", "Seconds from the beginning of the exchange to the action's commitment.", 1.0 if extra else 0.0, 0.0, 120.0, 0.01, " s")
	_label(grid, "Element", "Damage type for the custom hit or damage over time. An authored ability supplies its own type.")
	for side in 2:
		editors[side]["type"] = _add_option(grid, "Select custom damage type.", Simulator.ELEMENTS.map(func(element: String) -> String: return element.capitalize()))
		editors[side].type.item_selected.connect(_mark_stale)
	_action_stat(grid, editors, "amount", "Damage / DPS", "For direct damage, this is raw damage on impact. For a DoT, this is raw damage per second.", 25.0, 0.0, 100000.0, 0.01)
	_action_stat(grid, editors, "duration", "DoT duration", "Seconds the custom DoT lasts, including a partial final tick when needed.", 3.0, 0.01, 120.0, 0.01, " s")
	_action_stat(grid, editors, "interval", "DoT tick interval", "Seconds between ticks. Damage per tick is DPS multiplied by the elapsed tick time.", 1.0, 0.01, 120.0, 0.01, " s")


func _add_actions() -> void:
	if _extra_actions.size() + 1 >= MAX_ACTION_PAIRS:
		return
	var group := VBoxContainer.new()
	%ExtraActions.add_child(group)
	var heading := HBoxContainer.new()
	group.add_child(heading)
	var title := Label.new()
	title.text = "Additional actions"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var remove := Button.new()
	remove.text = "Remove"
	remove.tooltip_text = "Remove these additional actions from the exchange."
	remove.pressed.connect(_remove_actions.bind(group))
	heading.add_child(remove)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 5)
	group.add_child(grid)
	var editors: Array[Dictionary] = [{}, {}]
	_build_actions(grid, editors, true)
	_populate_actions(editors[0], [], 0)
	_populate_actions(editors[1], _enemy_loadout, 0)
	_extra_actions.append({"group": group, "editors": editors})
	%AddActions.disabled = _extra_actions.size() + 1 >= MAX_ACTION_PAIRS
	(editors[0].selection as OptionButton).grab_focus()
	_mark_stale()


func _remove_actions(group: VBoxContainer) -> void:
	for index in _extra_actions.size():
		if _extra_actions[index].group == group:
			_extra_actions.remove_at(index)
			group.queue_free()
			break
	%AddActions.disabled = false
	_mark_stale()


func _read_records() -> void:
	_records_loaded = true
	_enemies = _records("enemies", "scenes")
	_global_abilities.clear()
	for row in _records("abilities", "class_name", "AbilityDefinition"):
		var ability := _load_source(row.path) as AbilityDefinition
		if ability != null:
			_global_abilities.append(ability)
	_enemy_index.clear()
	for row in _enemies:
		_enemy_index.add_item(row.name)
	if _enemies.is_empty():
		_enemy_index.add_item("No enemy scenes")
	_enemy_index.select(0)
	_enemy_index.disabled = _enemies.is_empty()
	%Run.disabled = _enemies.is_empty()
	_populate_actions(_action_editors[0], [], 1)
	_select_enemy(0)
	_reset_combatants()


static func _records(group_id: String, key: String, value: Variant = true) -> Array[Dictionary]:
	for group: Dictionary in Catalog.GROUPS:
		if group.id != group_id:
			continue
		for category: Dictionary in group.categories:
			if category.get(key) == value:
				return Catalog.describe_records(category, null)
	return []


func _select_enemy(index: int) -> void:
	_enemy_scene = ResourceLoader.load(_enemies[index].path, "PackedScene") as PackedScene if index < _enemies.size() else null
	_enemy_loadout = EnemyRecord._ability_loadout(_enemy_scene) if _enemy_scene != null else []
	_populate_actions(_action_editors[1], _enemy_loadout, ACTIONS.size() if not _enemy_loadout.is_empty() else 0)
	for pair in _extra_actions:
		_populate_actions(pair.editors[1], _enemy_loadout, 0)
	_apply_enemy_defaults()


func _apply_enemy_defaults() -> void:
	if _enemy_scene == null:
		return
	var state := _enemy_scene.get_state()
	var base_life := float(EnemyRecord._root_property(state, &"base_life") if EnemyRecord._root_property(state, &"base_life") != null else 1.0)
	var base_damage := float(EnemyRecord._root_property(state, &"base_attack_damage") if EnemyRecord._root_property(state, &"base_attack_damage") != null else 1.0)
	var level := int(_fighters[1].level.value)
	var rarity := _rarity.get_item_text(_rarity.selected).to_lower()
	var affixes: Array[String] = []
	var values := EnemyStats.resolve(base_life, base_damage, 0.0, 0.0, level, rarity, affixes, _load_source(ENEMY_SCALING))
	_fighters[1].life.value = float(values.life)
	_fighters[1].base_damage.value = float(values.attack_damage)


func _reset_combatants() -> void:
	for fields in _fighters:
		for key: String in fields:
			if key not in ["level", "life", "base_damage"]:
				fields[key].value = 0.0
	_armor_affix.button_pressed = false
	_attribute.select(0)
	_fighters[0].life.value = _load_source(PROGRESSION).life_at_level(int(_fighters[0].level.value))
	_fighters[0].base_damage.value = 8.0
	_apply_enemy_defaults()


func _populate_actions(editor: Dictionary, loadout: Array, selected: int) -> void:
	var option := editor.selection as OptionButton
	option.clear()
	for text_value: String in ACTIONS:
		option.add_item(text_value)
	var available: Array[AbilityDefinition] = []
	for raw: Variant in loadout + _global_abilities:
		var ability := _resource_draft(raw as AbilityDefinition) as AbilityDefinition
		if ability == null or available.any(func(existing: AbilityDefinition) -> bool: return ability.id == existing.id):
			continue
		available.append(ability)
		option.add_item(ability.display_name if not ability.display_name.is_empty() else String(ability.id))
	editor["abilities"] = available
	option.select(mini(selected, option.item_count - 1))
	_action_changed(option.selected, editor)


func _action_changed(index: int, editor: Dictionary) -> void:
	editor.start.editable = index != 0
	editor.amount.editable = index == 1 or index == 2
	editor.type.disabled = index != 1 and index != 2
	editor.duration.editable = index == 2
	editor.interval.editable = index == 2
	_mark_stale()


func _run() -> void:
	var fighters: Array[Dictionary] = []
	var actions: Array[Dictionary] = []
	for side in 2:
		var stats: Dictionary = {}
		for key: String in _fighters[side]:
			stats[key] = _fighters[side][key].value
		stats["name"] = "Player" if side == 0 else _enemy_index.get_item_text(_enemy_index.selected)
		stats["armored"] = side == 1 and _armor_affix.button_pressed
		stats["attribute"] = _attribute.get_item_text(_attribute.selected).to_lower()
		fighters.append(stats)
		actions.append(_read_action(_action_editors[side], side))
	for pair in _extra_actions:
		for side in 2:
			actions.append(_read_action(pair.editors[side], side))
	var result := Simulator.new().simulate(fighters[0], fighters[1], actions,
		{"duration": _duration.value, "distance": _distance.value,
			"seed": int(_seed.value), "progression": _load_source(PROGRESSION),
			"enemy_scaling": _load_source(ENEMY_SCALING)})
	_show_results(result)


func _read_action(editor: Dictionary, side: int) -> Dictionary:
	var index: int = editor.selection.selected
	var kind: String = ["none", "direct", "dot"][index] if index < ACTIONS.size() else "ability"
	var action := {"kind": kind, "side": side, "type": Simulator.ELEMENTS[editor.type.selected],
		"start": editor.start.value, "amount": editor.amount.value,
		"duration": editor.duration.value, "interval": editor.interval.value}
	if kind == "ability":
		var ability := editor.abilities[index - ACTIONS.size()] as AbilityDefinition
		action["ability"] = _ability_snapshot(ability)
		if side == 1:
			action["binding"] = _enemy_binding(ability.id)
	return action


func _show_results(result: Dictionary) -> void:
	_has_run = true
	%Pages.current_tab = 1
	_summary.text = "Player   %s Life · %s Ward     |     Enemy   %s Life · %s Ward" % [
		_number(result.player_life), _number(result.player_ward),
		_number(result.enemy_life), _number(result.enemy_ward)]
	_warnings.visible = not result.warnings.is_empty()
	_warnings.text = "\n".join(result.warnings)
	_timeline.clear()
	var parent := _timeline.create_item()
	for event: Dictionary in result.events:
		var row := _timeline.create_item(parent)
		row.set_metadata(0, event)
		row.set_text(0, "%.2f" % float(event.time))
		row.set_tooltip_text(0, "%.2f seconds from the start" % float(event.time))
		var label := "%s → %s · %s" % [event.source, event.target, event.label]
		row.set_text(1, label)
		row.set_tooltip_text(1, label)
		if event.has("final"):
			var keys := ["raw", "mitigated", "resisted", "final", "life"]
			for index in keys.size():
				var value := _number(event[keys[index]])
				row.set_text(index + 2, value)
				row.set_tooltip_text(index + 2, value)
				row.set_text_alignment(index + 2, HORIZONTAL_ALIGNMENT_RIGHT)
	if result.events.is_empty():
		_detail.text = "No events resolved within this time."
	else:
		parent.get_first_child().select(1)
		_inspect_event()


func _inspect_event() -> void:
	var event: Dictionary = _timeline.get_selected().get_metadata(0)
	if not event.has("final"):
		_detail.text = "%s applied %s to %s." % [event.source, event.label, event.target]
		return
	_detail.text = "%s → %s · %s\n%s · %s · %s raw × level scaling = %s · %s resisted · %s resolved · %s Ward absorbed · %s Life lost." % [
		event.source, event.target, event.label, event.kind, String(event.type).capitalize(), _number(event.raw), _number(event.scaled), _number(event.resisted),
		_number(event.final), _number(event.ward), _number(event.life_lost)]
	if float(event.life_return) > 0.0:
		_detail.text += " %s recovered %s Life." % [event.source, _number(event.life_return)]


func _ability_snapshot(original: AbilityDefinition) -> AbilityDefinition:
	var copy := original.duplicate() as AbilityDefinition
	copy.delivery = _resource_draft(copy.delivery) as AbilityDelivery
	var presets: Array[EffectDefinition] = []
	for preset in copy.on_hit_effects:
		presets.append(_resource_draft(preset) as EffectDefinition)
	copy.on_hit_effects = presets
	var applications: Array[EffectApplication] = []
	for original_application in copy.effect_applications:
		var application := _resource_draft(original_application) as EffectApplication
		if application == null:
			continue
		application = application.duplicate() as EffectApplication
		application.effect = _resource_draft(application.effect) as EffectDefinition
		application.condition_effect = _resource_draft(application.condition_effect) as EffectDefinition
		applications.append(application)
	copy.effect_applications = applications
	return copy


func _enemy_binding(ability_id: StringName) -> EnemyAbilityBinding:
	if _enemy_scene == null:
		return null
	var candidates: Variant = EnemyRecord._root_property(_enemy_scene.get_state(), &"ability_bindings")
	if candidates is Array:
		for binding in candidates:
			if binding is EnemyAbilityBinding and binding.ability != null and binding.ability.id == ability_id:
				return _resource_draft(binding) as EnemyAbilityBinding
	return null


func _load_source(path: String) -> Resource:
	return _drafts.get(path) as Resource if _drafts.has(path) else ResourceLoader.load(path)


func _resource_draft(source: Resource) -> Resource:
	return _drafts.get(source.resource_path, source) as Resource if source != null else null


func _mark_stale(_value: Variant = null) -> void:
	if _has_run:
		_summary.text = "Inputs changed. Run again to update the previous timeline."


func _stat(key: String, title: String, help: String, initial: float, lower: float, upper: float,
		step: float, suffix := "", applies_to_enemy := true) -> void:
	_label(_stats, title, help)
	_fighters[0][key] = _spin(_stats, help, initial, lower, upper, step, suffix)
	if applies_to_enemy:
		_fighters[1][key] = _spin(_stats, help, initial, lower, upper, step, suffix)
	else:
		_stats.add_child(Control.new())


func _action_stat(grid: GridContainer, editors: Array[Dictionary], key: String, title: String,
		help: String, initial: float, lower: float, upper: float,
		step: float, suffix := "") -> void:
	_label(grid, title, help)
	for editor in editors:
		editor[key] = _spin(grid, help, initial, lower, upper, step, suffix)


func _scenario_number(title: String, help: String, initial: float, lower: float, upper: float,
		step: float, suffix := "") -> SpinBox:
	_label(_scenario, title, help)
	return _spin(_scenario, help, initial, lower, upper, step, suffix)


func _spin(parent: Container, help: String, initial: float, lower: float, upper: float, step: float,
		suffix: String) -> SpinBox:
	var control := SpinBox.new()
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x = 104.0
	control.min_value = lower
	control.max_value = upper
	control.step = step
	control.value = initial
	control.suffix = suffix
	control.tooltip_text = help
	control.get_line_edit().tooltip_text = help
	control.value_changed.connect(_mark_stale)
	parent.add_child(control)
	return control


static func _option(parent: Container, title: String, help: String, entries: Array) -> OptionButton:
	_label(parent, title, help)
	return _add_option(parent, help, entries)


static func _add_option(parent: Container, help: String, entries: Array) -> OptionButton:
	var control := OptionButton.new()
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.fit_to_longest_item = false
	control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	control.tooltip_text = help
	for entry: String in entries:
		control.add_item(entry)
	parent.add_child(control)
	return control


static func _headers(parent: Container) -> void:
	for title in ["", "Player", "Enemy"]:
		var label := Label.new()
		label.text = title
		label.theme_type_variation = &"WorkbenchMuted"
		parent.add_child(label)


static func _label(parent: Container, title: String, help: String) -> void:
	var label := Label.new()
	label.text = title
	label.tooltip_text = help
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(label)


static func _number(value: float) -> String:
	return ("%.2f" % value).rstrip("0").rstrip(".")
