extends SceneTree
## Exercises the Training Ground through the production main scene and input bindings.

const Game = preload("res://scenes/game/main.tscn")
const Catalog = preload("res://script/catalogs/enemy_catalog.gd")
const CardCatalog := preload("res://script/catalogs/card_catalog.gd")
const Enemy = preload("res://shared/combat/enemies/enemy.gd")
const EnemyProjectile = preload("res://shared/combat/effects/enemy_projectile.gd")
const CombatActor = preload("res://tests/fixtures/combat_actor.gd")
const Gear := preload("res://script/items/bases.gd")
const HeldModels := preload("res://script/items/held_item_models.gd")
const ItemArt := preload("res://shared/ui/items/item_art.gd")
const Items = preload("res://script/items/items.gd")
const SaveStore = preload("res://script/save/save_store.gd")
const CharacterSlots = preload("res://script/save/character_slots.gd")
const Arena = preload("res://scenes/locations/training_ground/training_ground.gd")
const CombatLifetimeRules := preload("res://shared/catalogs/campaign/combat_lifetime_rules.tres")
const SEED := 7395045
const BONEWORN_MAGUS_ID := 57

var _game: Node3D
var _checks := 0
var _failures := 0
var _save_path := "user://test_runs/training_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := {"character_name": "Existing Tester", "inventory": {"gold": 917}, "unlocked": 7}
	var slot := CharacterSlots.directory_for(_save_path, 0)
	_check(SaveStore.write_game(fixture, slot) == OK, "The title-entry fixture writes an existing checkpoint")
	var checkpoint := CharacterSlots.load_slot(_save_path, 0)
	var checkpoint_files := DirAccess.get_files_at(slot)
	_check_weapon_base_assets()
	_mount_game()
	if await _exercise_title_entry(checkpoint, checkpoint_files):
		_game.free()
		await _ticks(2)
		_mount_game()
		_game._create_character(1, "Training Tester")
		await _exercise_arena()
	_game.free()
	await _ticks(2)
	if DirAccess.dir_exists_absolute(_save_path):
		for index in [0, 1]:
			var directory := CharacterSlots.directory_for(_save_path, index)
			if not DirAccess.dir_exists_absolute(directory):
				continue
			for filename in DirAccess.get_files_at(directory):
				DirAccess.remove_absolute(directory.path_join(filename))
			DirAccess.remove_absolute(directory)
		for filename in DirAccess.get_files_at(_save_path):
			DirAccess.remove_absolute(_save_path.path_join(filename))
		DirAccess.remove_absolute(_save_path)
	print("Godot_RPG_Game Training Ground: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_weapon_base_assets() -> void:
	for base: Dictionary in Gear.BASES:
		var type := String(base.type)
		if Gear.TYPES[type].slot not in ["main_hand", "one_hand", "off_hand"]:
			continue
		var id := String(base.id)
		var model := HeldModels.scene_for(id, type)
		var portrait := ItemArt.texture_for_base(id, type)
		var model_filename := "" if model == null else model.resource_path.get_file()
		_check(model_filename in [id + ".glb", id + ".tscn"]
			and portrait != null and portrait.resource_path.get_file() == id + ".png",
			"%s resolves its own authored model and portrait" % base.name)


func _mount_game() -> void:
	_game = Game.instantiate()
	_game.save_directory = _save_path
	_game.preferences_path = _save_path.path_join("settings.cfg")
	root.add_child(_game)


func _exercise_title_entry(checkpoint: Dictionary, checkpoint_files: PackedStringArray) -> bool:
	var entry: Button
	for button: Button in _game.title_screen.find_children("*", "Button", true, false):
		if button.text == "Training Ground":
			entry = button
			break
	if not _check(is_instance_valid(entry) and entry.is_visible_in_tree() and not entry.disabled,
			"The title screen offers Training Ground with an existing checkpoint"):
		return false
	entry.grab_focus()
	await _tap(KEY_ENTER)
	var arena: Node3D = _game.training_ground
	if not _check(is_instance_valid(arena) and arena.is_inside_tree() and _on_arrival(arena)
			and not _game.title_screen.is_open() and not _game.hub.is_inside_tree(),
			"The title button starts at the arena entrance"):
		return false
	var practice: RefCounted = _game._training_inventory
	_check(_game.player.gameplay_enabled and _game.player.combat_enabled and _game.inventory.gold == 30
			and _game.unlocked == 1 and _game.player.weapon_type == "flail_1h" and _game.player._shield_equipped
			and practice.equipment.get("main_hand", {}).get("base_id") == "penitent_flail"
			and practice.equipment.get("off_hand", {}).get("base_id") == "sealed_tower_shield",
		"Direct entry equips Penitent Flail and Sealed Tower Shield for live combat")
	if not _check(await _wait_for_navigation(arena), "Title practice publishes navigation for manual spawns"):
		return false
	await _ticks(60)
	_check(_training_enemies().is_empty(), "Entering practice from the title leaves the arena clear")
	if await _open_roster():
		_check(_game.training_roster.selected_level() == 1, "The title-entry roster defaults to Enemy Level 1")
		var profile_level := _game.training_roster.find_child("PlayerLevel", true, false) as SpinBox
		_game.training_roster.set_player_level(9)
		_check(profile_level.get_line_edit().text == "9" and _game.training_roster.selected_player_level() == 9
			and _game.player.combat_ability_level() == 1, "Quiet Player Level assignment syncs its numeric text")
		profile_level.get_line_edit().text = "25"
		_check(_game.training_roster.selected_player_level() == 25 and _game.player.combat_ability_level() == 25
			and _game.training_roster.selected_level() == 1 and _game.training_roster.selected_weapon_item_level() == 1,
			"Training changes Player Level independently from Enemy and Item Level")
		profile_level.value = 1
		await _tap(KEY_F1)
	_game._training_rng.seed = SEED
	var opening := arena.to_global(arena.spawn_position + 4.7 * Vector3.FORWARD)
	var magus := await _check_enemy_tab(opening)
	if is_instance_valid(magus):
		await _check_title_magus_combat(magus, opening)
	for actor: CharacterBody3D in _training_enemies():
		actor.queue_free()
	await _ticks(1)
	await _exercise_training_weaponry()
	await _exercise_player_weapon_traces()
	return _check(_game._save_now() == OK and CharacterSlots.load_slot(_save_path, 0) == checkpoint
		and DirAccess.get_files_at(CharacterSlots.directory_for(_save_path, 0)) == checkpoint_files,
		"Visiting training from the title leaves the existing checkpoint untouched")


func _check_title_magus_combat(magus: Enemy, opening: Vector3) -> void:
	if not _check(magus.archetype_id == BONEWORN_MAGUS_ID and magus.enemy_level == 1
			and magus.rarity == "normal" and magus.affixes.is_empty(),
			"The manually placed actor is a Level 1 Normal Boneworn Magus"):
		return
	var player: CharacterBody3D = _game.player
	await _check_magus_bolt(magus, player, opening)
	await _check_magus_staff_socket(magus)
	await _check_magus_upper_body_recoil(magus, player)
	await _check_magus_stun_recoil(magus, player)


func _check_magus_bolt(magus: Enemy, player: CharacterBody3D, opening: Vector3) -> void:
	var playback := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
	var muzzle := magus.find_child("NecroticBoltOrigin", true, false) as Node3D
	var skull_attachment := muzzle.get_parent() as BoneAttachment3D if muzzle != null else null
	if not _check(skull_attachment != null and skull_attachment.bone_name == &"bolt_origin",
			"Godot imports the separate staff's skull socket on the authored bone"):
		return
	_check(magus.ability_loadout.size() == 3 and magus.ability_loadout[0].id == &"boneworn_magus_bolt"
		and magus.ability_loadout[1].id == &"boneworn_magus_bolt_arc"
		and magus.ability_loadout[2].display_name == "Life Drain",
		"The live Magus has the two Necrotic Bolts and Life Drain in its attack loadout")
	var skeleton := magus.find_child("Skeleton3D", true, false) as Skeleton3D
	var reaction := skeleton.get_node("HitReaction") as SkeletonModifier3D
	var player_body := player.get_node(^"Body") as CollisionShape3D
	var previous_body_position := player_body.position
	player_body.position.x += 0.12
	var initial_life: float = player.life
	var release := {"started": false, "clip": &"", "time": -1.0, "tick": -1,
		"skull": Vector3.INF, "recoiling": false}
	var record_release := func(event: Dictionary) -> void:
		if event.ability_id == &"boneworn_magus_bolt":
			if event.kind == &"cast_start":
				release.started = true
			elif event.kind == &"cast_end":
				release.clip = playback.current_animation
				release.time = playback.current_animation_position
				release.tick = Engine.get_physics_frames()
	# Capture the staff after the skeletal modifier, in the same tick as the release.
	var record_visible_skull := func() -> void:
		if release.tick == Engine.get_physics_frames():
				release.skull = muzzle.global_position
				release.recoiling = reaction.get("_clip") == playback.get_animation(&"Hit_Left")
	magus.combat_event.connect(record_release)
	skeleton.skeleton_updated.connect(record_visible_skull)
	var dealt_following_hit := false
	var projectile: EnemyProjectile
	for tick in ceili(4.0 * Engine.physics_ticks_per_second):
		await _ticks(1)
		if not dealt_following_hit and playback.current_animation == &"Necrotic Bolt" \
				and playback.current_animation_position >= 0.57 and release.tick < 0:
			magus.take_hit({"physical": 1.0}, player, magus.aim_point(), magus.global_basis.x)
			dealt_following_hit = true
		for actor: Node in magus.get_parent().get_children():
			if actor is EnemyProjectile and actor.in_flight():
				projectile = actor
				break
		if projectile != null:
			break
	magus.combat_event.disconnect(record_release)
	skeleton.skeleton_updated.disconnect(record_visible_skull)
	var expected_target: Vector3 = player.projectile_aim_point()
	_check(opening.distance_to(magus.global_position) > 0.10 and release.started,
		"The encounter director repositions the Magus before ordering a cast")
	_check(release.clip == &"Necrotic Bolt" and absf(release.time - 0.7322) < 0.00001,
		"Necrotic Bolt commits at the exact authored clip time")
	if not _check(projectile != null, "The autonomous cast launches a real pooled projectile"):
		player_body.position = previous_body_position
		return
	_check(dealt_following_hit and release.recoiling and projectile._trace_origin.distance_to(release.skull) < 0.0015
		and is_equal_approx(projectile._speed, 13.5) and projectile._custom_visual != null,
		"The bolt matches the rendered skull on the release tick during hit recoil and uses the authored flight")
	var expected_direction := projectile._trace_origin.direction_to(expected_target)
	_check(projectile._direction.distance_to(expected_direction) < 0.001,
		"The live bolt aims at the moved player collision shape in world space")
	for tick in Engine.physics_ticks_per_second:
		if player.life < initial_life:
			break
		await _ticks(1)
	_check(player.life < initial_life, "The launched bolt can hit the actual Training Ground player")
	player_body.position = previous_body_position
	player.life = initial_life


func _check_magus_staff_socket(magus: Enemy) -> void:
	var visual := magus.get_node("Model/Visual")
	var socket := visual.find_child("Socket_NecroStaff", true, false) as Node3D
	var attachment := socket.get_parent() as BoneAttachment3D if socket != null else null
	if not _check(attachment != null and attachment.get_parent() is Skeleton3D
			and attachment.bone_name == &"staff_carry",
			"Godot imports the authored staff socket on its animated carry bone"):
		return
	var staff := socket.get_node_or_null("NecroStaff") as Node3D
	if not _check(staff != null and staff.scene_file_path.ends_with("/necro_staff.tscn")
			and staff.transform.is_equal_approx(Transform3D.IDENTITY),
			"The separate staff scene uses the authored socket as its grip without a local correction"):
		return
	var skeleton := attachment.get_parent() as Skeleton3D
	var playback := visual.get_node("AnimationPlayer") as AnimationPlayer
	magus.set_physics_process(false)
	playback.play(&"Idle")
	playback.seek(0.0, true)
	playback.pause()
	await _ticks(2)
	_check(staff.global_basis.y.normalized().dot(Vector3.UP) > 0.70,
		"The ornament end of the held staff points upward during Idle")
	playback.play(&"Necrotic Bolt")
	playback.seek(0.68, true)
	playback.pause()
	await _ticks(2)
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone(&"hand.l")).origin
	var forearm := skeleton.get_bone_global_pose(skeleton.find_bone(&"forearm_stretch.l")).origin
	var forearm_direction := (skeleton.global_basis * (hand - forearm)).normalized()
	var shaft := staff.global_basis.y.normalized()
	_check(shaft.dot(-magus.global_basis.z.normalized()) > 0.90 and shaft.dot(forearm_direction) > 0.92,
		"At full bolt extension the staff points forward in line with the left forearm")
	var windup := playback.get_animation(&"Life Drain Windup")
	var channel := playback.get_animation(&"Life Drain Channel")
	if not _check(windup != null and channel != null and channel.loop_mode == Animation.LOOP_LINEAR,
			"The inherited model imports Life Drain windup and a looping channel"):
		return
	var cast_bone := skeleton.find_bone(&"life_drain_origin")
	var staff_bone := skeleton.find_bone(&"staff_carry")
	var left_hand := skeleton.find_bone(&"hand.l")
	var right_hand := skeleton.find_bone(&"hand.r")
	if not _check(cast_bone >= 0 and skeleton.get_bone_parent(cast_bone) == right_hand,
			"Godot imports the authored beam origin on the free right hand"):
		return
	for clip: StringName in [&"Life Drain Windup", &"Life Drain Channel"]:
		playback.play(clip)
		playback.pause()
		var keeps_left_grip := true
		for phase in [0.0, 0.35, 0.70, 0.98]:
			playback.seek(playback.get_animation(clip).length * phase, true)
			await _ticks(2)
			var mount := skeleton.get_bone_global_pose(staff_bone).origin
			var left := skeleton.get_bone_global_pose(left_hand).origin
			var right := skeleton.get_bone_global_pose(right_hand).origin
			keeps_left_grip = keeps_left_grip and mount.distance_to(left) < 0.17 \
				and mount.distance_to(right) > 0.22
		_check(keeps_left_grip, "%s keeps the staff in the left hand throughout" % clip)


func _check_magus_upper_body_recoil(magus: Enemy, player: CharacterBody3D) -> void:
	var visual := magus.get_node("Model/Visual")
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var reaction := skeleton.get_node_or_null("HitReaction") as SkeletonModifier3D
	if not _check(reaction != null, "The Magus has an authored hit layer"):
		return
	var playback := visual.get_node("AnimationPlayer") as AnimationPlayer
	# Hold one walk sample so motion measured here can only come from the hit layer.
	magus.set_physics_process(false)
	playback.play(&"Walk_Left")
	playback.seek(0.25, true)
	playback.pause()
	await _ticks(1)
	var head := skeleton.find_bone(&"head.x")
	var foot := skeleton.find_bone(&"foot.l")
	var head_start := skeleton.get_bone_global_pose(head).origin
	var foot_start := skeleton.get_bone_global_pose(foot)
	var sample := {"head_travel": 0.0, "foot_held": true}
	var measure := func() -> void:
		sample.head_travel = maxf(sample.head_travel, head_start.distance_to(skeleton.get_bone_global_pose(head).origin))
		sample.foot_held = sample.foot_held and foot_start.is_equal_approx(skeleton.get_bone_global_pose(foot))
	reaction.modification_processed.connect(measure)
	magus.take_hit({"physical": 1.0}, player, magus.aim_point(), magus.global_basis.z)
	await _ticks(18)
	reaction.modification_processed.disconnect(measure)
	_check(sample.head_travel > 0.02 and sample.foot_held,
		"The authored hit moves the head on the split deform skeleton and holds the walk foot pose")


func _check_magus_stun_recoil(magus: Enemy, player: CharacterBody3D) -> void:
	var playback := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
	var reaction := magus.find_child("HitReaction", true, false) as SkeletonModifier3D
	if reaction == null:
		return
	var stun_events: Array[Dictionary] = []
	var record_stun := func(event: Dictionary) -> void:
		if StringName(event.get("ability_id", "")) == &"stunned":
			stun_events.append(event)
	magus.combat_event.connect(record_stun)
	magus.set_physics_process(true)
	magus.take_hit({"physical": 1.0}, player, magus.aim_point(), magus.global_basis.x)
	_check(magus.receive_stun_impact(magus.stun_threshold + 1.0, player)
		and playback.current_animation == &"Stagger"
		and reaction.get("_clip") == playback.get_animation(&"Hit_Left") and stun_events.is_empty(),
		"Crossing the stun threshold starts Stagger and preserves the triggering directional hit")
	var stagger_duration := playback.get_animation(&"Stagger").length
	var tick_budget := ceili((stagger_duration + 0.5) * Engine.physics_ticks_per_second)
	for tick in tick_budget:
		if playback.current_animation == &"Stagger" and playback.current_animation_position >= stagger_duration - 0.18:
			break
		await _ticks(1)
	var held_stun := magus._stun.remaining
	var stagger_position := playback.current_animation_position
	magus.take_hit({"physical": 1.0}, player, magus.aim_point(), -magus.global_basis.x)
	var spanning_recoil := playback.get_animation(&"Hit_Right")
	_check(playback.current_animation == &"Stagger" and reaction.get("_clip") == spanning_recoil
		and is_equal_approx(playback.current_animation_position, stagger_position)
		and not magus.receive_stun_impact(magus.stun_threshold + 1.0, player)
		and is_equal_approx(magus._stun.remaining, held_stun),
		"A late hit during Stagger plays its own direction and preserves Stagger and the reserved stun time")
	for tick in tick_budget:
		if playback.current_animation == &"Stunned":
			break
		await _ticks(1)
	_check(playback.current_animation == &"Stunned" and reaction.get("_clip") == spanning_recoil
		and stun_events.size() == 1,
		"The same directional hit carries into the stun loop as timed stun starts once")
	var timed_remaining := magus._stun.remaining
	var loop_position := playback.current_animation_position
	magus.take_hit({"physical": 1.0}, player, magus.aim_point(), magus.global_basis.x)
	_check(playback.current_animation == &"Stunned" and reaction.get("_clip") == playback.get_animation(&"Hit_Left")
		and is_equal_approx(playback.current_animation_position, loop_position)
		and is_equal_approx(magus._stun.remaining, timed_remaining) and stun_events.size() == 1,
		"A fresh hit layers over the timed stun loop without restarting either clock")
	magus.combat_event.disconnect(record_stun)


func _check_enemy_tab(combat_lineup := Vector3.INF) -> Enemy:
	if not await _open_roster():
		return null
	var roster: Control = _game.training_roster
	var tabs := roster.find_child("TrainingTabs", true, false) as TabContainer
	tabs.current_tab = 0
	var grid := roster.find_child("EnemyGrid", true, false) as GridContainer
	var spawn := roster.find_child("SpawnEnemyQuantity", true, false) as Button
	var card := grid.get_node_or_null("Enemy%d" % BONEWORN_MAGUS_ID) as Button if grid != null else null
	var spec: Dictionary = Catalog.ARCHETYPES.get(BONEWORN_MAGUS_ID, {})
	_check(Catalog.is_retired(0) and card != null and card.is_visible_in_tree()
		and grid.get_child_count() == Catalog.ARCHETYPES.size(),
		"The Enemy tab lists active archetypes including the Boneworn Magus and keeps the old first ID retired")
	_check(spec.get("name", "") == "Boneworn Magus" and not bool(spec.get("spawn_in_pool", true)),
		"The Boneworn Magus is selectable for practice and excluded from random recruitment")
	_check(spawn != null and not spawn.disabled, "The Enemy tab enables spawning with a registered enemy")
	var before := _training_enemies()
	roster.spawn_requested.emit(0, 14, true)
	await _ticks(2)
	_check(_training_enemies() == before and roster.is_open() and not _game.player.gameplay_enabled,
		"The normal spawn handler ignores a stale retired enemy ID and keeps the roster paused")
	var magus: Enemy
	if card != null:
		card.grab_focus()
		await _tap(KEY_ENTER)
		var spawned := _training_enemies()
		if _check(spawned.size() == 1 and spawned[0].archetype_id == BONEWORN_MAGUS_ID and roster.is_open(),
				"Selecting the Magus card spawns one actor and keeps the roster open"):
			magus = spawned[0] as Enemy
			var nav_map: RID = _game.training_ground.navigation_map()
			var nav_point := NavigationServer3D.map_get_closest_point(nav_map, magus.global_position)
			_check(nav_point.distance_to(magus.global_position) < 0.25,
				"The roster places the Magus on navigable ground")
			if combat_lineup.is_finite():
				# Resume AI from a repeatable clear lane after validating the roster's spawn point.
				magus.global_position = combat_lineup
				magus.reset_physics_interpolation()
	await _tap(KEY_F1)
	_check(not roster.is_open() and _game.player.gameplay_enabled,
		"F1 closes the roster and resumes play")
	return magus


func _check_navigation_spawns(arena: Node3D) -> void:
	var occupied: Array[Vector3] = []
	var map: RID = arena.navigation_map()
	var player_position: Vector3 = _game.player.global_position
	var separated := true
	for _index in 14:
		var point: Vector3 = arena.random_enemy_spawn_point(player_position, occupied, 7.0)
		if not point.is_finite():
			break
		separated = separated and point.distance_to(NavigationServer3D.map_get_closest_point(map, point)) < 0.1
		separated = separated and point.distance_to(player_position) >= 6.999
		for other: Vector3 in occupied:
			separated = separated and other.distance_to(point) >= 1.999
		occupied.append(point)
	_check(separated and occupied.size() == 14,
		"The arena samples fourteen separated horde points on navigation at least 7 m from the player")
	var unreachable: Vector3 = arena.random_enemy_spawn_point(player_position, occupied, 100.0)
	_check(not unreachable.is_finite(), "The navigation sampler rejects unreachable spawn clearance")


func _exercise_training_weaponry() -> void:
	var inventory_before: Dictionary = _game.inventory.save_data()
	var saved_characters := CharacterSlots.list_slots(_save_path)
	if not await _open_roster():
		return
	var tabs := _game.training_roster.find_child("TrainingTabs", true, false) as TabContainer
	if not _check(tabs != null and tabs.get_tab_count() == 3 and tabs.get_tab_title(0) == "Enemy"
			and tabs.get_tab_title(1) == "Weaponry" and tabs.get_tab_title(2) == "Cards",
			"F1 offers Enemy, Weaponry, and Cards in that order"):
		return
	tabs.current_tab = 1
	var grid := _game.training_roster.find_child("WeaponGrid", true, false) as GridContainer
	var authored_weapons := Items.training_weapon_choices()
	if not _check(grid != null and grid.is_visible_in_tree() and grid.get_child_count() == authored_weapons.size(),
			"Weaponry lists all authored main-hand, off-hand, and Legendary items"):
		return
	var listed := {}
	for button: Button in grid.get_children():
		var choice_id := String(button.get_meta("choice_id"))
		var item := Items.training_weapon_item(choice_id, "test_" + choice_id)
		listed[choice_id] = item
	_check(listed.size() == authored_weapons.size() and listed.values().all(func(item: Dictionary) -> bool: return not item.is_empty()),
		"Every Weaponry choice builds a distinct authored item")

	var rapier := grid.get_node("Weapon_funeral_rapier") as Button
	var rapier_base := rapier.get_node("Contents/Labels/BaseStats") as Label
	var rapier_implicit := rapier.get_node("Contents/Labels/ImplicitStats") as Label
	_check(rapier_base.text == "6–10 Physical Damage" and rapier_implicit.text.contains("7% Critical Chance")
		and rapier.tooltip_text.contains("Edged"), "Weaponry shows base damage, implicits, and weapon family")
	var item_level := _game.training_roster.find_child("WeaponItemLevel", true, false) as SpinBox
	item_level.get_line_edit().text = "25"
	var preview_rng := RandomNumberGenerator.new()
	var rare_seed := 0
	for candidate in 200:
		preview_rng.seed = candidate
		var preview := Items.training_weapon_item("funeral_rapier", "fixture", 25, preview_rng, float(_game.player.stats.loot_rarity))
		if preview.get("unidentified", false):
			rare_seed = candidate
			break
	_game._training_rng.seed = rare_seed
	var rolled_drop := await _spawn_weapon_choice(grid, "funeral_rapier")
	if not _check(rolled_drop != null, "Selecting a regular base spawns a real rolled weapon"):
		return
	var rolled: Dictionary = rolled_drop.payload.item
	_check(rolled.base_id == "funeral_rapier" and rolled.item_level == 25 and rolled.rarity in ["magic", "rare"]
		and rolled.prefixes.size() + rolled.suffixes.size() > 0
		and rolled.base_stats.damage_min == 14 and rolled.base_stats.damage_max == 24,
		"The selected base, typed item level, and selected affixes reach the actual pickup")
	_check(rapier_base.text == "14–24 Physical Damage" and rapier_implicit.text.contains("7% Critical Chance"),
		"Changing Item Level updates the base preview without adding rolled affixes to the card")
	var practice_seal := false
	for prop: Node3D in _game._training_props.get_children():
		var supply: Dictionary = prop.payload.get("item", {})
		practice_seal = practice_seal or supply.get("supply_kind") == "unveiling_scroll"
	_check(rolled.get("unidentified", false) and practice_seal,
		"A practice rare drops fully pre-rolled alongside a Scribe's Seal for testing")
	item_level.value = 1

	var player: CharacterBody3D = _game.player
	var practice: RefCounted = _game._training_inventory
	var starter: StringName = practice.equipped_id("main_hand")
	var count_before: int = _game._training_props.get_child_count()
	var axe_button := grid.get_node("Weapon_pyre_of_the_unburied") as Button
	axe_button.pressed.emit()
	axe_button.pressed.emit()
	await _ticks(3)
	if not _check(_game.training_roster.is_open() and tabs.current_tab == 1 and not player.gameplay_enabled
			and _game._training_props.get_child_count() == count_before + 2,
			"Two Weaponry requests in one tick both drop pickups with the Weaponry tab still open"):
		return
	var first := _game._training_props.get_child(count_before) as Node3D
	var next := _game._training_props.get_child(count_before + 1) as Node3D
	var axe := StringName(first.payload.item.id)
	_check(player.weapon_type == "flail_1h" and practice.get_item(axe).is_empty(),
		"Clicking Weaponry leaves the item on the ground and keeps the current weapon equipped")
	_check(next.payload.item.id != first.payload.item.id
		and next.global_position.distance_to(first.global_position) > 0.75,
		"Spawning one weapon twice creates separate pickups with separate item IDs")
	await _tap(KEY_F1)
	await _pick_up_practice_item(first)
	_check(practice.get_item(axe).get("legendary_id") == "pyre_of_the_unburied"
		and player.weapon_type == "flail_1h" and _game.inventory.get_item(axe).is_empty(),
		"E moves the pickup into the practice pack for manual equipping")
	await _tap(KEY_I)
	if not _check(_game.inventory_ui.is_open() and _game.inventory_ui._inventory == practice,
			"I opens the normal inventory with the practice pack bound"):
		return
	_quick_equip_practice_item(axe)
	_check(player.weapon_type == "axe_2h" and player._weapon._type == "axe_2h" and player.effects.has("ashwake")
		and practice.equipped_id("off_hand") == axe and player.stats == Items.player_stats(practice.equipment),
		"Right-clicking the pickup equips its real first-person model, stats and Legendary effect")
	await _tap(KEY_I)

	if not await _open_roster():
		return
	var shield_drop: Node3D = await _spawn_weapon_choice(grid, "the_pale_door")
	if not _check(shield_drop != null, "Weaponry also spawns Legendary off-hand pickups"):
		return
	await _tap(KEY_F1)
	var shield := StringName(shield_drop.payload.item.id)
	await _pick_up_practice_item(shield_drop)
	await _tap(KEY_I)
	_quick_equip_practice_item(shield)
	_check(practice.equipped_id("off_hand") == axe and not player._shield_equipped,
		"Inventory still enforces the two-handed equipment rule")
	_quick_equip_practice_item(starter)
	_quick_equip_practice_item(shield)
	_check(practice.equipped_id("off_hand") == shield and player._shield_equipped
		and player._weapon._secondary == "shield" and player.effects.has("frostguard"),
		"After equipping a one-handed weapon, the Legendary shield equips and enables its effect")
	await _tap(KEY_I)
	_check(_game.inventory.save_data() == inventory_before and CharacterSlots.list_slots(_save_path) == saved_characters,
		"Practice gear leaves campaign gear and saved characters untouched")
	if await _open_roster():
		tabs.current_tab = 0
		await _tap(KEY_F1)


func _spawn_weapon_choice(grid: GridContainer, choice_id: String) -> Node3D:
	var button := grid.get_node_or_null("Weapon_" + choice_id) as Button
	if button == null or not button.is_visible_in_tree():
		return null
	var count: int = _game._training_props.get_child_count()
	button.pressed.emit()
	await _ticks(3)
	if not _game.training_roster.is_open() or _game._training_props.get_child_count() <= count:
		return null
	return _game._training_props.get_child(count) as Node3D


func _exercise_player_weapon_traces() -> void:
	if not await _open_roster():
		return
	var tabs := _game.training_roster.find_child("TrainingTabs", true, false) as TabContainer
	tabs.current_tab = 1
	await _exercise_contact_presets()
	var toggle := _game.training_roster.find_child("ShowPlayerWeaponTraces", true, false) as CheckButton
	if not _check(toggle != null and toggle.is_visible_in_tree() and not toggle.button_pressed,
			"Weaponry exposes disabled-by-default player weapon trace previews"):
		await _tap(KEY_F1)
		return
	toggle.button_pressed = true
	await _tap(KEY_F1)
	var trace: MultiMeshInstance3D = _game._training_weapon_trace
	var draw_box: Callable = _game.player.weapon_trace
	var initial_lifetimes: Array[float] = []
	_game.player.weapon_trace = func(pose: Transform3D, size: Vector3) -> void:
		draw_box.call(pose, size)
		if initial_lifetimes.is_empty():
			initial_lifetimes.append(trace._expires[trace._head] - trace._time)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await _ticks(2)
	click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(click)
	for frame in 60:
		if trace._count > 0:
			break
		await _ticks(1)
	await _ticks(2)
	_check(trace._count > 0 and trace.multimesh.visible_instance_count > 0,
		"A real input renders the actual sampled melee box transforms")
	var lifetime: float = CombatLifetimeRules.player_trace_seconds
	_check(not initial_lifetimes.is_empty() and is_equal_approx(initial_lifetimes[0], lifetime),
		"The trace starts with the authored lifetime (%s seconds)" % lifetime)
	for frame in ceili((lifetime + 0.7) * Engine.physics_ticks_per_second):
		if trace._count == 0:
			break
		await _ticks(1)
	_check(trace._count == 0 and trace.multimesh.visible_instance_count == 0,
		"Timed traces clear all boxes after the swing")
	toggle.button_pressed = false


func _exercise_contact_presets() -> void:
	var preset := _game.training_roster.find_child("MeleeContactPreset", true, false) as OptionButton
	var player: CharacterBody3D = _game.player
	if not _check(preset != null and preset.is_visible_in_tree() and preset.get_item_text(0) == "Training"
			and preset.selected == 0 and player.melee_stops_on_static_world and not player.melee_uses_refuge_sweep,
			"Weaponry starts at standard Training reach with solid stops enabled"):
		return
	await _choose_contact_preset(preset, 1)
	_check(preset.selected == 1 and preset.get_item_text(1) == "Carry Through"
		and not player.melee_stops_on_static_world and not player.melee_uses_refuge_sweep,
		"Selecting Carry Through uses standard reach and lets solid impacts carry through")
	await _choose_contact_preset(preset, 2)
	_check(preset.selected == 2 and player.melee_stops_on_static_world and player.melee_uses_refuge_sweep,
		"Selecting Refuge enables the shorter sweep and solid stops")
	await _choose_contact_preset(preset, 0)
	_check(preset.selected == 0 and player.melee_stops_on_static_world and not player.melee_uses_refuge_sweep,
		"Returning to Training restores its standard sweep settings")


func _choose_contact_preset(button: OptionButton, index: int) -> void:
	button.grab_focus()
	await _tap(KEY_ENTER)
	var popup := button.get_popup()
	if popup.visible:
		popup.set_focused_item(index)
		await _tap(KEY_ENTER)


func _pick_up_practice_item(prop: Node3D) -> void:
	_aim(_game.player.global_position, prop.global_position + prop.interaction_point)
	await _tap(KEY_E)


func _quick_equip_practice_item(id: StringName) -> void:
	var grid: Control = _game.inventory_ui._bag_grid
	var placement: Dictionary = grid.inventory.get_grid("bag").get_placement(id)
	if placement.is_empty():
		return
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = (Vector2(placement["origin"]) + Vector2.ONE * 0.5) * grid.cell_size
	grid._gui_input(click)


func _exercise_training_cards(campaign_deck: Dictionary) -> void:
	if not await _open_roster():
		return
	var tabs := _game.training_roster.find_child("TrainingTabs", true, false) as TabContainer
	var tab_bar := tabs.get_tab_bar()
	await _click_menu(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(2).get_center())
	var collection := _game.training_roster.find_child("CardCollection", true, false) as GridContainer
	if not _check(tabs.current_tab == 2 and collection != null and collection.is_visible_in_tree()
			and collection.get_child_count() == CardCatalog.CARDS.size(),
			"Clicking Cards opens the embedded collection with every authored card"):
		return
	var slot := _game.training_roster.find_child("DeckSlot2", true, false) as Button
	await _click_menu(slot.get_global_rect().get_center())
	var choice := collection.get_node("DeckCard_hollow_thunder") as Button
	choice.grab_focus()
	await _ticks(3)
	await _tap(KEY_ENTER)
	_check(_game._training_card_deck.equipped[1] == "hollow_thunder" and _game.training_roster.is_open()
		and not _game.player.gameplay_enabled and _game.card_deck.snapshot() == campaign_deck,
		"Mouse slot selection and keyboard card selection edit only the paused practice loadout")
	var empty := _game.training_roster.find_child("EmptySelectedSlot", true, false) as Button
	await _click_menu(empty.get_global_rect().get_center())
	_check(_game._training_card_deck.equipped[1].is_empty(), "The Cards tab can clear the selected slot")
	choice.grab_focus()
	await _tap(KEY_ENTER)
	await _tap(KEY_Q)
	_check(_game.training_roster.is_open() and not _game._card_hand_open and is_equal_approx(Engine.time_scale, 1.0),
		"Q leaves the modal Cards tab in control until the roster closes")
	await _tap(KEY_F1)
	await _tap(KEY_Q)
	_check(_game._card_hand_open and _game._remaining_cards() == ["red_mercy", "hollow_thunder", "iron_oath"],
		"Closing F1 and pressing Q opens the arena hand with the edited slot")
	await _tap(KEY_ESCAPE)
	if not await _open_roster():
		return
	_check(tabs.current_tab == 2 and _game._training_card_deck.equipped[1] == "hollow_thunder"
		and root.gui_get_focus_owner() == _game.training_roster.find_child("DeckSlot1", true, false),
		"Reopening F1 retains the card edit and focuses a visible equipped slot")
	await _click_menu(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(0).get_center())
	await _tap(KEY_ESCAPE)
	_check(tabs.current_tab == 0 and not _game.training_roster.is_open() and _game.player.gameplay_enabled,
		"Returning to Enemy and closing the roster restores gameplay")


func _exercise_arena() -> void:
	await _tap(KEY_F1)
	_check(not _game.training_roster.is_open() and _game.player.gameplay_enabled, "F1 leaves hub gameplay unchanged")
	var gold := int(_game.inventory.gold)
	var discovery_count: int = _game.bestiary_discoveries.size()
	var unlocked := int(_game.unlocked)
	var completions := int(_game.completions)
	var campaign_deck: Dictionary = _game.card_deck.snapshot()
	var hub_gate: Vector3 = _game.hub.interaction_position("training_portal")
	_aim(_game.hub.training_arrival_position(), hub_gate)
	await _ticks(4)
	var campaign_life := float(_game.player.stats.max_health) * 0.60
	_game.player.life = campaign_life
	await _tap(KEY_E)
	if not _check(is_instance_valid(_game.training_ground) and _game.training_ground.is_inside_tree(),
			"Aiming at Training Ground and pressing E enters the arena"):
		return
	var arena: Node3D = _game.training_ground
	_check(_game.player.combat_enabled and _on_arrival(arena), "Arrival places the player at the arena entrance with live combat enabled")
	_check(_game._training_inventory.equipment == _game.inventory.equipment,
		"Entering through Cinderhold copies the character's equipped campaign gear")
	if not _check(await _wait_for_navigation(arena), "The arena publishes a native navigation map"):
		return
	await _ticks(6)
	_check(_training_enemies().is_empty(), "Entering through Cinderhold leaves the arena clear")
	_check_pillar_cover(arena)
	await _check_magus_cover_strafe()
	await _exercise_swimming_pool(arena)
	await _exercise_training_cards(campaign_deck)
	await _check_bestiary_access(true)
	var magus := await _check_enemy_tab()
	if is_instance_valid(magus):
		magus.queue_free()
		await _ticks(1)
	_check_navigation_spawns(arena)

	if not await _open_roster():
		return
	var trace_toggle := _game.training_roster.find_child("ShowAbilityTraces", true, false) as CheckButton
	_check(trace_toggle != null and trace_toggle.is_visible_in_tree() and not trace_toggle.button_pressed,
		"The Enemy tab shows the ability trace control with tracing off by default")
	await _tap(KEY_ESCAPE)
	_check(not _game.training_roster.is_open() and not _game.hud.is_menu_open() and _game.player.gameplay_enabled,
		"Escape closes the roster and returns to play")

	var fixture := _spawn_combat_fixture(Vector3(0.0, 0.08, -3.0))
	var normal_stats := Vector3(fixture.max_health, fixture._base_damage, fixture._base_speed)
	var normal_scale: float = fixture._model.scale.x
	_check(fixture.enemy_level == 1 and fixture.rarity == "normal" and fixture.affixes.is_empty(),
		"The default arena combat setup uses Level 1 Normal without affixes")
	fixture.engage_player()
	_check(await _observe_native_movement(fixture),
		"The arena combat fixture advances through its native behavior runner")
	if is_instance_valid(fixture) and trace_toggle != null:
		await _check_ability_traces(fixture, trace_toggle)
	if is_instance_valid(fixture):
		fixture.take_damage(100000.0, "physical", _game.player)
	_check(int(_game.inventory.gold) == gold and _game.bestiary_discoveries.size() == discovery_count,
		"Training combat does not award gold or populate the campaign Bestiary")
	_check(int(_game.unlocked) == unlocked and int(_game.completions) == completions,
		"Training combat leaves the character's completion history unchanged")

	_game.player.life = float(_game.player.stats.max_health) * 0.30
	_check(_game._save_now() == OK, "Saving while in the arena writes a checkpoint")
	var checkpoint := CharacterSlots.load_slot(_save_path, 1)
	_check(not checkpoint.is_empty() and absf(float(checkpoint.get("life", 0.0)) - campaign_life) < 0.5,
		"The checkpoint retains pre-training Life")
	_check(checkpoint.get("bestiary", []).size() == discovery_count, "The checkpoint only stores campaign discoveries")
	_check(checkpoint.get("card_deck", {}) == campaign_deck,
		"Saving while the practice deck is edited stores only the campaign loadout")

	_game.player.stats.dodge_chance = 0.0
	_game.player.receive_enemy_hit(100000.0, "physical")
	await _ticks(10)
	if not _check(is_instance_valid(_game.training_ground) and _game.training_ground.is_inside_tree()
			and _training_enemies().is_empty() and _on_arrival(_game.training_ground),
			"Defeat resets the Training Ground at the arena entrance"):
		return
	_check(is_equal_approx(_game.player.life, float(_game.player.stats.max_health)),
		"A training defeat restores the player to full Life in the arena")
	await _check_affixed_fixtures(normal_stats, normal_scale)

	var return_portal: Node3D = _game._training_portal
	_aim(_game.training_ground.spawn_position, return_portal.global_position + return_portal.interaction_point)
	await _tap(KEY_E)
	if not _check(not is_instance_valid(_game.training_ground) and _game.hub.is_inside_tree() and not _game.player.combat_enabled,
			"Aiming at the arena return portal and pressing E returns to the hub"):
		return
	_check(_training_enemies().is_empty() and absf(_game.player.life - campaign_life) < 0.5,
		"Leaving the arena clears its actors and restores pre-training Life")
	_check(_game.player._water_volume == null and not _game.player._water_tint.visible,
		"Returning to the hub clears the Training Ground water volume and view")
	_check(_game._training_inventory == null and _game._training_props == null
		and _game.player.weapon_type == "sword_1h" and _game.inventory_ui._inventory == _game.inventory,
		"Leaving discards the practice pack and restores the campaign inventory and held weapon")
	_check(_game._training_card_deck == null and _game.card_deck.snapshot() == campaign_deck,
		"Leaving discards the loadout edited in F1 and restores the campaign deck")
	_check(not is_instance_valid(_game._training_trace_visuals),
		"Leaving the Training Ground removes its trace overlay")
	await _check_bestiary_access(false)
	_aim(_game.hub.training_arrival_position(), hub_gate)
	await _ticks(4)
	await _tap(KEY_E)
	await _ticks(6)
	_check(is_instance_valid(_game.training_ground) and _on_arrival(_game.training_ground)
		and _training_enemies().is_empty(), "Reentering from Cinderhold opens a fresh empty arena")


func _check_bestiary_access(in_training: bool) -> void:
	await _tap(KEY_ESCAPE)
	_game.hud.settings_requested.emit()
	_game.hud.bestiary_requested.emit()
	var bestiary: Control = _game.bestiary
	var index := Catalog.ARCHETYPES.keys().find(BONEWORN_MAGUS_ID)
	var card := bestiary._cards[index] as Button if index >= 0 and index < bestiary._cards.size() else null
	_check(bestiary.is_open() and bestiary._active_id == -1 and card != null and card.disabled == (not in_training),
		"The Training Ground Bestiary shows the Boneworn Magus" if in_training
		else "The Refuge Bestiary keeps the undiscovered Magus locked")
	var empty_roster := bestiary.find_child("EmptyRoster", true, false) as Label
	_check(empty_roster != null and not empty_roster.is_visible_in_tree(),
		"The Bestiary shows the registered roster")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)


func _open_roster() -> bool:
	await _tap(KEY_F1)
	return _check(_game.training_roster.is_open() and not _game.player.gameplay_enabled
			and not _game._training_actors.can_process(),
		"F1 in the Training Ground opens the roster and suspends combat")


func _spawn_combat_fixture(point: Vector3, level := 1, rarity := "normal",
		affixes: Array[String] = []) -> CharacterBody3D:
	var actor: CharacterBody3D = CombatActor.new_actor()
	_game._prepare_training_enemy(actor, level, rarity, affixes, point)
	_game._refresh_training_encounter_rating()
	return actor


func _check_affixed_fixtures(normal: Vector3, normal_scale: float) -> void:
	var magic := _spawn_combat_fixture(Vector3(-3.0, 0.08, -2.0), 1, "magic", ["vital"])
	magic.set_physics_process(false)
	var rare := _spawn_combat_fixture(Vector3(3.0, 0.08, -2.0), 1, "rare", ["vital", "ravaging", "quick"])
	rare.set_physics_process(false)
	_check(is_equal_approx(float(magic.max_health), normal.x * 1.46 * 1.42),
		"Magic rarity and the selected Vital affix multiply max life")
	_check(is_equal_approx(float(rare.max_health), normal.x * 2.27 * 1.42)
		and is_equal_approx(float(rare._base_damage), normal.y * 1.62 * 1.27)
		and is_equal_approx(float(rare._base_speed), normal.z * 1.17),
		"Rare rarity and the three chosen affixes affect life, damage, and movement")
	_check(magic._model.scale.x > normal_scale and rare._model.scale.x > magic._model.scale.x
		and magic.affixes.has("vital") and rare.affixes.has("ravaging") and rare.affixes.has("quick"),
		"Affixed fixtures retain their rarity scale and selected affixes")
	var hud: Control = _game.hud
	var eye_position := Vector3(0.0, 0.08, 3.0)
	magic.display_name = "Magic Target"
	rare.display_name = "Rare Target"
	_aim(eye_position, magic.aim_point())
	magic.take_damage(1.0, "physical", _game.player)
	magic.receive_stun_impact(magic.stun_threshold * 0.73, _game.player)
	await _ticks(3)
	_check(hud._enemy_target.visible and hud._enemy_name.text == magic.display_name
		and is_equal_approx(hud._enemy_life.value, magic.health / magic.max_health)
		and is_equal_approx(hud._enemy_stun.value, 0.73)
		and hud._enemy_name.get_theme_color("font_color") == Enemy.RARITY_COLORS["magic"]
		and magic.get_node_or_null("EnemyIndicator") == null,
		"The crosshair exposes current Life, stun buildup, and name in the HUD with no overhead plate")
	_aim(eye_position, rare.aim_point())
	await _ticks(3)
	_check(hud._enemy_target.visible and hud._enemy_name.text == rare.display_name
		and is_equal_approx(hud._enemy_stun.value, 0.0),
		"Aiming at a different enemy switches the readout immediately")
	_aim(eye_position, eye_position + Vector3(-2.0, 3.0, -4.0))
	rare.take_damage(2.0, "physical", _game.player)
	rare.receive_stun_impact(rare.stun_threshold * 0.35, _game.player)
	await _ticks(3)
	_check(hud._enemy_target.visible and hud._enemy_name.text == rare.display_name
		and is_equal_approx(hud._enemy_life.value, rare.health / rare.max_health)
		and is_equal_approx(hud._enemy_stun.value, 0.35),
		"A short aim break preserves the selected enemy and continues to show its live Life and stun")
	var linger := ceili(_game.ENEMY_TARGET_HOLD_SECONDS * Engine.physics_ticks_per_second)
	var fade := ceili(_game.ENEMY_TARGET_FADE_SECONDS * Engine.physics_ticks_per_second)
	await _ticks(linger - floori(fade * 0.5) - 3)
	_check(hud._enemy_target.visible and hud._enemy_target.modulate.a > 0.0 and hud._enemy_target.modulate.a < 1.0,
		"The retained target fades at the end of the hold interval")
	await _ticks(fade)
	_check(not hud._enemy_target.visible, "The HUD clears after sustained aim loss")
	var rare_position: Vector3 = rare.global_position
	rare.global_position = Vector3(-7.25, 0.06, 3.40)
	_aim(Vector3(-7.25, 0.06, -3.50), rare.aim_point())
	await _ticks(3)
	_check(not hud._enemy_target.visible, "A real arena pillar blocks fresh target acquisition")
	rare.global_position = rare_position
	_aim(eye_position, rare.aim_point())
	await _ticks(3)
	rare._target = _game.player
	rare._sight = true
	_aim(eye_position, eye_position + Vector3.BACK)
	await _ticks(linger + 3)
	_check(hud._enemy_target.visible and hud._enemy_name.text == rare.display_name,
		"An acquired enemy actively fighting the player remains visible after sustained aim loss")
	rare._sight = false
	_aim(eye_position, eye_position + Vector3.BACK)
	await _ticks(2)
	_check(not hud._enemy_target.visible, "Turning the target behind the player clears the retained readout")
	_aim(eye_position, rare.aim_point())
	await _ticks(3)
	rare.global_position = eye_position + Vector3.FORWARD * 30.0
	await _ticks(2)
	_check(not hud._enemy_target.visible, "A target outside HUD range clears immediately")
	rare.global_position = rare_position
	_check_high_level_spawn(rare)


func _check_high_level_spawn(level_one: CharacterBody3D) -> void:
	var arena_encounter: AIEncounter3D = _game._training_encounter
	var arena_rules := arena_encounter.get_attack_rules()
	var arena_peak: float = _game._training_pressure._director.peak_pressure
	var level_30 := _spawn_combat_fixture(Vector3(0.0, 0.08, -4.0), 30, "rare", ["vital", "ravaging", "quick"])
	level_30.set_physics_process(false)
	var summary: Dictionary = level_30.combat_tuning_summary()
	_check(summary.level == 30 and level_one.enemy_level == 1 and level_30.max_health > level_one.max_health
		and level_30._attack_damage() > level_one._attack_damage(),
		"Level 30 scales the new combat fixture while the earlier fixture stays Level 1")
	var other_encounter := Enemy.create_ai_encounter(20, _game.player, false)
	var deep_rules := other_encounter.get_attack_rules()
	_check(_game._training_encounter == arena_encounter and arena_encounter.get_attack_rules() == deep_rules
		and arena_encounter.get_attack_rules() != arena_rules and level_one._encounter == arena_encounter
		and is_equal_approx(_game._training_pressure._director.peak_pressure, 30.0),
		"The new high-level enemy raises the arena to deep encounter pressure without replacing the coordinator")
	var other_actor: CharacterBody3D = CombatActor.new_actor()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var affixes: Array[String] = ["vital", "ravaging", "quick"]
	other_actor.setup(null, 30, "rare", rng, Callable(), Callable(), affixes)
	other_actor.configure_ai(other_encounter)
	var other_summary: Dictionary = other_actor.combat_tuning_summary()
	_check(other_summary.level == summary.level
		and is_equal_approx(other_summary.life, summary.life)
		and is_equal_approx(other_summary.move_speed, summary.move_speed)
		and is_equal_approx(other_summary.attack_damage, summary.attack_damage)
		and is_equal_approx(other_actor._attack_damage(), level_30._attack_damage()),
		"A different encounter resolves identical Level 30 Life, movement, and damage with the same rarity and affixes")
	other_actor.free()
	other_encounter.free()
	arena_encounter.try_begin_attack(_game.player, &"rpg_melee", 0.1)
	var pressure := arena_encounter.get_attack_pressure(_game.player, &"rpg_melee")
	level_30.take_damage(100000.0, "physical", _game.player)
	_check(_game._training_encounter == arena_encounter and arena_encounter.get_attack_rules() == arena_rules
		and is_equal_approx(_game._training_pressure._director.peak_pressure, arena_peak)
		and is_equal_approx(arena_encounter.get_attack_pressure(_game.player, &"rpg_melee"), pressure)
		and arena_encounter.is_target_valid(_game.player) and level_one.is_in_group("enemies"),
		"Defeating the highest-level enemy restores the live low-level pressure without clearing the attack meter")


func _observe_native_movement(enemy: CharacterBody3D) -> bool:
	var runner := enemy.get_node_or_null("Brain") as AIBehaviorRunner
	if runner == null:
		return false
	var before := enemy.position
	for frame in range(110):
		await _ticks(1)
		if not is_instance_valid(enemy):
			return false
		if runner.get_active_node_ids().has(20) and enemy.position.distance_squared_to(before) > 0.25:
			return true
	return false


func _check_ability_traces(actor: CharacterBody3D, toggle: CheckButton) -> void:
	actor.global_position = Vector3(0.0, 0.08, 1.35)
	actor.velocity = Vector3.ZERO
	_aim(Vector3(0.0, 0.08, 3.0), actor.aim_point())
	var casts := _completed_fixture_attacks(actor)
	_check(await _wait_for_attack(actor, casts) and _visible_trace_count() == 0,
		"A real fixture attack draws no trace while the option is off")
	if not await _open_roster():
		return
	toggle.button_pressed = true
	_check(toggle.button_pressed, "The roster toggle enables enemy ability tracing")
	var trace_group: Node3D = _game._training_trace_visuals
	var trace_lifetimes := {}
	var measure_trace := func(visual: Node) -> void:
		var trace_id := visual.get_instance_id()
		var birth_frame := Engine.get_physics_frames()
		var record_exit := func() -> void:
			trace_lifetimes[trace_id] = Engine.get_physics_frames() - birth_frame
		visual.tree_exited.connect(record_exit, CONNECT_ONE_SHOT)
	trace_group.child_entered_tree.connect(measure_trace)
	await _tap(KEY_F1)

	var trace := await _wait_for_trace()
	trace_group.child_entered_tree.disconnect(measure_trace)
	if _check(is_instance_valid(trace), "An existing combat actor draws its next resolved attack"):
		var trace_id := trace.get_instance_id()
		for frame in range(140):
			if trace_lifetimes.has(trace_id):
				break
			await _ticks(1)
		var live_frames := int(trace_lifetimes.get(trace_id, -1))
		var duration_ticks := roundi(2.0 * Engine.physics_ticks_per_second)
		_check(not is_instance_valid(trace) and absi(live_frames - duration_ticks) <= 2,
			"Each trace expires after two seconds of active play (%d physics ticks)" % live_frames)

	trace = await _wait_for_trace()
	if not await _open_roster():
		return
	if _check(is_instance_valid(trace), "Another resolved attack draws another trace"):
		await _ticks(roundi(2.0 * Engine.physics_ticks_per_second) + 5)
		_check(is_instance_valid(trace), "Trace lifetime pauses while the F1 roster is open")
	toggle.button_pressed = false
	_check(not toggle.button_pressed and _visible_trace_count() == 0,
		"Turning tracing off clears the current overlays")
	await _tap(KEY_F1)
	casts = _completed_fixture_attacks(actor)
	_check(await _wait_for_attack(actor, casts) and _visible_trace_count() == 0,
		"Further attacks by the same actor leave tracing off")


func _completed_fixture_attacks(actor: CharacterBody3D) -> int:
	var count := 0
	for event: Dictionary in _game._combat_events:
		if event.kind == &"cast_end" and event.actor == actor.display_name and event.ability_id == actor.ability_loadout[0].id:
			count += 1
	return count


func _wait_for_attack(actor: CharacterBody3D, previous: int) -> bool:
	for frame in range(240):
		if _completed_fixture_attacks(actor) > previous:
			return true
		await _ticks(1)
	return false


func _wait_for_trace() -> Node:
	for frame in range(240):
		if _visible_trace_count() > 0:
			return _game._training_trace_visuals.get_child(-1)
		await _ticks(1)
	return null


func _visible_trace_count() -> int:
	var overlay: Node3D = _game._training_trace_visuals
	return overlay.get_child_count() if is_instance_valid(overlay) else 0


func _exercise_swimming_pool(arena: Node3D) -> void:
	var player: CharacterBody3D = _game.player
	var water: Node3D = arena.water_volume
	_check(player._water_volume == water, "Entering training registers the authored swimming pool")
	var surface := water.global_position
	var route: PackedVector3Array = arena.navigation_route(player.global_position, surface)
	_check(route.is_empty(), "The dry training navigation mesh excludes the pool")
	var saved_position := player.global_position
	var saved_heading := player.rotation.y
	var saved_pitch: float = player.view_pitch()
	var approach := Vector3(surface.x - 3.8, 0.04, surface.z + 0.2)
	player.place_at(approach, -PI * 0.5)
	await _ticks(5)
	var waded := false
	Input.action_press("forward")
	for _frame in range(150):
		await _ticks(1)
		var feet := player.global_position
		var torso_wet: bool = water.contains(feet + Vector3.UP * 0.76)
		waded = waded or (water.contains(feet + Vector3.UP * 0.12) and not torso_wet)
		if player._water_tint.visible:
			break
	Input.action_release("forward")
	_check(waded and player._water_tint.visible and player.global_position.y < surface.y - 1.56,
		"Walking down from the dry court progresses through wading, swimming, and underwater view")
	var depth := player.global_position.y
	Input.action_press("jump")
	await _ticks(16)
	Input.action_release("jump")
	_check(player.global_position.y > depth + 0.25, "Space swims upward from below the surface")
	player.place_at(player.global_position, PI * 0.5)
	Input.action_press("forward")
	await _ticks(130)
	Input.action_release("forward")
	_check(player.is_on_floor() and absf(player.global_position.y) < 0.05 and not player._water_tint.visible,
		"Swimming back up the ramp returns to the dry court and clears the underwater effect")
	player.place_at(saved_position, saved_heading, saved_pitch)
	await _ticks(2)


func _check_pillar_cover(arena: Node3D) -> void:
	var space := arena.get_world_3d().direct_space_state
	var clear := PhysicsRayQueryParameters3D.create(Vector3(0.0, 1.0, -5.5), Vector3(0.0, 1.0, 5.5), 1)
	_check(Arena.PILLAR_CENTERS.size() == 2 and space.intersect_ray(clear).is_empty(),
		"The two-pillar layout leaves an open center lane")
	for center: float in Arena.PILLAR_CENTERS:
		var start := Vector3(center, 0.0, -5.5)
		var finish := Vector3(center, 0.0, 5.5)
		var sight := PhysicsRayQueryParameters3D.create(start + Vector3.UP, finish + Vector3.UP, 1)
		var route: PackedVector3Array = arena.navigation_route(start, finish)
		var circles_pillar := route.size() >= 3 and route[-1].distance_to(finish) < 0.25
		var pillar := Vector2(center, 0.0)
		for index in range(1, route.size()):
			var previous := Vector2(route[index - 1].x, route[index - 1].z)
			var point := Vector2(route[index].x, route[index].z)
			var closest := Geometry2D.get_closest_point_to_segment(pillar, previous, point)
			if closest.distance_to(pillar) < Arena.PILLAR_RADIUS:
				circles_pillar = false
		_check(not space.intersect_ray(sight).is_empty() and circles_pillar,
			"The %s pillar blocks sight while leaving a complete native route around it" % ("left" if center < 0.0 else "right"))


func _check_magus_cover_strafe() -> void:
	var player: CharacterBody3D = _game.player
	var saved_position := player.global_position
	var saved_yaw := player.rotation.y
	var saved_pitch: float = player.get_node("Neck").rotation.x
	var center: float = Arena.PILLAR_CENTERS[0]
	var no_affixes: Array[String] = []
	for strafing: bool in [true, false]:
		player.place_at(Vector3(center + 3.8, 0.06, -2.35))
		var magus := Catalog.instantiate(BONEWORN_MAGUS_ID) as Enemy
		if not strafing:
			magus.strafe_while_targeting = false
		_game._prepare_training_enemy(magus, 1, "normal", no_affixes, Vector3(center, 0.07, -2.2), -1)
		magus.engage_player()
		magus._sample_perception()
		var acquired := magus._sight and magus._target == player
		player.place_at(Vector3(center, 0.06, 3.0))
		var animation := magus.get_node("Model/Visual/AnimationPlayer") as AnimationPlayer
		var matching_steps := 0
		for tick in ceili(1.25 * Engine.physics_ticks_per_second):
			await _ticks(1)
			var motion := magus.get_real_velocity().slide(Vector3.UP)
			if magus._sight or magus._target != player or motion.length_squared() < 0.04:
				continue
			var forward := -magus.global_basis.z
			var toward_player := (player.global_position - magus.global_position).slide(Vector3.UP).normalized()
			if strafing and forward.dot(toward_player) > 0.97 and animation.current_animation in [&"Walk_Left", &"Walk_Right"]:
				matching_steps += 1
			elif not strafing and forward.dot(motion.normalized()) > 0.97 and animation.current_animation == &"Walk":
				matching_steps += 1
		_check(acquired and matching_steps >= 12, "The Magus retains its target behind the pillar and %s" % (
			"faces it while using a side strafe" if strafing else "faces travel when target-relative movement is disabled"))
		magus.queue_free()
		await _ticks(2)
	player.place_at(saved_position, saved_yaw, saved_pitch)
	await _ticks(2)


func _training_enemies() -> Array[CharacterBody3D]:
	var actors: Array[CharacterBody3D] = []
	if not is_instance_valid(_game._training_actors):
		return actors
	for actor: Node in _game._training_actors.get_children():
		if actor is CharacterBody3D and actor.is_in_group("enemies"):
			actors.append(actor)
	return actors


func _on_arrival(arena: Node3D) -> bool:
	return _game.player.position.distance_squared_to(arena.spawn_position) < 0.35


func _wait_for_navigation(arena: Node3D) -> bool:
	for frame in range(180):
		if arena.navigation_map().is_valid():
			return true
		await _ticks(1)
	return false


func _aim(point: Vector3, target: Vector3) -> void:
	var direction := (target - point - Vector3.UP * 1.56).normalized()
	_game.player.place_at(point, atan2(-direction.x, -direction.z), asin(direction.y))


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(3)
	event = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	Input.parse_input_event(event)
	await _ticks(3)


func _click_menu(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)
	await _ticks(3)


func _ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS  " + description)
	else:
		_failures += 1
		push_error("FAIL  " + description)
	return condition
