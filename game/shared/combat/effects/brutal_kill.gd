extends RefCounted
## Classifies a blunt head impact and owns its visual handoff to the corpse.

const Ragdoll := preload("res://shared/combat/enemies/enemy_ragdoll.gd")
const BloodLayers := preload("res://addons/godot-dismemberment/effects/scenes/blood_gpu_emitter_layer.gd")
const HEAD_NAMES := [&"head", &"head.x", &"skull", &"bip01 head", &"bip001 head"]
const WEIGHT_CACHE := &"brutal_head_weights"
const HEAD_MODIFIER := &"BrutalKillHiddenHead"
const BLOOD_SCALE := 0.82


class HiddenHead extends SkeletonModifier3D:
	var head_bone := -1
	var neck_bone := -1
	var neck_offset := Vector3.ZERO

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		if not is_instance_valid(skeleton):
			return
		var stump := skeleton.get_bone_global_pose(neck_bone) * neck_offset
		var visual_parent := skeleton.get_bone_parent(head_bone)
		if visual_parent >= 0:
			stump = skeleton.get_bone_global_pose(visual_parent).affine_inverse() * stump
		skeleton.set_bone_pose_position(head_bone, stump)
		skeleton.set_bone_pose_scale(head_bone, Vector3.ZERO)


static func head_zones(model: Node3D, profile: EnemyRagdollProfile = null) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	var skeleton := Ragdoll.find_skeleton(model)
	if skeleton == null:
		return zones
	var excluded: Array = model.get_meta(Ragdoll.CUT_BONES, [])
	var authored: Array[StringName] = []
	for body: EnemyRagdollBody in (profile.bodies if profile != null else []):
		if body == null:
			continue
		authored.append(body.bone)
		if body.bone in excluded or body.combat_region == EnemyRagdollBody.CombatRegion.OTHER:
			continue
		var bone := skeleton.find_bone(body.bone)
		if bone < 0:
			continue
		if body.combat_region != EnemyRagdollBody.CombatRegion.HEAD and not _conventional_head(body.bone):
			continue
		var anchor := skeleton.get_bone_parent(bone)
		if anchor < 0:
			# Some deform rigs export their head as an independent root. Follow
			# the physical neck attachment recorded by the ragdoll profile.
			anchor = skeleton.find_bone(body.parent_bone)
		if anchor < 0 or anchor == bone:
			continue
		var radius := body.radius
		var height := body.height
		match body.shape:
			EnemyRagdollBody.Shape.BOX:
				radius = minf(body.size.x, body.size.z) * 0.5
				height = body.size.y
			EnemyRagdollBody.Shape.SPHERE:
				height = 2.0 * radius
		zones.append(_zone(skeleton, bone, anchor, Ragdoll.authored_body_pose(skeleton, body), radius, height))
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		if bone_name in authored or bone_name in excluded or skeleton.get_bone_parent(bone) < 0 \
				or not _conventional_head(bone_name) or not _has_head_weights(model, skeleton, bone):
			continue
		var pose := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		zones.append(_zone(skeleton, bone, skeleton.get_bone_parent(bone),
			pose.translated_local(Vector3.UP * 0.075), 0.105, 0.25))
	return zones


static func _conventional_head(bone: StringName) -> bool:
	var name := String(bone).get_file().to_lower()
	return StringName(name.get_slice(":", name.get_slice_count(":") - 1)) in HEAD_NAMES


static func _zone(skeleton: Skeleton3D, bone: int, anchor: int, pose: Transform3D,
		radius: float, height: float) -> Dictionary:
	return {"skeleton": skeleton, "bone": bone, "anchor": anchor, "center": pose.origin, "pose": pose,
		"radius": radius, "height": maxf(2.0 * radius, height)}


static func _has_head_weights(model: Node3D, skeleton: Skeleton3D, bone: int) -> bool:
	var cache: Dictionary = skeleton.get_meta(WEIGHT_CACHE, {})
	if not cache.has(bone):
		cache[bone] = _scan_head_weights(model, skeleton, bone)
		skeleton.set_meta(WEIGHT_CACHE, cache)
	return cache[bone]


static func _scan_head_weights(model: Node3D, skeleton: Skeleton3D, bone: int) -> bool:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin == null or mesh.mesh == null or mesh.get_node_or_null(mesh.skeleton) != skeleton:
			continue
		var binds := PackedInt32Array()
		for bind in mesh.skin.get_bind_count():
			var id := mesh.skin.get_bind_bone(bind)
			if id < 0:
				id = skeleton.find_bone(mesh.skin.get_bind_name(bind))
			while id >= 0 and id != bone:
				id = skeleton.get_bone_parent(id)
			if id == bone:
				binds.append(bind)
		if binds.is_empty():
			continue
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else []
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else []
			for index in mini(indices.size(), weights.size()):
				if weights[index] > 0.25 and indices[index] in binds:
					return true
	return false


static func find_head(model: Node3D, point: Vector3, profile: EnemyRagdollProfile,
		confirmed: Vector3 = Vector3.INF) -> Dictionary:
	var contact := confirmed if confirmed.is_finite() else point
	if not contact.is_finite():
		return {}
	for zone: Dictionary in head_zones(model, profile):
		var pose: Transform3D = zone.pose
		var radius: float = zone.radius
		var span := float(zone.height) * 0.5 - radius
		var local := pose.affine_inverse() * contact
		var axis := Vector3(0.0, clampf(local.y, -span, span), 0.0)
		if local.distance_squared_to(axis) <= (radius + 0.002) ** 2:
			return zone
	return {}


static func burst_head(head: Dictionary, corpse: Node3D, direction: Vector3) -> bool:
	if head.is_empty() or not is_instance_valid(corpse):
		return false
	var skeleton := head.skeleton as Skeleton3D
	var bone: int = head.bone
	if not is_instance_valid(skeleton) or bone < 0:
		return false
	var parent: int = head.anchor
	if parent < 0:
		return false
	var hidden: Array = corpse.get_meta(Ragdoll.CUT_BONES, [])
	var bone_name := skeleton.get_bone_name(bone)
	if bone_name in hidden:
		return false
	hidden.append(bone_name)
	corpse.set_meta(Ragdoll.CUT_BONES, hidden)
	var head_pose := skeleton.get_bone_global_pose(bone)
	var parent_pose := skeleton.get_bone_global_pose(parent)
	var neck_offset := parent_pose.affine_inverse() * head_pose.origin
	var modifier := HiddenHead.new()
	modifier.name = HEAD_MODIFIER
	modifier.head_bone = bone
	modifier.neck_bone = parent
	modifier.neck_offset = neck_offset
	skeleton.add_child(modifier)
	for child: Node in skeleton.get_children():
		var attachment := child as BoneAttachment3D
		if attachment == null:
			continue
		var attached_bone := skeleton.find_bone(attachment.bone_name)
		while attached_bone >= 0 and attached_bone != bone:
			attached_bone = skeleton.get_bone_parent(attached_bone)
		if attached_bone == bone:
			attachment.hide()
	var neck := BoneAttachment3D.new()
	neck.name = "BrutalKillNeck"
	neck.bone_name = skeleton.get_bone_name(parent)
	neck.transform = parent_pose
	var wound := Marker3D.new()
	wound.name = "Wound"
	wound.position = neck_offset
	neck.add_child(wound)
	skeleton.add_child(neck)
	_blood.call_deferred(corpse.get_instance_id(), wound.get_instance_id(), head.center, direction)
	return true


static func finish_handoff(corpse: Node3D) -> void:
	var skeleton := Ragdoll.find_skeleton(corpse)
	var modifier := skeleton.get_node_or_null(NodePath(HEAD_MODIFIER)) if skeleton != null else null
	if modifier != null:
		# Collapse mixed neck/hood weights into the current ragdoll stump.
		skeleton.move_child(modifier, skeleton.get_child_count() - 1)


static func _blood(corpse_id: int, wound_id: int, point: Vector3, direction: Vector3) -> void:
	var corpse := instance_from_id(corpse_id) as Node3D
	if corpse == null or not corpse.is_inside_tree() or not ClassDB.class_exists(&"GoreComponent"):
		return
	var emitter := ClassDB.instantiate(&"GoreComponent") as Node3D
	emitter.name = "BrutalKillBlood"
	emitter.disable_dismemberment = true
	emitter.enable_blood_skin_painting = false
	emitter.auto_apply_blood_material = false
	emitter.blood_pool_scale = 1.35
	emitter.blood_particle_scale = BLOOD_SCALE
	corpse.add_child(emitter)
	var excluded: Array[RID] = []
	var actor := corpse.get_parent() as CollisionObject3D
	if actor != null:
		excluded.append(actor.get_rid())
	var outward := Vector3.UP if not direction.is_finite() or direction.is_zero_approx() else direction.normalized()
	emitter.emit_blood_effect(&"brain_burst", point, (outward + Vector3.UP * 0.42).normalized(), 2,
		null, excluded)
	emitter.spawn_blood_droplets(point, Vector3.DOWN, excluded)
	var neck_pose := _neck_pose(wound_id, &"artery")
	if neck_pose.is_empty():
		return
	var at: Transform3D = neck_pose.pose
	emitter.emit_blood_effect(&"artery", at.origin, at.basis.y, 1, null, excluded, 1.10,
		_neck_pose.bind(wound_id, &"artery"), true)
	emitter.emit_blood_effect(&"dripping", at.origin, Vector3.DOWN, 1, null, excluded, 2.8,
		_neck_pose.bind(wound_id, &"dripping"), true)


static func _neck_pose(wound_id: int, family: StringName) -> Dictionary:
	var wound := instance_from_id(wound_id) as Marker3D
	if wound == null or not wound.is_inside_tree():
		return {}
	var direction := Vector3.DOWN if family == &"dripping" else wound.global_basis.y.normalized()
	return {"pose": BloodLayers.launch_pose(family, direction, BLOOD_SCALE, wound.global_position, true)}
