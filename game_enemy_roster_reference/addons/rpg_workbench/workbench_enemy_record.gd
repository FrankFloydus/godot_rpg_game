@tool
extends VBoxContainer
## Reads enemy ability references from the same packed scene used by combat.

const AbilityRow := preload("res://addons/rpg_workbench/workbench_enemy_ability_row.tscn")
const ENEMY_SCENES := "res://scenes/enemies"

var _scene: PackedScene
var _open_ability: Callable


func configure(scene: PackedScene, open_ability: Callable) -> void:
	_scene = scene
	_open_ability = open_ability
	if is_node_ready():
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	var records := ability_records(_scene)
	for child in %AbilityRows.get_children():
		%AbilityRows.remove_child(child)
		child.queue_free()
	%AbilityHeading.text = "Abilities (%d)" % records.size()
	%AbilityColumns.visible = not records.is_empty()
	%EmptyLoadout.visible = records.is_empty()
	for record in records:
		var row := AbilityRow.instantiate() as HBoxContainer
		%AbilityRows.add_child(row)
		var ability_name := row.get_node("%AbilityName") as Label
		var ability_id := row.get_node("%AbilityID") as Label
		var ability_role := row.get_node("%AbilityRole") as Label
		var ability_source := row.get_node("%AbilitySource") as Label
		var edit := row.get_node("%EditAbility") as Button
		var binding := row.get_node("%OpenBinding") as Button
		ability_name.text = record.name
		ability_name.tooltip_text = record.description if not record.description.is_empty() else record.name
		ability_id.text = record.id if not record.id.is_empty() else "Unassigned ID"
		ability_id.tooltip_text = "Stable ability ID used by combat and animations."
		if record.slots > 1:
			ability_id.text += " · %d slots" % record.slots
			ability_id.tooltip_text += " This preset appears in %d loadout slots." % record.slots
		ability_role.text = record.role
		ability_role.tooltip_text = "Delivery used by this ability during combat."
		ability_source.text = _source_label(record, _scene.resource_path)
		ability_source.tooltip_text = record.path if not record.path.is_empty() else _scene.resource_path
		edit.disabled = not record.editable or not _open_ability.is_valid()
		edit.tooltip_text = "This ability belongs to the enemy scene. Edit it in that scene."
		if record.editable:
			edit.tooltip_text = "Open %s in its own editor. Other enemies that use this resource share the saved values." % record.name
		if not edit.disabled:
			edit.pressed.connect(_open_ability.bind(record.path, record.name))
		binding.visible = not str(record.binding_path).is_empty()
		binding.disabled = not _open_ability.is_valid()
		if binding.visible:
			binding.tooltip_text = "Edit this enemy's animation clips and cast socket.\n%s" % record.binding_path
			if not binding.disabled:
				binding.pressed.connect(_open_ability.bind(record.binding_path, "%s binding" % record.name))


static func ability_records(scene: PackedScene) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var by_source: Dictionary[String, Dictionary] = {}
	var bindings := _binding_paths(scene)
	for ability in _ability_loadout(scene):
		if not ability is AbilityDefinition:
			continue
		var path: String = ability.resource_path
		var key := path if not path.is_empty() else str(ability.get_instance_id())
		if by_source.has(key):
			by_source[key]["slots"] += 1
			continue
		var name: String = ability.display_name
		if name.is_empty():
			name = String(ability.id).capitalize() if not ability.id.is_empty() else "Untitled ability"
		var record := {
			"name": name, "id": String(ability.id), "binding_path": bindings.get(ability.id, ""),
			"role": _ability_role(ability), "description": ability.description,
			"path": path, "slots": 1,
			"editable": path.begins_with("res://") and not path.contains("::")
				and path.get_extension() in ["tres", "res"] and ResourceLoader.exists(path),
		}
		records.append(record)
		by_source[key] = record
	return records


static func _binding_paths(scene: PackedScene) -> Dictionary[StringName, String]:
	var result: Dictionary[StringName, String] = {}
	if scene == null:
		return result
	var records: Variant = _root_property(scene.get_state(), &"ability_bindings")
	if records is Array:
		for binding in records:
			if binding is EnemyAbilityBinding and binding.ability != null and not binding.is_built_in():
				result[binding.ability.id] = binding.resource_path
	return result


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
	if scene == null:
		return []
	var state := scene.get_state()
	var loadout: Variant = _root_property(state, &"ability_loadout")
	if loadout == null:
		var actor_script := _root_property(state, &"script") as Script
		if actor_script != null:
			loadout = actor_script.get_property_default_value(&"ability_loadout")
	return loadout if loadout is Array else []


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
	while state != null:
		if state.get_node_count() > 0:
			for index in state.get_node_property_count(0):
				if state.get_node_property_name(0, index) == property:
					return state.get_node_property_value(0, index)
		state = state.get_base_scene_state()
	return null


static func _source_label(record: Dictionary, scene_path: String) -> String:
	var path: String = record.path
	if not record.editable:
		return "Scene file"
	if path.begins_with("res://shared/"):
		return "Shared"
	if path.begins_with(scene_path.get_base_dir() + "/"):
		return "Local"
	return "Linked"


static func _ability_role(ability: AbilityDefinition) -> String:
	match ability.delivery_kind():
		AbilityDelivery.Kind.COBWEB: return "Control"
		AbilityDelivery.Kind.WEAPON_MELEE: return "Weapon melee"
		AbilityDelivery.Kind.WEAPON_STAFF: return "Weapon cast"
		AbilityDelivery.Kind.THORNBACK_GUARD, AbilityDelivery.Kind.GUARD: return "Guard"
		AbilityDelivery.Kind.GROUND_BARRAGE: return "Barrage"
		AbilityDelivery.Kind.CUSTOM, AbilityDelivery.Kind.AUTO: return "Ability"
	return String(AbilityDelivery.Kind.keys()[ability.delivery_kind()]).capitalize()
