@tool
extends PanelContainer
## An orthographic rest-pose view of an enemy's isolated visual rig.

signal bone_selected(bone: StringName)

const BoneDamage := preload("res://shared/combat/enemies/enemy_bone_damage.gd")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const FRAME_PADDING := 1.16
const DOT_SIZE := 24.0
const LEADER_COLOR := Color(0.78, 0.79, 0.88, 0.5)

@onready var _stage: SubViewport = %Stage
@onready var _model_root: Node3D = %ModelRoot
@onready var _camera: Camera3D = %Camera
@onready var _markers: Control = %Markers
@onready var _empty: Label = %Empty

var _bounds := AABB()
var _world_points: Dictionary[StringName, Vector3] = {}
var _markers_by_bone: Dictionary[StringName, Button] = {}
var _leader_lines: Array[Vector2] = []


class BoneDot extends Button:
	func _init() -> void:
		var transparent := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(state, transparent)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		toggle_mode = true
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var center := size * 0.5
		var active := button_pressed or is_hovered() or has_focus()
		var radius := 6.0 if active else 4.0
		var color := Style.ACCENT if button_pressed else Style.TEXT
		if active:
			draw_circle(center, 10.0, Style.PRIMARY if button_pressed else Style.BORDER, true, -1.0, true)
		draw_circle(center, radius + 1.5, Style.SIDEBAR, true, -1.0, true)
		draw_circle(center, radius, color, true, -1.0, true)


func _ready() -> void:
	_stage.size_changed.connect(_frame_model)
	_markers.draw.connect(_draw_leaders)


func configure(scene: PackedScene, bone_names: PackedStringArray) -> bool:
	for child in _model_root.get_children():
		child.free()
	for child in _markers.get_children():
		child.free()
	_world_points.clear()
	_markers_by_bone.clear()
	_leader_lines.clear()
	_bounds = AABB()
	_markers.queue_redraw()
	_empty.show()
	var actor := scene.instantiate() if scene != null else null
	if actor == null:
		return false
	var model := actor.get_node_or_null(^"Model") as Node3D
	var skeleton := BoneDamage.main_skeleton(model)
	if skeleton == null:
		actor.free()
		return false
	actor.remove_child(model)
	actor.free()
	_prepare_model(model)
	_model_root.add_child(model)
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			var bounds := mesh.global_transform * mesh.get_aabb()
			_bounds = _bounds.merge(bounds) if _bounds.has_surface() else bounds
	if not _bounds.has_surface():
		return false
	for name: String in bone_names:
		var bone := skeleton.find_bone(name)
		if bone >= 0:
			var point := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
			_world_points[StringName(name)] = point
			_bounds = _bounds.expand(point)
			_add_marker(StringName(name))
	_empty.hide()
	_frame_model()
	return true


func select_bone(bone: StringName) -> void:
	for name: StringName in _markers_by_bone:
		var marker := _markers_by_bone[name]
		marker.set_pressed_no_signal(name == bone)
		marker.queue_redraw()


func _prepare_model(node: Node) -> void:
	node.set_script(null)
	for connection: Dictionary in node.get_incoming_connections():
		connection.signal.disconnect(connection.callable)
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
		if node is RigidBody3D:
			node.freeze = true
	if node is AnimationPlayer:
		node.autoplay = &""
	if node is GPUParticles3D or node is CPUParticles3D:
		node.emitting = false
	if node is AudioStreamPlayer3D or node is AudioStreamPlayer2D or node is AudioStreamPlayer:
		node.autoplay = false
	for child in node.get_children():
		# Bone attachments contain carried equipment and effect emitters.
		if child is BoneAttachment3D:
			child.free()
		else:
			_prepare_model(child)


func _add_marker(bone: StringName) -> void:
	var button := BoneDot.new()
	button.size = Vector2.ONE * DOT_SIZE
	button.accessibility_name = String(bone)
	button.tooltip_text = "Edit Light and Heavy damage multipliers for %s." % bone
	button.pressed.connect(_choose_marker.bind(bone))
	_markers.add_child(button, true)
	_markers_by_bone[bone] = button


func _choose_marker(bone: StringName) -> void:
	select_bone(bone)
	bone_selected.emit(bone)


func _frame_model() -> void:
	if not _bounds.has_surface() or mini(_stage.size.x, _stage.size.y) <= DOT_SIZE + 4.0:
		return
	var aspect := float(_stage.size.x) / _stage.size.y
	var half_depth := maxf(_bounds.size.z * 0.5, 0.01)
	var center := _bounds.get_center()
	_camera.position = center + Vector3.FORWARD * (half_depth + 2.0)
	_camera.look_at(center)
	_camera.far = 4.0 + _bounds.size.z
	_camera.size = maxf(_bounds.size.y, _bounds.size.x / aspect) * FRAME_PADDING
	var placed := PackedVector2Array()
	_leader_lines.clear()
	for bone: StringName in _markers_by_bone:
		var projected := _camera.unproject_position(_world_points[bone])
		var site := _marker_position(projected, placed)
		_markers_by_bone[bone].position = site - Vector2.ONE * (DOT_SIZE * 0.5)
		placed.append(site)
		if projected.distance_squared_to(site) > 4.0:
			_leader_lines.append(projected)
			_leader_lines.append(site)
	_markers.queue_redraw()


func _marker_position(projected: Vector2, placed: PackedVector2Array) -> Vector2:
	var edge := Vector2.ONE * (DOT_SIZE * 0.5 + 2.0)
	var limit := Vector2(_stage.size) - edge
	var center := projected.clamp(edge, limit)
	var separation := DOT_SIZE + 2.0
	if _site_is_free(center, placed, separation):
		return center
	# Separate nearby click targets without moving the projected bone itself.
	for ring in range(1, 13):
		for direction in 8:
			var position := center + Vector2.UP.rotated(direction * TAU / 8.0) * (separation * ring * 0.25)
			if position == position.clamp(edge, limit) and _site_is_free(position, placed, separation):
				return position
	return center


func _site_is_free(site: Vector2, placed: PackedVector2Array, separation: float) -> bool:
	for other: Vector2 in placed:
		var offset := (site - other).abs()
		if offset.x < separation and offset.y < separation:
			return false
	return true


func _draw_leaders() -> void:
	for index in range(0, _leader_lines.size(), 2):
		_markers.draw_line(_leader_lines[index], _leader_lines[index + 1], LEADER_COLOR, 1.0, true)
