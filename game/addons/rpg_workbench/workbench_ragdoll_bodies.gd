@tool
extends RefCounted
## Authoring hierarchy and fit in the source skeleton's rest space.

var names := PackedStringArray()
var order := PackedInt32Array()
var parents := PackedInt32Array()

var _native_parents := PackedInt32Array()
var _rest: Array[Transform3D] = []
var _indices: Dictionary[StringName, int] = {}


func bind_skeleton(skeleton: Skeleton3D, profile: EnemyRagdollProfile) -> void:
	names.clear()
	order.clear()
	parents.clear()
	_native_parents.clear()
	_rest.clear()
	_indices.clear()
	if skeleton == null:
		return
	for index in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(index)
		_indices[bone] = index
		names.append(bone)
		_native_parents.append(skeleton.get_bone_parent(index))
		_rest.append(skeleton.get_bone_global_rest(index))
	parents = _native_parents.duplicate()
	var explicit: Dictionary[int, bool] = {}
	# Imported deform bones can be independent islands, even within a limb.
	# Keep the real hierarchy and bridge disconnected branches using authored joints and followers.
	for body in profile.bodies:
		if body == null:
			continue
		var index := int(_indices.get(body.bone, -1))
		var parent := int(_indices.get(body.parent_bone, -1))
		if _bridge(index, parent):
			explicit[index] = true
		for follower in body.followers:
			var follower_index := int(_indices.get(follower, -1))
			if _bridge(follower_index, index):
				explicit[follower_index] = true
	_bridge_auto_rig_pro(explicit)
	var children: Array[PackedInt32Array] = []
	children.resize(names.size())
	for index in names.size():
		var parent := parents[index]
		if parent >= 0:
			children[parent].append(index)
	for index in names.size():
		if parents[index] < 0:
			_append_branch(index, children)


func fit(selection: Dictionary[StringName, bool], existing: Array[EnemyRagdollBody]) -> Array[EnemyRagdollBody]:
	var bodies: Array[EnemyRagdollBody] = []
	var retained: Dictionary[StringName, EnemyRagdollBody] = {}
	for body in existing:
		if body != null:
			retained[body.bone] = body
	var selected := PackedInt32Array()
	for index in order:
		if selection.has(StringName(names[index])):
			selected.append(index)
	if selected.is_empty():
		return bodies
	var root := selected[0]
	var owner := PackedInt32Array()
	owner.resize(names.size())
	var physical_parents: Dictionary[int, int] = {}
	for index in order:
		var ancestor := root if parents[index] < 0 else owner[parents[index]]
		var included := selection.has(StringName(names[index]))
		owner[index] = index if included else ancestor
		if included and index != root:
			physical_parents[index] = ancestor
	var by_index: Dictionary[int, EnemyRagdollBody] = {}
	for index in selected:
		var bone := StringName(names[index])
		var body := retained.get(bone) as EnemyRagdollBody
		if body == null:
			body = _fit_body(index, selected, physical_parents)
		else:
			body = body.duplicate() as EnemyRagdollBody
		body.bone = bone
		body.parent_bone = &"" if index == root else StringName(names[physical_parents[index]])
		body.followers = []
		bodies.append(body)
		by_index[index] = body
	for index in order:
		if by_index.has(index):
			continue
		var native_parent := _native_parents[index]
		if native_parent < 0 or owner[native_parent] != owner[index]:
			by_index[owner[index]].followers.append(StringName(names[index]))
	return bodies


func _bridge_auto_rig_pro(explicit: Dictionary[int, bool]) -> void:
	if not (_indices.has(&"root.x") and _indices.has(&"spine_02.x") and _indices.has(&"arm_stretch.l")):
		return
	# Auto-Rig Pro's flattened deform export drops some of its anatomical parent links.
	# Restore those from its naming convention when there is no authored connection, including a blank profile.
	var links := {&"spine_01.x": &"root.x", &"spine_02.x": &"spine_01.x", &"head.x": &"neck.x"}
	for side: String in [".l", ".r"]:
		for pair: Array in [["arm_stretch", "shoulder"], ["forearm_stretch", "arm_stretch"],
				["hand", "forearm_stretch"], ["leg_stretch", "thigh_stretch"], ["foot", "leg_stretch"],
				["thigh_twist", "thigh_stretch"], ["c_arm_twist_offset", "arm_stretch"],
				["c_robe_front", "thigh_stretch"], ["c_robe_back", "thigh_stretch"]]:
			links[StringName(pair[0] + side)] = StringName(pair[1] + side)
		links[StringName("thigh_stretch" + side)] = &"root.x"
	for bone in links:
		var child := int(_indices.get(bone, -1))
		if not explicit.has(child):
			_bridge(child, int(_indices.get(links[bone], -1)))


func _bridge(child: int, parent: int) -> bool:
	if child < 0 or parent < 0 or child == parent:
		return false
	if _under(parent, child):
		return false
	if not _under(child, parent):
		parents[child] = parent
	return true


func _under(child: int, ancestor: int) -> bool:
	var current := parents[child]
	while current >= 0:
		if current == ancestor:
			return true
		current = parents[current]
	return false


func _append_branch(index: int, children: Array[PackedInt32Array]) -> void:
	order.append(index)
	for child in children[index]:
		_append_branch(child, children)


func _fit_body(index: int, selected: PackedInt32Array,
		physical_parents: Dictionary[int, int]) -> EnemyRagdollBody:
	var frame := _rest[index]
	var delta := Vector3.ZERO
	for child in selected:
		if physical_parents.get(child, -1) != index:
			continue
		var candidate := _rest[child].origin - frame.origin
		if candidate.length_squared() > delta.length_squared():
			delta = candidate
	if delta.length_squared() < 0.000001 and physical_parents.has(index):
		delta = (frame.origin - _rest[physical_parents[index]].origin) * 0.6
	var span := Vector3.UP * 0.15 if delta.length_squared() < 0.000001 else frame.basis.inverse() * delta
	var length := span.length()
	var body := EnemyRagdollBody.new()
	body.offset = span * 0.5
	body.rotation_degrees = Basis(Quaternion(Vector3.UP, span.normalized())).get_euler() * (180.0 / PI)
	body.joint_rotation_degrees = body.rotation_degrees
	body.radius = clampf(length * 0.18, 0.015, 0.25)
	body.height = length + body.radius * 2.0
	body.size = Vector3(body.radius * 2.0, body.height, body.radius * 2.0)
	body.mass = maxf(0.05, length * 4.0)
	return body
