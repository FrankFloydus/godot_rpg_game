extends SceneTree
## Exercises Magus footwork and real staff-to-player trajectories in Training Ground.

const Game := preload("res://scenes/game/main.tscn")
const Catalog := preload("res://script/catalogs/enemy_catalog.gd")
const Enemy := preload("res://shared/combat/enemies/enemy.gd")
const Magus := preload("res://scenes/enemies/boneworn/magus/boneworn_magus_enemy.gd")
const Projectile := preload("res://shared/combat/effects/enemy_projectile.gd")
const Trajectory := preload("res://shared/combat/effects/projectile_trajectory.gd")
const BONEWORN_MAGUS_ID := 57
const TRAINING_SEED := 6
const TACTIC_SEEDS := [6, 27, 119]
const STRAIGHT_BOLT := &"boneworn_magus_bolt"
const ARC_BOLT := &"boneworn_magus_bolt_arc"
const BOLT_VISUAL := "res://scenes/enemies/boneworn/magus/necrotic_bolt_visual.tscn"

var _game: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	_game.save_directory = "user://test_runs/magus_ranged_%d" % OS.get_process_id()
	_game.preferences_path = _game.save_directory.path_join("settings.cfg")
	root.add_child(_game)
	_game._training_rng.seed = TRAINING_SEED
	_game.title_screen.training_requested.emit()
	await _ticks(12)
	for actor in _game._training_actors.get_children():
		if actor is Enemy:
			actor.queue_free()
	await _ticks(2)
	await _check_pacing()
	await _check_close_shot()
	await _check_continuous_approach()
	await _check_covered_muzzle()
	await _check_ballistic_bolt()
	_game.free()
	print("Magus ranged combat: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _spawn_magus(position: Vector3, player_position: Vector3, allowed_abilities: Array[StringName] = [],
		knockback := true) -> Enemy:
	_game.player.place_at(player_position)
	_game.player.restore_full()
	_game.player.stats.dodge_chance = 0.0
	var magus := Catalog.instantiate(BONEWORN_MAGUS_ID) as Enemy
	if not allowed_abilities.is_empty() or not knockback:
		var loadout: Array[AbilityDefinition] = []
		for ability: AbilityDefinition in magus.ability_loadout:
			if not allowed_abilities.is_empty() and not allowed_abilities.has(ability.id):
				continue
			if not knockback:
				ability = ability.duplicate() as AbilityDefinition
				ability.knockback_speed = 0.0
			loadout.append(ability)
		magus.ability_loadout = loadout
	var affixes: Array[String] = []
	_game._prepare_training_enemy(magus, 1, "normal", affixes, position, -1)
	return magus


func _check_pacing() -> void:
	var modes := {}
	var actual_delays: Array[float] = []
	var sampled_positions: Array[float] = []
	var lateral_travel := 0.0
	var retreat_travel := 0.0
	var holding_distance := INF
	for seed: int in TACTIC_SEEDS:
		var windows := await _observe_cast_windows(seed)
		_check(windows.size() == 2 and windows[0].mode != windows[1].mode,
			"Seed %d changes footwork between consecutive casts (%d windows observed)" % [seed, windows.size()])
		for window: Dictionary in windows:
			modes[window.mode] = true
			actual_delays.append(window.delay)
			if window.maximum > window.minimum:
				sampled_positions.append(inverse_lerp(window.minimum, window.maximum, window.sampled_delay))
			_check(window.sampled_delay >= window.minimum - 0.03 and window.sampled_delay <= window.maximum + 0.03
				and window.delay >= window.sampled_delay - 0.03 and window.delay <= window.maximum + 1.35,
				"Seed %d waits %.2f s after its bolt, respecting the %.2f s footwork plan" % [seed, window.delay, window.sampled_delay])
			match window.mode:
				Magus.Footwork.HOLD: holding_distance = minf(holding_distance, window.displacement)
				Magus.Footwork.STRAFE: lateral_travel = maxf(lateral_travel, window.lateral)
				Magus.Footwork.REPOSITION: retreat_travel = maxf(retreat_travel, window.retreat)
	_check(modes.size() == Magus.Footwork.size() and holding_distance < 0.2 and lateral_travel > 0.40 and retreat_travel > 0.40,
		"Seeded open-space bouts exhibit a planted hold, lateral strafe, and retreat (%.2f/%.2f/%.2f m)"
		% [holding_distance, lateral_travel, retreat_travel])
	_check(not actual_delays.is_empty() and float(actual_delays.max()) - float(actual_delays.min()) > 0.35,
		"The observed post-bolt delay varies across the fixed seeds")
	_check(sampled_positions.is_empty() or float(sampled_positions.max()) - float(sampled_positions.min()) > 0.15,
		"The seeded plans sample different points within their footwork timing ranges")
	_game._training_rng.seed = TRAINING_SEED


func _observe_cast_windows(seed: int) -> Array[Dictionary]:
	_game._training_rng.seed = seed
	# Hold the open lane steady while real damage, flight and admission still run.
	var magus := _spawn_magus(Vector3(0, 0.06, 0), Vector3(0, 0.03, 5.2), [STRAIGHT_BOLT, ARC_BOLT], false) as Magus
	var player: CharacterBody3D = _game.player
	var cast_starts: Array[float] = []
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.kind == &"cast_start":
			cast_starts.append(magus._combat_time))
	var windows: Array[Dictionary] = []
	for sample in 2:
		if await _wait_for_shot(magus) == null:
			break
		var starting_casts := cast_starts.size()
		var release_time := magus._combat_time
		var release_point := magus.global_position
		var away := (release_point - player.global_position).slide(Vector3.UP).normalized()
		var sideways := away.cross(Vector3.UP)
		var mode := magus._footwork
		var sampled_delay := magus._footwork_until - release_time
		var range_scale := 0.55 if mode == Magus.Footwork.HOLD else 1.0
		var displacement := 0.0
		var lateral := 0.0
		var retreat := 0.0
		for frame in ceili(4.5 * Engine.physics_ticks_per_second):
			await _ticks(1)
			var travel := (magus.global_position - release_point).slide(Vector3.UP)
			displacement = maxf(displacement, travel.length())
			lateral = maxf(lateral, absf(travel.dot(sideways)))
			retreat = maxf(retreat, travel.dot(away))
			if cast_starts.size() > starting_casts:
				windows.append({"mode": mode, "delay": cast_starts.back() - release_time, "sampled_delay": sampled_delay,
					"minimum": magus.minimum_reposition_seconds * range_scale,
					"maximum": maxf(magus.minimum_reposition_seconds, magus.maximum_reposition_seconds) * range_scale,
					"displacement": displacement, "lateral": lateral, "retreat": retreat})
				break
	magus.queue_free()
	await _ticks(2)
	return windows


func _check_close_shot() -> void:
	var magus := _spawn_magus(Vector3(0, 0.06, 0), Vector3(0, 0.03, 0.82))
	var original_life: float = _game.player.life
	var shot := await _wait_for_shot(magus)
	if _check(shot != null, "The Magus casts at a close player"):
		var target: Vector3 = _game.player.projectile_aim_point()
		_check(shot._direction.dot(shot._trace_origin.direction_to(target)) > 0.999
			and shot._direction.y < 0.85, "The close bolt flies from the skull toward the live collision shape")
		await _ticks(20)
		_check(_game.player.life < original_life, "The close aim still hits the real player capsule")
	magus.queue_free()
	await _ticks(2)


func _check_continuous_approach() -> void:
	var magus := _spawn_magus(Vector3(0, 0.06, 0), Vector3(0, 0.03, 1.7))
	var player: CharacterBody3D = _game.player
	var previous_life: float = player.life
	var nearest_distance := INF
	var damaging_hits := 0
	var traces: Array[Dictionary] = []
	magus.set_ability_trace(traces.append)
	Input.action_press(&"forward")
	for tick in ceili(6.0 * Engine.physics_ticks_per_second):
		var toward := magus.global_position - player.global_position
		player.rotation.y = atan2(-toward.x, -toward.z)
		await _ticks(1)
		nearest_distance = minf(nearest_distance, toward.slide(Vector3.UP).length())
		if player.life < previous_life - 0.5:
			damaging_hits += 1
			if damaging_hits >= 2:
				break
		previous_life = player.life
	Input.action_release(&"forward")
	var landed_bolts := traces.filter(func(trace: Dictionary) -> bool: return trace.hit).size()
	_check(nearest_distance < 1.2 and landed_bolts >= 2 and damaging_hits >= 2,
		"Holding forward into melee distance still allows successive damaging bolts within six seconds")
	magus.queue_free()
	await _ticks(2)


func _check_covered_muzzle() -> void:
	var magus := _spawn_magus(Vector3(-7.5, 0.06, -2.7), Vector3(-10.75, 0.06, 3.2), [STRAIGHT_BOLT, ARC_BOLT])
	var start := magus.global_position
	var target: Vector3 = _game.player.projectile_aim_point()
	_check(magus._has_sight() and not magus._projected_bolt_line_clear(start, target, String(STRAIGHT_BOLT)),
		"The test pillar leaves body sight clear and blocks the straight bolt's skull path")
	var traces: Array[Dictionary] = []
	magus.set_ability_trace(traces.append)
	var shot := await _wait_for_shot(magus)
	if _check(shot != null, "The Magus finds a shot around the muzzle obstruction"):
		_check(shot._ability.get("id") == ARC_BOLT or magus.global_position.distance_to(start) > 0.20,
			"The Magus uses the ballistic alternative or repositions before firing across the pillar")
		await _wait_for_trace(traces)
		_check(not traces.is_empty() and traces[0].hit,
			"The launched path from the animated skull clears the pillar and hits the player")
	magus.queue_free()
	await _ticks(2)


func _check_ballistic_bolt() -> void:
	# Each actor uses its normal director and authored binding with one trajectory equipped.
	var straight := await _observe_bolt(STRAIGHT_BOLT)
	var arc := await _observe_bolt(ARC_BOLT)
	var reused := await _observe_bolt(STRAIGHT_BOLT)
	_check(not straight.is_empty() and is_zero_approx(float(straight.gravity)),
		"The straight bolt releases and flies with zero gravity")
	if _check(not arc.is_empty() and is_equal_approx(float(arc.gravity), 18.0),
			"The arc bolt releases and flies with its authored gravity"):
		_check(not straight.is_empty() and arc.projectile == straight.projectile
			and arc.visual == BOLT_VISUAL and straight.visual == BOLT_VISUAL,
			"Both trajectories reuse the same pooled flight and GPU visual")
		_check(not straight.is_empty() and is_equal_approx(float(straight.release), 0.7322)
			and is_equal_approx(float(arc.release), 0.7322), "Both bolts release at the same authored clip sample")
		if _check(not straight.is_empty() and straight.result.get("hit", false) and arc.result.get("hit", false),
				"The straight and ballistic bolts both reach the player"):
			var points: PackedVector3Array = arc.result.get("points", PackedVector3Array())
			if _check(points.size() > 5, "The trace retains sampled points after the projectile returns to the pool"):
				var peak := points[0].y
				for point in points:
					peak = maxf(peak, point.y)
				_check(peak > maxf(points[0].y, points[-1].y) + 0.20
					and points[1].y > points[0].y and points[-1].y < points[-2].y,
					"The collision trace rises and descends before impact")
	_check(not reused.is_empty() and not arc.is_empty() and reused.projectile == arc.projectile
			and is_zero_approx(float(reused.gravity)) and reused.initial_points == 0,
			"Reusing the arc projectile for a straight bolt clears gravity and the curved trace")
	_check(Trajectory.launch_velocity(Vector3.ZERO, Vector3(20, 0, 0), 13.5, 18.0).is_zero_approx(),
		"An unreachable target yields no ballistic launch solution")


func _observe_bolt(ability_id: StringName) -> Dictionary:
	var magus := _spawn_magus(Vector3(0, 0.06, 0), Vector3(0, 0.03, 7.0), [ability_id])
	var trace: Array[Dictionary] = []
	magus.set_ability_trace(trace.append)
	var playback := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
	var release: Array[float] = []
	magus.combat_event.connect(func(event: Dictionary) -> void:
		if event.kind == &"cast_end" and event.ability_id == ability_id:
			release.append(playback.current_animation_position))
	var shot := await _wait_for_shot(magus, ability_id)
	var observation := {}
	if shot != null:
		observation = {
			"projectile": shot,
			"gravity": shot._gravity,
			"visual": shot._custom_visual.scene_file_path if shot._custom_visual != null else "",
			"initial_points": shot._trace_points.size(),
			"release": release[0] if not release.is_empty() else -1.0,
		}
		await _wait_for_trace(trace)
		observation["result"] = trace[0] if not trace.is_empty() else {}
	magus.queue_free()
	await _ticks(8)
	return observation


func _wait_for_trace(trace: Array[Dictionary]) -> void:
	for frame in ceili(1.5 * Engine.physics_ticks_per_second):
		if not trace.is_empty():
			return
		await _ticks(1)


func _wait_for_shot(magus: Enemy, ability_id: StringName = &"") -> Projectile:
	for tick in ceili(5.5 * Engine.physics_ticks_per_second):
		await _ticks(1)
		for actor in _game._training_actors.get_children():
			if actor is Projectile and actor.in_flight() and actor._source.get_ref() == magus \
					and (ability_id.is_empty() or actor._ability.get("id") == ability_id):
				return actor
	return null


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	_failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + label)
	return condition
