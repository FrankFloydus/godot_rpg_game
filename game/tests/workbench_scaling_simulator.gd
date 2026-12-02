extends SceneTree
## Checks the isolated sandbox through the same controls used in Workbench.

const SimulatorScene := preload("res://addons/rpg_workbench/workbench_scaling_simulator.tscn")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const EnemyStats := preload("res://script/combat/enemy_stat_resolver.gd")
const Damage := preload("res://script/combat/damage_resolution.gd")
const Magus := preload("res://scenes/enemies/boneworn/magus/boneworn_magus_enemy.tscn")
const EnemyScaling := preload("res://shared/catalogs/combat/enemy_scaling.tres")
const PlayerProgression := preload("res://shared/catalogs/campaign/player_progression_records.tres")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var panel := SimulatorScene.instantiate() as ScrollContainer
	panel.theme = Style.build(ThemeDB.get_default_theme(), 1.0)
	panel.size = Vector2(460, 690)
	root.add_child(panel)
	var draft := PlayerProgression.duplicate(true) as Resource
	draft.incoming_per_level += 0.125
	panel.configure({PlayerProgression.resource_path: draft})
	var matchups := panel.get_node("%Comparisons")
	var row := matchups.get_child(0)
	_check(matchups.get_child_count() == 2, "Two comparison rows open with the sandbox")
	var enemy_picker := row.get_node("%EnemySelect") as OptionButton
	for index in enemy_picker.item_count:
		if enemy_picker.get_popup().get_item_tooltip(index) == Magus.resource_path:
			_select(enemy_picker, index)
			break

	panel.get_node("%PlayerLevel").value = 20.0
	panel.get_node("%PlayerPoints").value = 12.0
	row.get_node("%EnemyLevel").value = 25.0
	_select(row.get_node("%RaritySelect"), 2)
	var magus := Magus.instantiate()
	var stats := EnemyStats.resolve(magus.base_life, magus.base_attack_damage,
		magus.base_move_speed, 1.0, 25, "rare")
	magus.free()
	var runtime_life := CharacterProgression.for_training(20).max_life()
	var outgoing_factor := CharacterProgression.outgoing_multiplier(20, 25)
	var incoming_factor: float = draft.incoming_multiplier(25, 20)
	_check(panel.get_node("%PlayerResult").text.begins_with("%.1f maximum Life" % runtime_life),
		"Player Life matches runtime progression")
	_check(row.get_node("%EnemyLife").text == "%.1f (%.2f×)" % [stats.life, stats.life / runtime_life],
		"Enemy Life matches the runtime resolver after level and rarity")
	var player_hit: float = panel.get_node("%PlayerHit").value * draft.damage_multiplier(12)
	_check(row.get_node("%OutgoingHit").text == "%d (%.1f%%)" % [
		Damage.hit(player_hit * outgoing_factor), outgoing_factor * 100.0],
		"Outgoing hit uses the runtime attribute, disparity and rounding rules")
	_check(row.get_node("%IncomingHit").text == "%d (%.1f%%)" % [
		Damage.hit(stats.attack_damage * incoming_factor), incoming_factor * 100.0],
		"Incoming hit uses the level disparity from the supplied draft")
	_check((row.get_node("%AttackSelect") as OptionButton).item_count > 1, "The attack picker loads the authored moves")

	panel.get_node("%Tune").set_pressed(true)
	var tune := panel.get_node("%TuningSelect") as OptionButton
	_select(panel.get_node("%CurveSelect"), 1)
	var authored_curve: Curve = EnemyScaling.damage_by_level
	var curve_point := authored_curve.get_point_position(0)
	row.get_node("%EnemyLevel").value = curve_point.x
	var baseline: String = row.get_node("%EnemyDamage").text
	var graph := panel.get_node("%EnemyGraph")
	_select_first_point(graph)
	graph.get_node("%Value").value = (curve_point.y + authored_curve.max_value) * 0.5
	_check(row.get_node("%EnemyDamage").text != baseline, "Editing a curve point refreshes the comparison")
	_check(authored_curve.get_point_position(0) == curve_point, "The saved enemy curve is untouched")

	_select(tune, 2)
	var life_point := draft.life_by_level[0] as Vector2
	panel.get_node("%PlayerLevel").value = life_point.x
	var life_graph := panel.get_node("%PlayerLifeGraph")
	_select_first_point(life_graph)
	life_graph.get_node("%Value").value = life_point.y + 25.0
	_check(panel.get_node("%PlayerResult").text.begins_with("%.1f maximum Life" % (life_point.y + 25.0)),
		"The player milestone edit refreshes maximum Life")
	_check(draft.life_by_level[0] == life_point, "The supplied player draft remains untouched")
	panel.get_node("%Reset").pressed.emit()
	_check(panel.get_node("%PlayerLevel").value == life_point.x
		and panel.get_node("%PlayerResult").text.begins_with("%.1f maximum Life" % life_point.y)
		and row.get_node("%EnemyDamage").text == baseline, "Reset restores tuning and keeps comparison levels")

	for group in tune.item_count:
		_select(tune, group)
		await process_frame
		await process_frame
		_check((panel.get_node("Stack") as Control).size.x <= panel.size.x,
			"Tuning group %d fits the narrow Workbench pane" % group)
	panel.get_node("%AddEnemy").pressed.emit()
	var added := matchups.get_child(2)
	_check(root.gui_get_focus_owner() == added.get_node("%EnemyLevel").get_line_edit(),
		"Add focuses the new matchup's enemy level")
	added.get_node("%Remove").pressed.emit()
	_check(matchups.get_child_count() == 2 and root.gui_get_focus_owner() == panel.get_node("%AddEnemy"),
		"Remove restores keyboard focus to Add enemy")
	panel.free()
	print("Godot_RPG_Game Workbench scaling simulator: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _select(option: OptionButton, index: int) -> void:
	option.select(index)
	option.item_selected.emit(index)


func _select_first_point(graph: Control) -> void:
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	graph.graph_control().gui_input.emit(enter)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
