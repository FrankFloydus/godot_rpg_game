@tool
class_name EnemyRagdoll
extends RefCounted
## Builds terrain-only ragdolls for gameplay and the Workbench preview.

const CUT_BONES := &"engore_severed_bones"
const VISUAL_ONLY_BRANCHES := &"ragdoll_visual_only_branches"
const JOINT_BIAS := &"ragdoll_joint_bias"
const ATTACHMENT_SHAPE := &"ragdoll_attachment_shape"
const WORLD_LAYER := 1
const HANDOFF_CLEARANCE := 0.006
const MAX_HANDOFF_SHIFT := 0.48
const MAX_LINEAR_SPEED := 11.0
const MAX_ANGULAR_SPEED := 21.0
const LIMB_CONTACT_DEPTH := 0.035
const SNAPSHOT_ANCHOR_TOLERANCE := 0.12
const MAX_ANCHOR_SEPARATION := 0.30
const STATIONARY_FALL_SPIN := 1.1

enum BoneRole { OTHER, HEAD, UPPER_ARM, FOREARM, THIGH, SHIN, WING, TAIL }


class LaunchEnvelope:
	var direction: Vector3
	var forward_speed: float
	var coast_distance: float
	var decay_duration: float
	var curve: Curve
	var _anchor: RID
	var _start_position: Vector3
	var _base_forward_speed: float
	var _decay_time := -1.0
	var _speed_ratio := 1.0
	var _updated_frame := -1

	func arm(anchor: Node3D, momentum: Vector3, applied: Vector3) -> bool:
		var applied_forward := maxf(applied.dot(direction), 0.0)
		var speed_scale := applied.length() / momentum.length() if not momentum.is_zero_approx() else 0.0
		forward_speed = minf(forward_speed * speed_scale, applied_forward)
		_base_forward_speed = applied_forward - forward_speed
		_anchor = anchor.get_rid()
		_start_position = anchor.global_position
		return forward_speed > 0.0

	func limit_motion(state: PhysicsDirectBodyState3D, local_kick: float) -> bool:
		var frame := Engine.get_physics_frames()
		if frame != _updated_frame:
			_updated_frame = frame
			if _decay_time >= 0.0:
				_decay_time = minf(_decay_time + state.step, decay_duration)
			elif coast_distance == 0.0 or _forward_distance() >= coast_distance:
				_decay_time = 0.0
			if _decay_time >= 0.0:
				var ratio := curve.sample(_decay_time / decay_duration)
				if is_finite(ratio):
					_speed_ratio = minf(_speed_ratio, clampf(ratio, 0.0, 1.0))
		if _decay_time < 0.0:
			return false
		var limit := _base_forward_speed + local_kick + forward_speed * _speed_ratio
		var excess := state.linear_velocity.dot(direction) - limit
		if excess > 0.0:
			state.linear_velocity -= direction * excess
		return _decay_time >= decay_duration

	func _forward_distance() -> float:
		var pose: Transform3D = PhysicsServer3D.body_get_state(_anchor, PhysicsServer3D.BODY_STATE_TRANSFORM)
		return (pose.origin - _start_position).dot(direction)


class RagdollBone extends PhysicalBone3D:
	var launch: LaunchEnvelope
	var local_launch_kick := 0.0

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		EnemyRagdoll._cap_motion(state)
		if launch != null and launch.limit_motion(state, local_launch_kick):
			launch = null


class ProfileBody extends RigidBody3D:
	var launch: LaunchEnvelope
	var local_launch_kick := 0.0

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		EnemyRagdoll._cap_motion(state)
		if launch != null and launch.limit_motion(state, local_launch_kick):
			launch = null


class ProfileJoint:
	var parent: RigidBody3D
	var child: RigidBody3D
	var parent_anchor: Vector3
	var child_anchor: Vector3
	var friction: float

	func settle(delta: float) -> void:
		if friction <= 0.0:
			return
		var relative_spin := child.angular_velocity - parent.angular_velocity
		var speed := relative_spin.length()
		if speed < 0.001:
			return
		var axis := relative_spin / speed
		var inverse_inertia := 0.0
		if not child.freeze:
			inverse_inertia += axis.dot(child.get_inverse_inertia_tensor() * axis)
		if not parent.freeze:
			inverse_inertia += axis.dot(parent.get_inverse_inertia_tensor() * axis)
		if inverse_inertia <= 0.0:
			return
		# Opposing torques resist relative spin without reversing the two bodies.
		var torque := axis * minf(friction, speed * 0.65 / (inverse_inertia * delta))
		child.apply_torque(-torque)
		parent.apply_torque(torque)


class ProfileSimulation extends SkeletonModifier3D:
	var bone_order := PackedInt32Array()
	var bone_bodies: Array[RigidBody3D] = []
	var bone_offsets: Array[Transform3D] = []
	var posed_bones: Array[Transform3D] = []
	var root_body: RigidBody3D
	var pending_contacts: Array[CollisionShape3D] = []
	var pending_attachments: Array[CollisionShape3D] = []
	var joints: Array[ProfileJoint] = []
	var _connected_poses: Dictionary[RigidBody3D, Transform3D] = {}
	var _contact_revision := 0
	var _recovery_pending := false

	func capture(skeleton: Skeleton3D, bindings: Dictionary[int, RigidBody3D],
			bodies: Array[RigidBody3D], severed: PackedInt32Array) -> void:
		root_body = bodies[0]
		for body in bodies:
			_connected_poses[body] = body.global_transform
		set_physics_process(not pending_contacts.is_empty() or not pending_attachments.is_empty())
		for joint in joints:
			if joint.friction > 0.0:
				set_physics_process(true)
		var count := skeleton.get_bone_count()
		bone_bodies.resize(count)
		bone_offsets.resize(count)
		posed_bones.resize(count)
		bone_order = skeleton.get_parentless_bones()
		var cursor := 0
		while cursor < bone_order.size():
			var index := bone_order[cursor]
			cursor += 1
			bone_order.append_array(skeleton.get_bone_children(index))
			if EnemyRagdoll._is_excluded_branch(skeleton, index, severed):
				continue
			var parent := skeleton.get_bone_parent(index)
			var inherited := bone_bodies[parent] if parent >= 0 else root_body
			var body: RigidBody3D = bindings.get(index, inherited)
			bone_bodies[index] = body
			bone_offsets[index] = body.global_transform.affine_inverse() * skeleton.global_transform \
				* skeleton.get_bone_global_pose(index)

	func _process_modification_with_delta(_delta: float) -> void:
		var anchor_error := _max_anchor_error()
		if anchor_error <= SNAPSHOT_ANCHOR_TOLERANCE:
			for body in _connected_poses:
				_connected_poses[body] = body.global_transform
		var use_snapshot := anchor_error > MAX_ANCHOR_SEPARATION
		if use_snapshot and not _recovery_pending:
			_recovery_pending = true
			_restore_articulation.call_deferred()
		var skeleton := get_skeleton()
		var world_to_skeleton := skeleton.global_transform.affine_inverse()
		for index in bone_order:
			var body := bone_bodies[index]
			if body == null:
				continue
			var body_pose: Transform3D = _connected_poses[body] if use_snapshot else body.global_transform
			var pose := world_to_skeleton * body_pose * bone_offsets[index]
			var parent := skeleton.get_bone_parent(index)
			var local := posed_bones[parent].affine_inverse() * pose if parent >= 0 else pose
			skeleton.set_bone_pose(index, local)
			posed_bones[index] = pose

	func _physics_process(delta: float) -> void:
		for joint in joints:
			joint.settle(delta)
		if pending_contacts.is_empty() and pending_attachments.is_empty():
			return
		var space := get_world_3d().direct_space_state
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = WORLD_LAYER
		var ray := PhysicsRayQueryParameters3D.create(root_body.global_position, root_body.global_position, WORLD_LAYER)
		for shape in pending_contacts:
			query.shape = shape.shape
			query.transform = shape.global_transform
			ray.to = query.transform.origin
			if space.intersect_shape(query, 1).is_empty() and space.intersect_ray(ray).is_empty():
				_enable_terrain_contact.call_deferred(shape, _contact_revision)
		for shape in pending_attachments:
			if not EnemyRagdoll._attachment_is_blocked(space, root_body.global_position, shape, Vector3.ZERO):
				_enable_terrain_contact.call_deferred(shape, _contact_revision)

	func _enable_terrain_contact(shape: CollisionShape3D, revision: int) -> void:
		if revision != _contact_revision or _recovery_pending or not is_instance_valid(shape):
			return
		shape.disabled = false
		pending_contacts.erase(shape)
		pending_attachments.erase(shape)

	func _max_anchor_error() -> float:
		for body in _connected_poses:
			if not body.global_transform.is_finite():
				return INF
		var error := 0.0
		for joint in joints:
			var a := joint.parent.to_global(joint.parent_anchor)
			var b := joint.child.to_global(joint.child_anchor)
			error = maxf(error, a.distance_squared_to(b))
		return sqrt(error)

	func _restore_articulation() -> void:
		if not is_inside_tree() or not is_instance_valid(root_body):
			return
		# A pose sampled during contact can have a small anchor error. Close it
		# from the root outwards before handing the bodies back to the solver.
		_contact_revision += 1
		for body in _connected_poses:
			body.freeze = true
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			(body as ProfileBody).launch = null
			body.global_transform = _connected_poses[body]
		for joint in joints:
			joint.child.global_position += joint.parent.to_global(joint.parent_anchor) \
				- joint.child.to_global(joint.child_anchor)
		var space := get_world_3d().direct_space_state
		var bodies := _connected_poses.keys()
		var correction := EnemyRagdoll._terrain_clearance(self, bodies)
		for body in _connected_poses:
			body.global_position += correction
			body.reset_physics_interpolation()
			_connected_poses[body] = body.global_transform
			for shape: CollisionShape3D in body.get_children():
				if shape.name.begins_with("AttachmentShape_") and not shape.disabled \
						and EnemyRagdoll._attachment_is_blocked(space, root_body.global_position, shape, Vector3.ZERO):
					shape.disabled = true
					pending_attachments.append(shape)
		EnemyRagdoll._defer_penetrating_limb_contacts(space, self, bodies)
		for body in _connected_poses:
			body.freeze = false
			body.sleeping = false
		_recovery_pending = false
		if not pending_contacts.is_empty() or not pending_attachments.is_empty():
			set_physics_process(true)


static func _cap_motion(state: PhysicsDirectBodyState3D) -> void:
	# A terrain contact can impart extreme spin to a small limb collider.
	var spin := state.angular_velocity
	if spin.length_squared() > MAX_ANGULAR_SPEED * MAX_ANGULAR_SPEED:
		state.angular_velocity = spin.limit_length(MAX_ANGULAR_SPEED)
	var travel := state.linear_velocity
	if travel.length_squared() > MAX_LINEAR_SPEED * MAX_LINEAR_SPEED:
		state.linear_velocity = travel.limit_length(MAX_LINEAR_SPEED)


static func make_launch_envelope(added_velocity: Vector3, profile: LethalImpactProfile) -> LaunchEnvelope:
	var horizontal := Vector3(added_velocity.x, 0.0, added_velocity.z)
	var forward_speed := horizontal.length()
	if profile.launch_velocity_curve == null or not is_finite(forward_speed) or horizontal.is_zero_approx() \
			or not profile.launch_curve_error().is_empty():
		return null
	var launch := LaunchEnvelope.new()
	launch.direction = horizontal / forward_speed
	launch.forward_speed = forward_speed
	launch.coast_distance = profile.launch_full_speed_distance
	launch.decay_duration = profile.launch_decay_duration
	launch.curve = profile.launch_velocity_curve.duplicate()
	return launch


static func start(corpse: Node3D, momentum: Vector3, hit_point := Vector3.INF,
		hit_velocity := Vector3.ZERO, profile: EnemyRagdollProfile = null,
		launch: LaunchEnvelope = null) -> Node3D:
	if not is_instance_valid(corpse) or not corpse.is_inside_tree():
		return null
	var skeleton := find_skeleton(corpse)
	if skeleton != null:
		var existing := skeleton.get_node_or_null("DeathRagdoll") as Node3D
		if existing != null:
			return existing
	if profile != null:
		var issues := profile_issues(profile, skeleton)
		if issues.is_empty():
			var authored := _start_profile(corpse, skeleton, momentum, hit_point, hit_velocity, profile, launch)
			if authored != null:
				return authored
		else:
			push_warning("Enemy ragdoll profile %s: %s" % [profile.resource_path, " ".join(issues)])
	if skeleton != null:
		var generated := _start_skeleton(corpse, skeleton, momentum, hit_point, hit_velocity, launch)
		if generated != null:
			return generated
	return _start_rigid(corpse, momentum, launch)


static func find_skeleton(corpse: Node3D) -> Skeleton3D:
	if corpse == null:
		return null
	if corpse is Skeleton3D:
		return corpse
	var skeletons := corpse.find_children("*", "Skeleton3D", true, false)
	return null if skeletons.is_empty() else skeletons[0] as Skeleton3D


static func profile_issues(profile: EnemyRagdollProfile, skeleton: Skeleton3D) -> PackedStringArray:
	var issues := PackedStringArray()
	if profile == null:
		issues.append("No ragdoll profile is assigned.")
		return issues
	var validation := profile.validation_error()
	if not validation.is_empty():
		issues.append(validation)
	if profile.bodies.is_empty():
		issues.append("Add a body before simulating the ragdoll.")
	if skeleton == null:
		issues.append("The enemy model has no Skeleton3D.")
		return issues
	for body in profile.bodies:
		if body == null:
			continue
		if skeleton.find_bone(body.bone) < 0:
			issues.append("Body bone %s is missing from this rig." % body.bone)
		for follower in body.followers:
			if skeleton.find_bone(follower) < 0:
				issues.append("Follower bone %s is missing from this rig." % follower)
	return issues


static func authored_body_pose(skeleton: Skeleton3D, body: EnemyRagdollBody) -> Transform3D:
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(body.bone))
	return bone_world * Transform3D(Basis.from_euler(body.rotation_degrees * (PI / 180.0)), body.offset)


static func authored_body_shape(specification: EnemyRagdollBody, world_scale := 1.0) -> Shape3D:
	match specification.shape:
		EnemyRagdollBody.Shape.BOX:
			var box := BoxShape3D.new()
			box.size = specification.size * world_scale
			return box
		EnemyRagdollBody.Shape.SPHERE:
			var sphere := SphereShape3D.new()
			sphere.radius = specification.radius * world_scale
			return sphere
	var capsule := CapsuleShape3D.new()
	capsule.radius = specification.radius * world_scale
	capsule.height = specification.height * world_scale
	return capsule


static func authored_joint_pose(skeleton: Skeleton3D, body: EnemyRagdollBody) -> Transform3D:
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(body.bone))
	var frame := bone_world * Transform3D(
		Basis.from_euler(body.joint_rotation_degrees * (PI / 180.0)), body.joint_offset)
	# Cone twist rotates about joint-local +X. Use bone-local +Y as the default shaft axis.
	frame.basis = frame.basis.orthonormalized() * Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	return frame


static func authored_attachment_contacts(skeleton: Skeleton3D) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	for child in skeleton.get_children():
		var attachment := child as BoneAttachment3D
		if attachment == null:
			continue
		var index := skeleton.find_bone(attachment.bone_name)
		if index < 0 or attachment.global_basis.determinant() == 0.0:
			continue
		var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(index)
		var attachment_inverse := attachment.global_transform.affine_inverse()
		for marker: Marker3D in attachment.find_children("*", "Marker3D", true, false):
			if not marker.has_meta(ATTACHMENT_SHAPE):
				continue
			var capsule := marker.get_meta(ATTACHMENT_SHAPE) as CapsuleShape3D
			if capsule != null:
				contacts.append({"name": marker.name, "bone_index": index, "shape": capsule,
					"pose": bone_world * attachment_inverse * marker.global_transform})
	return contacts


static func _start_profile(corpse: Node3D, skeleton: Skeleton3D, momentum: Vector3,
		hit_point: Vector3, hit_velocity: Vector3, profile: EnemyRagdollProfile,
		launch: LaunchEnvelope) -> Node3D:
	var severed := _branch_ids(corpse, skeleton, CUT_BONES)
	var root_bone := skeleton.find_bone(profile.bodies[0].bone)
	if _is_excluded_branch(skeleton, root_bone, severed):
		return null
	skeleton.force_update_all_bone_transforms()
	var simulation := ProfileSimulation.new()
	simulation.name = "DeathRagdoll"
	simulation.active = false
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	skeleton.add_child(simulation)
	var bodies: Array[RigidBody3D] = []
	var body_by_name: Dictionary[StringName, RigidBody3D] = {}
	var bindings: Dictionary[int, RigidBody3D] = {}
	for specification in profile.bodies:
		var index := skeleton.find_bone(specification.bone)
		var parent: RigidBody3D = body_by_name.get(specification.parent_bone)
		# Some deform bones are independent roots. Remove cut body branches using
		# the authored physical hierarchy as well as the imported skin hierarchy.
		if _is_excluded_branch(skeleton, index, severed) or (index != root_bone and parent == null):
			severed.append(index)
			for follower in specification.followers:
				severed.append(skeleton.find_bone(follower))
			continue
		var body := _add_profile_body(simulation, skeleton, specification, profile)
		bodies.append(body)
		body_by_name[specification.bone] = body
		bindings[index] = body
		for follower in specification.followers:
			bindings[skeleton.find_bone(follower)] = body
	var clearance := _terrain_clearance(corpse, bodies)
	var attachments := _add_attachment_shapes(skeleton, bindings, bodies[0], severed)
	if not attachments.is_empty():
		clearance = _clear_attachment_shapes(corpse, simulation, bodies, attachments, clearance)
	if not clearance.is_zero_approx():
		# Proxies use world transforms. Translate every proxy along with the skin
		# so the pose and its joint anchors share the same clearance correction.
		for body in bodies:
			body.global_position += clearance
		corpse.global_position += clearance
		corpse.reset_physics_interpolation()
		var normal := clearance.normalized()
		if momentum.dot(normal) < 0.0:
			momentum = momentum.slide(normal)
		if hit_velocity.dot(normal) < 0.0:
			hit_velocity = hit_velocity.slide(normal)
	for specification in profile.bodies:
		var body: RigidBody3D = body_by_name.get(specification.bone)
		var parent: RigidBody3D = body_by_name.get(specification.parent_bone)
		if body != null and parent != null:
			_add_profile_joint(simulation, skeleton, specification, parent, body)
	_defer_penetrating_limb_contacts(corpse.get_world_3d().direct_space_state, simulation, bodies)
	simulation.capture(skeleton, bindings, bodies, severed)
	simulation.active = true
	var applied := momentum.limit_length(MAX_LINEAR_SPEED)
	for body in bodies:
		body.freeze = false
		body.linear_velocity = applied
		body.sleeping = false
		body.reset_physics_interpolation()
	bodies[0].angular_velocity = Vector3.UP.cross(applied) * 0.72
	if applied.slide(Vector3.UP).is_zero_approx() and not simulation.joints.is_empty() \
			and profile.gravity_scale > 0.0:
		bodies[0].angular_velocity = corpse.global_basis.x.normalized() * STATIONARY_FALL_SPIN
	_arm_launch(launch, bodies, momentum, applied)
	if hit_point.is_finite() and not hit_velocity.is_zero_approx():
		_apply_contact(bodies, hit_point, hit_velocity)
	return simulation


static func _defer_penetrating_limb_contacts(space: PhysicsDirectSpaceState3D,
		simulation: ProfileSimulation, bodies: Array) -> void:
	if space == null:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = WORLD_LAYER
	# Keep pelvis and floor contacts for support. A limb embedded in a wall
	# can still articulate freely before we re-enable its terrain contact.
	for i in range(1, bodies.size()):
		var shape := bodies[i].get_node("ContactShape") as CollisionShape3D
		if shape.disabled:
			continue
		query.shape = shape.shape
		query.transform = shape.global_transform
		var contacts := space.collide_shape(query, 6)
		var side_overlap := false
		var floor_contact := false
		for j in range(0, contacts.size(), 2):
			var correction := contacts[j + 1] - contacts[j]
			var depth := correction.length()
			if depth > HANDOFF_CLEARANCE and absf(correction.y) > depth * 0.7:
				floor_contact = true
			elif depth > LIMB_CONTACT_DEPTH:
				side_overlap = true
		if side_overlap and not floor_contact:
			shape.disabled = true
			simulation.pending_contacts.append(shape)


static func _add_attachment_shapes(skeleton: Skeleton3D, bindings: Dictionary[int, RigidBody3D],
		root_body: RigidBody3D, severed: PackedInt32Array) -> Array[CollisionShape3D]:
	# A carried prop stays driven by its bone and contributes terrain contacts to
	# the same body, with no extra joint or binding that could drift out of grip.
	var shapes: Array[CollisionShape3D] = []
	for contact in authored_attachment_contacts(skeleton):
		var index: int = contact.bone_index
		if _is_excluded_branch(skeleton, index, severed):
			continue
		while index >= 0 and not bindings.has(index):
			index = skeleton.get_bone_parent(index)
		var body: RigidBody3D = bindings.get(index, root_body)
		var pose: Transform3D = contact.pose
		var source: CapsuleShape3D = contact.shape
		var scale := maxf(pose.basis.y.length(), 0.001)
		var capsule := CapsuleShape3D.new()
		capsule.radius = source.radius * scale
		capsule.height = source.height * scale
		var shape := CollisionShape3D.new()
		shape.name = ("AttachmentShape_" + String(contact.name)).validate_node_name()
		shape.transform = body.global_transform.affine_inverse() \
			* Transform3D(pose.basis.orthonormalized(), pose.origin)
		shape.shape = capsule
		body.add_child(shape, true)
		shapes.append(shape)
	return shapes


static func _clear_attachment_shapes(corpse: Node3D, simulation: ProfileSimulation, bodies: Array[RigidBody3D],
		shapes: Array[CollisionShape3D], clearance: Vector3) -> Vector3:
	var space := corpse.get_world_3d().direct_space_state
	var root_center := bodies[0].global_position
	var allowed_overlap := maxf(HANDOFF_CLEARANCE * 2.0, _deepest_world_overlap(space, bodies, clearance).length())
	# A long prop can already straddle a wall when the live pose is frozen.
	# Find its clear side from the torso to avoid pushing through the far face.
	for _pass in range(3):
		var deepest := Vector3.ZERO
		for shape in shapes:
			var shift := _attachment_near_side_shift(space, root_center, shape, clearance)
			if shift.length_squared() > deepest.length_squared():
				deepest = shift
		var proposed := clearance + deepest
		if deepest.is_zero_approx() or proposed.y < 0.0 or proposed.length() > MAX_HANDOFF_SHIFT:
			break
		if _deepest_world_overlap(space, bodies, proposed).length() > allowed_overlap:
			break
		clearance = proposed
	for shape in shapes:
		if _attachment_is_blocked(space, root_center, shape, clearance):
			# Keep the visual grip through deep initial overlaps. Contacts resume
			# once the staff returns to the playable side and fits outside terrain.
			shape.disabled = true
			simulation.pending_attachments.append(shape)
	return clearance


static func _attachment_near_side_shift(space: PhysicsDirectSpaceState3D, root_center: Vector3,
		shape: CollisionShape3D, clearance: Vector3) -> Vector3:
	var capsule := shape.shape as CapsuleShape3D
	var pose := shape.global_transform.translated(clearance)
	var segment := pose.basis.y * (capsule.height * 0.5 - capsule.radius)
	var origin := root_center + clearance
	var query := PhysicsRayQueryParameters3D.create(origin, origin, WORLD_LAYER)
	var deepest := Vector3.ZERO
	for sample: Vector3 in [pose.origin - segment, pose.origin, pose.origin + segment]:
		query.to = sample + (sample - origin).normalized() * capsule.radius
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.normal
		var depth := capsule.radius + HANDOFF_CLEARANCE - normal.dot(sample - hit.position)
		if depth > deepest.length():
			deepest = normal * depth
	return deepest


static func _attachment_is_blocked(space: PhysicsDirectSpaceState3D, root_center: Vector3,
		shape: CollisionShape3D, clearance: Vector3) -> bool:
	if not _attachment_near_side_shift(space, root_center, shape, clearance).is_zero_approx():
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = WORLD_LAYER
	query.shape = shape.shape
	query.transform = shape.global_transform.translated(clearance)
	return not space.intersect_shape(query, 1).is_empty()


static func _add_profile_body(simulation: ProfileSimulation, skeleton: Skeleton3D,
		specification: EnemyRagdollBody, profile: EnemyRagdollProfile) -> RigidBody3D:
	var pose := authored_body_pose(skeleton, specification)
	var world_scale := maxf(pose.basis.y.length(), 0.001)
	var body := ProfileBody.new()
	body.name = ("Body_" + String(specification.bone)).validate_node_name()
	body.set_meta(&"ragdoll_bone", specification.bone)
	body.top_level = true
	body.collision_layer = 0
	body.collision_mask = WORLD_LAYER
	body.freeze = true
	body.continuous_cd = true
	body.linear_damp = profile.linear_damp
	body.angular_damp = profile.angular_damp
	body.gravity_scale = profile.gravity_scale
	body.mass = specification.mass * clampf(world_scale * world_scale, 0.4, 3.0)
	var material := PhysicsMaterial.new()
	material.friction = specification.friction
	material.bounce = specification.restitution
	body.physics_material_override = material
	var collision := CollisionShape3D.new()
	collision.name = "ContactShape"
	collision.shape = authored_body_shape(specification, world_scale)
	body.add_child(collision)
	simulation.add_child(body)
	body.global_transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
	return body


static func _add_profile_joint(simulation: ProfileSimulation, skeleton: Skeleton3D,
		specification: EnemyRagdollBody, parent: RigidBody3D, body: RigidBody3D) -> void:
	var joint := _profile_joint(specification)
	joint.name = ("Joint_" + String(specification.bone)).validate_node_name()
	joint.set_meta(&"ragdoll_bone", specification.bone)
	joint.top_level = true
	simulation.add_child(joint)
	joint.global_transform = authored_joint_pose(skeleton, specification)
	joint.node_a = joint.get_path_to(parent)
	joint.node_b = joint.get_path_to(body)
	var connection := ProfileJoint.new()
	connection.parent = parent
	connection.child = body
	connection.parent_anchor = parent.to_local(joint.global_position)
	connection.child_anchor = body.to_local(joint.global_position)
	connection.friction = specification.joint_friction
	simulation.joints.append(connection)


static func _profile_joint(specification: EnemyRagdollBody) -> Generic6DOFJoint3D:
	var swing_y := deg_to_rad(specification.swing_y_degrees)
	var swing_z := deg_to_rad(specification.swing_z_degrees)
	var twist_min := deg_to_rad(specification.twist_min_degrees)
	var twist_max := deg_to_rad(specification.twist_max_degrees)
	# The authored profile defines separate axes even if limits happen to be
	# equal. Use the same anchored 6DOF constraint for both kinds of profile.
	var joint := Generic6DOFJoint3D.new()
	_set_joint_axis(joint.set_flag_x, joint.set_param_x, Vector2(twist_min, twist_max))
	_set_joint_axis(joint.set_flag_y, joint.set_param_y, Vector2(-swing_y, swing_y))
	_set_joint_axis(joint.set_flag_z, joint.set_param_z, Vector2(-swing_z, swing_z))
	return joint


static func _set_joint_axis(set_flag: Callable, set_param: Callable, limits: Vector2) -> void:
	set_flag.call(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	set_param.call(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	set_param.call(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	set_flag.call(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	set_param.call(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, limits.x)
	set_param.call(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, limits.y)


static func _start_skeleton(corpse: Node3D, skeleton: Skeleton3D, momentum: Vector3,
		hit_point: Vector3, hit_velocity: Vector3, launch: LaunchEnvelope) -> PhysicalBoneSimulator3D:
	var severed := _branch_ids(corpse, skeleton, CUT_BONES)
	var visual_only := _branch_ids(corpse, skeleton, VISUAL_ONLY_BRANCHES)
	var multi_legged := _has_four_or_more_legs(skeleton)
	var trunk := skeleton.find_bone(&"Pelvis") if multi_legged else -1
	var spine := skeleton.find_bone(&"Spine") if multi_legged else -1
	# The hound and spider rigs attach their legs to Pelvis while weighting the
	# body to Spine. These two bones carry a single physical trunk.
	var merge_trunk := trunk >= 0 and spine >= 0 and skeleton.get_bone_parent(spine) == trunk
	skeleton.force_update_all_bone_transforms()
	var equipment: Dictionary[int, PackedVector3Array] = {}
	var points := _bone_points(corpse, skeleton, equipment)
	if not visual_only.is_empty():
		_attach_visual_points(skeleton, points, visual_only, severed)
		_attach_visual_points(skeleton, equipment, visual_only, severed)
	if merge_trunk and points.has(spine):
		var to_trunk := skeleton.get_bone_global_pose(trunk).affine_inverse() * skeleton.get_bone_global_pose(spine)
		var trunk_points: PackedVector3Array = points.get(trunk, PackedVector3Array())
		for point in points[spine]:
			trunk_points.append(to_trunk * point)
		points[trunk] = trunk_points
		points.erase(spine)
	if points.is_empty():
		return null
	var bounds: Dictionary[int, AABB] = {}
	for index in points:
		bounds[index] = _point_bounds(points[index])
	_add_joint_anchors(skeleton, bounds)
	# The generated joints can only link skeletal parents. Independent weighted
	# roots need an authored physical hierarchy to move under the same skin.
	var root_count := 0
	for index in skeleton.get_parentless_bones():
		if bounds.has(index) and not _is_excluded_branch(skeleton, index, severed):
			root_count += 1
	if root_count > 1:
		return null
	var simulator := PhysicalBoneSimulator3D.new()
	simulator.name = "DeathRagdoll"
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	skeleton.add_child(simulator)
	var bodies: Array[PhysicalBone3D] = []
	for index in skeleton.get_bone_count():
		if not bounds.has(index) or _is_excluded_branch(skeleton, index, severed):
			continue
		var surface: PackedVector3Array = points.get(index, PackedVector3Array())
		var body := _create_bone(skeleton, index, bounds[index], surface, multi_legged,
			equipment.get(index, PackedVector3Array()))
		simulator.add_child(body)
		PhysicsServer3D.body_set_enable_continuous_collision_detection(body.get_rid(), true)
		bodies.append(body)
	if bodies.is_empty():
		simulator.queue_free()
		return null
	var joint_bias := float(corpse.get_meta(JOINT_BIAS, -1.0))
	for body in bodies:
		_limit_joint(skeleton, body, multi_legged, joint_bias)
	var clearance := _terrain_clearance(corpse, bodies)
	if not clearance.is_zero_approx():
		corpse.global_position += clearance
		corpse.reset_physics_interpolation()
		var normal := clearance.normalized()
		if momentum.dot(normal) < 0.0:
			momentum = momentum.slide(normal)
		if hit_velocity.dot(normal) < 0.0:
			hit_velocity = hit_velocity.slide(normal)
	skeleton.force_update_all_bone_transforms()
	simulator.physical_bones_start_simulation()
	var applied := momentum.limit_length(MAX_LINEAR_SPEED) if launch != null else momentum
	for body in bodies:
		body.linear_velocity = applied
		body.reset_physics_interpolation()
		if skeleton.get_bone_parent(body.get_bone_id()) < 0:
			body.angular_velocity = Vector3.UP.cross(momentum) * 0.72
	_arm_launch(launch, bodies, momentum, applied)
	if hit_point.is_finite() and not hit_velocity.is_zero_approx():
		_apply_contact(bodies, hit_point, hit_velocity)
	return simulator


static func _has_four_or_more_legs(skeleton: Skeleton3D) -> bool:
	var legs := 0
	for index in skeleton.get_bone_count():
		var name := String(skeleton.get_bone_name(index))
		if name.begins_with("Leg") and not name.ends_with("Bend"):
			legs += 1
	return legs >= 4


static func _add_joint_anchors(skeleton: Skeleton3D, bounds: Dictionary[int, AABB]) -> void:
	# Weightless ancestors can still be shared attachment points for limbs.
	var indices := bounds.keys()
	for index: int in indices:
		var ancestor := skeleton.get_bone_parent(index)
		var world_center := skeleton.get_bone_global_rest(index) * bounds[index].get_center()
		var spine := skeleton.find_bone(&"Spine")
		if spine >= 0 and bounds.has(spine):
			world_center = skeleton.get_bone_global_rest(spine) * bounds[spine].get_center()
		while ancestor >= 0 and not bounds.has(ancestor):
			var center := skeleton.get_bone_global_rest(ancestor).affine_inverse() * world_center
			bounds[ancestor] = AABB(center - Vector3.ONE * 0.08, Vector3.ONE * 0.16)
			ancestor = skeleton.get_bone_parent(ancestor)


static func _bone_role(label: String) -> BoneRole:
	if label.begins_with("Head") or label == "head":
		return BoneRole.HEAD
	if label.begins_with("Arm"):
		return BoneRole.FOREARM if label.ends_with("Bend") else BoneRole.UPPER_ARM
	if label.begins_with("Leg"):
		return BoneRole.SHIN if label.ends_with("Bend") else BoneRole.THIGH
	if label.begins_with("Wing"):
		return BoneRole.WING
	if label.begins_with("Tail"):
		return BoneRole.TAIL
	match label:
		"upper_arm.L", "upper_arm.R": return BoneRole.UPPER_ARM
		"forearm.L", "forearm.R": return BoneRole.FOREARM
		"thigh.L", "thigh.R": return BoneRole.THIGH
		"shin.L", "shin.R": return BoneRole.SHIN
	return BoneRole.OTHER


static func _create_bone(skeleton: Skeleton3D, index: int, bounds: AABB,
		points: PackedVector3Array, multi_legged: bool, equipment: PackedVector3Array) -> PhysicalBone3D:
	var id := skeleton.get_bone_name(index)
	var role := _bone_role(String(id))
	var body := RagdollBone.new()
	body.name = "Body_" + String(id)
	body.set("bone_name", id)
	body.collision_layer = 0
	body.collision_mask = WORLD_LAYER
	body.friction = 0.85
	body.linear_damp = 0.68
	body.angular_damp = 3.2
	var is_root := skeleton.get_bone_parent(index) < 0
	var arm := role == BoneRole.UPPER_ARM or role == BoneRole.FOREARM
	var leg := role == BoneRole.THIGH or role == BoneRole.SHIN
	var limb := arm or leg or role == BoneRole.WING
	var extent := bounds.size
	var center := bounds.get_center()
	if arm:
		# Some melee weapons share the forearm's weights. Keep only the part
		# within reach of the physical arm when sizing its collider.
		var span := _limb_span(skeleton, index)
		var arm_points := PackedVector3Array()
		for point in points:
			if point.y >= -span * 0.20 and point.y <= span * 1.17 \
					and Vector2(point.x, point.z).length() <= span * 0.32:
				arm_points.append(point)
		if not arm_points.is_empty():
			var arm_bounds := _point_bounds(arm_points)
			center = arm_bounds.get_center()
			extent = arm_bounds.size
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(index)
	# PhysicalBone3D removes world scale from its rigid transform. The inverse
	# scale here restores it to the skin and keeps the joint anchor in metres.
	var world_scale := maxf(0.001, absf(bone_world.basis.get_scale().y))
	body.body_offset = Transform3D(Basis.from_scale(Vector3.ONE / world_scale), center)
	var mass_scale := clampf(world_scale * world_scale, 0.4, 3.0)
	body.mass = (5.0 if is_root else clampf(extent.length() * (2.3 if limb else 3.5), 0.65, 3.5)) * mass_scale
	var collision := CollisionShape3D.new()
	collision.name = "ContactShape"
	if points.size() >= 4 and (multi_legged or not (arm or leg) or role == BoneRole.SHIN):
		collision.shape = _surface_hull(points, center, world_scale)
	else:
		var capsule := CapsuleShape3D.new()
		capsule.radius = maxf(0.032, (extent.x + extent.z) * 0.25) * world_scale
		capsule.height = maxf(capsule.radius * 2.0, extent.y * world_scale)
		collision.shape = capsule
	body.add_child(collision)
	if equipment.size() >= 4:
		var gear_center := _point_bounds(equipment).get_center()
		var gear := CollisionShape3D.new()
		gear.name = "EquipmentShape"
		gear.position = (gear_center - center) * world_scale
		gear.shape = _surface_hull(equipment, gear_center, world_scale)
		body.add_child(gear)
	return body


static func _limit_joint(skeleton: Skeleton3D, body: PhysicalBone3D, multi_legged: bool, joint_bias: float) -> void:
	var index := body.get_bone_id()
	if skeleton.get_bone_parent(index) < 0:
		return
	var limits := Vector2(23.0, 16.0)
	match _bone_role(String(skeleton.get_bone_name(index))):
		BoneRole.HEAD: limits = Vector2(33.0, 28.0)
		BoneRole.UPPER_ARM: limits = Vector2(63.0, 28.0)
		BoneRole.FOREARM: limits = Vector2(62.0, 14.0)
		# Splayed legs have to fold enough for the low trunk to hit the floor.
		BoneRole.THIGH: limits = Vector2(108.0, 30.0) if multi_legged else Vector2(47.0, 17.0)
		BoneRole.SHIN: limits = Vector2(86.0, 22.0) if multi_legged else Vector2(43.0, 10.0)
		BoneRole.WING, BoneRole.TAIL: limits = Vector2(49.0, 22.0)
	# The authored long axis is bone-local +Y. Cone twist uses its frame's X.
	body.joint_rotation = Vector3(0.0, 0.0, PI * 0.5)
	body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
	body.set("joint_constraints/swing_span", limits.x)
	body.set("joint_constraints/twist_span", limits.y)
	if joint_bias >= 0.0:
		body.set("joint_constraints/bias", minf(joint_bias, 1.0))


static func _terrain_clearance(corpse: Node3D, bodies: Array) -> Vector3:
	var space := corpse.get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var shift := Vector3.ZERO
	var best := Vector3.ZERO
	var depth := INF
	for _pass in range(4):
		var deepest := _deepest_world_overlap(space, bodies, shift)
		if deepest.length() < HANDOFF_CLEARANCE:
			return shift
		if deepest.length() < depth:
			depth = deepest.length()
			best = shift
		shift += deepest + deepest.normalized() * HANDOFF_CLEARANCE
		shift.y = maxf(0.0, shift.y)
		shift = shift.limit_length(MAX_HANDOFF_SHIFT)
	return best


static func _deepest_world_overlap(space: PhysicsDirectSpaceState3D, bodies: Array, shift: Vector3) -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = WORLD_LAYER
	var deepest := Vector3.ZERO
	for body in bodies:
		var collision := body.get_node("ContactShape") as CollisionShape3D
		query.shape = collision.shape
		query.transform = collision.global_transform.translated(shift)
		var contacts := space.collide_shape(query, 6)
		for i in range(0, contacts.size(), 2):
			var correction := contacts[i + 1] - contacts[i]
			if correction.length_squared() > deepest.length_squared():
				deepest = correction
	return deepest


static func _apply_contact(bodies: Array, hit_point: Vector3,
		hit_velocity: Vector3) -> void:
	var nearest = bodies[0]
	var distance := INF
	for body in bodies:
		var separation: float = body.global_position.distance_squared_to(hit_point)
		if separation < distance:
			distance = separation
			nearest = body
	# Offset the real strike slightly from the selected body's centre. Cap the
	# lever to keep a hand or head tap from spinning the whole corpse.
	var offset: Vector3 = (hit_point - nearest.global_position).limit_length(0.07)
	var kick := hit_velocity.limit_length(2.4) * 0.43
	if nearest.launch != null:
		nearest.local_launch_kick = maxf(kick.dot(nearest.launch.direction), 0.0)
	nearest.apply_impulse(kick * nearest.mass, offset)


static func _arm_launch(launch: LaunchEnvelope, bodies: Array, momentum: Vector3, applied: Vector3) -> void:
	if launch != null and launch.arm(bodies[0], momentum, applied):
		for body in bodies:
			body.launch = launch


static func _surface_hull(points: PackedVector3Array, center: Vector3, world_scale: float) -> Shape3D:
	# Preserve thickness and silhouette with directional extremes rather than
	# making a hull from every render vertex.
	var extremes := PackedVector3Array()
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var direction := Vector3(x, y, z)
				if direction == Vector3.ZERO:
					continue
				var best := -INF
				var extreme := Vector3.ZERO
				for point in points:
					var projection := point.dot(direction)
					if projection > best:
						best = projection
						extreme = (point - center) * world_scale
				if not extremes.has(extreme):
					extremes.append(extreme)
	var bounds := _point_bounds(extremes)
	if extremes.size() < 4 or bounds.get_shortest_axis_size() < 0.006:
		var box := BoxShape3D.new()
		box.size = bounds.size.max(Vector3.ONE * 0.012)
		return box
	var shape := ConvexPolygonShape3D.new()
	shape.margin = 0.004
	shape.points = extremes
	return shape


static func _point_bounds(points: PackedVector3Array) -> AABB:
	var bounds := AABB(points[0], Vector3.ZERO)
	for i in range(1, points.size()):
		bounds = bounds.expand(points[i])
	return bounds


static func _limb_span(skeleton: Skeleton3D, index: int) -> float:
	var children := skeleton.get_bone_children(index)
	var span := skeleton.get_bone_rest(children[0] if not children.is_empty() else index).origin.length()
	return clampf(span, 0.16, 0.65)


static func _branch_ids(corpse: Node3D, skeleton: Skeleton3D, property: StringName) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for branch: StringName in corpse.get_meta(property, []):
		var id := skeleton.find_bone(branch)
		if id >= 0 and (property != VISUAL_ONLY_BRANCHES or skeleton.get_bone_parent(id) >= 0):
			ids.append(id)
	return ids


static func _attach_visual_points(skeleton: Skeleton3D, points: Dictionary[int, PackedVector3Array],
		visual_only: PackedInt32Array, severed: PackedInt32Array) -> void:
	# Preserve terrain contact for pose-only appendages on their nearest physical ancestor.
	for bone: int in points.keys():
		if not _is_excluded_branch(skeleton, bone, visual_only):
			continue
		var surface: PackedVector3Array = points[bone]
		points.erase(bone)
		if _is_excluded_branch(skeleton, bone, severed):
			continue
		var anchor := skeleton.get_bone_parent(bone)
		while _is_excluded_branch(skeleton, anchor, visual_only):
			anchor = skeleton.get_bone_parent(anchor)
		var to_anchor := skeleton.get_bone_global_pose(anchor).affine_inverse() * skeleton.get_bone_global_pose(bone)
		var anchored: PackedVector3Array = points.get(anchor, PackedVector3Array())
		for point in surface:
			anchored.append(to_anchor * point)
		points[anchor] = anchored


static func _is_excluded_branch(skeleton: Skeleton3D, index: int, excluded_branches: PackedInt32Array) -> bool:
	while index >= 0:
		if index in excluded_branches:
			return true
		index = skeleton.get_bone_parent(index)
	return false


static func anatomy_points(model: Node3D, skeleton: Skeleton3D) -> Dictionary[int, PackedVector3Array]:
	return _bone_points(model, skeleton, {})


static func _bone_points(corpse: Node3D, skeleton: Skeleton3D,
		equipment: Dictionary[int, PackedVector3Array]) -> Dictionary[int, PackedVector3Array]:
	var points: Dictionary[int, PackedVector3Array] = {}
	var equipment_surface := String(corpse.get_meta(&"ragdoll_equipment_surface_prefix", ""))
	for mesh: MeshInstance3D in corpse.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.skin == null or mesh.get_node_or_null(mesh.skeleton) != skeleton:
			continue
		var indices := PackedInt32Array()
		var binds: Array[Transform3D] = []
		for i in mesh.skin.get_bind_count():
			var name := mesh.skin.get_bind_name(i)
			indices.append(skeleton.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(i))
			binds.append(mesh.skin.get_bind_pose(i))
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			if arrays.is_empty() or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty() or joints.size() != weights.size():
				continue
			var stride := floori(float(joints.size()) / vertices.size())
			if stride > 0 and joints.size() == vertices.size() * stride:
				var material := mesh.mesh.surface_get_material(surface)
				var is_equipment := not equipment_surface.is_empty() and material != null \
					and material.resource_name.begins_with(equipment_surface)
				_collect_points(vertices, joints, weights, stride, indices, binds, equipment if is_equipment else points)
	return points


static func _collect_points(vertices: PackedVector3Array, joints: PackedInt32Array,
		weights: PackedFloat32Array, stride: int, indices: PackedInt32Array, binds: Array[Transform3D],
		points: Dictionary[int, PackedVector3Array]) -> void:
	for i in vertices.size():
		var begin := i * stride
		var strongest := begin
		for j in range(begin + 1, begin + stride):
			if weights[j] > weights[strongest]:
				strongest = j
		var bind := joints[strongest]
		if bind < 0 or bind >= indices.size() or indices[bind] < 0 or weights[strongest] <= 0.0:
			continue
		var bone := indices[bind]
		var point := binds[bind] * vertices[i]
		if not points.has(bone):
			points[bone] = PackedVector3Array()
		points[bone].append(point)


static func _start_rigid(corpse: Node3D, momentum: Vector3, launch: LaunchEnvelope) -> RigidBody3D:
	var old_parent := corpse.get_parent()
	if old_parent is RigidBody3D and old_parent.name == &"DeathRagdoll":
		return old_parent
	var bounds := AABB()
	var world_to_corpse := corpse.global_transform.affine_inverse()
	for mesh: MeshInstance3D in corpse.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			var local_box := world_to_corpse * mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(local_box) if bounds.has_volume() else local_box
	if not bounds.has_volume():
		return null
	var body := ProfileBody.new() if launch != null else RigidBody3D.new()
	body.name = "DeathRagdoll"
	body.collision_layer = 0
	body.collision_mask = WORLD_LAYER
	body.linear_damp = 0.45
	body.angular_damp = 1.45
	body.continuous_cd = true
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	var dimensions := bounds.size * corpse.global_transform.basis.get_scale().abs()
	capsule.radius = maxf(0.06, maxf(dimensions.x, dimensions.z) * 0.5)
	capsule.height = maxf(capsule.radius * 2.0, dimensions.y + 0.09)
	shape.shape = capsule
	body.add_child(shape)
	corpse.get_parent().add_child(body)
	body.global_transform = Transform3D(corpse.global_basis.orthonormalized(), corpse.to_global(bounds.get_center()))
	corpse.reparent(body, true)
	var applied := momentum.limit_length(MAX_LINEAR_SPEED) if launch != null else momentum
	body.linear_velocity = applied
	_arm_launch(launch, [body], momentum, applied)
	body.angular_velocity = Vector3.UP.cross(momentum) * 1.8
	return body
