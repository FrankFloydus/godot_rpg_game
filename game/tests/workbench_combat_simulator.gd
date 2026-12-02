extends SceneTree
## Exercises the Workbench's isolated calculation and its normal panel controls.

const Simulator := preload("res://addons/rpg_workbench/workbench_combat_simulator_model.gd")
const SimulatorPanel := preload("res://addons/rpg_workbench/workbench_combat_simulator.tscn")
const LifeDrain := preload("res://scenes/enemies/boneworn/magus/life_drain.tres")
const EnemyScaling := preload("res://shared/catalogs/combat/enemy_scaling.tres")
const Game := preload("res://scenes/game/main.tscn")
const CombatActor := preload("res://tests/fixtures/combat_actor.gd")
const HitEffects := preload("res://script/combat/hit_effects.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_inline_exchange()
	_check_ability_delivery()
	_check_projectile_lifetime()
	_check_status_refresh()
	_check_existing_channel()
	await _check_panel()
	print("Godot_RPG_Game Workbench combat simulator: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_inline_exchange() -> void:
	var player := {"name": "Player", "life": 80.0, "ward": 5.0, "cold_resist": 20.0}
	var enemy := {"name": "Boneworn Magus", "life": 80.0, "ward": 5.0, "fire_resist": 40.0}
	var actions: Array[Dictionary] = [
		{"kind": "direct", "type": "fire", "amount": 25.0},
		{"kind": "dot", "type": "cold", "amount": 12.0, "duration": 2.5, "interval": 1.0},
	]
	var model := Simulator.new()
	var result := model.simulate(player, enemy, actions, {"duration": 3.0})
	var events: Array = result.events
	if not _check(events.size() == 4, "One direct hit and three timed ticks resolve"):
		return
	_check(events[0].raw == 25.0 and events[0].resisted == 10.0 and events[0].final == 15
		and events[0].ward == 5.0 and events[0].life_lost == 10.0,
		"Fire resistance, damage rounding, Ward and Life each appear in the direct-hit result")
	_check(events[1].time == 1.0 and events[2].time == 2.0 and events[3].time == 2.5
		and [events[1].final, events[2].final, events[3].final] == [10, 9, 5],
		"Periodic rounding preserves the fractional balance and applies the partial last tick")
	_check(result.player_life == 61.0 and result.enemy_life == 70.0
		and result.player_ward == 0.0 and result.enemy_ward == 0.0,
		"Ending Life and Ward agree with the chronological damage exchange")
	_check(result == model.simulate(player, enemy, actions, {"duration": 3.0}) and enemy.life == 80.0,
		"Re-running the same exchange is deterministic and leaves the input records unchanged")


func _check_ability_delivery() -> void:
	var projectile := AbilityDefinition.new()
	projectile.display_name = "Authored Fire Bolt"
	projectile.id = &"simulator_fixture"
	projectile.damage_type = "fire"
	projectile.damage_multiplier = 2.0
	projectile.scaling_attribute = "intelligence"
	projectile.windup = 0.5
	projectile.delivery = AbilityDelivery.new()
	projectile.delivery.kind = AbilityDelivery.Kind.PROJECTILE
	projectile.delivery.projectile_speed = 10.0
	var burning := DamageOverTimeEffectDefinition.new()
	burning.id = &"fixture_burning"
	burning.display_name = "Fixture Burning"
	burning.duration = 1.0
	burning.damage_type = "fire"
	burning.tick_interval = 0.5
	burning.hit_damage_percent = 50.0
	var application := EffectApplication.new()
	application.effect = burning
	application.minimum_caster_level = 2
	projectile.effect_applications.append(application)
	var player := {"life": 80.0, "base_damage": 10.0, "intelligence": 3, "level": 2}
	var enemy := {"life": 100.0, "level": 2.0, "fire_resist": 20.0}
	var actions: Array[Dictionary] = [{"kind": "ability", "ability": projectile}]
	var result := Simulator.new().simulate(player, enemy, actions, {"distance": 4.0, "seed": 10})
	var rows: Array = result.events
	if not _check(rows.size() == 4, "A typed projectile applies its qualifying effect and its two periodic ticks"):
		return
	_check(is_equal_approx(rows[0].time, 0.9) and rows[0].raw > 20.0
		and rows[1].kind == "Effect" and is_equal_approx(rows[3].time, 1.9),
		"Authored speed, windup and attribute scaling feed the same ordered timeline")
	player.level = 1
	_check(Simulator.new().simulate(player, enemy, actions).events.size() == 1,
		"The shared effect resolver enforces the caster level on the authored application")
	projectile.delivery.kind = AbilityDelivery.Kind.GUARD
	result = Simulator.new().simulate(player, enemy, actions)
	_check(result.events.is_empty() and not result.warnings.is_empty(),
		"A delivery that cannot be represented produces a visible diagnostic and no assumed damage")


func _check_existing_channel() -> void:
	var player := {"life": 100.0, "ward": 3.0}
	var enemy := {"life": 100.0, "base_damage": 4.0}
	var actions: Array[Dictionary] = [{"kind": "direct", "amount": 10.0}, {"kind": "ability", "ability": LifeDrain}]
	var result := Simulator.new().simulate(player, enemy, actions, {"duration": 8.0})
	var ticks: Array = result.events.filter(func(event: Dictionary) -> bool: return event.kind == "Tick")
	if not _check(ticks.size() == 6, "The active Magus Life Drain schedules six full channel ticks"):
		return
	var scaled_windup: float = LifeDrain.windup * EnemyScaling.windup_multiplier(1)
	_check(is_equal_approx(ticks[0].time, scaled_windup + LifeDrain.delivery.beam_tick_interval)
		and is_equal_approx(ticks[5].time, scaled_windup + LifeDrain.delivery.beam_duration)
		and result.player_life < 100.0 and result.enemy_life > 90.0,
		"Magus windup, channel timing, Ward and Life return are reflected in the exchange")


func _check_projectile_lifetime() -> void:
	var projectile := AbilityDefinition.new()
	projectile.display_name = "Slow Bolt"
	projectile.windup = 0.25
	projectile.delivery = AbilityDelivery.new()
	projectile.delivery.kind = AbilityDelivery.Kind.PROJECTILE
	projectile.delivery.projectile_speed = 10.0
	var player := {"life": 80.0}
	var enemy := {"life": 30.0, "base_damage": 10.0}
	var actions: Array[Dictionary] = [
		{"side": 1, "kind": "ability", "ability": projectile},
		{"side": 0, "kind": "direct", "amount": 30.0, "start": 0.50},
	]
	var model := Simulator.new()
	var result := model.simulate(player, enemy, actions, {"distance": 5.0})
	var arrival: float = projectile.windup * EnemyScaling.windup_multiplier(1) \
		+ 5.0 / (projectile.delivery.projectile_speed * EnemyScaling.projectile_speed_multiplier(1))
	_check(result.events.size() == 2 and result.events[1].label == projectile.display_name
		and is_equal_approx(result.events[1].time, arrival) and result.enemy_life == 0.0
		and result.player_life == 70.0, "A bolt still hits when its caster dies after release")
	actions[1].start = 0.10
	result = model.simulate(player, enemy, actions, {"distance": 5.0})
	_check(result.events.size() == 1 and result.enemy_life == 0.0 and result.player_life == 80.0,
		"A caster defeated during windup never releases the projectile")


func _check_status_refresh() -> void:
	var game := Game.instantiate()
	game.save_enabled = false
	game.preferences_path = "user://test_runs/simulator_%d/settings.cfg" % OS.get_process_id()
	root.add_child(game)
	game.title_screen.training_requested.emit()
	game._reset_training_combat()
	var player: CharacterBody3D = game.player
	player.stats.merge({"max_health": 100.0, "armor": 0.0, "ward": 0.0, "dodge_chance": 0.0,
		"life_regen": 0.0, "fire_resist": 0.0}, true)
	player.restore_full()
	var burn := DamageOverTimeEffectDefinition.new()
	burn.id = &"simulator_fixture_burn"
	burn.display_name = "Fixture Burn"
	burn.damage_type = "fire"
	burn.duration = 1.5
	burn.tick_interval = 1.0
	burn.hit_damage_percent = 150.0
	var incoming := _status_ability(burn, 1.0)
	var stronger := _status_ability(burn, 2.0)
	player.receive_enemy_hit(8.0, "fire", "", null, incoming.combat_details())
	player._tick_ailments(0.25)
	player.receive_enemy_hit(16.0, "fire", "", null, stronger.combat_details())
	player._tick_ailments(0.75)
	var first_tick_life: float = player.life
	player._tick_ailments(0.75)
	var actions: Array[Dictionary] = [
		{"side": 1, "kind": "ability", "ability": incoming},
		{"side": 1, "kind": "ability", "ability": stronger, "start": 0.25},
	]
	var model := Simulator.new()
	var result := model.simulate({"life": 100.0}, {"life": 100.0, "base_damage": 8.0}, actions)
	var ticks: Array = result.events.filter(func(event: Dictionary) -> bool: return event.kind == "Tick")
	_check(ticks.size() == 2 and is_equal_approx(ticks[0].time, 1.0)
		and ticks[0].life == first_tick_life and ticks[0].final == 14,
		"Refreshing an incoming ailment preserves the pending pulse time and accrued damage")
	_check(ticks.size() == 2 and is_equal_approx(ticks[1].time, 1.75)
		and result.player_life == player.life and result.player_life == 50.0,
		"The simulator and live player lose the same Life through refreshed ailment expiry")

	var enemy := CombatActor.new_actor()
	game._prepare_training_enemy(enemy, 1, "normal", [] as Array[String], Vector3(3.0, 0.06, 0.0))
	enemy.health = 100.0
	var bleed := BleedEffectDefinition.new()
	bleed.on_applied_fx = null
	bleed.duration = 1.5
	bleed.tick_interval = 1.0
	bleed.hit_damage_percent = 150.0
	var first_cut := _status_ability(bleed, 1.0)
	var second_cut := _status_ability(bleed, 2.0)
	var rng := RandomNumberGenerator.new()
	enemy.take_damage(8.0, "physical", player)
	HitEffects.apply_ability_on_hit(first_cut, enemy, 8.0, 8.0, player, {}, rng, 8.0)
	enemy._update_statuses(0.25)
	enemy.take_damage(16.0, "physical", player)
	HitEffects.apply_ability_on_hit(second_cut, enemy, 16.0, 16.0, player, {}, rng, 16.0)
	enemy._update_statuses(0.75)
	first_tick_life = enemy.health
	enemy._update_statuses(0.75)
	actions = [
		{"side": 0, "kind": "ability", "ability": first_cut},
		{"side": 0, "kind": "ability", "ability": second_cut, "start": 0.25},
	]
	result = model.simulate({"life": 100.0, "base_damage": 8.0}, {"life": 100.0}, actions)
	ticks = result.events.filter(func(event: Dictionary) -> bool: return event.kind == "Tick")
	_check(ticks.size() == 2 and is_equal_approx(ticks[0].time, 1.0)
		and ticks[0].life == first_tick_life and result.enemy_life == enemy.health and result.enemy_life == 50.0,
		"The simulator matches the live enemy's Bleed refresh clock and Life loss")
	game.free()


func _status_ability(effect: EffectDefinition, damage: float) -> AbilityDefinition:
	var ability := AbilityDefinition.new()
	ability.display_name = effect.display_name + " Hit"
	ability.damage_type = effect.damage_type
	ability.damage_multiplier = damage
	ability.delivery = AbilityDelivery.new()
	ability.delivery.kind = AbilityDelivery.Kind.MELEE_SWEEP
	ability.on_hit_effects = [effect]
	return ability


func _check_panel() -> void:
	var panel := SimulatorPanel.instantiate() as VBoxContainer
	var draft := LifeDrain.duplicate() as AbilityDefinition
	var damage_draft := LifeDrain.effect_applications[0].duplicate() as EffectApplication
	damage_draft.caster_damage_multiplier = 3.0
	draft.effect_applications = LifeDrain.effect_applications.duplicate()
	draft.effect_applications[0] = damage_draft
	var delivery_draft := LifeDrain.delivery.duplicate() as AbilityDelivery
	delivery_draft.beam_tick_interval = 0.75
	panel.configure({LifeDrain.resource_path: draft, LifeDrain.delivery.resource_path: delivery_draft})
	root.add_child(panel)
	await process_frame
	var enemy := panel.find_child("EnemySelector", true, false) as OptionButton
	var action := panel.find_child("EnemyAction", true, false) as OptionButton
	if _check(enemy != null and action != null and enemy.get_item_text(0).contains("Magus")
			and action.item_count > 3 and panel._fighters[1].life.value > 1.0,
			"The panel opens the active Magus scene and fills typed ability choices and authored Life"):
		(panel.get_node("%Run") as Button).pressed.emit()
		var timeline := panel.get_node("%Timeline") as Tree
		var summary := panel.get_node("%Summary") as Label
		_check(timeline.get_root() != null and timeline.get_root().get_child_count() >= 1
			and summary.text.contains("Life") and summary.text.contains("Ward")
			and panel.get_node("%Pages").current_tab == 1,
			"The real Simulate Exchange button presents a timeline and ending totals")
		for index in action.item_count:
			if action.get_item_text(index) == "Life Drain":
				action.select(index)
				action.item_selected.emit(index)
				break
		panel._fighters[0].life.value = 100.0
		(panel.get_node("%Run") as Button).pressed.emit()
		var expected := draft.damage_amount(float(panel._fighters[1].base_damage.value)) * delivery_draft.beam_tick_interval
		var saw_draft_damage := false
		for row in timeline.get_root().get_children():
			var event: Dictionary = row.get_metadata(0)
			if event.label == "Life Drain" and is_equal_approx(event.raw, expected):
				saw_draft_damage = true
		_check(saw_draft_damage and LifeDrain.effect_applications[0].caster_damage_multiplier != damage_draft.caster_damage_multiplier
			and LifeDrain.delivery.beam_tick_interval != delivery_draft.beam_tick_interval,
			"The normal panel combines the unsaved ability and linked delivery snapshots without changing either source")
		(panel.get_node("%AddActions") as Button).pressed.emit()
		if _check(panel._extra_actions.size() == 1, "The panel adds a pair of separately timed action editors"):
			var extra: Dictionary = panel._extra_actions[0].editors[0]
			extra.selection.select(1)
			extra.selection.item_selected.emit(1)
			extra.amount.value = 7.0
			extra.start.value = 2.25
			(panel.get_node("%Run") as Button).pressed.emit()
			var extra_hit_found := false
			for row in timeline.get_root().get_children():
				var event: Dictionary = row.get_metadata(0)
				if event.label == "Direct damage" and event.time == 2.25 and event.raw == 7.0:
					extra_hit_found = true
			_check(extra_hit_found, "An added player action resolves independently at its authored time")
			panel._remove_actions(panel._extra_actions[0].group)
			(panel.get_node("%Run") as Button).pressed.emit()
			var event_times := timeline.get_root().get_children().map(func(row: TreeItem) -> float: return row.get_metadata(0).time)
			_check(not event_times.has(2.25), "Removing an additional action removes its simulated event")
	panel.free()


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", label)
	return condition
