@tool
extends Resource
## An actor scene's assignment draft. Shared ability resources keep their own editors.

var loadout: Array[AbilityDefinition] = []
var bindings: Array[EnemyAbilityBinding] = []


static func from_scene(scene: PackedScene) -> Resource:
	var draft := new()
	draft.loadout.assign(scene_loadout(scene))
	draft.bindings.assign(_scene_array(scene, &"ability_bindings"))
	return draft


static func scene_loadout(scene: PackedScene) -> Array:
	return _scene_array(scene, &"ability_loadout")


static func _scene_array(scene: PackedScene, property: StringName) -> Array:
	if scene == null:
		return []
	var state := scene.get_state()
	var authored: Variant = root_property(state, property)
	if authored == null:
		var script := root_property(state, &"script") as Script
		if script != null:
			authored = script.get_property_default_value(property)
	return authored if authored is Array else []


static func root_property(state: SceneState, property: StringName) -> Variant:
	while state != null:
		if state.get_node_count() > 0:
			for index in state.get_node_property_count(0):
				if state.get_node_property_name(0, index) == property:
					return state.get_node_property_value(0, index)
		state = state.get_base_scene_state()
	return null


func binding_for(ability: AbilityDefinition) -> EnemyAbilityBinding:
	for binding in bindings:
		if binding != null and binding.ability != null and binding.ability.id == ability.id:
			return binding
	return null


func can_attach(ability: AbilityDefinition) -> bool:
	if ability == null or ability.id.is_empty():
		return false
	for equipped in loadout:
		if equipped != null and equipped.id == ability.id:
			return false
	return true


func attach_path(path: String) -> bool:
	var ability := ResourceLoader.load(path) as AbilityDefinition
	if not can_attach(ability):
		return false
	loadout.append(ability)
	return true


func remove_ability(ability: AbilityDefinition) -> void:
	for index in range(loadout.size() - 1, -1, -1):
		var equipped := loadout[index]
		if equipped == ability or (equipped != null and not ability.resource_path.is_empty()
			and equipped.resource_path == ability.resource_path):
			loadout.remove_at(index)
	for equipped in loadout:
		if equipped != null and equipped.id == ability.id:
			return
	for index in range(bindings.size() - 1, -1, -1):
		var binding := bindings[index]
		if binding != null and binding.ability != null and binding.ability.id == ability.id:
			bindings.remove_at(index)


func set_binding_property(ability: AbilityDefinition, property: StringName, value: Variant) -> void:
	var binding := binding_for(ability)
	if binding == null:
		binding = EnemyAbilityBinding.new()
		binding.ability = ability
		bindings.append(binding)
	elif not binding.resource_path.is_empty():
		# The form changes an actor's assignment. Retain the original asset as
		# a separate source for any other scene that still references it.
		var local := binding.duplicate() as EnemyAbilityBinding
		bindings[bindings.find(binding)] = local
		binding = local
	binding.set(property, value)


func save_scene(path: String) -> String:
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		return "Could not read the actor scene."
	if Engine.is_editor_hint() and path in EditorInterface.get_unsaved_scenes():
		return "The actor scene has unsaved edits in Godot. Save or discard them before saving this draft."
	var source_hash := FileAccess.get_sha256(path)
	var actor := scene.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	if actor == null or not (&"ability_loadout" in actor and &"ability_bindings" in actor):
		if actor != null:
			actor.free()
		return "The scene root has no editable enemy loadout."
	actor.set(&"ability_loadout", loadout)
	actor.set(&"ability_bindings", bindings)
	var packed := PackedScene.new()
	var error := packed.pack(actor)
	actor.free()
	if error != OK:
		return "Could not pack the updated actor scene. %s" % error_string(error)
	var staging := path.get_base_dir().path_join(".workbench-%d-%d.%s" %
		[OS.get_process_id(), Time.get_ticks_usec(), path.get_extension()])
	error = ResourceSaver.save(packed, staging)
	var uid := ResourceLoader.get_resource_uid(path)
	if error == OK and uid != ResourceUID.INVALID_ID:
		error = ResourceSaver.set_uid(staging, uid)
	if error == OK:
		error = DirAccess.rename_absolute(staging, path) if FileAccess.get_sha256(path) == source_hash else ERR_BUSY
	if error != OK:
		if FileAccess.file_exists(staging):
			DirAccess.remove_absolute(staging)
		return "Could not save the actor scene. %s" % error_string(error)
	if Engine.is_editor_hint() and path in EditorInterface.get_open_scenes():
		EditorInterface.reload_scene_from_path.call_deferred(path)
	return ""
