extends SceneTree
## Exercises the Sentinel through the Training Ground roster and native encounter.

const Game := preload("res://scenes/game/main.tscn")
const Sentinel := preload("res://scenes/enemies/ossuary_archer/ossuary_archer_ai.gd")
const SentinelScene := preload("res://scenes/enemies/ossuary_archer/ossuary_archer.tscn")
const AttackTiming := preload("res://script/combat/attack_animation.gd")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const ARCHETYPE := 1
const GUARD := &"ossuary_shield_guard"
const DESCENDING := &"ossuary_descending_cut"
const BACKHAND := &"ossuary_backhand_cut"
const TRAINING_CENTER := Vector3(0.0, 0.08, 0.0)

var _game: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	root.add_child(_game)
	_game.title_screen.training_requested.emit()
	await _ticks(5)
	_game.player.stats.merge({"max_health": 1000.0, "dodge_chance": 0.0, "life_regen": 0.0, "armor": 0.0}, true)
	var sentinel := await _spawn()
	if sentinel != null:
		_check_clips(sentinel)
		await _check_guard_and_combo(sentinel)
	await _check_retreat()
	await _check_interrupt()
	_game.free()
	await _check_wall_ragdoll()
	await _ticks(2)
	print("Ossuary Sentinel: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _spawn() -> Sentinel:
	_game._reset_training_combat()
	_game._training_actors.rotation.y = 0.74
	_game.player.place_at(TRAINING_CENTER + Vector3.FORWARD * 1.55, PI)
	_game.player.restore_full()
	_game._combat_events.clear()
	await _ticks(4)
	await _tap(KEY_F1)
	var card := _game.training_roster.find_child("Enemy%d" % ARCHETYPE, true, false) as Button
	if not _check(_game.training_roster.is_open() and card != null, "F1 exposes enemy ID 1"):
		return null
	card.grab_focus()
	await _tap(KEY_ENTER)
	for child: Node in _game._training_actors.get_children():
		var sentinel := child as Sentinel
		if sentinel == null:
			continue
		sentinel.global_position = TRAINING_CENTER
		sentinel.global_rotation.y = 0.0
		sentinel.reset_physics_interpolation()
		sentinel.engage_player()
		_check(sentinel.archetype_id == ARCHETYPE and sentinel.archetype_name == "Ossuary Sentinel"
			and not sentinel._ranged, "The roster spawns the level-one melee Sentinel on its persistent ID")
		await _tap(KEY_F1)
		return sentinel
	_check(false, "The roster creates a Sentinel")
	return null


func _check_clips(sentinel: Sentinel) -> void:
	var model := sentinel._model
	var animator := model.get_node("Rig/AnimationPlayer") as AnimationPlayer
	_check(animator.has_animation(&"Idle") and animator.has_animation(&"Walk")
		and not model._motion.is_empty(), "The live model has bound idle and walk bone tracks")
	for ability: StringName in [DESCENDING, BACKHAND]:
		var animation := animator.get_animation(StringName("Strike_" + String(ability)))
		_check(model._attack_clips.has(ability) and AttackTiming.read(animation) != null
			and animation.has_marker(&"Impact"), "%s has its own marked native attack pair" % ability)
	var block := animator.get_animation(&"Windup_ossuary_shield_guard")
	_check(model._attack_clips.has(GUARD) and block.has_marker(&"Block On") and block.has_marker(&"Block Off")
		and is_equal_approx(block.get_marker_time(&"Block Off") - block.get_marker_time(&"Block On"), 2.0),
		"Native Block markers define the two-second active shield window")


func _check_guard_and_combo(sentinel: Sentinel) -> void:
	if not _check(await _wait_event(&"cast_start", GUARD, 180), "Close engagement begins with a visible shield raise"):
		return
	var source := Node3D.new()
	sentinel.get_parent().add_child(source)
	sentinel.max_health = 100.0
	sentinel.health = 100.0
	_place_source(source, sentinel, true)
	_check(not sentinel.is_shield_blocking() and sentinel.take_damage(2.0, "physical", source) == 2.0,
		"A frontal hit reaches the Sentinel before the shield comes up")
	if not _check(await _wait_block(sentinel, true, 60), "The raised shield starts guarding"):
		return
	_place_source(source, sentinel, true)
	var life := sentinel.health
	var blocked := sentinel.take_hit({"physical": 2.0}, source)
	var mixed := sentinel.take_hit({"physical": 2.0, "fire": 2.0}, source)
	_check(blocked.dealt == 0.0 and mixed.physical == 0.0 and mixed.dealt == 2.0 and sentinel.health == life - 2.0,
		"Front guard blocks the Physical component and leaves elemental damage intact")
	_place_source(source, sentinel, false)
	_check(sentinel.take_damage(2.0, "physical", source) == 2.0,
		"A rear hit bypasses guard under a rotated parent")
	var blocked_frames := 0
	while sentinel.is_shield_blocking() and blocked_frames < 151:
		blocked_frames += 1
		await _ticks(1)
	_check(absi(blocked_frames - 2 * Engine.physics_ticks_per_second) <= 1,
		"The active block lasts two seconds (%d physics ticks)" % blocked_frames)
	_place_source(source, sentinel, true)
	_check(sentinel.take_damage(2.0, "physical", source) == 2.0,
		"The frontal opening returns at Block Off")
	source.queue_free()
	var opener_landed := await _wait_event(&"damage", DESCENDING, 155)
	var followup_landed := await _wait_event(&"damage", BACKHAND, 165)
	_check(opener_landed and followup_landed and _event_count(&"damage", DESCENDING) == 1
		and _event_count(&"damage", BACKHAND) == 1, "A close target takes one distinct contact from each combo cut")


func _check_retreat() -> void:
	var sentinel := await _spawn()
	if sentinel == null:
		return
	if not _check(await _wait_event(&"cast_end", DESCENDING, 380), "The opener resolves before the retreat check"):
		return
	_game.player.place_at(TRAINING_CENTER + Vector3.FORWARD * 5.2, PI)
	await _ticks(70)
	_check(_event_count(&"cast_start", BACKHAND) == 0 and _event_count(&"damage", BACKHAND) == 0,
		"Stepping back between cuts cancels the follow-up opportunity")


func _check_interrupt() -> void:
	var sentinel := await _spawn()
	if sentinel == null:
		return
	if not _check(await _wait_event(&"cast_start", BACKHAND, 490), "The Sentinel admits the return windup"):
		return
	var applied := sentinel.receive_stun_impact(500.0, _game.player)
	var cancelled := await _wait_event(&"cast_cancel", BACKHAND, 20)
	_check(applied and cancelled and _event_count(&"damage", BACKHAND) == 0 and not sentinel._attack_claim,
		"Stun during the second windup cancels the cast and releases its melee slot")


func _check_wall_ragdoll() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	_add_world_box(arena, Vector3(0.0, -0.15, 0.0), Vector3(40.0, 0.30, 40.0))
	_add_world_box(arena, Vector3(6.72, 1.50, 0.0), Vector3(0.40, 3.0, 7.0))
	var source := Node3D.new()
	source.position.x = 4.0
	arena.add_child(source)
	var sentinel := SentinelScene.instantiate() as Sentinel
	sentinel.position.x = 6.0
	arena.add_child(sentinel)
	sentinel.set_physics_process(false)
	await _ticks(3)
	sentinel._model.select_attack_animation(BACKHAND)
	sentinel._model.animate(0.0, 0.0, 0.0, 0.15)
	sentinel.velocity = Vector3.BACK * 1.36
	var strike := WeaponRoles.contact("mace_2h", "charnel_mallet", true, {})
	sentinel.take_damage(sentinel.health * 2.25 + 1.0, "physical", source,
		Vector3(5.88, 1.15, 0.05), Vector3(1.0, 0.10, 0.0), strike)
	await _ticks(180)
	var body := sentinel.find_child("DeathRagdoll", true, false) as PhysicalBoneSimulator3D
	if _check(body != null and body.is_simulating_physics(), "The Backhand pose hands off to a live corpse beside a wall"):
		var settled := true
		var equipment_count := 0
		var torso := body.get_node("Body_pelvis") as PhysicalBone3D
		for joint: PhysicalBone3D in body.get_children():
			settled = settled and joint.global_position.is_finite() and joint.global_position.y > -0.18 \
				and joint.linear_velocity.length() < 0.7 and joint.angular_velocity.length() < 2.5
			if joint.has_node("EquipmentShape"):
				equipment_count += 1
		_check(settled and torso.global_position.x < 6.52 and torso.global_position.y < 0.55,
			"The struck Sentinel settles on the playable side of the wall")
		_check(equipment_count == 2 and not body.has_node("Body_hand_R") and not body.has_node("Body_foot_R"),
			"Sword and shield retain terrain contacts while hands and feet follow their supporting joints")
	arena.queue_free()


func _add_world_box(arena: Node3D, at: Vector3, size: Vector3) -> void:
	var block := StaticBody3D.new()
	block.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	block.add_child(collider)
	arena.add_child(block)


func _place_source(source: Node3D, sentinel: Sentinel, in_front: bool) -> void:
	source.global_position = sentinel.global_position + sentinel.global_basis.z * (-1.6 if in_front else 1.6)


func _wait_block(sentinel: Sentinel, active: bool, limit: int) -> bool:
	for frame in limit:
		if sentinel.is_shield_blocking() == active:
			return true
		await _ticks(1)
	return false


func _event_count(kind: StringName, ability: StringName) -> int:
	var found := 0
	for event: Dictionary in _game._combat_events:
		if event.get("kind") == kind and event.get("ability_id") == ability:
			found += 1
	return found


func _wait_event(kind: StringName, ability: StringName, limit: int) -> bool:
	for frame in limit:
		if _event_count(kind, ability) > 0:
			return true
		await _ticks(1)
	return false


func _tap(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _ticks(3)


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS " + description)
	else:
		_failures += 1
		printerr("FAIL " + description)
	return condition
