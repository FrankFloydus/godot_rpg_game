extends SceneTree
## Spawns the vault creatures from F1 and observes their live ability casts.

const Game := preload("res://scenes/game/main.tscn")
const Catalog := preload("res://script/catalogs/enemy_catalog.gd")
const Bestiary := preload("res://script/catalogs/bestiary.gd")
const Enemy := preload("res://shared/combat/enemies/enemy.gd")
const EnemyProjectile := preload("res://shared/combat/effects/enemy_projectile.gd")
const FLOOR_WARNING_SCENE := "res://shared/combat/effects/enemy_telegraph.tscn"
const MARKED_CRITICAL_MOVES := ["lantern_polyp_eclipse", "cinder_urchin_cinder_crown"]

const CREATURES := {
	29: ["Saltjaw Croaker", ["saltjaw_split_spit", "saltjaw_belly_drop"]],
	30: ["Shroudback", ["shroudback_snap", "shroudback_pall_break"]],
	31: ["Rattlewing", ["rattlewing_rib_dive", "rattlewing_bellows_shove"]],
	32: ["Saltblind Lamprey", ["salt_funnel", "sucker_rake"]],
	33: ["Marrow Stilt", ["marrow_stilt_procession", "marrow_stilt_skewer"]],
	34: ["Tallow Gastropod", ["tallow_wake", "tallow_reflux"]],
	36: ["Suture Spindle", ["spindle_tendon_line", "spindle_cross_stitch"]],
	37: ["Lantern Polyp", ["lantern_polyp_eclipse", "lantern_polyp_siphon"]],
	40: ["Reliquary Tick", ["reliquary_tick_shell_rattle", "reliquary_tick_marrowsnare"]],
	41: ["Kilnback", ["cinder_urchin_cinder_crown", "cinder_urchin_clinker_clamp"]],
	42: ["Ossuary Shrike", ["marrow_kite_crooked_recall", "marrow_kite_husk_scissor"]],
	43: ["Pallid Bell", ["pallid_aftertone", "pallid_frill_draw"]],
	44: ["Slag Millipede", ["slag_furnace_coil", "slag_shearing_fold"]],
}
# Arena samples reposition late in windup, after ordinary melee aim has already committed.
const CONTACT_CASES := {
	"spindle_tendon_line": [{"distance": 5.0, "settle_ticks": 50, "hit": true, "projectile": &"SilkNeedle"},
		{"distance": 5.0, "settle_ticks": 50, "move_after_end": Vector3(1.45, 0, -5.0), "hit": false}],
	"spindle_cross_stitch": [{"distance": 1.4, "hit": true}],
	"lantern_polyp_eclipse": [{"distance": 3.3, "hit": true},
		{"distance": 3.3, "move_to": Vector3(0.82, 0, -3.60), "hit": false}],
	"lantern_polyp_siphon": [{"distance": 3.85, "settle_ticks": 61, "hit": true, "projectile": &"SilkNeedle"},
		{"distance": 3.85, "settle_ticks": 61, "move_to": Vector3(1.7, 0, -3.85),
			"windup_move_fraction": 0.9, "hit": false}],
	"reliquary_tick_shell_rattle": [{"distance": 3.35, "settle_ticks": 45, "hit": true, "projectile": &"ShellShard"},
		{"distance": 3.35, "settle_ticks": 45, "move_after_end": Vector3(1.5, 0, -3.35), "hit": false}],
	"reliquary_tick_marrowsnare": [{"distance": 1.55, "settle_ticks": 74, "hit": true, "follow_up_hit": true},
		{"distance": 1.55, "settle_ticks": 74, "move_after_end": Vector3(3.8, 0, -0.55),
			"hit": true, "follow_up_hit": false}],
	"cinder_urchin_cinder_crown": [{"hit": true}, {"move_to": Vector3(1.60, 0, -1.60), "hit": false}],
	"cinder_urchin_clinker_clamp": [{"hit": true}],
	"marrow_kite_crooked_recall": [{"distance": 1.34, "hit": true},
		{"distance": 1.34, "move_to": Vector3(1.70, 0, -0.75), "hit": false}],
	"marrow_kite_husk_scissor": [{"distance": 4.0, "settle_ticks": 45, "hit": true, "projectile": &"SilkNeedle"},
		{"distance": 4.0, "settle_ticks": 45, "move_after_end": Vector3(1.45, 0, -4.0), "hit": false}],
	"pallid_aftertone": [{"distance": 3.6, "settle_ticks": 60, "hit": true, "projectile": &"ShellShard"},
		{"distance": 3.6, "settle_ticks": 60, "move_after_end": Vector3(1.3, 0, -3.6), "hit": false}],
	"pallid_frill_draw": [{"distance": 1.55, "hit": true}],
	"slag_furnace_coil": [{"distance": 2.05, "hit": true},
		{"distance": 2.05, "move_to": Vector3(2.55, 0, -2.05), "hit": false}],
	"slag_shearing_fold": [{"distance": 2.04, "hit": true},
		{"distance": 2.04, "move_to": Vector3(1.4, 0, -1.9), "hit": false}],
}
const CENTER := Vector3(0.0, 0.08, 0.0)
const FIRST_NEW_CREATURE := 36
const SAMPLE_LEVEL := 6
const CAST_TIMEOUT_TICKS := 480
const ROSTER_SEED := 9742

var _game: Node3D
var _checks := 0
var _failures := 0
var _capture_directory := ""
var _selected_ids: Array[int] = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_directory = argument.trim_prefix("--capture-dir=")
		elif argument.begins_with("--creature-id="):
			_selected_ids.append(argument.trim_prefix("--creature-id=").to_int())
	if not _capture_directory.is_empty() and DisplayServer.get_name() != "headless":
		physics_frame.connect(_dismiss_focus_pause)
	_run.call_deferred()


func _dismiss_focus_pause() -> void:
	if is_instance_valid(_game) and _game.hud._active_menu == _game.hud._pause:
		# A desktop focus change opens Pause during an unattended rendered run.
		_game.hud.close_menu()


func _run() -> void:
	_game = Game.instantiate()
	_game.save_enabled = false
	root.add_child(_game)
	_game._create_character(0, "Vault Creature Fixture")
	_game._enter_training_ground()
	await _ticks(5)
	if _check(is_instance_valid(_game.training_ground), "Entered the live Training Ground"):
		_check_catalog_gaps()
		_game._training_rng.seed = ROSTER_SEED
		_game.training_roster._enemy_level.value = SAMPLE_LEVEL
		_game.player.stats.dodge_chance = 0.0
		_game.player.stats.life_regen = 0.0
		var ids: Array = CREATURES.keys() if _selected_ids.is_empty() else _selected_ids
		for id: int in ids:
			if _check(CREATURES.has(id), "Fixture covers creature ID %d" % id):
				await _exercise_creature(id)
	_game.free()
	await _ticks(2)
	print("new_creature_roster: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_catalog_gaps() -> void:
	var retained := Catalog.ARCHETYPES.keys()
	var retired: Array[int] = []
	for id in range(int(retained.back()) + 1):
		if Catalog.ARCHETYPES.has(id):
			continue
		retired.append(id)
		var actor := Catalog.instantiate(id)
		_check(actor == null and Bestiary.entry(id).is_empty(),
			"Retired ID %d has no registered scene or Bestiary entry" % id)
		if actor != null:
			actor.free()
	var restored: Dictionary = _game._read_bestiary({"bestiary": retained + retired})
	_check(restored.keys() == retained, "Saved Bestiary discoveries retain active IDs across removed slots")


func _exercise_creature(id: int) -> void:
	var expected: Array = CREATURES[id]
	if not _check(Catalog.ARCHETYPES.has(id), "%s has persistent ID %d" % [expected[0], id]):
		return
	var spec := Bestiary.entry(id)
	var bestiary_ids: Array[String] = []
	for details: Dictionary in spec.get("abilities", []):
		if not String(details.get("tooltip", "")).is_empty():
			bestiary_ids.append(String(details["id"]))
	_check(spec.get("name") == expected[0] and not String(spec.get("lore", "")).is_empty()
		and bestiary_ids.size() == expected[1].size()
		and expected[1].all(func(key: String) -> bool: return key in bestiary_ids),
		"%s has its documented Bestiary moves" % expected[0])
	var portrait := Bestiary.portrait_texture(id)
	_check(portrait != null and portrait.resource_path.ends_with("/%d.png" % id), "%s has its own portrait" % expected[0])

	for key: String in expected[1]:
		var actor := await _spawn(id, key)
		if actor == null:
			continue
		var ability: AbilityDefinition = actor._abilities_by_id.get(key)
		if not _check(ability != null, "%s equips %s" % [actor.display_name, key]):
			await _tap(KEY_F1)
			continue
		if key == expected[1][0]:
			_check_rig(actor, expected[1])
		var samples: Array = CONTACT_CASES.get(key, [{}])
		await _observe_cast(actor, ability, samples[0], true)
		for sample: Dictionary in samples.slice(1):
			actor = await _spawn(id, key)
			if actor != null:
				await _observe_cast(actor, ability, sample)
	if id >= FIRST_NEW_CREATURE:
		await _interrupt_cast(id, expected[1][0])
	if id == 41:
		await _interrupt_cast(id, "cinder_urchin_clinker_clamp", true)


func _spawn(id: int, key: String) -> Enemy:
	_game._reset_training_combat()
	if id >= FIRST_NEW_CREATURE:
		# Force world-space tells and contacts to work below a rotated encounter parent.
		_game._training_actors.rotation.y = deg_to_rad(47.0)
	_game.player.restore_full()
	_game.player.place_at(CENTER + Vector3.FORWARD * 4.0, PI)
	await _ticks(4)
	await _tap(KEY_F1)
	var card := _game.training_roster.find_child("Enemy%d" % id, true, false) as Button
	if not _check(_game.training_roster.is_open() and card != null, "F1 offers %s" % CREATURES[id][0]):
		if _game.training_roster.is_open():
			await _tap(KEY_F1)
		return null
	var portrait := card.get_node("PortraitWell/Portrait") as TextureRect
	var caption := card.get_node("Caption") as Label
	_check(portrait.texture != null and caption.text == CREATURES[id][0], "%s has its own roster card" % caption.text)
	card.grab_focus()
	await _tap(KEY_ENTER)
	for child in _game._training_actors.get_children():
		var actor := child as Enemy
		if actor == null or actor.archetype_id != id:
			continue
		actor.global_position = CENTER
		actor.reset_physics_interpolation()
		_check(actor.enemy_level == SAMPLE_LEVEL, "F1 spawns %s for %s" % [actor.display_name, key])
		return actor
	_check(false, "F1 spawns %s" % CREATURES[id][0])
	await _tap(KEY_F1)
	return null


func _check_rig(actor: Enemy, keys: Array) -> void:
	var model := actor.get_node("Model")
	var animator := model.get_node_or_null("Rig/AnimationPlayer") as AnimationPlayer
	var skeleton := model.find_children("*", "Skeleton3D", true, false)
	var skinned_surfaces := 0
	var textured_matte_surfaces := 0
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.skin == null or mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			skinned_surfaces += 1
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if material == null or material.albedo_texture == null or uv.is_empty() \
					or not is_equal_approx(material.roughness, 1.0) or not is_zero_approx(material.metallic_specular):
				continue
			var low := uv[0]
			var high := uv[0]
			for point in uv:
				low = low.min(point)
				high = high.max(point)
			if high.x - low.x > 0.003 and high.y - low.y > 0.003:
				textured_matte_surfaces += 1
	_check(skeleton.size() == 1 and skeleton[0].get_bone_count() > 5
		and skinned_surfaces > 0 and textured_matte_surfaces == skinned_surfaces and not model._motion.is_empty(),
		"%s has bound skeletal motion and %d/%d UV-mapped matte surfaces"
		% [actor.display_name, textured_matte_surfaces, skinned_surfaces])
	var names := PackedStringArray(["Idle", "Walk", "Windup", "Strike"])
	for key: String in keys:
		names.append("Windup_" + key)
		names.append("Strike_" + key)
	_check(animator != null and Array(names).all(func(clip: String) -> bool:
		return animator.has_animation(clip) and animator.get_animation(clip).get_track_count() > 0)
		and keys.all(func(key: String) -> bool: return model._attack_clips.has(StringName(key))),
		"%s exposes base motion and dedicated clips for every ability" % actor.display_name)


func _observe_cast(actor: Enemy, ability: AbilityDefinition, sample: Dictionary, primary_sample := false) -> void:
	var key := String(ability.id)
	# Exercise each move independently through native attack admission and the normal attack driver.
	var events: Array[StringName] = []
	var windup_captured := false
	var capture := primary_sample and not _capture_directory.is_empty() and DisplayServer.get_name() != "headless"
	var move_on_windup := sample.has("move_to")
	var windup_move_fraction := float(sample.get("windup_move_fraction", 0.78))
	var check_warning := primary_sample and actor.archetype_id >= FIRST_NEW_CREATURE
	var projectile_mesh: StringName = sample.get("projectile", &"")
	var check_projectile := not projectile_mesh.is_empty()
	var saw_warning := false
	var saw_projectile := false
	var vitality_before: float = _game.player.life + _game.player.ward
	_prepare_cast(actor, ability, events, float(sample.get("distance", 0.0)))
	await _tap(KEY_F1)
	for frame in CAST_TIMEOUT_TICKS:
		await physics_frame
		if frame % 3 == 0:
			await process_frame
		if check_warning and not saw_warning:
			saw_warning = _has_floor_warning()
		if check_projectile and not saw_projectile:
			saw_projectile = _has_visible_projectile(projectile_mesh)
		if &"cast_end" in events:
			break
		if move_on_windup and actor._windup_pose >= windup_move_fraction:
			var clear_position: Vector3 = sample["move_to"]
			_game.player.place_at(CENTER + clear_position, PI)
			move_on_windup = false
		if capture and not windup_captured and actor._windup_pose >= 0.42:
			await _capture_frame(key + "_windup", actor)
			windup_captured = true
	_check(&"cast_start" in events and &"cast_end" in events and &"cast_cancel" not in events,
		"%s commits and resolves its live cast (events %s)" % [key, str(events)])
	_check(ability.cooldown <= 0.0 or actor._ability_runtime.remaining(ability) > 0.0,
		"%s starts its authored cooldown" % key)
	if capture:
		await _capture_frame(key + "_contact", actor)
	if sample.has("hit"):
		var vitality_at_commit: float = _game.player.life + _game.player.ward
		if sample.has("move_after_end"):
			var new_position: Vector3 = sample["move_after_end"]
			_game.player.place_at(CENTER + new_position, PI)
		for frame in int(sample.get("settle_ticks", 1)):
			await _ticks(1)
			if check_warning and not saw_warning:
				saw_warning = _has_floor_warning()
			if check_projectile and not saw_projectile:
				saw_projectile = _has_visible_projectile(projectile_mesh)
		var vitality_after: float = _game.player.life + _game.player.ward
		var result := "damages the exposed sample" if sample["hit"] else "leaves the safe sample unharmed"
		_check((vitality_after < vitality_before) == sample["hit"], "%s %s" % [key, result])
		if sample.has("follow_up_hit"):
			var connected := "stays attached" if sample["follow_up_hit"] else "breaks when you outdistance the tether"
			_check((vitality_after < vitality_at_commit) == sample["follow_up_hit"], "%s %s" % [key, connected])
	if check_warning:
		var expects_warning := key in MARKED_CRITICAL_MOVES
		var presentation := "shows its critical floor warning" if expects_warning else "casts with no floor warning"
		_check(saw_warning == expects_warning, "%s %s" % [key, presentation])
	if check_projectile:
		_check(saw_projectile, "%s launches a visible %s projectile" % [key, projectile_mesh])


func _has_floor_warning() -> bool:
	for child: MeshInstance3D in _game._training_actors.find_children("*", "MeshInstance3D", true, false):
		if child.scene_file_path == FLOOR_WARNING_SCENE and child.is_visible_in_tree():
			return true
	return false


func _has_visible_projectile(mesh_name: StringName) -> bool:
	for child: Node in _game._training_actors.find_children("*", "Node3D", true, false):
		if not child is EnemyProjectile or not child.in_flight():
			continue
		for mesh: MeshInstance3D in child.find_children("*", "MeshInstance3D", true, false):
			if mesh.name == mesh_name and mesh.mesh != null and mesh.is_visible_in_tree():
				return true
	return false


func _prepare_cast(actor: Enemy, ability: AbilityDefinition, events: Array[StringName], distance := 0.0) -> void:
	if distance <= 0.0:
		var profile := ability.runtime_profile()
		distance = float(profile.get("start", 2.0)) * 0.80
	var pitch := atan2(actor._body_height * 0.5 - 1.56, distance)
	_game.player.place_at(CENTER + Vector3.FORWARD * distance, PI, pitch)
	actor._patterns.assign([String(ability.id)])
	actor._choose_profile()
	actor.combat_event.connect(func(event: Dictionary) -> void:
		if event.get("ability_id") == ability.id:
			events.append(event["kind"]))
	actor.engage_player()


func _interrupt_cast(id: int, key: String, strike_exposed_clinker := false) -> void:
	var actor := await _spawn(id, key)
	if actor == null:
		return
	var ability: AbilityDefinition = actor._abilities_by_id.get(key)
	if ability == null:
		await _tap(KEY_F1)
		return
	var events: Array[StringName] = []
	_prepare_cast(actor, ability, events)
	await _tap(KEY_F1)
	for frame in CAST_TIMEOUT_TICKS:
		if &"cast_start" in events:
			break
		await physics_frame
	if not _check(&"cast_start" in events and &"cast_end" not in events, "%s winds up before interruption" % key):
		return
	if strike_exposed_clinker:
		actor.take_damage(4.0, "physical", _game.player)
		await _ticks(4)
		_check(&"cast_cancel" in events and &"cast_end" not in events,
			"Clinker Clamp breaks when a frontal hit damages the exposed shell")
		return
	var previous_actors: Node3D = _game._training_actors
	_game._reset_training_combat()
	await _ticks(3)
	_check(&"cast_cancel" in events and &"cast_end" not in events and not is_instance_valid(previous_actors),
		"%s cancels when the practice encounter resets" % key)


func _capture_frame(name: String, actor: Enemy) -> void:
	var previous_camera := root.get_camera_3d()
	var weapon_view := _game.player.get_node("Neck/Camera3D/WeaponView") as Node3D
	var weapon_was_visible := weapon_view.visible
	weapon_view.hide()
	var camera := Camera3D.new()
	camera.fov = 52.0
	_game.training_ground.add_child(camera)
	var focus := actor.global_position
	var target: Vector3 = _game.player.global_position
	var horizontal := Vector3(target.x - focus.x, 0.0, target.z - focus.z)
	var zoom_out := clampf(horizontal.length() - 2.0, 0.0, 2.2)
	camera.global_position = focus + Vector3(2.4, 2.5 + zoom_out * 0.45, -4.6 - zoom_out * 0.65)
	var framing_height := maxf(0.40, actor._body_height * 0.47)
	camera.look_at(focus + horizontal * 0.42 + Vector3.UP * framing_height)
	camera.make_current()
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	if is_instance_valid(previous_camera):
		previous_camera.make_current()
	weapon_view.visible = weapon_was_visible
	camera.queue_free()
	_check(screenshot.save_png(_capture_directory.path_join(name + ".png")) == OK, "Captured " + name)


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(3)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await _ticks(3)


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
	print("%s %s" % ["PASS " if condition else "FAIL ", description])
	return condition
