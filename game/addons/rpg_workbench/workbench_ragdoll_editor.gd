@tool
extends HSplitContainer
## Edits the active enemy's ragdoll draft alongside its isolated preview.

const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const RagdollPreview := preload("res://addons/rpg_workbench/workbench_ragdoll_preview.gd")
const Bodies := preload("res://addons/rpg_workbench/workbench_ragdoll_bodies.gd")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")

const BODY_BINDINGS := ["bone", "parent_bone", "followers"]
const JOINT_FIELDS := ["joint_offset", "joint_rotation_degrees", "swing_y_degrees", "swing_z_degrees",
	"twist_min_degrees", "twist_max_degrees", "joint_friction"]
const BONE_COLUMN := 0
const INCLUDE_COLUMN := 1

@onready var _preview: RagdollPreview = %RagdollPreview
@onready var _bone_tree: Tree = %BoneTree
@onready var _bone_binding: Label = %BoneBinding
@onready var _property_scroll: ScrollContainer = %PropertyScroll
@onready var _motion: ResourceForm = %MotionProperties
@onready var _form: ResourceForm = %Properties

var _topology := Bodies.new()
var _scene_path := ""
var _profile: EnemyRagdollProfile
var _selected_bone: StringName
var _items: Dictionary[StringName, TreeItem] = {}
var _included: Dictionary[StringName, bool] = {}
var _bodies: Dictionary[StringName, EnemyRagdollBody] = {}
var _changed := Callable()
var _history := UndoRedo.new()
var _checkpoint: EnemyRagdollProfile
var _start_version: int
var _started_dirty := false
var _last_action_time := 0


func _ready() -> void:
	var scale := 1.0
	if Engine.is_editor_hint():
		scale = EditorInterface.get_editor_scale()
		%BonesPane.custom_minimum_size.x *= scale
		%Inspector.custom_minimum_size.x *= scale
	_bone_tree.add_theme_constant_override("item_margin", roundi(9 * scale))
	_bone_tree.set_column_expand(INCLUDE_COLUMN, false)
	_bone_tree.set_column_custom_minimum_width(INCLUDE_COLUMN, roundi(25 * scale))
	_bone_tree.set_column_clip_content(BONE_COLUMN, true)
	_bone_tree.item_edited.connect(_toggle_inclusion)
	_bone_tree.item_selected.connect(_select_tree_row)
	_preview.bone_selected.connect(_select_bone)
	_preview.body_edited.connect(_viewport_body_edited)
	var sidebar := _preview.take_sidebar()
	%SimulationSidebar.add_child(sidebar)
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%SelectAll.pressed.connect(_include_all.bind(true))
	%ClearSelection.pressed.connect(_include_all.bind(false))
	%GenerateBodies.pressed.connect(_generate)
	%AddBody.pressed.connect(_add_body)
	%RemoveBody.pressed.connect(_remove_body)
	%LockBoxProportions.toggled.connect(_preview.set_lock_box_proportions)
	_motion.property_edited.connect(_edit_profile_property)
	_form.property_edited.connect(_edit_body_property)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_history):
		_history.free()


func configure(scene_path: String, profile: EnemyRagdollProfile, changed: Callable, already_dirty := false) -> void:
	_profile = profile
	_changed = changed
	_started_dirty = already_dirty
	_history.clear_history()
	_checkpoint = copy_profile(_profile)
	_start_version = _history.get_version()
	_last_action_time = 0
	if scene_path == _scene_path:
		_preview.set_profile(profile)
	else:
		_scene_path = scene_path
		_preview.configure(scene_path, profile)
		_topology.bind_skeleton(_preview.source_skeleton(), profile)
		_build_tree()
		_selected_bone = &""
		for body in _profile.bodies:
			if body != null and _items.has(body.bone):
				_selected_bone = body.bone
				break
	_refresh_bodies()
	_build_motion_form()
	_select_bone(_selected_bone)


func set_filter(query: String) -> void:
	_form.set_filter(query)
	_motion.set_filter(query)


func cancel_viewport_interaction() -> bool:
	return _preview.cancel_viewport_interaction()


func can_undo() -> bool:
	return _history.has_undo()


func can_redo() -> bool:
	return _history.has_redo()


func undo() -> void:
	if can_undo():
		_history.undo()
		_report_dirty()


func redo() -> void:
	if can_redo():
		_history.redo()
		_report_dirty()


static func copy_profile(profile: EnemyRagdollProfile) -> EnemyRagdollProfile:
	var copy := profile.duplicate() as EnemyRagdollProfile
	var bodies: Array[EnemyRagdollBody] = []
	for body in profile.bodies:
		bodies.append(body.duplicate(true) as EnemyRagdollBody if body != null else null)
	copy.bodies = bodies
	return copy


func _build_tree() -> void:
	_items.clear()
	_included.clear()
	_bone_tree.clear()
	var root := _bone_tree.create_item()
	var by_index: Dictionary[int, TreeItem] = {}
	for index in _topology.order:
		var parent := _topology.parents[index]
		var item := _bone_tree.create_item(root if parent < 0 else by_index[parent])
		var bone := StringName(_topology.names[index])
		item.set_cell_mode(INCLUDE_COLUMN, TreeItem.CELL_MODE_CHECK)
		item.set_editable(INCLUDE_COLUMN, true)
		item.set_selectable(INCLUDE_COLUMN, false)
		item.set_tooltip_text(INCLUDE_COLUMN, "Include %s when generating bodies." % bone)
		item.set_text(BONE_COLUMN, bone)
		item.set_text_overrun_behavior(BONE_COLUMN, TextServer.OVERRUN_TRIM_ELLIPSIS)
		item.set_metadata(BONE_COLUMN, bone)
		by_index[index] = item
		_items[bone] = item


func _select_tree_row() -> void:
	var item := _bone_tree.get_selected()
	if item != null:
		var bone: StringName = item.get_metadata(BONE_COLUMN)
		if bone != _selected_bone:
			_select_bone(bone)


func _select_bone(bone: StringName) -> void:
	if bone != _selected_bone:
		_last_action_time = 0
	_selected_bone = bone
	var item: TreeItem = _items.get(bone)
	if item != null and not item.is_selected(BONE_COLUMN):
		var branch := item.get_parent()
		while branch != null:
			branch.collapsed = false
			branch = branch.get_parent()
		item.select(BONE_COLUMN)
		_bone_tree.scroll_to_item(item)
	_preview.set_selected_bone(bone)
	_refresh_body_form()
	_property_scroll.scroll_vertical = 0
	_update_actions()


func _toggle_inclusion() -> void:
	var item := _bone_tree.get_edited()
	if item == null or _bone_tree.get_edited_column() != INCLUDE_COLUMN:
		return
	var bone: StringName = item.get_metadata(BONE_COLUMN)
	if item.is_checked(INCLUDE_COLUMN):
		_included[bone] = true
	else:
		_included.erase(bone)
	_update_actions()


func _include_all(included: bool) -> void:
	_included.clear()
	for bone in _items:
		_items[bone].set_checked(INCLUDE_COLUMN, included)
		if included:
			_included[bone] = true
	_update_actions()


func _update_actions() -> void:
	var selected_has_body := _bodies.has(_selected_bone)
	%SelectAll.disabled = _items.is_empty() or _included.size() == _items.size()
	%ClearSelection.disabled = _included.is_empty()
	%GenerateBodies.disabled = _items.is_empty()
	%GenerateBodies.text = "Generate All Bodies" if _included.is_empty() else "Generate Selected Bodies"
	%AddBody.disabled = not _items.has(_selected_bone) or selected_has_body
	%RemoveBody.disabled = not selected_has_body


func _generate() -> void:
	var selection := _included
	if selection.is_empty():
		selection = {}
		for bone in _items:
			selection[bone] = true
	_set_bodies(_topology.fit(selection, []), "Generate bodies")


func _add_body() -> void:
	var selection := _body_selection()
	selection[_selected_bone] = true
	_set_bodies(_topology.fit(selection, _profile.bodies), "Add body")


func _remove_body() -> void:
	var selection := _body_selection()
	selection.erase(_selected_bone)
	_set_bodies(_topology.fit(selection, _profile.bodies), "Remove body")


func _body_selection() -> Dictionary[StringName, bool]:
	var selection: Dictionary[StringName, bool] = {}
	for bone in _bodies:
		selection[bone] = true
	return selection


func _set_bodies(bodies: Array[EnemyRagdollBody], action: String) -> void:
	_profile.bodies = bodies
	_refresh_bodies()
	_refresh_body_form()
	_update_actions()
	_record_edit(action)


func _refresh_bodies() -> void:
	_bodies.clear()
	for body in _profile.bodies:
		if body != null:
			_bodies[body.bone] = body
	for bone in _items:
		var item := _items[bone]
		if _bodies.has(bone):
			item.set_custom_color(BONE_COLUMN, Style.ACCENT)
			item.set_tooltip_text(BONE_COLUMN, "%s · Physical body" % bone)
		else:
			item.clear_custom_color(BONE_COLUMN)
			item.set_tooltip_text(BONE_COLUMN, "%s · Bone without a physical body" % bone)
	%BodyCount.text = "%d %s" % [_bodies.size(), "body" if _bodies.size() == 1 else "bodies"]


func _refresh_body_form() -> void:
	var body: EnemyRagdollBody = _bodies.get(_selected_bone)
	_bone_binding.visible = not _selected_bone.is_empty()
	_form.visible = body != null
	%LockBoxProportions.visible = body != null and body.shape == EnemyRagdollBody.Shape.BOX
	if body == null:
		_bone_binding.text = "%s  ·  No body" % _selected_bone
		_bone_binding.tooltip_text = "Use Add Body to fit a collision shape to this bone."
		return
	var parent := String(body.parent_bone)
	_bone_binding.text = "%s  ·  Root body" % body.bone if parent.is_empty() else "%s  →  %s" % [body.bone, parent]
	_bone_binding.tooltip_text = "Deform bone for the collider and the physical parent at its joint."
	var excluded := PackedStringArray(BODY_BINDINGS)
	if parent.is_empty():
		excluded.append_array(PackedStringArray(JOINT_FIELDS))
	if body.shape == EnemyRagdollBody.Shape.BOX:
		excluded.append("radius")
	else:
		excluded.append("size")
	if body.shape != EnemyRagdollBody.Shape.CAPSULE:
		excluded.append("height")
	_form.build(body, Callable(), Callable(), excluded)


func _build_motion_form() -> void:
	_motion.build(_profile, Callable(), Callable(), PackedStringArray(["bodies"]))
	_motion.set_sections_expanded(_selected_bone.is_empty())


func _viewport_body_edited(bone: StringName) -> void:
	_select_bone(bone)
	_record_edit("Transform body in preview", false, false)


func _edit_profile_property(key: String) -> void:
	_record_edit("Edit " + key.capitalize(), true)


func _edit_body_property(key: String) -> void:
	var body: EnemyRagdollBody = _bodies.get(_selected_bone)
	if body == null:
		return
	match key:
		"radius", "height", "shape":
			if body.shape == EnemyRagdollBody.Shape.CAPSULE:
				body.height = maxf(body.height, body.radius * 2.0)
				_form.show_numeric_value("height", body.height)
			if key == "shape":
				_refresh_body_form.call_deferred()
		"size":
			body.size = body.size.max(Vector3.ONE * 0.005)
			if %LockBoxProportions.button_pressed:
				for previous in _checkpoint.bodies:
					if previous != null and previous.bone == body.bone:
						var difference := (body.size - previous.size).abs()
						var axis := difference.max_axis_index()
						var factor := maxf(body.size[axis] / previous.size[axis], 0.005 / previous.size[previous.size.min_axis_index()])
						body.size = previous.size * factor
						break
			_form.show_numeric_value(key, body.size)
		"twist_min_degrees":
			body.twist_min_degrees = minf(body.twist_min_degrees, body.twist_max_degrees)
			_form.show_numeric_value(key, body.twist_min_degrees)
		"twist_max_degrees":
			body.twist_max_degrees = maxf(body.twist_min_degrees, body.twist_max_degrees)
			_form.show_numeric_value(key, body.twist_max_degrees)
	_record_edit("Edit " + key.capitalize(), true)


func _record_edit(action: String, merge := false, refresh_preview := true) -> void:
	var now := Time.get_ticks_msec()
	var merge_mode := UndoRedo.MERGE_ENDS if merge and _last_action_time > 0 \
		and now - _last_action_time < 650 else UndoRedo.MERGE_DISABLE
	_last_action_time = now if merge else 0
	var next := copy_profile(_profile)
	_history.create_action(action, merge_mode)
	_history.add_undo_method(_restore_snapshot.bind(_checkpoint))
	_history.add_do_method(_restore_snapshot.bind(next))
	_history.commit_action(false)
	_checkpoint = next
	_report_dirty()
	if refresh_preview:
		_preview.set_profile(_profile)


func _restore_snapshot(snapshot: EnemyRagdollProfile) -> void:
	_profile.bodies = copy_profile(snapshot).bodies
	_profile.gravity_scale = snapshot.gravity_scale
	_profile.linear_damp = snapshot.linear_damp
	_profile.angular_damp = snapshot.angular_damp
	_checkpoint = snapshot
	_last_action_time = 0
	_refresh_bodies()
	_update_actions()
	_build_motion_form()
	_refresh_body_form()
	_preview.set_profile(_profile)


func _report_dirty() -> void:
	_changed.call(_started_dirty or _start_version != _history.get_version())
