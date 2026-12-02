extends RefCounted
## Resolves living melee contacts against the main rig's weighted anatomy.

const Ragdoll := preload("res://shared/combat/enemies/enemy_ragdoll.gd")

var _skeleton: Skeleton3D
var _points: Dictionary[int, PackedVector3Array] = {}
var _bounds: Dictionary[int, AABB] = {}


static func main_skeleton(model: Node3D) -> Skeleton3D:
	if model == null or model is Skeleton3D:
		return model as Skeleton3D
	var selected: Skeleton3D
	var weighted_rigs: Dictionary[Skeleton3D, bool] = {}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var rig := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if mesh.mesh != null and mesh.skin != null and rig != null:
			weighted_rigs[rig] = true
	for rig: Skeleton3D in model.find_children("*", "Skeleton3D", true, false):
		var ancestor := rig.get_parent()
		while ancestor != model and not (ancestor is Skeleton3D or ancestor is BoneAttachment3D):
			ancestor = ancestor.get_parent()
		if ancestor != model:
			continue
		if selected == null or (weighted_rigs.has(rig) and not weighted_rigs.has(selected)) \
				or (weighted_rigs.has(rig) == weighted_rigs.has(selected) \
				and rig.get_bone_count() > selected.get_bone_count()):
			selected = rig
	return selected


func _init(model: Node3D) -> void:
	_skeleton = main_skeleton(model)
	if _skeleton == null:
		return
	_points = Ragdoll.anatomy_points(model, _skeleton)
	for bone: int in _points:
		var points := _points[bone]
		var bounds := AABB(points[0], Vector3.ZERO)
		for index in range(1, points.size()):
			bounds = bounds.expand(points[index])
		_bounds[bone] = bounds


func has_weighted_anatomy() -> bool:
	return is_instance_valid(_skeleton) and not _points.is_empty()


func contact_bone(world_point: Vector3) -> StringName:
	if not is_instance_valid(_skeleton) or not world_point.is_finite():
		return &""
	var closest := INF
	var closest_bone := -1
	for bone: int in _points:
		var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
		if is_zero_approx(pose.basis.determinant()):
			continue
		var contact := pose.affine_inverse() * world_point
		# The transformed bounds can cheaply reject distant bones before scanning their samples.
		var bounds := pose * _bounds[bone]
		var bounds_distance := world_point.distance_squared_to(world_point.clamp(bounds.position, bounds.end))
		if bounds_distance >= closest:
			continue
		for point: Vector3 in _points[bone]:
			var distance := (pose.basis * (point - contact)).length_squared()
			if distance < closest:
				closest = distance
				closest_bone = bone
	return _skeleton.get_bone_name(closest_bone) if closest_bone >= 0 else &""


func swept_contact(casts: Array[Dictionary], aim: Transform3D, visible: Callable) -> Dictionary:
	if not is_instance_valid(_skeleton):
		return {}
	var to_aim := aim.affine_inverse()
	var best := INF
	var result := {}
	for bone: int in _points:
		var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
		var bounds := pose * _bounds[bone]
		var overlapping: Array[Dictionary] = []
		for cast in casts:
			if bounds.intersects(cast.bounds):
				overlapping.append(cast)
		if overlapping.is_empty():
			continue
		for sample: Vector3 in _points[bone]:
			var point := pose * sample
			var local := to_aim * point
			if local.z >= 0.0:
				continue
			var score := Vector2(local.x, local.y).length_squared() / (local.z * local.z)
			if score >= best:
				continue
			for cast in overlapping:
				if not cast.bounds.has_point(point):
					continue
				var box: AABB = cast.box
				var box_point: Vector3 = cast.inverse * point
				if not box.has_point(box_point) and box.intersects_segment(box_point, box_point - cast.motion) == null:
					continue
				if not visible.call(point):
					break
				best = score
				result = {"point": point, "bone": _skeleton.get_bone_name(bone)}
				break
	return result
