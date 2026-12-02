@tool
class_name EnemyRagdollProfile
extends Resource
## Authored physical bodies for one creature's deform rig.

## Connected physical bodies in parent-first order. The first entry is the root body.
@export var bodies: Array[EnemyRagdollBody] = []

@export_group("Motion")
## Additional drag on the bodies' translation, applied alongside the world's damping.
@export_range(0.0, 20.0, 0.01, "or_greater") var linear_damp := 0.68
## Additional drag on the bodies' rotation. Higher values settle the corpse sooner.
@export_range(0.0, 20.0, 0.01, "or_greater") var angular_damp := 3.2
## Multiplier for world gravity while this creature is a ragdoll.
@export_range(0.0, 5.0, 0.01, "or_greater") var gravity_scale := 1.0


func validation_error() -> String:
	for value: float in [linear_damp, angular_damp, gravity_scale]:
		if not is_finite(value) or value < 0.0:
			return "Damping and gravity scale must be finite and at least zero."
	var body_bones: Dictionary[StringName, bool] = {}
	for index in bodies.size():
		var body := bodies[index]
		if body == null or body.bone.is_empty():
			return "Choose a bone for body %d." % (index + 1)
		if body_bones.has(body.bone):
			return "Bone %s is assigned to more than one body." % body.bone
		if index == 0 and not body.parent_bone.is_empty():
			return "Root body %s needs an empty parent." % body.bone
		if index > 0 and not body_bones.has(body.parent_bone):
			return "Choose an earlier parent body for %s." % body.bone
		if not _valid_body(body):
			return "Check %s's collider dimensions, transform, mass, friction, bounce, and joint limits." % body.bone
		body_bones[body.bone] = true
	var assigned := body_bones.duplicate()
	for body in bodies:
		for follower in body.followers:
			if follower.is_empty() or assigned.has(follower):
				return "Choose a distinct follower bone for %s (%s)." % [body.bone, follower]
			assigned[follower] = true
	return ""


func _valid_body(body: EnemyRagdollBody) -> bool:
	return body.offset.is_finite() and body.rotation_degrees.is_finite() \
		and body.joint_offset.is_finite() and body.joint_rotation_degrees.is_finite() \
		and _valid_shape(body) \
		and is_finite(body.mass) and body.mass >= 0.05 \
		and body.friction >= 0.0 and body.friction <= 1.0 \
		and body.restitution >= 0.0 and body.restitution <= 1.0 \
		and body.swing_y_degrees >= 0.0 and body.swing_y_degrees <= 179.9 \
		and body.swing_z_degrees >= 0.0 and body.swing_z_degrees <= 179.9 \
		and body.twist_min_degrees >= -180.0 and body.twist_min_degrees <= body.twist_max_degrees \
		and body.twist_max_degrees <= 180.0 \
		and is_finite(body.joint_friction) and body.joint_friction >= 0.0


func _valid_shape(body: EnemyRagdollBody) -> bool:
	match body.shape:
		EnemyRagdollBody.Shape.BOX:
			return body.size.is_finite() and body.size[body.size.min_axis_index()] >= 0.01
		EnemyRagdollBody.Shape.SPHERE:
			return is_finite(body.radius) and body.radius >= 0.005
		EnemyRagdollBody.Shape.CAPSULE:
			return is_finite(body.radius) and body.radius >= 0.005 \
				and is_finite(body.height) and body.height >= body.radius * 2.0
	return false
