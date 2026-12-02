@tool
extends ScrollContainer
## Uses isolated copies of the actor and progression inputs for level comparisons.

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const EnemyRecord := preload("res://addons/rpg_workbench/workbench_enemy_record.gd")
const Matchup := preload("res://addons/rpg_workbench/workbench_scaling_simulator_matchup.tscn")
const MatchupView := preload("res://addons/rpg_workbench/workbench_scaling_simulator_matchup.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const Progression := preload("res://script/campaign/character_progression.gd")
const Help := preload("res://addons/rpg_workbench/workbench_property_help.gd")

const ENEMY_SCALING_PATH := "res://shared/catalogs/combat/enemy_scaling.tres"
const PLAYER_PROGRESS_PATH := "res://shared/catalogs/campaign/player_progression_records.tres"
const ENEMY_CURVES: PackedStringArray = [
	"life_by_level", "damage_by_level", "movement_bonus_by_level", "attack_windup_by_level",
	"attack_recovery_by_level", "projectile_speed_by_level", "projectile_lead_by_level",
	"projectile_lead_limit_by_level",
]
const PLAYER_COMPARISON_FIELDS: PackedStringArray = [
	"damage_per_point", "grace_levels", "outgoing_per_level", "standard_outgoing_levels",
	"overmatched_outgoing_per_level", "minimum_outgoing", "incoming_per_level", "maximum_incoming_bonus",
]

var _enemy_records: Array[Dictionary]
var _baseline_enemy: Resource
var _baseline_player: Resource
var _enemy_scaling: Resource
var _player_progression: Resource
var _enemy_tail: ResourceForm
var _player_rules: ResourceForm
var _configured := false

@onready var _player_level: SpinBox = %PlayerLevel
@onready var _player_hit: SpinBox = %PlayerHit
@onready var _player_points: SpinBox = %PlayerPoints
@onready var _player_bonus_life: SpinBox = %PlayerBonusLife


func _ready() -> void:
	_explain_input(_player_level, "Level", "Player level from 1 to %d. This determines base Life, available attribute points, and the level difference from each enemy." % Progression.MAX_LEVEL)
	_explain_input(_player_hit, "Base hit", "Damage of a reference hit before the attribute bonus, level difference, defenses, or critical strikes.")
	_explain_input(_player_points, "Attribute points", "Points allocated to the reference hit's scaling attribute. The player earns one point per level after level 1.")
	_explain_input(_player_bonus_life, "Bonus Life", "Flat Life from equipment or other sources to add to the player level's base Life.")
	_player_level.max_value = Progression.MAX_LEVEL
	_player_level.value_changed.connect(_player_level_changed)
	for input: SpinBox in [_player_hit, _player_points, _player_bonus_life]:
		input.value_changed.connect(func(_value: float) -> void: _refresh())
	%AddEnemy.pressed.connect(func() -> void: _add_matchup(int(_player_level.value), 0, true))
	%Tune.toggled.connect(_toggle_tuning)
	%Reset.pressed.connect(_reset_tuning)
	%TuningSelect.item_selected.connect(_show_tuning_group)
	%CurveSelect.item_selected.connect(_show_enemy_curve)
	%EnemyGraph.curve_committed.connect(_replace_enemy_curve)
	%PlayerLifeGraph.milestones_committed.connect(_replace_player_life)
	for key: String in ENEMY_CURVES:
		%CurveSelect.add_item(Help.property_label(key))
	%CurveSelect.select(0)
	%PlayerLifeGraph.configure("Player level", "Maximum Life",
		"The game interpolates between these milestones for the player's base maximum Life.")
	_enemy_tail = ResourceForm.new()
	%EnemyTail.add_child(_enemy_tail)
	_player_rules = ResourceForm.new()
	%PlayerRules.add_child(_player_rules)
	if _configured:
		_setup()


func configure(current_drafts: Dictionary = {}) -> void:
	if _configured:
		return
	_baseline_enemy = _snapshot(ENEMY_SCALING_PATH, current_drafts)
	_baseline_player = _snapshot(PLAYER_PROGRESS_PATH, current_drafts)
	_enemy_records = _read_enemies(current_drafts)
	_configured = true
	if is_node_ready():
		_setup()


func _setup() -> void:
	_reset_tuning()
	%Tune.disabled = false
	%Reset.disabled = false
	%AddEnemy.disabled = _enemy_records.is_empty()
	if not _enemy_records.is_empty():
		var level := int(_player_level.value)
		_add_matchup(level)
		if _enemy_records.size() > 1:
			_add_matchup(level, 1)
		else:
			_add_matchup(level + 5)
	_refresh()


func _reset_tuning() -> void:
	_enemy_scaling = _baseline_enemy.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_player_progression = _baseline_player.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_enemy_tail.build(_enemy_scaling, _refresh, Callable(), ENEMY_CURVES)
	var excluded := PackedStringArray()
	for property: Dictionary in _player_progression.get_property_list():
		if String(property.name) not in PLAYER_COMPARISON_FIELDS:
			excluded.append(String(property.name))
	_player_rules.build(_player_progression, _refresh, Callable(), excluded)
	_show_enemy_curve(%CurveSelect.selected)
	%PlayerLifeGraph.show_milestones(_player_progression.life_by_level, Progression.MAX_LEVEL)
	_refresh()


func _show_tuning_group(index: int) -> void:
	var pages: Array[Control] = [%EnemyCurves, %EnemyTail, %PlayerLifeGraph, %PlayerRules]
	for page in pages.size():
		pages[page].visible = page == index


func _toggle_tuning(open: bool) -> void:
	%Tuning.visible = open
	%Tune.text = "Hide tuning" if open else "Tune scaling"


func _show_enemy_curve(index: int) -> void:
	var key := ENEMY_CURVES[index]
	var property_help: Array = Help.CURVE_PROPERTIES.get(key, ["Enemy level", "Value",
		"Adjust the value sampled at each enemy level."])
	%EnemyGraph.configure(property_help[0], property_help[1], property_help[2])
	%EnemyGraph.show_curve(_enemy_scaling.get(key) as Curve)


func _replace_enemy_curve(curve: Curve) -> void:
	var key := ENEMY_CURVES[%CurveSelect.selected]
	_enemy_scaling.set(key, curve)
	_refresh()


func _replace_player_life(points: Array[Vector2], _operation: StringName, _index: int) -> void:
	_player_progression.life_by_level = points
	_refresh()


func _player_level_changed(value: float) -> void:
	_player_points.max_value = value - 1.0
	_refresh()


func _add_matchup(level: int, enemy_index := 0, focus_level := false) -> void:
	var row := Matchup.instantiate() as MatchupView
	%Comparisons.add_child(row)
	row.configure(_enemy_records, level, enemy_index)
	row.changed.connect(_refresh)
	row.remove_requested.connect(_remove_matchup.bind(row))
	_refresh()
	if focus_level:
		row.edit_level()


func _remove_matchup(row: MatchupView) -> void:
	%Comparisons.remove_child(row)
	row.queue_free()
	%AddEnemy.grab_focus()
	_refresh()


func _refresh() -> void:
	if _player_progression == null:
		return
	var level := int(_player_level.value)
	var attribute: float = _player_progression.damage_multiplier(int(_player_points.value))
	var player := {
		"level": level,
		"life": float(_player_progression.life_at_level(level)) + _player_bonus_life.value,
		"hit": _player_hit.value * attribute,
	}
	%PlayerResult.text = "%.1f maximum Life · %.2f damage before level difference" % [player.life, player.hit]
	var summaries := PackedStringArray()
	for row: MatchupView in %Comparisons.get_children():
		summaries.append(row.evaluate(player, _player_progression, _enemy_scaling))
	%LiveSummary.text = "\n".join(summaries)
	%LiveSummary.visible = not summaries.is_empty()
	%Empty.visible = summaries.is_empty()
	%Empty.text = "No enemy scenes are available." if _enemy_records.is_empty() else (
		"Add an enemy to compare Life and damage at different levels.")


func _read_enemies(drafts: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var entries := Catalog.describe_records({"directory": Catalog.ENEMY_SCENES, "scenes": true}, null)
	for entry: Dictionary in entries:
		var scene := load(entry.path) as PackedScene
		if scene == null:
			continue
		var state := scene.get_state()
		var actor_script := EnemyRecord._root_property(state, &"script") as Script
		var life := _authored_number(state, actor_script, &"base_life")
		if life <= 0.0:
			continue
		var abilities: Array[Dictionary] = []
		for loadout in EnemyRecord._ability_loadout(scene):
			var source := loadout as AbilityDefinition
			if source == null:
				continue
			var ability := drafts.get(source.resource_path, source) as AbilityDefinition
			if ability != null:
				var display := ability.display_name if not ability.display_name.is_empty() else String(ability.id)
				abilities.append({"name": display, "definition": ability,
					"continuous": ability.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM})
		var definition: Dictionary = {}
		if actor_script != null:
			definition = actor_script.get_script_constant_map().get("DEFINITION", {})
		var behavior: Dictionary = definition.get("behavior", {})
		result.append({"name": entry.name, "path": entry.path, "life": life,
			"damage": _authored_number(state, actor_script, &"base_attack_damage"),
			"speed": _authored_number(state, actor_script, &"base_move_speed"),
			"approach": float(behavior.get("advance_speed", 1.0)), "abilities": abilities})
	return result


func _authored_number(state: SceneState, actor_script: Script, property: StringName) -> float:
	var value: Variant = EnemyRecord._root_property(state, property)
	if value == null and actor_script != null:
		value = actor_script.get_property_default_value(property)
	return float(value) if value != null else 0.0


func _snapshot(path: String, drafts: Dictionary) -> Resource:
	var source := drafts.get(path) as Resource
	if source == null:
		source = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	return source.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)


func _explain_input(control: SpinBox, label: String, help: String) -> void:
	control.tooltip_text = help
	control.get_parent().get_node("Caption").tooltip_text = help
	var line := control.get_line_edit()
	line.tooltip_text = help
	line.accessibility_name = label
	line.accessibility_description = help
