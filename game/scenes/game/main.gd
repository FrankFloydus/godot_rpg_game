extends Node3D

const NATURAL_EXPEDITION_SCENE := "res://scenes/locations/natural_dungeon/natural_dungeon_preview.tscn"
const TrainingGround = preload("res://scenes/locations/training_ground/training_ground.tscn")
const TrainingRecoveryWell = preload("res://scenes/locations/training_ground/props/recovery_well/training_recovery_well.gd")
const TrainingAbilityTrace = preload("res://scenes/locations/training_ground/debug/training_ability_trace.gd")
const TrainingWeaponTrace = preload("res://scenes/locations/training_ground/debug/training_weapon_trace.gd")
const Enemy = preload("res://shared/combat/enemies/enemy.gd")
const EnemyCatalog = preload("res://script/catalogs/enemy_catalog.gd")
const EncounterPressure = preload("res://script/combat/ai/encounter_pressure.gd")
const Prop = preload("res://shared/world/props/world_prop.gd")
const Items = preload("res://script/items/items.gd")
const Inventory = preload("res://script/inventory/inventory.gd")
const Progression = preload("res://script/campaign/character_progression.gd")
const WindowPreferences = preload("res://script/services/window_preferences.gd")
const DESTROY_ITEM_DIALOG := preload("res://scenes/ui/inventory/destroy_item_dialog.tscn")
const BestiaryData = preload("res://script/catalogs/bestiary.gd")
const SaveStore = preload("res://script/save/save_store.gd")
const CharacterSlots = preload("res://script/save/character_slots.gd")
const CardCatalog = preload("res://script/catalogs/card_catalog.gd")
const CardDeck = preload("res://script/cards/card_deck.gd")
const CardCast = preload("res://scenes/items/cards/effects/card_cast.gd")
const CARD_WORLD_SPEED := 0.075
const Supplies := preload("res://script/inventory/pack_supplies.gd")
const CharacterStatistics := preload("res://script/campaign/character_statistics.gd")
const AudioService := preload("res://script/services/game_audio.gd")
const GameServices := preload("res://script/services/game_services.gd")
const HitStop := preload("res://scenes/game/hit_stop.gd")
const Pointer := preload("res://script/services/game_pointer.gd")

enum SessionMode { TITLE, CHARACTER, PRACTICE }

const COMBAT_LOG_LIMIT := 1000
const ENEMY_TARGET_RANGE := 25.0
const ENEMY_TARGET_HOLD_SECONDS := 2.0
const ENEMY_TARGET_FADE_SECONDS := 0.25
const TRAINING_SPAWN_CLEARANCE := 2.0
const TRAINING_HORDE_CLEARANCE := 7.0
const TRAINING_SPAWN_BATCH_LIMIT := 30

const WALK_KEYS := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"sprint": KEY_SHIFT, "jump": KEY_SPACE, "interact": KEY_E,
	"inventory": KEY_I, "pause": KEY_ESCAPE, "training_roster": KEY_F1, "cards": KEY_Q}

@export_group("Player Abilities")
## Ability used by a quick left-mouse tap. Leave empty for the equipped weapon's light attack.
@export var primary_ability: AbilityDefinition
## Ability released automatically when the left-mouse hold finishes charging.
## Leave empty for the equipped weapon's charged attack.
@export var charged_ability: AbilityDefinition

var player: CharacterBody3D
var hub: Node3D
var training_ground: Node3D
var inventory: Inventory
var lifetime := CharacterStatistics.new()
var hud: Control
var inventory_ui: Control
var bestiary: Control
var combat_log: Control
var training_roster: Control
var title_screen: Control
var card_screen: Control
var card_deck := CardDeck.new()
var progression := Progression.new()
var bestiary_discoveries: Dictionary[int, bool] = {}
var audio: AudioService
var unlocked := 1
var completions := 0
var save_enabled := true
var save_directory := SaveStore.SAVE_DIRECTORY
var preferences_path := WindowPreferences.PREFERENCES_PATH

@onready var _weapon_hit_stop: HitStop = $WeaponHitStop

var _rng := RandomNumberGenerator.new()
var _world: Node3D
var _modal := false
var _changing := false
var _interact_pending := false
var _updating := true
var _death_pending := false
var _hud_clock := 0.0
var _last_target: Node3D
var _enemy_target: Enemy
var _enemy_target_remaining := 0.0
var _last_hub_target := ""
var _cached_equipment: Dictionary = {}
var _session_mode := SessionMode.TITLE
var _character_slot := -1
var _character_name := ""
var _fullscreen := false
var _pause_on_focus_loss := false
var _windowed_mode := Window.MODE_WINDOWED
var _natural_expedition: Node3D
var _training_actors: Node3D
var _training_props: Node3D
var _training_trace_visuals: Node3D
var _training_weapon_trace: TrainingWeaponTrace
var _training_portal: Node3D
var _training_encounter: AIEncounter3D
var _training_encounter_rating := 1
var _training_pressure: Node
var _training_rng := RandomNumberGenerator.new()
var _training_campaign_vitals := Vector3.ZERO
var _training_campaign_stamina := 0.0
var _training_inventory: Inventory
var _training_progression: Progression
var _pending_training_weapons: Array[Dictionary] = []
var _training_weapon_serial := 0
var _combat_clock := 0.0
var _combat_events: Array[Dictionary] = []
var _card_hand_open := false
var _card_editor_open := false
var _card_original_speed := 1.0
var _queued_card := ""
var _training_card_deck: CardDeck
var _training_used_cards: Dictionary = {}
var _training_campaign_card_buffs: Dictionary = {}
var _carried_drop: Dictionary = {}


func _enter_tree() -> void:
	var services := GameServices.from_context(self)
	audio = get_node_or_null("GameAudio") as AudioService
	if services != null and audio != null:
		services.register_audio(audio)


func _ready() -> void:
	_install_inputs()
	_rng.randomize()
	_training_rng.randomize()
	get_tree().set_auto_accept_quit(false)
	_world = $ActiveWorld
	hub = $ActiveWorld/Hub
	# Main owns the editable composition. At runtime the fixtures follow their room.
	for fixture in get_tree().get_nodes_in_group(&"refuge_composition"):
		if fixture.get_parent() == self:
			fixture.reparent(hub, true)
	player = $Player
	_set_combat_location(false)
	player.light_ability_override = primary_ability
	player.heavy_ability_override = charged_ability
	player.feedback.connect(_feedback)
	player.died.connect(_schedule_death)
	player.struck.connect(_struck)
	player.weapon_hit_stop_requested.connect(_request_weapon_hit_stop)
	_weapon_hit_stop.resumed.connect(player.resume_after_weapon_hit_stop)
	_weapon_hit_stop.shortcut_received.connect(_hit_stop_shortcut)
	player.combat_event.connect(_record_combat_event)
	hud = $Interface/HUD
	hud.bind_effect_source(player)
	player.melee_direction_indicator_changed.connect(_show_melee_direction)
	inventory_ui = $Interface/Inventory
	card_screen = $Interface/Cards
	card_screen.card_played.connect(_choose_card)
	card_screen.slot_changed.connect(_equip_card)
	card_screen.close_requested.connect(_close_card_screen)
	bestiary = $Interface/Bestiary
	bestiary.back_requested.connect(_close_bestiary)
	combat_log = $Interface/CombatLog
	combat_log.back_requested.connect(_close_combat_log)
	training_roster = $Interface/TrainingRoster
	training_roster.set_enemy_spawn_limit(TRAINING_SPAWN_BATCH_LIMIT)
	training_roster.spawn_requested.connect(_spawn_training_enemy)
	training_roster.weapon_requested.connect(_request_training_weapon)
	training_roster.player_level_changed.connect(_set_training_player_level)
	training_roster.set_weapon_choices(Items.training_weapon_choices())
	training_roster.close_requested.connect(_close_training_roster)
	training_roster.ability_traces_changed.connect(_set_training_ability_traces)
	training_roster.player_weapon_traces_changed.connect(_set_training_weapon_traces)
	training_roster.melee_contact_preset_changed.connect(_set_training_melee_contact_preset)
	title_screen = $Interface/Title
	title_screen.character_selected.connect(_select_character)
	title_screen.character_created.connect(_create_character)
	title_screen.training_requested.connect(_start_training_from_title)
	title_screen.settings_requested.connect(_open_settings)
	title_screen.quit_requested.connect(_quit_without_save)
	inventory = Inventory.new()
	inventory.changed.connect(_on_inventory_changed)
	inventory.economy_event.connect(_record_economy)
	lifetime.achievement_unlocked.connect(hud.present_achievement)
	inventory.transaction_committed.connect(_on_inventory_transaction)
	inventory_ui.bind(inventory)
	inventory_ui.bind_card_deck(card_deck)
	inventory_ui.bind_progression(progression)
	inventory_ui.attributes_changed.connect(_on_attributes_changed)
	inventory_ui.closed.connect(_close_inventory_menu)
	inventory_ui.item_drop_requested.connect(_request_inventory_disposal)
	hud.statistics_requested.connect(_open_lifetime_statistics)
	hud.achievements_requested.connect(_open_achievements)
	hud.resume_requested.connect(_resume)
	hud.quit_requested.connect(_save_and_quit)
	hud.settings_requested.connect(_open_settings)
	hud.settings_back_requested.connect(_close_settings)
	hud.bestiary_requested.connect(_open_bestiary)
	hud.combat_log_requested.connect(_open_combat_log)
	hud.cards_requested.connect(_open_cards_from_pause)
	hud.fullscreen_changed.connect(_set_fullscreen)
	hud.pause_on_focus_loss_toggled.connect(_set_pause_on_focus_loss)
	hud.directional_charge_toggled.connect(_set_directional_charge)
	var fullscreen_default := get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if save_enabled:
		var legacy_fullscreen: Variant = SaveStore.load_game(save_directory).get("fullscreen", fullscreen_default)
		if legacy_fullscreen is bool:
			fullscreen_default = legacy_fullscreen
		fullscreen_default = WindowPreferences.load_fullscreen(preferences_path, fullscreen_default)
		_pause_on_focus_loss = WindowPreferences.load_pause_on_focus_loss(preferences_path)
		player.directional_charge_enabled = WindowPreferences.load_directional_charge(preferences_path)
	_apply_fullscreen(fullscreen_default)
	player.place_at(Vector3(-2.5, hub.spawn_position.y, 10.0), 0.108, -0.01)
	hud.set_world_visible(false)
	_suspend()
	_show_title()


func _show_title() -> void:
	hud.hide_menu()
	var characters: Array[Dictionary] = []
	if save_enabled:
		characters = CharacterSlots.list_slots(save_directory)
	title_screen.present(characters)


func _select_character(slot: int) -> void:
	if _session_mode != SessionMode.TITLE or not save_enabled:
		return
	var saved := CharacterSlots.load_slot(save_directory, slot)
	if saved.is_empty():
		title_screen.show_roster_error("Could not read this character's checkpoint.")
		return
	var saved_inventory: Variant = saved.get("inventory", {})
	if not saved_inventory is Dictionary or not inventory.restore_data(saved_inventory):
		title_screen.show_roster_error("Could not restore this character's inventory. The checkpoint was kept.")
		return
	_character_slot = slot
	_character_name = String(saved.get("character_name", "Wanderer"))
	_begin_campaign(SessionMode.CHARACTER, saved)


func _create_character(slot: int, character_name: String) -> void:
	if (_session_mode != SessionMode.TITLE or slot < 0 or slot >= CharacterSlots.SLOT_COUNT
			or not CharacterSlots.valid_name(character_name)):
		return
	if save_enabled and not CharacterSlots.load_slot(save_directory, slot).is_empty():
		return
	_character_slot = slot
	_character_name = character_name.strip_edges()
	_begin_campaign(SessionMode.CHARACTER, {})


func _start_training_from_title() -> void:
	if _session_mode == SessionMode.TITLE:
		_begin_campaign(SessionMode.PRACTICE, {}, true)


func _begin_campaign(mode: SessionMode, saved: Dictionary, start_in_training := false) -> void:
	_session_mode = mode
	lifetime.restore(saved.get("lifetime", {}))
	title_screen.close()
	hud.hide_menu()
	hud.set_world_visible(true)
	if saved.is_empty():
		inventory.grant_gold(30)
		inventory.equip_starter(Items.starter_weapon())
		_restock()
	else:
		_restore(saved)
	player.set_character_progression(progression)
	inventory_ui.refresh_progression()
	player.update_equipment(inventory.equipment)
	_cached_equipment = inventory.equipment.duplicate(true)
	player.restore_full()
	if saved.has("life"):
		player.life = clampf(float(saved.life), 1.0, player.stats.max_health)
		player.mana = clampf(float(saved.get("mana", player.stats.max_mana)), 0.0, player.stats.max_mana)
		player.ward = clampf(float(saved.get("ward", player.stats.ward)), 0.0, player.stats.ward)
		player.restore_stamina(float(saved.get("stamina", player.max_stamina())))
	if start_in_training:
		_enter_training_ground()
	else:
		player.place_at(hub.spawn_position)
		audio.set_zone(&"hub")
	_updating = false
	_resume()
	_update_hud()


func _install_inputs() -> void:
	for action in WALK_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		if InputMap.action_get_events(action).is_empty():
			var event := InputEventKey.new()
			event.physical_keycode = WALK_KEYS[action]
			InputMap.action_add_event(action, event)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_natural_expedition):
		return
	if is_instance_valid(training_roster) and training_roster.is_open() \
			and (event.is_action_pressed("pause") or _logical_menu_key_pressed(event, KEY_ESCAPE)) \
			and training_roster.dismiss_enemy_quantity():
		get_viewport().set_input_as_handled()
		return
	if not _card_hand_open and not _card_editor_open:
		return
	if (event.is_action_pressed("cards") or _logical_menu_key_pressed(event, KEY_Q)
			or event.is_action_pressed("pause") or _logical_menu_key_pressed(event, KEY_ESCAPE)):
		_close_card_screen()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_natural_expedition):
		return
	if _card_hand_open or _card_editor_open:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("cards") or _logical_menu_key_pressed(event, KEY_Q):
		if not _modal and not _changing and not _death_pending:
			_open_card_screen()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		player.look(event)
		return
	if event.is_action_pressed("pause") or _logical_menu_key_pressed(event, KEY_ESCAPE):
		if combat_log.is_open():
			_close_combat_log()
		elif training_roster.is_open():
			_close_training_roster()
		elif bestiary.is_open():
			bestiary.back()
		elif inventory_ui.is_open():
			inventory_ui.close()
		elif hud.is_menu_open():
			hud.back_from_menu()
		elif _session_mode != SessionMode.TITLE:
			_suspend()
			hud.open_pause()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("training_roster") and is_instance_valid(training_ground):
		if training_roster.is_open():
			_close_training_roster()
		elif not _modal and not _changing and not _death_pending:
			_suspend()
			training_roster.present()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		if inventory_ui.is_open():
			inventory_ui.close()
		elif not _modal:
			_open_inventory("inventory")
		get_viewport().set_input_as_handled()
		return
	if _modal or _changing:
		return
	if event.is_action_pressed("interact"):
		_interact_pending = true


func _logical_menu_key_pressed(event: InputEvent, key: Key) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != key:
		return false
	# Some Windows input providers give logical shortcuts an absent or Pause scancode.
	return event.physical_keycode == 0 or event.physical_keycode == KEY_PAUSE


func _request_weapon_hit_stop(seconds: float) -> void:
	if not (_modal or _changing or _death_pending or _card_hand_open) and player.gameplay_enabled:
		_weapon_hit_stop.request(seconds)


func _hit_stop_shortcut(event: InputEvent) -> void:
	if (event.is_action_pressed("pause") or _logical_menu_key_pressed(event, KEY_ESCAPE)
			or event.is_action_pressed("cards") or _logical_menu_key_pressed(event, KEY_Q)
			or event.is_action_pressed("inventory")
			or (is_instance_valid(training_ground) and event.is_action_pressed("training_roster"))):
		_weapon_hit_stop.cancel()
		_unhandled_input(event)


func _physics_process(delta: float) -> void:
	if is_instance_valid(_natural_expedition) or not is_instance_valid(hud):
		return
	if not _carried_drop.is_empty():
		_drop_carried_item()
	if _changing or _death_pending:
		return
	for request in _pending_training_weapons:
		_drop_training_weapon(request.choice_id, request.item_level)
	_pending_training_weapons.clear()
	if _modal:
		return
	hud.set_stamina(player.stamina, player.max_stamina(), player.guard_is_held(),
		player.is_blocking(), player.attack_charge_fraction())
	if is_instance_valid(training_ground):
		_combat_clock += delta
		player.card_effects.advance(delta)
		if not _queued_card.is_empty():
			var card_id := _queued_card
			_queued_card = ""
			var card: CardDefinition = CardCatalog.record(card_id)
			if card != null and not player.is_stunned():
				_training_used_cards[card_id] = true
				CardCast.play(card, player, _training_actors, _enemy_target)
				var sound := card.use_cue
				if sound == null:
					audio.cue(CardCatalog.default_use_sound(card))
				else:
					audio.play_sound(sound)
				hud.notify(card.display_name)
	if _card_hand_open:
		player._tick_ailments(delta)
		return
	_update_enemy_target(delta)
	_hud_clock -= delta
	if _hud_clock <= 0.0 or _interact_pending:
		_hud_clock = 0.085
		_update_hud()
		_update_interactions()
	if _interact_pending:
		_interact_pending = false
		if not player.is_stunned():
			_interact()


func _update_enemy_target(delta: float) -> void:
	if not player.combat_enabled or not player.gameplay_enabled:
		_clear_enemy_target()
		return
	var aim: Transform3D = player.get_aim_transform()
	var end := aim.origin - aim.basis.z * ENEMY_TARGET_RANGE
	var query := PhysicsRayQueryParameters3D.create(aim.origin, end,
		Enemy.WORLD_LAYER | Enemy.ENEMY_LAYER, [player.get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var enemy := hit.get("collider") as Enemy
	if _can_show_enemy(enemy, aim.origin):
		_enemy_target = enemy
		_enemy_target_remaining = ENEMY_TARGET_HOLD_SECONDS
	elif is_instance_valid(_enemy_target) and _can_show_enemy(_enemy_target, aim.origin):
		if _enemy_target.targets_player_in_combat():
			_enemy_target_remaining = ENEMY_TARGET_HOLD_SECONDS
		else:
			_enemy_target_remaining -= delta
			if _enemy_target_remaining <= 0.0 or not _within_enemy_target_angle(_enemy_target, aim):
				_clear_enemy_target()
				return
	else:
		_clear_enemy_target()
		return
	var tint: Color = Enemy.RARITY_COLORS.get(_enemy_target.rarity, Color("#eeeae4"))
	var opacity := clampf(_enemy_target_remaining / ENEMY_TARGET_FADE_SECONDS, 0.0, 1.0)
	hud.set_enemy_target(_enemy_target.display_name, _enemy_target.health / _enemy_target.max_health,
		_enemy_target.stun_buildup_fraction(), tint, opacity)


func _can_show_enemy(enemy: Enemy, origin: Vector3) -> bool:
	return is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_queued_for_deletion() \
		and enemy.health > 0.0 and enemy.max_health > 0.0 \
		and origin.distance_squared_to(enemy.aim_point()) <= ENEMY_TARGET_RANGE * ENEMY_TARGET_RANGE


func _within_enemy_target_angle(enemy: Enemy, aim: Transform3D) -> bool:
	var offset: Vector3 = enemy.aim_point() - aim.origin
	var forward := -aim.basis.z
	return Vector2(forward.x, forward.z).dot(Vector2(offset.x, offset.z)) >= 0.0


func _clear_enemy_target() -> void:
	_enemy_target = null
	_enemy_target_remaining = 0.0
	hud.clear_enemy_target()


func _update_interactions() -> void:
	var aim: Transform3D = player.get_aim_transform()
	var origin := aim.origin
	var direction := -aim.basis.z
	_last_hub_target = ""
	if is_instance_valid(training_ground):
		_set_world_target(_pick_prop(origin, direction,
			_training_props.get_children() + training_ground.recovery_wells))
		if is_instance_valid(_last_target):
			hud.set_prompt("E   " + _last_target.text, _last_target.tint)
		else:
			hud.set_prompt("")
		return
	_set_world_target(null)
	_last_hub_target = hub.active_interaction(origin, direction, 4.0)
	var label: String = {"vendor": "Trade with the Merchant", "blacksmith": "Speak to the Blacksmith",
		"training_portal": "Enter Training Ground",
		"natural_expedition_portal": "Explore Natural Expeditions",
		"stash": "Open Stash"}.get(_last_hub_target, "")
	hud.set_prompt("E   " + label if not label.is_empty() else "")


func _set_world_target(target: Node3D) -> void:
	if _last_target == target:
		return
	if is_instance_valid(_last_target) and _last_target.has_method("set_targeted"):
		_last_target.set_targeted(false)
	_last_target = target
	if is_instance_valid(target) and target.has_method("set_targeted"):
		target.set_targeted(true)


func _pick_prop(origin: Vector3, direction: Vector3, props: Array[Node]) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	for candidate in props:
		if candidate.is_queued_for_deletion() or not candidate.pick_available():
			continue
		var anchors: PackedVector3Array = (candidate.loot_aim_points() if candidate.has_method("loot_aim_points")
			else PackedVector3Array([candidate.interaction_point]))
		for anchor in anchors:
			var point: Vector3 = candidate.global_position + anchor
			var offset := point - origin
			var depth := direction.dot(offset)
			if depth < 0.25 or depth > 4.8:
				continue
			var distance := (offset - direction * depth).length()
			if distance > candidate.margin:
				continue
			var score := distance + depth * 0.045
			if score >= best_score:
				continue
			var ray := PhysicsRayQueryParameters3D.create(origin, point, 1)
			if candidate is StaticBody3D:
				ray.exclude = [candidate.get_rid()]
			if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
			best = candidate
			best_score = score
	return best


func _interact() -> void:
	if _modal:
		return
	if is_instance_valid(training_ground):
		if _last_target == _training_portal:
			_leave_training_ground()
		elif _last_target is TrainingRecoveryWell:
			if _last_target.restores_mana:
				player.mana = player.stats.max_mana
			else:
				player.heal(player.stats.max_health)
			hud.notify(_last_target.resource_label() + " refilled")
			_update_hud()
		elif is_instance_valid(_last_target):
			_pickup(_last_target)
		return
	match _last_hub_target:
		"vendor":
			_open_inventory("vendor")
		"blacksmith":
			_open_inventory("smith")
		"stash":
			_open_inventory("stash")
		"training_portal":
			_enter_training_ground()
		"natural_expedition_portal":
			_enter_natural_expedition()


func _suspend() -> void:
	_weapon_hit_stop.cancel()
	_close_card_hand(false)
	_modal = true
	_interact_pending = false
	player.gameplay_enabled = false
	player.velocity = Vector3.ZERO
	_set_world_target(null)
	_clear_enemy_target()
	hud.set_gameplay(false)
	Pointer.set_gameplay_aim(false)
	_set_encounters_enabled(false)


func _resume() -> void:
	_modal = false
	player.gameplay_enabled = true
	hud.set_gameplay(true)
	Pointer.set_gameplay_aim(true)
	_set_encounters_enabled(true)


func _set_encounters_enabled(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_training_actors):
		_training_actors.process_mode = mode


func _enter_natural_expedition() -> void:
	if _changing or _modal or _session_mode != SessionMode.CHARACTER \
			or is_instance_valid(_natural_expedition) or is_instance_valid(training_ground):
		return
	var scene := load(NATURAL_EXPEDITION_SCENE) as PackedScene
	if scene == null:
		hud.notify("Could not open Natural Expeditions")
		return
	_changing = true
	_natural_expedition = scene.instantiate() as Node3D
	_natural_expedition.set("embedded", true)
	_natural_expedition.connect(&"exit_requested", _leave_natural_expedition, CONNECT_DEFERRED)
	_suspend()
	$Interface.hide()
	player.hide()
	_world.remove_child(hub)
	_world.add_child(_natural_expedition)
	audio.cue("portal")
	_changing = false


func _leave_natural_expedition() -> void:
	if not is_instance_valid(_natural_expedition):
		return
	_changing = true
	_world.remove_child(_natural_expedition)
	_natural_expedition.queue_free()
	_natural_expedition = null
	_world.add_child(hub)
	player.show()
	player.camera.make_current()
	$Interface.show()
	_last_hub_target = ""
	hud.set_prompt("")
	_resume()
	audio.cue("portal")
	_update_hud()
	_changing = false


func _enter_training_ground() -> void:
	if _changing or is_instance_valid(training_ground) or is_instance_valid(_natural_expedition):
		return
	_changing = true
	var starting_equipment: Array[Dictionary]
	if _session_mode == SessionMode.PRACTICE:
		starting_equipment = [
			{"item": Items.training_weapon_item("penitent_flail", "training_starter_flail"), "slot": "main_hand"},
			{"item": Items.training_weapon_item("sealed_tower_shield", "training_starter_shield"), "slot": "off_hand"},
		]
	else:
		starting_equipment = inventory.save_data().equipment
	_training_inventory = Inventory.new()
	if not _training_inventory.restore_data({"equipment": starting_equipment}):
		_training_inventory = null
		_changing = false
		_feedback("Could not prepare the practice inventory", "error")
		return
	_training_inventory.changed.connect(_on_inventory_changed)
	_training_campaign_vitals = Vector3(player.life, player.mana, player.ward)
	_training_campaign_stamina = player.stamina
	_training_progression = Progression.new()
	_training_progression.restore(progression.snapshot())
	player.set_character_progression(_training_progression)
	training_roster.set_player_level(_training_progression.level)
	inventory_ui.bind(_training_inventory)
	inventory_ui.bind_progression(_training_progression, true)
	var equipment := _training_inventory.equipment
	player.update_equipment(equipment)
	_cached_equipment = equipment.duplicate(true)
	_training_weapon_serial = 0
	_world.remove_child(hub)
	training_ground = TrainingGround.instantiate()
	training_ground.name = "TrainingGround"
	_world.add_child(training_ground)
	player.set_water_volume(training_ground.water_volume)
	_training_props = Node3D.new()
	_training_props.name = "TrainingProps"
	training_ground.add_child(_training_props)
	_training_portal = Prop.new()
	_training_portal.name = "ReturnPortal"
	_training_portal.position = training_ground.return_portal_position
	_training_portal.rotation.y = PI
	_training_portal.setup({"kind": "portal", "show_world_label": true})
	_training_props.add_child(_training_portal)
	_begin_training_cards()
	_reset_training_combat()
	training_roster.reset_melee_contact_preset()
	_set_combat_location(true, true)
	player.place_at(training_ground.spawn_position, training_ground.spawn_yaw)
	player.restore_full()
	audio.set_zone(&"training")
	audio.cue("portal")
	hud.set_prompt("")
	_update_hud()
	_changing = false


func _leave_training_ground() -> void:
	if _session_mode == SessionMode.PRACTICE:
		_set_combat_location(false)
		_changing = true
		get_tree().reload_current_scene()
		return
	_changing = true
	_end_training_cards()
	player.set_water_volume(null)
	_world.remove_child(training_ground)
	training_ground.queue_free()
	training_ground = null
	_training_actors = null
	player.ability_actor_space = null
	_training_props = null
	_training_trace_visuals = null
	_training_weapon_trace = null
	player.set("weapon_trace", Callable())
	_training_portal = null
	_training_encounter = null
	_training_pressure = null
	_last_target = null
	_world.add_child(hub)
	_set_combat_location(false)
	_pending_training_weapons.clear()
	inventory_ui.bind(inventory)
	inventory_ui.bind_progression(progression)
	_training_inventory = null
	_training_progression = null
	player.set_character_progression(progression)
	var equipment: Dictionary = inventory.equipment
	player.update_equipment(equipment)
	_cached_equipment = equipment.duplicate(true)
	var arrival: Vector3 = hub.training_arrival_position()
	player.place_at(arrival, atan2(arrival.x, arrival.z))
	player.restore_full()
	player.life = clampf(_training_campaign_vitals.x, 1.0, player.stats.max_health)
	player.mana = clampf(_training_campaign_vitals.y, 0.0, player.stats.max_mana)
	player.ward = clampf(_training_campaign_vitals.z, 0.0, player.stats.ward)
	player.restore_stamina(_training_campaign_stamina)
	audio.set_zone("hub")
	audio.cue("portal")
	hud.set_prompt("")
	_update_hud()
	_changing = false


func _reset_training_combat() -> void:
	_clear_enemy_target()
	_reset_training_cards()
	if is_instance_valid(_training_actors):
		training_ground.remove_child(_training_actors)
		_training_actors.queue_free()
	_training_actors = Node3D.new()
	_training_actors.name = "TrainingActors"
	training_ground.add_child(_training_actors)
	player.ability_actor_space = _training_actors
	_training_trace_visuals = Node3D.new()
	_training_trace_visuals.name = "AbilityTraces"
	_training_actors.add_child(_training_trace_visuals)
	_training_weapon_trace = TrainingWeaponTrace.new()
	_training_weapon_trace.name = "PlayerWeaponTraces"
	_training_actors.add_child(_training_weapon_trace)
	_set_training_weapon_traces(training_roster.player_weapon_traces_enabled())
	_training_encounter_rating = 1
	_training_encounter = Enemy.create_ai_encounter(_training_encounter_rating, player)
	_training_encounter.name = "TrainingEncounter"
	_training_actors.add_child(_training_encounter)
	_training_pressure = EncounterPressure.new()
	_training_pressure.name = "TrainingPressure"
	_training_pressure.configure(player, _training_encounter_rating)
	_training_actors.add_child(_training_pressure)


func _close_training_roster() -> void:
	if training_roster.is_open():
		training_roster.close()
		_resume()


func _set_training_player_level(level: int) -> void:
	if _training_progression == null or _training_progression.level == level:
		return
	_training_progression = Progression.for_training(level)
	player.set_character_progression(_training_progression)
	inventory_ui.bind_progression(_training_progression, true)
	player.restore_full()
	_update_hud()


func _request_training_weapon(choice_id: String) -> void:
	if not training_roster.is_open() or not is_instance_valid(_training_props):
		return
	_pending_training_weapons.append({
		"choice_id": choice_id,
		"item_level": training_roster.selected_weapon_item_level(),
	})


func _drop_training_weapon(choice_id: String, item_level: int) -> void:
	var item := Items.training_weapon_item(choice_id, "training_weapon_%d" % _training_weapon_serial,
		item_level, _training_rng, float(player.stats.loot_rarity))
	if item.is_empty():
		return
	var point: Vector3 = training_ground.weapon_drop_point(player.global_position,
		-player.global_basis.z, _training_props.get_children())
	if not point.is_finite():
		var message := "No clear spot for a practice weapon"
		training_roster.set_spawn_status(message)
		_feedback(message, "error")
		return
	_training_weapon_serial += 1
	var prop := _make_prop({"kind": "loot", "category": "item", "item": item, "label_height": 0.48},
		_training_props.to_local(point), _training_props)
	prop.animate_drop()
	if item.get("unidentified", false):
		var seal_point: Vector3 = training_ground.weapon_drop_point(player.global_position,
			-player.global_basis.z, _training_props.get_children())
		var seal := Supplies.unveiling_scroll()
		seal.id = "practice_seal_%d" % _training_weapon_serial
		if seal_point.is_finite():
			var supply := _make_prop({"kind": "loot", "category": "item", "item": seal, "label_height": 0.38},
				_training_props.to_local(seal_point), _training_props)
			supply.animate_drop()
		else:
			_training_inventory.add_item(seal)
	training_roster.set_spawn_status("Dropped %s" % Items.visible_name(item))


func _set_training_ability_traces(enabled: bool) -> void:
	if not is_instance_valid(_training_actors):
		return
	var trace := Callable(self, "_draw_training_ability_trace") if enabled else Callable()
	for actor: Node in _training_actors.get_children():
		if actor is Enemy:
			actor.set_ability_trace(trace)
	if not enabled:
		for visual: Node in _training_trace_visuals.get_children():
			_training_trace_visuals.remove_child(visual)
			visual.queue_free()


func _draw_training_ability_trace(data: Dictionary) -> void:
	if is_instance_valid(_training_trace_visuals) and training_roster.ability_traces_enabled():
		TrainingAbilityTrace.draw(_training_trace_visuals, data)


func _set_training_weapon_traces(enabled: bool) -> void:
	var visual := _training_weapon_trace
	if not is_instance_valid(visual):
		return
	player.set("weapon_trace", visual.draw_box if enabled else Callable())
	if not enabled:
		visual.clear()


func _set_training_melee_contact_preset(stops_on_static_world: bool, uses_refuge_sweep: bool) -> void:
	if is_instance_valid(training_ground):
		_set_combat_location(true, stops_on_static_world, uses_refuge_sweep)


func _spawn_training_enemy(archetype_id: int, amount := 1, horde_rush := false) -> void:
	if not training_roster.is_open() or not is_instance_valid(training_ground):
		return
	if not EnemyCatalog.ARCHETYPES.has(archetype_id) or amount < 1:
		return
	var enemy_level: int = training_roster.selected_level()
	var rarity: String = training_roster.selected_rarity()
	var selected_affixes: Array[String] = training_roster.selected_affixes()
	var requested := mini(amount, TRAINING_SPAWN_BATCH_LIMIT)
	var occupied := _occupied_training_enemy_positions()
	var clearance := TRAINING_HORDE_CLEARANCE if horde_rush else TRAINING_SPAWN_CLEARANCE
	var spawned := 0
	var enemy: CharacterBody3D
	for index in requested:
		var point: Vector3 = training_ground.random_enemy_spawn_point(player.global_position, occupied, clearance)
		if not point.is_finite():
			break
		enemy = EnemyCatalog.instantiate(archetype_id)
		_prepare_training_enemy(enemy, enemy_level, rarity, selected_affixes, point, -1 if horde_rush else 0)
		if horde_rush:
			enemy.engage_player()
		occupied.append(point)
		spawned += 1
	if spawned == 0:
		training_roster.set_spawn_status("No clear enemy spawn point")
		return
	_refresh_training_encounter_rating()
	if requested == 1:
		var tuning: Dictionary = enemy.combat_tuning_summary()
		training_roster.set_spawn_status("%s · Level %d · %.1f Life · %.1f Attack Damage · %.2f m/s" % [
			enemy.display_name, tuning.level, tuning.life, tuning.attack_damage, tuning.move_speed,
		])
	elif spawned == requested:
		training_roster.set_spawn_status("Spawned %d × %s · Level %d" % [spawned, enemy.display_name, enemy_level])
	else:
		training_roster.set_spawn_status("Spawned %d of %d × %s · No more clear spawn points" % [
			spawned, requested, enemy.display_name,
		])


func _prepare_training_enemy(enemy: CharacterBody3D, enemy_level: int, rarity: String,
		selected_affixes: Array[String], point: Vector3, pack := 0) -> void:
	enemy.setup(player, enemy_level, rarity, _training_rng, Callable(training_ground, "navigation_route"),
		BestiaryData.combat_ability, selected_affixes)
	enemy.configure_encounter(pack, false, 16.0)
	enemy.configure_ai(_training_encounter, _training_pressure)
	if training_roster.ability_traces_enabled():
		enemy.set_ability_trace(_draw_training_ability_trace)
	enemy.died.connect(_training_enemy_died)
	enemy.combat_event.connect(_record_combat_event)
	if enemy.has_signal("summon_requested"):
		enemy.summon_requested.connect(_training_legate_summoned)
	if enemy.has_method("configure_revival"):
		enemy.configure_revival(_find_training_corpse, _revive_training_corpse)
	enemy.position = _training_actors.to_local(point)
	_training_actors.add_child(enemy)


func _training_legate_summoned(caster: Node3D) -> void:
	var level := int(caster.enemy_level)
	var occupied := _occupied_training_enemy_positions()
	for index in 3:
		var point: Vector3 = training_ground.random_enemy_spawn_point(player.global_position,
			occupied, TRAINING_SPAWN_CLEARANCE)
		if not point.is_finite():
			point = caster.global_position + Vector3(0, 0, -1.15).rotated(Vector3.UP, TAU * index / 3.0)
		var recruit := EnemyCatalog.instantiate(EnemyCatalog.pick_archetype(level, _training_rng))
		if recruit == null:
			break
		var chosen_affixes: Array[String] = []
		_prepare_training_enemy(recruit, level, _legate_rarity(index, _training_rng), chosen_affixes, point)
		occupied.append(point)
	_refresh_training_encounter_rating()


func _find_training_corpse(caster: Node3D, radius: float) -> Node3D:
	var nearest: Node3D
	var distance := radius * radius
	for actor in _training_actors.get_children():
		if not actor is Enemy or not actor.can_be_raised() or actor.has_meta("raised_from_corpse"):
			continue
		var weight: float = actor.global_position.distance_squared_to(caster.global_position)
		if weight < distance and caster.can_reach_corpse(actor):
			distance = weight
			nearest = actor
	return nearest


func _revive_training_corpse(_caster: Node3D, corpse: Node3D) -> bool:
	if not is_instance_valid(corpse) or not corpse.can_be_raised() or corpse.has_meta("raised_from_corpse"):
		return false
	var enemy := EnemyCatalog.instantiate(int(corpse.archetype_id))
	if enemy == null:
		return false
	enemy.set_meta("raised_from_corpse", true)
	_prepare_training_enemy(enemy, int(corpse.enemy_level), String(corpse.rarity), corpse.affixes, corpse.global_position)
	corpse.queue_free()
	return true


func _occupied_training_enemy_positions() -> Array[Vector3]:
	var occupied: Array[Vector3] = []
	for actor in _training_actors.get_children():
		if actor is CharacterBody3D and actor.is_in_group("enemies"):
			occupied.append(actor.global_position)
	return occupied


func _training_enemy_died(enemy: CharacterBody3D) -> void:
	_refresh_training_encounter_rating()
	player.on_kill()
	player.present_nearby_enemy_death(enemy)
	if player.global_position.distance_squared_to(enemy.global_position) <= 144.0:
		_record_combat_pressure(2.5)
	audio.cue("kill")


func _refresh_training_encounter_rating() -> void:
	var rating := 1
	for actor in _training_actors.get_children():
		if actor is Enemy and actor.is_in_group("enemies"):
			rating = maxi(rating, actor.enemy_level)
	if rating == _training_encounter_rating:
		return
	_training_encounter_rating = rating
	Enemy.apply_encounter_attack_rating(_training_encounter, rating)
	_training_pressure.set_encounter_rating(rating)


func _open_inventory(mode: String) -> void:
	_suspend()
	inventory_ui.open(mode)


func _close_inventory_menu() -> void:
	_resume()


func _can_edit_cards() -> bool:
	return (_session_mode != SessionMode.TITLE and not is_instance_valid(training_ground)
		and is_instance_valid(hub) and hub.is_inside_tree())


func _request_inventory_disposal(source: String, id: StringName) -> void:
	var inventory_owner := _active_inventory()
	var item := inventory_owner.get_item(id)
	if item.is_empty() or source not in ["equipment", "bag"]:
		return
	if is_instance_valid(training_ground):
		if _carried_drop.is_empty():
			_carried_drop = {"owner": inventory_owner, "source": source, "id": id}
		return
	var confirmation := DESTROY_ITEM_DIALOG.instantiate() as ConfirmationDialog
	confirmation.dialog_text = "Destroy %s? This permanently removes the item." % Items.visible_name(item)
	confirmation.confirmed.connect(func() -> void:
		if not inventory_owner.take_item(source, id).is_empty():
			audio.cue("loot")
		confirmation.queue_free())
	confirmation.canceled.connect(confirmation.queue_free)
	inventory_ui.add_child(confirmation)
	confirmation.popup_centered.call_deferred()


func _drop_carried_item() -> void:
	var request := _carried_drop
	_carried_drop = {}
	var inventory_owner: Inventory = request.owner
	if inventory_owner != _active_inventory() or not is_instance_valid(training_ground):
		return
	var direction: Vector3 = -player.global_basis.z
	var point: Vector3 = training_ground.weapon_drop_point(player.global_position, direction, _training_props.get_children())
	if not point.is_finite():
		_feedback("There is no clear space to drop that item", "error")
		return
	var item := inventory_owner.take_item(request.source, request.id)
	if item.is_empty():
		return
	var data := {"kind": "loot", "category": "item", "item": item, "dropped_by_player": true}
	match item.get("supply_kind", ""):
		"material":
			data.category = "material"
			data.id = item.supply_id
			data.quantity = maxi(1, int(item.get("quantity", 1)))
		"treasure_key":
			data.category = "key"
	var prop := _make_prop(data, _training_props.to_local(point), _training_props)
	prop.animate_drop()
	audio.place_item(item)


func _begin_training_cards() -> void:
	_training_campaign_card_buffs = player.card_effects.snapshot()
	_training_card_deck = CardDeck.new()
	for id: String in CardCatalog.CARDS:
		_training_card_deck.unlock(id, true)
	_training_card_deck.equipped.assign(card_deck.equipped)
	inventory_ui.bind_card_deck(_training_card_deck)
	training_roster.bind_card_deck(_training_card_deck)


func _reset_training_cards(buffs: Dictionary = {}) -> void:
	_training_used_cards.clear()
	_queued_card = ""
	if _card_hand_open:
		_close_card_hand(false)
		if not _modal:
			_resume()
	player.card_effects.restore(buffs)


func _end_training_cards() -> void:
	_reset_training_cards(_training_campaign_card_buffs)
	_training_campaign_card_buffs.clear()
	training_roster.bind_card_deck(null)
	_training_card_deck = null
	inventory_ui.bind_card_deck(card_deck)


func _active_card_loadout() -> Array:
	return _training_card_deck.equipped if _training_card_deck != null else []


func _remaining_cards() -> Array[String]:
	var remaining: Array[String] = []
	for id: String in _active_card_loadout():
		if not id.is_empty() and not _training_used_cards.has(id) and CardCatalog.CARDS.has(id):
			remaining.append(id)
	return remaining


func _open_card_screen() -> void:
	if _session_mode == SessionMode.TITLE or player.is_stunned():
		return
	if _training_card_deck == null:
		_suspend()
		_card_editor_open = true
		card_screen.show_loadout(card_deck.owned, card_deck.equipped)
		return
	if not _queued_card.is_empty():
		return
	var cards := _remaining_cards()
	if cards.is_empty():
		var equipped := _active_card_loadout().any(func(id: String) -> bool: return not id.is_empty())
		hud.notify("All training cards are spent until the arena resets" if equipped else "Equip cards in F1 → Cards")
		return
	_card_original_speed = Engine.time_scale
	Engine.time_scale *= CARD_WORLD_SPEED
	_card_hand_open = true
	_interact_pending = false
	player.gameplay_enabled = false
	player.velocity = Vector3.ZERO
	hud.set_gameplay(false)
	hud.set_card_hand_open(true)
	Pointer.set_gameplay_aim(false)
	card_screen.show_hand(cards)


func _open_cards_from_pause() -> void:
	hud.hide_menu()
	if _training_card_deck != null:
		_card_editor_open = true
		card_screen.show_loadout(_training_card_deck.owned, _training_card_deck.equipped, true, "", "Training Deck")
		return
	_resume()
	_open_card_screen()


func _close_card_screen() -> void:
	if _card_editor_open:
		_card_editor_open = false
		card_screen.dismiss()
		_resume()
	else:
		_close_card_hand(true)


func _close_card_hand(restore_controls: bool) -> void:
	if not _card_hand_open:
		return
	Engine.time_scale = _card_original_speed
	_card_hand_open = false
	hud.set_card_hand_open(false)
	if is_instance_valid(card_screen):
		card_screen.dismiss()
	if restore_controls and not _modal and not _death_pending:
		player.gameplay_enabled = true
		hud.set_gameplay(true)
		Pointer.set_gameplay_aim(true)


func _equip_card(slot: int, id: String) -> void:
	if not _card_editor_open:
		return
	if _training_card_deck != null:
		if _training_card_deck.equip(slot, id):
			card_screen.show_loadout(_training_card_deck.owned, _training_card_deck.equipped, false, "", "Training Deck")
	elif _can_edit_cards() and card_deck.equip(slot, id):
		card_screen.show_loadout(card_deck.owned, card_deck.equipped)


func _choose_card(id: String) -> void:
	if not _card_hand_open or _death_pending or player.is_stunned() or not _queued_card.is_empty():
		return
	if not _remaining_cards().has(id):
		return
	_queued_card = id
	_close_card_hand(true)


func _legate_rarity(index: int, rng: RandomNumberGenerator) -> String:
	if index == 0:
		return "rare"
	return "magic" if rng.randf() < 0.42 else "normal"


func _set_combat_location(enabled: bool, stops_on_static_world := false, uses_refuge_sweep := false) -> void:
	player.melee_stops_on_static_world = stops_on_static_world
	player.melee_uses_refuge_sweep = uses_refuge_sweep
	player.combat_enabled = enabled


func _make_prop(data: Dictionary, point: Vector3, container: Node3D) -> Node3D:
	var prop := Prop.new()
	prop.position = point
	prop.setup(data)
	container.add_child(prop)
	return prop


func _restock() -> void:
	var offers := Items.roll_vendor(maxi(1, unlocked - 1), _rng, 7)
	for index in 3:
		var seal := Supplies.unveiling_scroll()
		seal.id = "seal_%d_%d" % [_rng.randi(), index]
		offers.append(seal)
	inventory.set_vendor_items(offers)


func _pickup(prop: Node3D) -> void:
	if prop.is_queued_for_deletion():
		return
	var data: Dictionary = prop.payload
	var inventory_owner := _active_inventory()
	var added := true
	var picked_item: Dictionary
	if data.get("item") is Dictionary:
		picked_item = data.item
		added = inventory_owner.add_item(picked_item)
	elif data.category == "material":
		picked_item = Supplies.material(String(data.id))
		added = inventory_owner.add_material(String(data.id), int(data.get("quantity", 1)))
	else:
		return
	if not added:
		_feedback("Inventory is full", "error")
		return
	hud.notify("+ " + prop.text)
	audio.place_item(picked_item)
	prop.queue_free()
	_last_target = null
	_update_hud()


func _update_hud() -> void:
	hud.set_character_tools(_session_mode == SessionMode.CHARACTER)
	if is_instance_valid(training_ground):
		hud.set_training_zone(_remaining_cards().size())
	else:
		hud.set_hub_zone()
	hud.set_vitals(player.life, player.stats.max_health, player.mana, player.stats.max_mana, player.ward)


func _feedback(message: String, event: String) -> void:
	if not message.is_empty():
		hud.notify(message)
	if event == "swing" or event == "swing_weapon":
		audio.swing(player.weapon_audio_type(), player.weapon_audio_heft())
	elif not event.is_empty():
		audio.cue(event)
	if event == "player_hit":
		_record_combat_pressure(8.0)
	elif event == "block":
		_record_combat_pressure(2.0)


func _record_combat_pressure(amount: float) -> void:
	if is_instance_valid(_training_pressure):
		_training_pressure.record_pressure(amount)


func _struck(_enemy: Node3D, amount: float, _critical: bool) -> void:
	if amount > 0.0:
		audio.cue(&"hit", player.weapon_audio_heft())


func _schedule_death() -> void:
	if not _death_pending:
		_death_pending = true
		call_deferred("_handle_death")


func _handle_death() -> void:
	if is_instance_valid(training_ground):
		_reset_training_combat()
		player.place_at(training_ground.spawn_position, training_ground.spawn_yaw)
		player.restore_full()
		_death_pending = false
		audio.cue("death")
		hud.set_prompt("")
		hud.notify("Training Ground reset")
		_update_hud()
		return
	lifetime.death("")
	player.restore_full()
	_death_pending = false
	audio.cue("death")
	hud.notify("You fell · Returned to Cinderhold")
	_update_hud()


func _on_inventory_changed() -> void:
	if _updating:
		return
	if not _modal:
		_update_hud()
	var equipment := _active_inventory().equipment
	if equipment != _cached_equipment:
		player.update_equipment(equipment)
		_cached_equipment = equipment.duplicate(true)
		if _modal and not inventory_ui.is_open():
			audio.cue("equip")


func _on_inventory_transaction(event: StringName) -> void:
	if event != &"trade" or not inventory_ui.is_open():
		audio.cue(event)


func _record_economy(kind: StringName, amount: int) -> void:
	if _session_mode == SessionMode.CHARACTER and not is_instance_valid(training_ground):
		lifetime.add(String(kind), amount)


func _on_attributes_changed() -> void:
	player.refresh_character_progression()
	_update_hud()


func _save_now() -> Error:
	if not save_enabled or _updating or _session_mode != SessionMode.CHARACTER:
		return OK
	var practice := is_instance_valid(training_ground)
	var vitals := _training_campaign_vitals if practice else Vector3(player.life, player.mana, player.ward)
	var stamina: float = _training_campaign_stamina if practice else player.stamina
	var state := {"character_name": _character_name, "inventory": inventory.save_data(),
		"unlocked": unlocked, "completions": completions, "rng_state": str(_rng.state),
		"life": vitals.x, "mana": vitals.y, "ward": vitals.z, "stamina": stamina,
		"bestiary": bestiary_discoveries.keys(), "card_deck": card_deck.snapshot(),
		"progression": progression.snapshot(), "lifetime": lifetime.snapshot()}
	return SaveStore.write_game(state, CharacterSlots.directory_for(save_directory, _character_slot))


func _read_bestiary(saved: Dictionary) -> Dictionary[int, bool]:
	var known: Dictionary[int, bool] = {}
	var discoveries: Variant = saved.get("bestiary", [])
	if discoveries is Array:
		for value: Variant in discoveries:
			if value is int or value is float:
				var id := int(value)
				if float(value) == float(id) and (EnemyCatalog.ARCHETYPES.has(id) or EnemyCatalog.is_retired(id)):
					known[id] = true
	return known


func _restore(saved: Dictionary) -> void:
	bestiary_discoveries = _read_bestiary(saved)
	unlocked = maxi(1, int(saved.get("unlocked", 1)))
	completions = maxi(0, int(saved.get("completions", 0)))
	var progression_data: Variant = saved.get("progression", {})
	progression.restore(progression_data if progression_data is Dictionary else {}, unlocked - 1)
	if saved.has("rng_state") and String(saved.rng_state).is_valid_int():
		_rng.state = int(saved.rng_state)
	card_deck.restore(saved.get("card_deck", {}))
	inventory.clear_expedition_keys()


func _open_settings() -> void:
	title_screen.close()
	var embedded := Engine.is_embedded_in_editor()
	hud.open_settings(_fullscreen and not embedded, embedded, _session_mode == SessionMode.CHARACTER,
		player.directional_charge_enabled, _pause_on_focus_loss)


func _show_melee_direction(active: bool, direction: StringName) -> void:
	hud.set_melee_direction_indicator(active, direction, player.melee_direction_gestures())


func _set_directional_charge(enabled: bool) -> void:
	player.directional_charge_enabled = enabled
	if save_enabled and WindowPreferences.save_directional_charge(preferences_path, enabled) != OK:
		hud.notify("Could not save the combat controls setting")


func _set_pause_on_focus_loss(enabled: bool) -> void:
	_pause_on_focus_loss = enabled
	if save_enabled and WindowPreferences.save_pause_on_focus_loss(preferences_path, enabled) != OK:
		hud.notify("Could not save the focus loss setting")


func _open_lifetime_statistics() -> void:
	player.flush_combat_log()
	hud.open_lifetime_statistics(_character_name, lifetime.groups())


func _open_achievements() -> void:
	player.flush_combat_log()
	hud.open_achievements(lifetime.achievements(), lifetime.points())


func _active_inventory() -> Inventory:
	return _training_inventory if _training_inventory != null else inventory


func _close_settings() -> void:
	if _session_mode == SessionMode.TITLE:
		_show_title()
	else:
		hud.open_pause()


func _open_bestiary() -> void:
	hud.hide_menu()
	bestiary.present(bestiary_discoveries, is_instance_valid(training_ground))


func _close_bestiary() -> void:
	bestiary.close()
	_open_settings()


func _record_combat_event(event: Dictionary) -> void:
	if _session_mode == SessionMode.TITLE:
		return
	var entry := event.duplicate()
	entry["time"] = _combat_clock
	if _combat_events.size() >= COMBAT_LOG_LIMIT:
		_combat_events.pop_front()
	_combat_events.append(entry)


func _open_combat_log() -> void:
	player.flush_combat_log()
	hud.hide_menu()
	combat_log.present(_combat_events)


func _close_combat_log() -> void:
	combat_log.close()
	hud.open_pause()


func _set_fullscreen(enabled: bool) -> void:
	_apply_fullscreen(enabled)
	if save_enabled and WindowPreferences.save_fullscreen(preferences_path, enabled) != OK:
		hud.notify("Could not save the fullscreen setting")


func _apply_fullscreen(enabled: bool) -> void:
	_fullscreen = enabled
	var window := get_window()
	var currently_fullscreen := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if not Engine.is_embedded_in_editor() and DisplayServer.get_name() != "headless" and currently_fullscreen != enabled:
		if enabled:
			_windowed_mode = Window.MODE_MAXIMIZED if window.mode == Window.MODE_MAXIMIZED else Window.MODE_WINDOWED
			window.mode = Window.MODE_FULLSCREEN
		else:
			window.mode = _windowed_mode


func _save_and_quit() -> void:
	if _save_now() != OK:
		_suspend()
		hud.open_save_error()
		return
	_close_card_hand(false)
	if get_tree().reload_current_scene() != OK:
		hud.notify("Could not return to character selection")


func _quit_without_save() -> void:
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _save_now() == OK:
			_quit_without_save()
		else:
			_leave_natural_expedition()
			_suspend()
			hud.open_save_error()
	elif (what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pause_on_focus_loss
			and _session_mode != SessionMode.TITLE and not _modal):
		_suspend()
		hud.open_pause()


func _exit_tree() -> void:
	var services := GameServices.from_context(self)
	if services != null and is_instance_valid(audio):
		services.unregister_audio(audio)
	_close_card_hand(false)
	if is_instance_valid(hub) and hub.get_parent() == null:
		hub.free()
