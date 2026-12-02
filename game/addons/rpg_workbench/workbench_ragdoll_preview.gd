@tool
extends VBoxContainer
## Isolated Workbench stage for inspecting the authored profile and running the death solver.

signal bone_selected(bone: StringName)
signal body_edited(bone: StringName)

const Ragdoll := preload("res://shared/combat/enemies/enemy_ragdoll.gd")
const GRAB_FREQUENCY := 6.0
const SELECTED_COLOR := Color(0.82, 0.60, 1.0, 0.9)
const JOINT_COLOR := Color(0.49, 0.70, 0.89, 0.46)

enum Scope { WHOLE, BODY, BRANCH }
enum Gizmo { SELECT, MOVE, ROTATE, RESIZE, MOVE_JOINT, ROTATE_JOINT }

@onready var _view: SubViewportContainer = %View
@onready var _stage: SubViewport = %Stage
@onready var _camera: Camera3D = %Camera
@onready var _actor_mount: Node3D = %PreviewActor
@onready var _body_wires: Node3D = %BodyWires
@onready var _joint_wires: MeshInstance3D = %JointWires
@onready var _bone_wires: MeshInstance3D = %BoneWires
@onready var _gizmo_wires: MeshInstance3D = %GizmoWires
@onready var _sidebar: VBoxContainer = %SimulationSidebar
@onready var _simulate: Button = %Drop
@onready var _impulse_button: Button = %Impulse
@onready var _reset: Button = %Reset
@onready var _scope: OptionButton = %TestMode
@onready var _pin: CheckBox = %PinSelected
@onready var _clear_pins: Button = %ClearPins
@onready var _drop_height: SpinBox = %DropHeight
@onready var _pose: OptionButton = %StartPose
@onready var _pose_time: SpinBox = %PoseTime
@onready var _show_bones: CheckBox = %Bones
@onready var _show_shapes: CheckBox = %Shapes
@onready var _show_joints: CheckBox = %Joints
@onready var _edit_mode: OptionButton = %GizmoMode
@onready var _status: Label = %Status

var _source_path := ""
var _source: PackedScene
var _profile: EnemyRagdollProfile
var _actor: Node3D
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _simulation: Node3D
var _selected_bone := &""
var _wires: Dictionary[StringName, MeshInstance3D] = {}
var _pick_planes: Dictionary[MeshInstance3D, Array] = {}
var _contacts: Dictionary[MeshInstance3D, StringName] = {}
var _contact_frames: Dictionary[MeshInstance3D, Transform3D] = {}
var _bodies: Dictionary[StringName, RigidBody3D] = {}
var _joint_frames: Dictionary[StringName, Transform3D] = {}
var _bone_positions := PackedVector3Array()
var _manual_pins: Dictionary[StringName, bool] = {}
var _scope_pins: Dictionary[StringName, bool] = {}
var _paused_motion: Dictionary[StringName, PackedVector3Array] = {}
var _joint_mesh := ImmediateMesh.new()
var _bone_mesh := ImmediateMesh.new()
var _gizmo_mesh := ImmediateMesh.new()
var _wire_material: StandardMaterial3D
var _selected_material: StandardMaterial3D
var _pin_material: StandardMaterial3D
var _scope_material: StandardMaterial3D
var _joint_material: StandardMaterial3D
var _camera_target := Vector3.ZERO
var _camera_offset := Vector3.ONE
var _refresh_pending := false
var _can_run := false
var _running := false
var _paused := false
var _editor_physics := false
var _muted_worlds: Array[World3D] = []
var _grab_body: RigidBody3D
var _grab_local := Vector3.ZERO
var _grab_target := Vector3.ZERO
var _grab_plane := Plane()
var _grab_force_limit := 200.0
var _gizmo_body: EnemyRagdollBody
var _gizmo_candidate: EnemyRagdollBody
var _gizmo_baseline := Transform3D.IDENTITY
var _gizmo_axis := -1
var _gizmo_start := Vector2.ZERO
var _gizmo_start_radial := Vector3.ZERO
var _lock_box_proportions := false


func _ready() -> void:
	_wire_material = _line_material(Color(0.50, 0.73, 0.92, 0.34))
	_selected_material = _line_material(SELECTED_COLOR)
	_pin_material = _line_material(Color(0.98, 0.38, 0.66, 0.9))
	_scope_material = _line_material(Color(0.48, 0.53, 0.64, 0.46))
	_joint_material = _line_material(Color.WHITE)
	_joint_material.vertex_color_use_as_albedo = true
	_joint_wires.mesh = _joint_mesh
	_bone_wires.mesh = _bone_mesh
	_gizmo_wires.mesh = _gizmo_mesh
	_make_grid()
	for label: String in ["Whole Ragdoll", "Selected Body", "Selected Branch"]:
		_scope.add_item(label)
	_scope.select(Scope.WHOLE)
	for label: String in ["Select", "Move Collider", "Rotate Collider", "Resize Collider", "Move Joint", "Rotate Joint"]:
		_edit_mode.add_item(label)
	_edit_mode.select(Gizmo.SELECT)
	_simulate.pressed.connect(_toggle_simulation)
	_impulse_button.pressed.connect(_impulse)
	_reset.pressed.connect(_reset_test)
	%Frame.pressed.connect(_frame_actor)
	_scope.item_selected.connect(func(_index: int) -> void: _update_controls())
	_pin.toggled.connect(_set_pinned)
	_clear_pins.pressed.connect(_clear_manual_pins)
	_show_bones.toggled.connect(func(_visible: bool) -> void: _draw_bones())
	_show_shapes.toggled.connect(_set_shapes)
	_show_joints.toggled.connect(func(_visible: bool) -> void: _update_wires())
	_edit_mode.item_selected.connect(func(_index: int) -> void: _update_gizmo_controls())
	_pose.item_selected.connect(_choose_pose)
	_pose_time.value_changed.connect(func(_value: float) -> void: _schedule_refresh())
	_view.gui_input.connect(_view_input)
	visibility_changed.connect(_visibility_changed)
	get_window().visibility_changed.connect(_visibility_changed)
	get_window().focus_exited.connect(cancel_viewport_interaction)
	set_process(false)
	set_physics_process(false)
	_load_source()


func _exit_tree() -> void:
	_end_physics()


func configure(scene_path: String, profile: Resource) -> void:
	var source_changed := _source_path != scene_path
	_source_path = scene_path
	set_profile(profile)
	if is_node_ready() and source_changed:
		_load_source()


func set_profile(profile: Resource) -> void:
	var next := profile as EnemyRagdollProfile
	if _profile != next:
		if _profile != null:
			_profile.changed.disconnect(_schedule_refresh)
		_profile = next
		if _profile != null:
			_profile.changed.connect(_schedule_refresh)
	_schedule_refresh()


func set_selected_bone(bone: StringName) -> void:
	if _selected_bone != bone and _gizmo_candidate != null:
		cancel_viewport_interaction()
	_selected_bone = bone
	_update_wires()
	_update_controls()


func source_skeleton() -> Skeleton3D:
	return _skeleton


func take_sidebar() -> Control:
	if _sidebar.get_parent() == self:
		remove_child(_sidebar)
	return _sidebar


func set_lock_box_proportions(enabled: bool) -> void:
	_lock_box_proportions = enabled


func _load_source() -> void:
	_manual_pins.clear()
	_scope.select(Scope.WHOLE)
	_source = load(_source_path) as PackedScene if not _source_path.is_empty() else null
	_load_actor()
	_pose.clear()
	_pose.add_item("Scene pose")
	_pose.set_item_metadata(0, &"")
	if _animation != null:
		for clip in _animation.get_animation_list():
			if clip == "RESET":
				continue
			_pose.add_item(clip)
			_pose.set_item_metadata(_pose.item_count - 1, StringName(clip))
	_pose.select(0)
	for index in range(1, _pose.item_count):
		if _pose.get_item_text(index).nocasecmp_to("Idle") == 0:
			_pose.select(index)
			break
	_configure_pose_time()
	_sample_pose()
	_rebuild_wires()
	_frame_actor()


func _load_actor() -> void:
	cancel_viewport_interaction()
	_end_physics()
	if is_instance_valid(_skeleton):
		_skeleton.skeleton_updated.disconnect(_capture_bones)
	_bone_positions.clear()
	_paused_motion.clear()
	_paused = false
	if is_instance_valid(_actor):
		_actor_mount.remove_child(_actor)
		_actor.queue_free()
	_actor = null
	_skeleton = null
	_animation = null
	_simulation = null
	if _source == null:
		return
	var scene := _source.instantiate()
	_actor = scene.get_node_or_null(^"Model") as Node3D
	if _actor != null:
		if scene is Node3D and not _actor.top_level:
			_actor.transform = scene.transform * _actor.transform
		scene.remove_child(_actor)
		scene.free()
	else:
		_actor = scene as Node3D
		if _actor == null:
			scene.free()
			return
	_prepare_visual(_actor)
	_actor_mount.add_child(_actor)
	_skeleton = Ragdoll.find_skeleton(_actor)
	_animation = _actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton != null:
		_skeleton.skeleton_updated.connect(_capture_bones)


func _prepare_visual(node: Node) -> void:
	node.set_script(null)
	for connection: Dictionary in node.get_incoming_connections():
		connection.signal.disconnect(connection.callable)
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
		if node is RigidBody3D:
			node.freeze = true
	if node is Timer:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is AnimationPlayer:
		node.autoplay = &""
	for child in node.get_children():
		_prepare_visual(child)


func _configure_pose_time() -> void:
	var clip: StringName = _pose.get_selected_metadata()
	_pose_time.editable = _animation != null and not clip.is_empty()
	_pose_time.set_value_no_signal(0.0)
	_pose_time.max_value = _animation.get_animation(clip).length if _pose_time.editable else 0.0


func _choose_pose(_index: int) -> void:
	_configure_pose_time()
	_schedule_refresh()


func _sample_pose() -> void:
	if _animation != null:
		var clip: StringName = _pose.get_selected_metadata()
		if not clip.is_empty() and _animation.has_animation(clip):
			_animation.play(clip)
			_animation.seek(_pose_time.value, true, true)
			_animation.pause()
	if _skeleton != null:
		_skeleton.force_update_all_bone_transforms()
		_capture_bones()


func _schedule_refresh() -> void:
	if not is_node_ready() or _refresh_pending:
		return
	_refresh_pending = true
	_apply_refresh.call_deferred()


func _apply_refresh() -> void:
	_refresh_pending = false
	if is_inside_tree():
		_restore_pose()


func _restore_pose() -> void:
	_load_actor()
	_sample_pose()
	_rebuild_wires()


func _reset_test() -> void:
	_manual_pins.clear()
	_restore_pose()


func _toggle_simulation() -> void:
	if _simulation == null:
		_begin_test(false)
	elif _running:
		_pause()
	else:
		_begin_physics()


func _impulse() -> void:
	if _simulation == null:
		_begin_test(true)
		return
	var bone := _target_bone()
	var body: RigidBody3D = _bodies.get(bone)
	if body != null and not body.freeze and _running:
		body.apply_central_impulse(-_camera.global_basis.z * body.mass * 2.8)


func _begin_test(with_impact: bool) -> void:
	if not _can_run or (_scope.selected != Scope.WHOLE and not _wires.has(_selected_bone)):
		return
	_restore_pose()
	if not _can_run:
		return
	_actor.position.y += _drop_height.value
	_actor.force_update_transform()
	var hit_point := Vector3.INF
	var velocity := Vector3.ZERO
	if with_impact:
		var wire: MeshInstance3D = _wires.get(_target_bone())
		if wire != null:
			hit_point = wire.global_position + Vector3.UP * _drop_height.value
			velocity = -_camera.global_basis.z * 2.8
	_simulation = Ragdoll.start(_actor, Vector3.ZERO, hit_point, velocity, _profile)
	if _simulation == null:
		_restore_pose()
		_status.text = "The runtime ragdoll could not start."
		return
	var joints: Dictionary[StringName, Joint3D] = {}
	for child in _simulation.get_children():
		var bone: StringName = child.get_meta(&"ragdoll_bone", &"")
		if child is RigidBody3D and not bone.is_empty():
			_bodies[bone] = child
		elif child is Joint3D and not bone.is_empty():
			joints[bone] = child
	for bone in joints:
		var joint := joints[bone]
		var parent := joint.get_node_or_null(joint.node_a) as RigidBody3D
		if parent != null:
			_joint_frames[bone] = parent.global_transform.affine_inverse() * joint.global_transform
	if _bodies.is_empty():
		_restore_pose()
		_status.text = "The runtime ragdoll could not start."
		return
	var total_mass := 0.0
	for body in _bodies.values():
		total_mass += body.mass
	_grab_force_limit = maxf(200.0, total_mass * 100.0)
	_apply_scope()
	_bind_supplemental_shapes()
	_update_wires()
	_begin_physics()


func _target_bone() -> StringName:
	if _wires.has(_selected_bone):
		return _selected_bone
	return _profile.bodies.front().bone if _profile != null and not _profile.bodies.is_empty() else &""


func _apply_scope() -> void:
	_scope_pins.clear()
	if _scope.selected != Scope.WHOLE:
		var moving: Dictionary[StringName, bool] = {_selected_bone: true}
		for entry: EnemyRagdollBody in _profile.bodies:
			if _scope.selected == Scope.BRANCH and moving.has(entry.parent_bone):
				moving[entry.bone] = true
			if not moving.has(entry.bone):
				_scope_pins[entry.bone] = true
	for bone in _bodies:
		_apply_pin(bone)


func _set_pinned(pinned: bool) -> void:
	if not _wires.has(_selected_bone) or _scope_pins.has(_selected_bone):
		return
	if pinned:
		_manual_pins[_selected_bone] = true
	else:
		_manual_pins.erase(_selected_bone)
	_apply_pin(_selected_bone)
	_update_controls()
	_update_wires()


func _clear_manual_pins() -> void:
	var bones := _manual_pins.keys()
	_manual_pins.clear()
	for bone in bones:
		_apply_pin(bone)
	_update_controls()
	_update_wires()


func _apply_pin(bone: StringName) -> void:
	var body: RigidBody3D = _bodies.get(bone)
	if body == null:
		return
	var pinned := _manual_pins.has(bone) or _scope_pins.has(bone)
	if _paused:
		if pinned:
			_paused_motion.erase(bone)
		elif not _paused_motion.has(bone):
			_paused_motion[bone] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
		return
	if body.freeze == pinned:
		return
	if pinned and _grab_body == body:
		_release_grab()
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze = pinned
	body.sleeping = false


func _begin_physics() -> void:
	# Godot leaves 3D physics off in the editor. Only the preview World3D may step.
	if Engine.is_editor_hint() and not _editor_physics:
		var stage_world := _stage.find_world_3d()
		var viewports := get_tree().root.find_children("*", "Viewport", true, false)
		viewports.push_back(get_tree().root)
		for viewport: Viewport in viewports:
			var world := viewport.find_world_3d()
			if world != stage_world and world != null and PhysicsServer3D.space_is_active(world.space):
				PhysicsServer3D.space_set_active(world.space, false)
				_muted_worlds.append(world)
		PhysicsServer3D.set_active(true)
		_editor_physics = true
	for bone in _paused_motion:
		var body: RigidBody3D = _bodies.get(bone)
		if body != null:
			var motion := _paused_motion[bone]
			body.freeze = false
			body.linear_velocity = motion[0]
			body.angular_velocity = motion[1]
			body.sleeping = false
	_paused_motion.clear()
	_paused = false
	_running = true
	_status.text = "Simulating · %d bodies" % _wires.size()
	set_process(true)
	set_physics_process(true)
	_update_controls()


func _end_physics() -> void:
	_release_grab()
	if _editor_physics:
		PhysicsServer3D.set_active(false)
		for world in _muted_worlds:
			PhysicsServer3D.space_set_active(world.space, true)
		_muted_worlds.clear()
		_editor_physics = false
	_running = false
	set_process(false)
	set_physics_process(false)


func _pause() -> void:
	_release_grab()
	for bone in _bodies:
		var body := _bodies[bone]
		if not body.freeze:
			_paused_motion[bone] = PackedVector3Array([body.linear_velocity, body.angular_velocity])
			body.freeze = true
	_end_physics()
	_paused = true
	_status.text = "Paused"
	_update_controls()


func _visibility_changed() -> void:
	if not is_visible_in_tree() or not get_window().visible:
		cancel_viewport_interaction()
		if _running:
			_pause()


func _process(_delta: float) -> void:
	_update_wires()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_grab_body):
		return
	# Integrate the critically damped spring implicitly at the preview's physics step.
	var offset := _grab_body.global_basis * _grab_local
	var point := _grab_body.global_position + offset
	var velocity := _grab_body.linear_velocity + _grab_body.angular_velocity.cross(offset)
	var frequency := TAU * GRAB_FREQUENCY
	var stiffness := frequency * frequency
	var damping := 2.0 * frequency
	var stable := 1.0 / (1.0 + damping * delta + stiffness * delta * delta)
	var force := (stiffness * (_grab_target - point) - (damping + stiffness * delta) * velocity)
	_grab_body.apply_force((force * stable * _grab_body.mass).limit_length(_grab_force_limit), offset)


func _update_controls() -> void:
	var has_simulation := _simulation != null
	var scoped := _scope.selected != Scope.WHOLE
	var has_body := _wires.has(_selected_bone)
	var scope_fixed := _scope_pins.has(_selected_bone)
	_simulate.text = "Pause" if _running else ("Resume" if has_simulation else "Simulate")
	_simulate.disabled = not has_simulation and (not _can_run or (scoped and not has_body))
	_scope.disabled = has_simulation
	_drop_height.editable = not has_simulation
	_pose.disabled = has_simulation
	_pose_time.editable = not has_simulation and _animation != null and _pose.selected > 0
	_reset.disabled = _actor == null
	_pin.disabled = not has_body or scope_fixed
	_pin.set_pressed_no_signal(has_body and (scope_fixed or _manual_pins.has(_selected_bone)))
	_clear_pins.disabled = _manual_pins.is_empty()
	var target := _target_bone()
	var target_fixed := _scope_pins.has(target) or _manual_pins.has(target)
	_impulse_button.disabled = not _can_run or target_fixed or (has_simulation and not _running) or (scoped and not has_body)
	_update_gizmo_controls()


func _rebuild_wires() -> void:
	for wire in _contacts.keys():
		_body_wires.remove_child(wire)
		wire.queue_free()
	_wires.clear()
	_pick_planes.clear()
	_contacts.clear()
	_contact_frames.clear()
	_bodies.clear()
	_joint_frames.clear()
	_scope_pins.clear()
	_joint_mesh.clear_surfaces()
	_can_run = false
	var issues := PackedStringArray()
	if _skeleton == null:
		issues.append("No skeleton found in this enemy's model.")
	elif _profile == null:
		issues.append("This enemy has no authored ragdoll profile.")
	else:
		issues = Ragdoll.profile_issues(_profile, _skeleton)
	_can_run = issues.is_empty()
	_status.text = "Authoring pose · %d bodies" % _profile.bodies.size() if _can_run else issues[0]
	_status.tooltip_text = "\n".join(issues)
	if not _can_run:
		_update_controls()
		_draw_bones()
		return
	for body: EnemyRagdollBody in _profile.bodies:
		var wire := _attach_wire(body.bone)
		_wires[body.bone] = wire
		_set_contact_shape(wire, _body_shape(body))
	for contact in Ragdoll.authored_attachment_contacts(_skeleton):
		var bone := _physical_owner(contact.bone_index as int)
		if _wires.has(bone):
			var pose: Transform3D = contact.pose
			var source_shape: CapsuleShape3D = contact.shape
			var shape := CapsuleShape3D.new()
			var world_scale := maxf(pose.basis.y.length(), 0.001)
			shape.radius = source_shape.radius * world_scale
			shape.height = source_shape.height * world_scale
			var wire := _attach_wire(bone)
			_set_contact_shape(wire, shape)
			wire.global_transform = pose.orthonormalized()
	_update_wires()
	_update_controls()


func _physical_owner(index: int) -> StringName:
	while index >= 0:
		var bone := _skeleton.get_bone_name(index)
		for body: EnemyRagdollBody in _profile.bodies:
			if body.bone == bone or body.followers.has(bone):
				return body.bone
		index = _skeleton.get_bone_parent(index)
	return _profile.bodies[0].bone


func _attach_wire(bone: StringName) -> MeshInstance3D:
	var wire := MeshInstance3D.new()
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_wires.add_child(wire)
	_contacts[wire] = bone
	return wire


func _body_shape(body: EnemyRagdollBody) -> Shape3D:
	var pose := Ragdoll.authored_body_pose(_skeleton, body)
	return Ragdoll.authored_body_shape(body, maxf(pose.basis.y.length(), 0.001))


func _set_contact_shape(wire: MeshInstance3D, shape: Shape3D) -> void:
	if shape is CapsuleShape3D:
		var cylinder_height := maxf(0.0, shape.height - shape.radius * 2.0)
		_pick_planes[wire] = Geometry3D.build_capsule_planes(shape.radius, cylinder_height, 24, 8, Vector3.AXIS_Y)
	elif shape is BoxShape3D:
		_pick_planes[wire] = Geometry3D.build_box_planes(shape.size * 0.5)
	elif shape is SphereShape3D:
		_pick_planes[wire] = Geometry3D.build_capsule_planes(shape.radius, 0.0, 24, 8, Vector3.AXIS_Y)
	var debug_mesh := shape.get_debug_mesh()
	var lines := ArrayMesh.new()
	for surface in debug_mesh.get_surface_count():
		if debug_mesh.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_LINES:
			lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, debug_mesh.surface_get_arrays(surface))
	wire.mesh = lines


func _bind_supplemental_shapes() -> void:
	for wire in _contacts.keys():
		if _wires[_contacts[wire]] == wire:
			continue
		_pick_planes.erase(wire)
		_contacts.erase(wire)
		_body_wires.remove_child(wire)
		wire.queue_free()
	for bone in _bodies:
		for child in _bodies[bone].get_children():
			if child is CollisionShape3D and String(child.name).begins_with("AttachmentShape_"):
				var wire := _attach_wire(bone)
				_set_contact_shape(wire, child.shape)
				_contact_frames[wire] = child.transform


func _update_wires() -> void:
	_draw_bones()
	if _skeleton == null or _profile == null or _wires.is_empty():
		_gizmo_mesh.clear_surfaces()
		return
	for entry: EnemyRagdollBody in _profile.bodies:
		var wire: MeshInstance3D = _wires.get(entry.bone)
		if wire == null:
			continue
		var body: RigidBody3D = _bodies.get(entry.bone)
		var authored := _shown_body(entry)
		var pose := body.global_transform if body != null else Ragdoll.authored_body_pose(_skeleton, authored)
		wire.global_transform = pose.orthonormalized()
	for wire in _contacts:
		var bone := _contacts[wire]
		if _contact_frames.has(wire):
			wire.global_transform = _bodies[bone].global_transform * _contact_frames[wire]
		if _manual_pins.has(bone):
			wire.material_override = _pin_material
		elif _scope_pins.has(bone):
			wire.material_override = _scope_material
		else:
			wire.material_override = _selected_material if bone == _selected_bone else _wire_material
	_set_shapes(_show_shapes.button_pressed)
	_draw_joints()
	_draw_gizmo()


func _draw_joints() -> void:
	_joint_mesh.clear_surfaces()
	if not _show_joints.button_pressed and _grab_body == null:
		return
	var underway := false
	for entry: EnemyRagdollBody in _profile.bodies:
		if not _show_joints.button_pressed:
			break
		if not _wires.has(entry.parent_bone) or not _wires.has(entry.bone):
			continue
		if not underway:
			_joint_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _joint_material)
			underway = true
		var body: RigidBody3D = _bodies.get(entry.parent_bone)
		var authored := _shown_body(entry)
		var joint := body.global_transform * _joint_frames[entry.bone] \
			if body != null and _joint_frames.has(entry.bone) else Ragdoll.authored_joint_pose(_skeleton, authored)
		var child: MeshInstance3D = _wires[entry.bone]
		var parent: MeshInstance3D = _wires[entry.parent_bone]
		var selected := entry.bone == _selected_bone
		var color := SELECTED_COLOR if selected else JOINT_COLOR
		_line(_joint_mesh, parent.global_position, joint.origin, color)
		_line(_joint_mesh, joint.origin, child.global_position, color)
		if selected:
			_line(_joint_mesh, joint.origin, joint.origin + joint.basis.x * 0.105, Color(1.0, 0.52, 0.52))
			_line(_joint_mesh, joint.origin, joint.origin + joint.basis.y * 0.075, Color(0.57, 0.95, 0.68))
			_line(_joint_mesh, joint.origin, joint.origin + joint.basis.z * 0.075, Color(0.54, 0.75, 1.0))
			_draw_joint_limits(joint, authored)
	if _grab_body != null:
		if not underway:
			_joint_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _joint_material)
			underway = true
		var contact := _grab_body.global_transform * _grab_local
		_line(_joint_mesh, contact, _grab_target, SELECTED_COLOR)
		_draw_cross(_joint_mesh, _grab_target, 0.026, SELECTED_COLOR)
	if underway:
		_joint_mesh.surface_end()


func _draw_joint_limits(joint: Transform3D, body: EnemyRagdollBody) -> void:
	const SEGMENTS := 32
	const LENGTH := 0.13
	var swing_y := sin(deg_to_rad(body.swing_y_degrees) * 0.5)
	var swing_z := sin(deg_to_rad(body.swing_z_degrees) * 0.5)
	var previous := Vector3.ZERO
	for step in range(SEGMENTS + 1):
		var angle := TAU * float(step) / float(SEGMENTS)
		var y := swing_y * cos(angle)
		var z := swing_z * sin(angle)
		var rotation := Quaternion(0.0, y, z, sqrt(maxf(0.0, 1.0 - y * y - z * z)))
		var point := joint * (rotation * (Vector3.RIGHT * LENGTH))
		if step > 0:
			_line(_joint_mesh, previous, point, SELECTED_COLOR)
		if step % 8 == 0:
			_line(_joint_mesh, joint.origin, point, SELECTED_COLOR)
		previous = point
	for step in range(SEGMENTS + 1):
		var angle := deg_to_rad(lerpf(body.twist_min_degrees, body.twist_max_degrees, float(step) / SEGMENTS))
		var point := joint * (Vector3(0.0, cos(angle), sin(angle)) * LENGTH * 0.55)
		if step > 0:
			_line(_joint_mesh, previous, point, Color(1.0, 0.52, 0.52))
		previous = point


func _set_shapes(visible_shapes: bool) -> void:
	for wire in _contacts:
		wire.visible = visible_shapes


func _capture_bones() -> void:
	if not is_instance_valid(_skeleton) or not _skeleton.is_inside_tree():
		return
	var world := _skeleton.global_transform
	_bone_positions.resize(_skeleton.get_bone_count())
	for index in _bone_positions.size():
		_bone_positions[index] = world * _skeleton.get_bone_global_pose(index).origin


func _draw_bones() -> void:
	_bone_mesh.clear_surfaces()
	if not _show_bones.button_pressed or _skeleton == null or _bone_positions.is_empty():
		return
	_bone_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _joint_material)
	for index in _bone_positions.size():
		var selected := _skeleton.get_bone_name(index) == _selected_bone
		var color := SELECTED_COLOR if selected else Color(0.82, 0.86, 0.94, 0.55)
		var point := _bone_positions[index]
		var parent := _skeleton.get_bone_parent(index)
		if parent >= 0:
			_line(_bone_mesh, point, _bone_positions[parent], color)
		_draw_cross(_bone_mesh, point, 0.016 if selected else 0.007, color)
	_bone_mesh.surface_end()


func _draw_cross(mesh: ImmediateMesh, point: Vector3, extent: float, color: Color) -> void:
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(mesh, point - axis * extent, point + axis * extent, color)


func _line_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.albedo_color = color
	return material


func _line(mesh: ImmediateMesh, from: Vector3, to: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)


func _make_grid() -> void:
	var grid := ImmediateMesh.new()
	var material := _line_material(Color.WHITE)
	material.no_depth_test = false
	material.vertex_color_use_as_albedo = true
	grid.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in range(-16, 17):
		var step := float(i) * 0.5
		var color := Color(0.6, 0.67, 0.84, 0.19 if i % 2 == 0 else 0.08)
		_line(grid, Vector3(step, 0.002, -8), Vector3(step, 0.002, 8), color)
		_line(grid, Vector3(-8, 0.002, step), Vector3(8, 0.002, step), color)
	grid.surface_end()
	%Grid.mesh = grid


func _frame_actor() -> void:
	var bounds := _visual_bounds(_actor)
	if _simulation != null and not _wires.is_empty():
		bounds = AABB()
		for wire: MeshInstance3D in _wires.values():
			var box := wire.global_transform * wire.get_aabb()
			bounds = bounds.merge(box) if bounds.has_volume() else box
	_camera_target = bounds.get_center() if bounds.has_volume() else Vector3.UP * 0.9
	var span := maxf(bounds.size.length(), 1.8)
	var aspect := _view.size.x / maxf(_view.size.y, 1.0)
	var distance := span * 1.32 / clampf(aspect, 0.7, 1.0)
	_camera_offset = Vector3(0.78, 0.36, -1.6).normalized() * distance
	_update_camera()


func _visual_bounds(node: Node) -> AABB:
	var result := AABB()
	if node == null:
		return result
	if node is MeshInstance3D and node.mesh != null and node.visible:
		result = node.global_transform * node.get_aabb()
	for child in node.get_children():
		var bounds := _visual_bounds(child)
		if bounds.has_volume():
			result = result.merge(bounds) if result.has_volume() else bounds
	return result


func _update_camera() -> void:
	_camera.global_position = _camera_target + _camera_offset
	_camera.look_at(_camera_target)
	_draw_gizmo()


func _view_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _gizmo_key(event.keycode):
			_view.accept_event()
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var zoom := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
			var distance := clampf(_camera_offset.length() * zoom, 0.32, 24.0)
			_camera_offset = _camera_offset.normalized() * distance
			_update_camera()
			_view.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_view.grab_focus()
				if not _begin_gizmo(event.position):
					_select_or_grab(event.position)
			else:
				_release_grab()
				_finish_gizmo(true)
			_view.accept_event()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_view.accept_event()
	elif event is InputEventMouseMotion:
		if _gizmo_candidate != null or _grab_body != null:
			if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				cancel_viewport_interaction()
			elif _gizmo_candidate != null:
				_drag_gizmo(event.position)
			else:
				_update_grab_target(event.position)
			_view.accept_event()
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			if event.shift_pressed:
				var scale_per_pixel := _camera_offset.length() * 0.002
				_camera_target += (
					-_camera.global_basis.x * event.relative.x + _camera.global_basis.y * event.relative.y
				) * scale_per_pixel
			else:
				_camera_offset = _camera_offset.rotated(Vector3.UP, -event.relative.x * 0.012)
				var next := _camera_offset.rotated(_camera.global_basis.x, -event.relative.y * 0.012)
				if absf(next.normalized().y) < 0.97:
					_camera_offset = next
			_update_camera()
			_view.accept_event()


func cancel_viewport_interaction() -> bool:
	var active := _grab_body != null or _gizmo_candidate != null
	_release_grab()
	_finish_gizmo(false)
	return active


func _select_or_grab(point: Vector2) -> void:
	var hit := _pick_body(point)
	if hit.is_empty():
		return
	var picked: StringName = hit.bone
	set_selected_bone(picked)
	bone_selected.emit(picked)
	var body: RigidBody3D = _bodies.get(picked)
	if _running and body != null and not body.freeze:
		_grab_body = body
		_grab_target = hit.point
		_grab_local = body.to_local(_grab_target)
		_grab_plane = Plane(_camera.global_basis.z, _grab_target)
		body.sleeping = false


func _update_grab_target(point: Vector2) -> void:
	var hit: Variant = _screen_plane_hit(point, _grab_plane)
	if hit != null:
		var displacement := (hit as Vector3) - _grab_body.global_position
		_grab_target = _grab_body.global_position + displacement.limit_length(12.0)


func _release_grab() -> void:
	if is_instance_valid(_grab_body):
		_grab_body.sleeping = false
	_grab_body = null


func _screen_plane_hit(point: Vector2, plane: Plane) -> Variant:
	return plane.intersects_ray(_camera.project_ray_origin(point), _camera.project_ray_normal(point))


func _pick_body(point: Vector2) -> Dictionary:
	var start := _camera.project_ray_origin(point)
	var end := start + _camera.project_ray_normal(point) * _camera.far
	var closest := INF
	var picked := {}
	for wire in _pick_planes:
		var inverse := wire.global_transform.affine_inverse()
		var hit := Geometry3D.segment_intersects_convex(inverse * start, inverse * end, _pick_planes[wire])
		if not hit.is_empty():
			var world_hit := wire.global_transform * hit[0]
			var distance := start.distance_squared_to(world_hit)
			if distance < closest:
				closest = distance
				picked = {"bone": _contacts[wire], "point": world_hit}
	return picked


func _selected_body() -> EnemyRagdollBody:
	if _profile != null:
		for body: EnemyRagdollBody in _profile.bodies:
			if body != null and body.bone == _selected_bone:
				return body
	return null


func _shown_body(body: EnemyRagdollBody) -> EnemyRagdollBody:
	return _gizmo_candidate if body == _gizmo_body else body


func _update_gizmo_controls() -> void:
	_edit_mode.disabled = _simulation != null or not _can_run or not _wires.has(_selected_bone)
	var body := _selected_body()
	var joint_available := body != null and not body.parent_bone.is_empty()
	_edit_mode.set_item_disabled(Gizmo.MOVE_JOINT, not joint_available)
	_edit_mode.set_item_disabled(Gizmo.ROTATE_JOINT, not joint_available)
	if _edit_mode.selected >= Gizmo.MOVE_JOINT and not joint_available:
		_edit_mode.select(Gizmo.SELECT)
	_draw_gizmo()


func _gizmo_key(key: Key) -> bool:
	if key == KEY_ESCAPE:
		return cancel_viewport_interaction()
	if _edit_mode.disabled or _gizmo_candidate != null:
		return false
	match key:
		KEY_T: _edit_mode.select(Gizmo.MOVE)
		KEY_R: _edit_mode.select(Gizmo.ROTATE)
		KEY_E: _edit_mode.select(Gizmo.RESIZE)
		_: return false
	_update_gizmo_controls()
	return true


func _gizmo_frame(body: EnemyRagdollBody) -> Transform3D:
	if _edit_mode.selected >= Gizmo.MOVE_JOINT:
		return Ragdoll.authored_joint_pose(_skeleton, body)
	return Ragdoll.authored_body_pose(_skeleton, body).orthonormalized()


func _handle_size(frame: Transform3D) -> float:
	return clampf(_camera.global_position.distance_to(frame.origin) * 0.12, 0.10, 4.0)


func _rotate_gizmo() -> bool:
	return _edit_mode.selected == Gizmo.ROTATE or _edit_mode.selected == Gizmo.ROTATE_JOINT


func _gizmo_handle(frame: Transform3D, axis: int, length: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	if _rotate_gizmo():
		for step in range(49):
			var angle := TAU * float(step) / 48.0
			var ring := frame.basis[(axis + 1) % 3] * cos(angle) + frame.basis[(axis + 2) % 3] * sin(angle)
			points.append(frame.origin + ring * length * 0.71)
	else:
		points.append(frame.origin + frame.basis[axis] * length * 0.18)
		points.append(frame.origin + frame.basis[axis] * length)
	return points


func _draw_gizmo() -> void:
	_gizmo_mesh.clear_surfaces()
	if not is_instance_valid(_edit_mode) or _edit_mode.disabled or _edit_mode.selected == Gizmo.SELECT:
		return
	var body := _shown_body(_selected_body())
	if body == null or _skeleton == null:
		return
	var frame := _gizmo_frame(body)
	if _camera.is_position_behind(frame.origin):
		return
	var length := _handle_size(frame)
	const COLORS := [Color(1.0, 0.44, 0.46), Color(0.52, 0.93, 0.60), Color(0.52, 0.73, 1.0)]
	_gizmo_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _joint_material)
	for axis in 3:
		var color: Color = Color.WHITE if axis == _gizmo_axis else COLORS[axis]
		var handle := _gizmo_handle(frame, axis, length)
		for index in range(1, handle.size()):
			_line(_gizmo_mesh, handle[index - 1], handle[index], color)
		if not _rotate_gizmo():
			_draw_cross(_gizmo_mesh, handle[1], length * 0.065, color)
	_gizmo_mesh.surface_end()


func _begin_gizmo(point: Vector2) -> bool:
	if _edit_mode.disabled or _edit_mode.selected == Gizmo.SELECT:
		return false
	var body := _selected_body()
	var frame := _gizmo_frame(body)
	if _camera.is_position_behind(frame.origin):
		return false
	var length := _handle_size(frame)
	var closest := 100.0
	var picked := -1
	for axis in 3:
		var handle := _gizmo_handle(frame, axis, length)
		for index in range(1, handle.size()):
			var start := _camera.unproject_position(handle[index - 1])
			var finish := _camera.unproject_position(handle[index])
			if start.is_equal_approx(finish):
				continue
			var candidate := Geometry2D.get_closest_point_to_segment(point, start, finish)
			var distance := point.distance_squared_to(candidate)
			if distance < closest:
				closest = distance
				picked = axis
	if picked < 0:
		return false
	if _rotate_gizmo():
		var plane := Plane(frame.basis[picked], frame.origin)
		var intersection: Variant = _screen_plane_hit(point, plane)
		if intersection == null:
			return false
		_gizmo_start_radial = ((intersection as Vector3) - frame.origin).normalized()
	_gizmo_body = body
	_gizmo_candidate = body.duplicate() as EnemyRagdollBody
	_gizmo_baseline = frame
	_gizmo_axis = picked
	_gizmo_start = point
	_draw_gizmo()
	return true


func _drag_gizmo(point: Vector2) -> void:
	var axis := _gizmo_baseline.basis[_gizmo_axis]
	var bone_index := _skeleton.find_bone(_gizmo_body.bone)
	var bone := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone_index)
	if _rotate_gizmo():
		_rotate_draft(point, axis, bone)
	else:
		var projected_origin := _camera.unproject_position(_gizmo_baseline.origin)
		var length := _handle_size(_gizmo_baseline)
		var projected_end := _camera.unproject_position(_gizmo_baseline.origin + axis * length)
		var screen_axis := (projected_end - projected_origin) / length
		var metres := (point - _gizmo_start).dot(screen_axis) / maxf(screen_axis.length_squared(), 0.01)
		if _edit_mode.selected == Gizmo.RESIZE:
			_resize_draft(metres, bone)
		else:
			var motion := bone.basis.inverse() * (axis * metres)
			if _edit_mode.selected == Gizmo.MOVE_JOINT:
				_gizmo_candidate.joint_offset = _gizmo_body.joint_offset + motion
			else:
				_gizmo_candidate.offset = _gizmo_body.offset + motion
	_update_wires()


func _rotate_draft(point: Vector2, axis: Vector3, bone: Transform3D) -> void:
	var intersection: Variant = _screen_plane_hit(point, Plane(axis, _gizmo_baseline.origin))
	if intersection == null:
		return
	var radial := ((intersection as Vector3) - _gizmo_baseline.origin).normalized()
	var angle := _gizmo_start_radial.signed_angle_to(radial, axis)
	var local_axis := bone.basis.orthonormalized().inverse() * axis
	if _edit_mode.selected == Gizmo.ROTATE_JOINT:
		var original := Basis.from_euler(_gizmo_body.joint_rotation_degrees * (PI / 180.0))
		_gizmo_candidate.joint_rotation_degrees = (Basis(local_axis, angle) * original).get_euler() * (180.0 / PI)
	else:
		var original := Basis.from_euler(_gizmo_body.rotation_degrees * (PI / 180.0))
		_gizmo_candidate.rotation_degrees = (Basis(local_axis, angle) * original).get_euler() * (180.0 / PI)


func _resize_draft(metres: float, bone: Transform3D) -> void:
	var amount := metres * 2.0 / maxf(bone.basis.y.length(), 0.001)
	match _gizmo_body.shape:
		EnemyRagdollBody.Shape.BOX:
			var size := _gizmo_body.size
			var dimension := maxf(size[_gizmo_axis] + amount, 0.01)
			if _lock_box_proportions:
				var minimum_scale := 0.01 / size[size.min_axis_index()]
				size *= maxf(dimension / size[_gizmo_axis], minimum_scale)
			else:
				size[_gizmo_axis] = dimension
			_gizmo_candidate.size = size
		EnemyRagdollBody.Shape.SPHERE:
			_gizmo_candidate.radius = maxf(_gizmo_body.radius + amount * 0.5, 0.005)
		EnemyRagdollBody.Shape.CAPSULE:
			if _gizmo_axis == Vector3.AXIS_Y:
				_gizmo_candidate.height = maxf(_gizmo_body.height + amount, _gizmo_body.radius * 2.0)
			else:
				_gizmo_candidate.radius = clampf(_gizmo_body.radius + amount * 0.5, 0.005, _gizmo_body.height * 0.5)
	_set_contact_shape(_wires[_gizmo_candidate.bone], _body_shape(_gizmo_candidate))


func _finish_gizmo(commit: bool) -> void:
	if _gizmo_candidate == null:
		return
	var body := _gizmo_body
	var edited := _gizmo_candidate
	_gizmo_body = null
	_gizmo_candidate = null
	_gizmo_axis = -1
	var changed := false
	if commit:
		for property: StringName in [&"offset", &"rotation_degrees", &"size", &"radius", &"height",
				&"joint_offset", &"joint_rotation_degrees"]:
			if body.get(property) != edited.get(property):
				body.set(property, edited.get(property))
				changed = true
	_set_contact_shape(_wires[body.bone], _body_shape(body))
	_update_wires()
	if changed:
		body_edited.emit(body.bone)
