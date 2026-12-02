extends RefCounted
## Builds terrain-only physical bodies for the weighted bones of a defeated enemy.

const CUT_BONES := &"engore_severed_bones"
const VISUAL_ONLY_BRANCHES := &"ragdoll_visual_only_branches"
const JOINT_BIAS := &"ragdoll_joint_bias"
const WORLD_LAYER := 1
const HANDOFF_CLEARANCE := 0.006
const MAX_HANDOFF_SHIFT := 0.48
const MAX_LINEAR_SPEED := 11.0
const MAX_ANGULAR_SPEED := 21.0

enum BoneRole { OTHER, HEAD, UPPER_ARM, FOREARM, THIGH, SHIN, WING, TAIL }


class RagdollBone extends PhysicalBone3D:
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		# A terrain contact can impart extreme spin to a small limb collider.
		var spin := state.angular_velocity
		if spin.length_squared() > MAX_ANGULAR_SPEED * MAX_ANGULAR_SPEED:
			state.angular_velocity = spin.limit_length(MAX_ANGULAR_SPEED)
		var travel := state.linear_velocity
		if travel.length_squared() > MAX_LINEAR_SPEED * MAX_LINEAR_SPEED:
			state.linear_velocity = travel.limit_length(MAX_LINEAR_SPEED)


static func start(corpse: Node3D, momentum: Vector3, hit_point := Vector3.INF,
		hit_velocity := Vector3.ZERO) -> void:
	if not is_instance_valid(corpse) or not corpse.is_inside_tree():
		return
	var skeletons := corpse.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty() and _start_skeleton(corpse, skeletons[0] as Skeleton3D,
			momentum, hit_point, hit_velocity):
		return
	_start_rigid(corpse, momentum)


static func _start_skeleton(corpse: Node3D, skeleton: Skeleton3D, momentum: Vector3,
		hit_point: Vector3, hit_velocity: Vector3) -> bool:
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
		return false
	var bounds: Dictionary[int, AABB] = {}
	for index in points:
		bounds[index] = _point_bounds(points[index])
	_add_joint_anchors(skeleton, bounds)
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
		return false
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
	for body in bodies:
		body.linear_velocity = momentum
		body.reset_physics_interpolation()
		if skeleton.get_bone_parent(body.get_bone_id()) < 0:
			body.angular_velocity = Vector3.UP.cross(momentum) * 0.72
	if hit_point.is_finite() and not hit_velocity.is_zero_approx():
		_apply_contact(bodies, hit_point, hit_velocity)
	return true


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


static func _terrain_clearance(corpse: Node3D, bodies: Array[PhysicalBone3D]) -> Vector3:
	var space := corpse.get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = WORLD_LAYER
	var shift := Vector3.ZERO
	for _pass in range(4):
		var deepest := Vector3.ZERO
		for body in bodies:
			for collision: CollisionShape3D in body.get_children():
				query.shape = collision.shape
				query.transform = collision.global_transform.translated(shift)
				var contacts := space.collide_shape(query, 6)
				for i in range(0, contacts.size(), 2):
					var correction := contacts[i + 1] - contacts[i]
					if correction.length_squared() > deepest.length_squared():
						deepest = correction
		if deepest.length() < HANDOFF_CLEARANCE:
			break
		shift = (shift + deepest + deepest.normalized() * HANDOFF_CLEARANCE).limit_length(MAX_HANDOFF_SHIFT)
	return shift


static func _apply_contact(bodies: Array[PhysicalBone3D], hit_point: Vector3,
		hit_velocity: Vector3) -> void:
	var nearest := bodies[0]
	var distance := INF
	for body in bodies:
		var separation := body.global_position.distance_squared_to(hit_point)
		if separation < distance:
			distance = separation
			nearest = body
	# Offset the real strike slightly from the selected body's centre. Cap the
	# lever to keep a hand or head tap from spinning the whole corpse.
	var offset := (hit_point - nearest.global_position).limit_length(0.07)
	nearest.apply_impulse(hit_velocity.limit_length(2.4) * nearest.mass * 0.43, offset)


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


static func _start_rigid(corpse: Node3D, momentum: Vector3) -> void:
	var bounds := AABB()
	var world_to_corpse := corpse.global_transform.affine_inverse()
	for mesh: MeshInstance3D in corpse.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			var local_box := world_to_corpse * mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(local_box) if bounds.has_volume() else local_box
	if not bounds.has_volume():
		return
	var body := RigidBody3D.new()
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
	body.linear_velocity = momentum
	body.angular_velocity = Vector3.UP.cross(momentum) * 1.8
