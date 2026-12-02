@tool
extends VBoxContainer
## Edits an actor's ability assignments and links to the shared ability editors.

const AbilityRow := preload("res://addons/rpg_workbench/workbench_enemy_ability_row.tscn")
const EnemyLinks := preload("res://addons/rpg_workbench/workbench_enemy_links.gd")
const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const ENEMY_SCENES := "res://scenes/enemies"

var _scene: PackedScene
var _open_ability: Callable
var _draft: EnemyLinks
var _changed: Callable
var _create_ability: Callable
var _clips := PackedStringArray()
var _bones := PackedStringArray()
var _picker_records: Array[Dictionary] = []


func configure(scene: PackedScene, open_ability: Callable, draft: EnemyLinks = null,
		changed := Callable(), create_ability := Callable()) -> void:
	_scene = scene
	_open_ability = open_ability
	_draft = draft
	_changed = changed
	_create_ability = create_ability
	_read_rig()
	if is_node_ready():
		_rebuild()


func _ready() -> void:
	%AddAbility.pressed.connect(_show_ability_picker)
	%CreateAbility.pressed.connect(_create_and_attach)
	%AbilitySearch.text_changed.connect(_filter_picker)
	%AbilityPickerList.item_selected.connect(func(_index: int) -> void:
		%AbilityPicker.get_ok_button().disabled = false)
	%AbilityPickerList.item_activated.connect(func(_index: int) -> void: _confirm_attach())
	%AbilityPicker.confirmed.connect(_confirm_attach)
	_rebuild()


func _rebuild() -> void:
	var records := ability_records(_scene, _draft)
	for child in %AbilityRows.get_children():
		%AbilityRows.remove_child(child)
		child.queue_free()
	%AbilityHeading.text = "Abilities (%d)" % records.size()
	%EmptyLoadout.visible = records.is_empty()
	%AddAbility.disabled = _draft == null
	%CreateAbility.disabled = _draft == null or not _create_ability.is_valid()
	for record in records:
		var row := AbilityRow.instantiate() as Control
		%AbilityRows.add_child(row)
		_populate_row(row, record)


func _populate_row(row: Control, record: Dictionary) -> void:
	var ability_name := row.get_node("%AbilityName") as Label
	ability_name.text = record.name
	ability_name.tooltip_text = record.description if not record.description.is_empty() else record.name
	var description := row.get_node("%AbilityDescription") as Label
	description.text = "%s · %s" % [record.role, record.id if not record.id.is_empty() else "Unassigned ID"]
	var source := str(record.path) if not record.path.is_empty() else _scene.resource_path
	description.tooltip_text = "Delivery, stable ID and source used by combat.\n" + source
	if record.slots > 1:
		description.text += " · %d slots" % record.slots
	var edit := row.get_node("%EditAbility") as Button
	edit.disabled = not record.editable or not _open_ability.is_valid()
	if edit.disabled:
		edit.tooltip_text = "This ability is embedded in the actor scene. Open the scene in Godot to edit it."
	else:
		edit.pressed.connect(_open_ability.bind(record.path, record.name))
	var remove := row.get_node("%RemoveAbility") as Button
	remove.disabled = _draft == null
	remove.pressed.connect(_remove.bind(record.ability))
	_bind_actor_settings(row, record.ability, record.binding)


func _bind_actor_settings(row: Control, ability: AbilityDefinition, binding: EnemyAbilityBinding) -> void:
	row.get_node("%ActorSettings").visible = _draft != null
	if _draft == null:
		return
	var values := binding if binding != null else EnemyAbilityBinding.new()
	for rarity: String in EnemyAbilityBinding.RARITY_FLAGS:
		var toggle := row.get_node("%" + rarity.capitalize()) as CheckButton
		toggle.button_pressed = values.applies_to_rarity(rarity)
		toggle.tooltip_text = "Allow this actor to use the ability when spawned at %s rarity." % rarity
		toggle.toggled.connect(_set_rarity.bind(ability, EnemyAbilityBinding.RARITY_FLAGS[rarity]))
	_set_choices(row.get_node("%CastBone"), _bones, values.cast_bone, ability, &"cast_bone")
	_set_choices(row.get_node("%ChannelBone"), _bones, values.channel_bone, ability, &"channel_bone")
	_set_choices(row.get_node("%WindupClip"), _clips, values.windup_clip, ability, &"windup_clip")
	_set_choices(row.get_node("%ReleaseClip"), _clips, values.release_clip, ability, &"release_clip")
	_set_choices(row.get_node("%ChannelIntroClip"), _clips, values.channel_intro_clip, ability, &"channel_intro_clip")
	_set_choices(row.get_node("%ChannelClip"), _clips, values.channel_clip, ability, &"channel_clip")
	var scale := row.get_node("%WindupScale") as SpinBox
	scale.set_value_no_signal(values.windup_scale)
	scale.value_changed.connect(_set_binding.bind(ability, &"windup_scale"))
	var release_time := row.get_node("%ReleaseTime") as SpinBox
	release_time.visible = &"release_time" in values
	row.get_node("%ReleaseTimeLabel").visible = release_time.visible
	if release_time.visible:
		release_time.set_value_no_signal(values.get(&"release_time"))
		release_time.value_changed.connect(_set_binding.bind(ability, &"release_time"))
	var clip_duration := row.get_node("%UseClipDuration") as CheckButton
	clip_duration.button_pressed = values.use_release_clip_duration
	clip_duration.toggled.connect(_set_binding.bind(ability, &"use_release_clip_duration"))
	var track := row.get_node("%TrackChannel") as CheckButton
	track.button_pressed = values.track_target_during_channel
	track.toggled.connect(_set_binding.bind(ability, &"track_target_during_channel"))


func _set_choices(menu: OptionButton, options: PackedStringArray, chosen: StringName,
		ability: AbilityDefinition, property: StringName) -> void:
	menu.add_item("Inherit")
	menu.set_item_metadata(0, &"")
	var selected := 0
	for option in options:
		menu.add_item(option)
		menu.set_item_metadata(menu.item_count - 1, StringName(option))
		if option == chosen:
			selected = menu.item_count - 1
	if selected == 0 and not chosen.is_empty():
		menu.add_item(String(chosen) + " (missing)")
		selected = menu.item_count - 1
		menu.set_item_metadata(selected, chosen)
	menu.select(selected)
	menu.get_popup().allow_search = true
	menu.item_selected.connect(func(index: int) -> void:
		_set_binding(menu.get_item_metadata(index), ability, property))


func _set_binding(value: Variant, ability: AbilityDefinition, property: StringName) -> void:
	_draft.set_binding_property(ability, property, value)
	_changed.call()


func _set_rarity(value: bool, ability: AbilityDefinition, flag: int) -> void:
	var binding := _draft.binding_for(ability)
	var flags := binding.available_rarities if binding != null else EnemyAbilityBinding.ALL_RARITIES
	_set_binding(flags | flag if value else flags & ~flag, ability, &"available_rarities")


func _remove(ability: AbilityDefinition) -> void:
	_draft.remove_ability(ability)
	_changed.call()
	_rebuild()


func _read_rig() -> void:
	_bones.clear()
	_clips.clear()
	if _scene == null or _draft == null:
		return
	var actor := _scene.instantiate()
	if actor == null:
		return
	var model := actor.get_node_or_null("Model")
	if model != null:
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player != null:
			_clips = player.get_animation_list()
			_clips.sort()
		for skeleton: Skeleton3D in model.find_children("*", "Skeleton3D", true, false):
			for index in skeleton.get_bone_count():
				var bone := skeleton.get_bone_name(index)
				if not _bones.has(bone):
					_bones.append(bone)
		_bones.sort()
	actor.free()


func _show_ability_picker() -> void:
	_picker_records.clear()
	for path in Catalog.ability_paths():
		var ability := ResourceLoader.load(path) as AbilityDefinition
		if _draft.can_attach(ability):
			_picker_records.append({"name": _ability_name(ability), "id": String(ability.id), "path": path})
	_picker_records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	%AbilitySearch.clear()
	_filter_picker("")
	%AbilityPicker.popup_centered()
	%AbilitySearch.grab_focus()


func _filter_picker(query: String) -> void:
	var list := %AbilityPickerList as ItemList
	var term := query.strip_edges().to_lower()
	list.clear()
	for record in _picker_records:
		if not term.is_empty() and not (record.name + " " + record.id).to_lower().contains(term):
			continue
		var index := list.add_item("%s  ·  %s" % [record.name, record.id])
		list.set_item_metadata(index, record.path)
		list.set_item_tooltip(index, record.path)
	%AbilityPickerEmpty.visible = list.item_count == 0
	%AbilityPicker.get_ok_button().disabled = true


func _confirm_attach() -> void:
	var list := %AbilityPickerList as ItemList
	var selected := list.get_selected_items()
	if not selected.is_empty() and _draft.attach_path(list.get_item_metadata(selected[0])):
		%AbilityPicker.hide()
		_changed.call()
		_rebuild()


func _create_and_attach() -> void:
	var draft := _draft
	var changed := _changed
	var view := weakref(self)
	_create_ability.call(func(path: String) -> void:
		if draft.attach_path(path):
			changed.call()
			var record := view.get_ref() as Control
			if record != null:
				record._rebuild(), _scene.resource_path.get_base_dir())


static func ability_records(scene: PackedScene, draft: EnemyLinks = null) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var by_source: Dictionary[String, Dictionary] = {}
	var bindings := _bindings(scene)
	var loadout: Array = draft.loadout if draft != null else _ability_loadout(scene)
	for ability in loadout:
		if not ability is AbilityDefinition:
			continue
		var path: String = ability.resource_path
		var key := path if not path.is_empty() else str(ability.get_instance_id())
		if by_source.has(key):
			by_source[key]["slots"] += 1
			continue
		var name := _ability_name(ability)
		var binding: EnemyAbilityBinding = draft.binding_for(ability) if draft != null else bindings.get(ability.id)
		var record := {
			"name": name, "id": String(ability.id),
			"binding_path": binding.resource_path if binding != null and not binding.is_built_in() else "",
			"availability": _availability_label(binding),
			"role": _ability_role(ability), "description": ability.description,
			"path": path, "slots": 1, "ability": ability, "binding": binding,
			"editable": path.begins_with("res://") and not path.contains("::")
				and path.get_extension() in ["tres", "res"] and ResourceLoader.exists(path),
		}
		records.append(record)
		by_source[key] = record
	return records


static func _ability_name(ability: AbilityDefinition) -> String:
	if not ability.display_name.is_empty():
		return ability.display_name
	return String(ability.id).capitalize() if not ability.id.is_empty() else "Untitled ability"


static func _bindings(scene: PackedScene) -> Dictionary[StringName, EnemyAbilityBinding]:
	var result: Dictionary[StringName, EnemyAbilityBinding] = {}
	if scene == null:
		return result
	var records: Variant = _root_property(scene.get_state(), &"ability_bindings")
	if records is Array:
		for binding in records:
			if binding is EnemyAbilityBinding and binding.ability != null and not result.has(binding.ability.id):
				result[binding.ability.id] = binding
	return result


static func _availability_label(binding: EnemyAbilityBinding) -> String:
	if binding == null or binding.available_rarities == EnemyAbilityBinding.ALL_RARITIES:
		return "All rarities"
	var names := PackedStringArray()
	for rarity: String in EnemyAbilityBinding.RARITY_FLAGS:
		if binding.applies_to_rarity(rarity):
			names.append(rarity.capitalize())
	return "Unavailable" if names.is_empty() else " · ".join(names)


static func ragdoll_profile_source(scene: PackedScene) -> String:
	if scene == null:
		return ""
	var profile := _root_property(scene.get_state(), &"ragdoll_profile") as EnemyRagdollProfile
	if profile == null or profile.is_built_in():
		return ""
	return profile.resource_path


static func owners_for(ability_path: String, candidates: Array[Dictionary] = []) -> Array[Dictionary]:
	var owners: Array[Dictionary] = []
	if ability_path.is_empty() or not ResourceLoader.exists(ability_path):
		return owners
	var target := ResourceLoader.load(ability_path) as AbilityDefinition
	if target == null:
		return owners
	var scene_rows := candidates
	if scene_rows.is_empty():
		scene_rows = []
		for slug in DirAccess.get_directories_at(ENEMY_SCENES):
			var path := ENEMY_SCENES.path_join(slug).path_join(slug + ".tscn")
			if ResourceLoader.exists(path, "PackedScene"):
				scene_rows.append({"name": slug.capitalize(), "id": slug, "path": path})
	for owner in scene_rows:
		var path: String = owner.path
		if not ResourceLoader.exists(path, "PackedScene"):
			continue
		var direct_sources: Variant = _external_loadout_sources(path)
		if direct_sources is PackedStringArray:
			if target.resource_path in direct_sources:
				owners.append(owner)
			continue
		var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		for ability in _ability_loadout(scene):
			if ability is AbilityDefinition and ability.resource_path == target.resource_path:
				owners.append(owner)
				break
	owners.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return String(left.name).naturalnocasecmp_to(String(right.name)) < 0)
	return owners


static func _ability_loadout(scene: PackedScene) -> Array:
	return EnemyLinks.scene_loadout(scene)


static func _external_loadout_sources(path: String) -> Variant:
	# Most enemies serialize the root loadout as a direct, single-line array
	# of external references. Read these without loading the scene's rig.
	# Inherited, embedded, or unfamiliar declarations use SceneState instead.
	if path.get_extension() != "tscn":
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var declarations: Dictionary[String, PackedStringArray] = {}
	var in_root := false
	while file.get_position() < file.get_length():
		var line := file.get_line().strip_edges()
		if line.begins_with("["):
			if in_root:
				break
			in_root = line.begins_with("[node ")
			if line.begins_with("[ext_resource "):
				var id := _scene_attribute(line, "id")
				declarations[id] = PackedStringArray([
					_scene_attribute(line, "path"), _scene_attribute(line, "uid")])
		if in_root and line.begins_with("ability_loadout = Array["):
			return _decode_external_loadout(line, declarations)
	return null


static func _decode_external_loadout(line: String, declarations: Dictionary[String, PackedStringArray]) -> Variant:
	const REF_START := 'ExtResource("'
	const REF_END := '")'
	var start := line.find("]([") + 3
	if start < 3 or not line.ends_with("])"):
		return null
	var body := line.substr(start, line.length() - start - 2).strip_edges()
	var sources := PackedStringArray()
	for piece in body.split(",", false):
		var token := piece.strip_edges()
		if token == "null":
			continue
		if not token.begins_with(REF_START) or not token.ends_with(REF_END):
			return null
		var id := token.trim_prefix(REF_START).trim_suffix(REF_END)
		if id.is_empty() or not declarations.has(id):
			return null
		var declaration := declarations[id]
		var path := declaration[0].simplify_path()
		if not path.begins_with("res://") and not path.begins_with("user://"):
			return null
		if not declaration[1].is_empty():
			var uid := ResourceUID.text_to_id(declaration[1])
			if ResourceUID.has_id(uid) and ResourceUID.get_id_path(uid) != path:
				return null  # Let Godot resolve moved or ambiguous UIDs.
		sources.append(path)
	return sources


static func _scene_attribute(line: String, key: String) -> String:
	var prefix := ' %s="' % key
	var start := line.find(prefix)
	if start == -1:
		return ""
	start += prefix.length()
	var end := line.find('"', start)
	return line.substr(start, end - start) if end > start else ""


static func _root_property(state: SceneState, property: StringName) -> Variant:
	return EnemyLinks.root_property(state, property)


static func _ability_role(ability: AbilityDefinition) -> String:
	match ability.delivery_kind():
		AbilityDelivery.Kind.COBWEB: return "Control"
		AbilityDelivery.Kind.WEAPON_MELEE: return "Weapon melee"
		AbilityDelivery.Kind.WEAPON_STAFF: return "Weapon cast"
		AbilityDelivery.Kind.THORNBACK_GUARD, AbilityDelivery.Kind.GUARD: return "Guard"
		AbilityDelivery.Kind.GROUND_BARRAGE: return "Barrage"
		AbilityDelivery.Kind.TARGET_BEAM: return "Channelled beam"
		AbilityDelivery.Kind.CUSTOM, AbilityDelivery.Kind.AUTO: return "Ability"
	return String(AbilityDelivery.Kind.keys()[ability.delivery_kind()]).capitalize()
