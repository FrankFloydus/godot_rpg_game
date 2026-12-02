extends RefCounted
## A small weighted rig for testing contact feedback and detached body parts.

const JOINTS := [
	[&"Pelvis", -1, Vector3(0, 0.86, 0), Vector3(0.39, 0.24, 0.24)],
	[&"Spine", 0, Vector3(0, 0.34, 0), Vector3(0.42, 0.40, 0.24)],
	[&"Head", 1, Vector3(0, 0.43, 0), Vector3(0.26, 0.29, 0.24)],
	[&"ArmLeft", 1, Vector3(-0.26, 0.15, 0), Vector3(0.20, 0.17, 0.15)],
	[&"ArmLeftBend", 3, Vector3(-0.19, -0.18, 0), Vector3(0.17, 0.21, 0.13)],
	[&"ArmRight", 1, Vector3(0.26, 0.15, 0), Vector3(0.20, 0.17, 0.15)],
	[&"ArmRightBend", 5, Vector3(0.19, -0.18, 0), Vector3(0.17, 0.21, 0.13)],
	[&"LegLeft", 0, Vector3(-0.15, -0.25, 0), Vector3(0.17, 0.42, 0.17)],
	[&"LegRight", 0, Vector3(0.15, -0.25, 0), Vector3(0.17, 0.42, 0.17)],
]


static func attach(model: Node3D) -> void:
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	model.add_child(skeleton)
	skeleton.owner = model
	for index in JOINTS.size():
		var joint: Array = JOINTS[index]
		skeleton.add_bone(joint[0])
		skeleton.set_bone_parent(index, joint[1])
		skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, joint[2]))
	skeleton.reset_bone_poses()

	var skin := Skin.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in JOINTS.size():
		var rest := skeleton.get_bone_global_rest(index)
		skin.add_bind(index, rest.affine_inverse())
		_append_joint_geometry(surface, index, rest.origin, JOINTS[index][3])
	var mesh := MeshInstance3D.new()
	mesh.name = "EnemySkin"
	mesh.mesh = surface.commit()
	mesh.skin = skin
	mesh.skeleton = NodePath("..")
	skeleton.add_child(mesh)
	mesh.owner = model


static func _append_joint_geometry(surface: SurfaceTool, joint: int, center: Vector3, size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var element_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for index: int in element_indices:
		surface.set_bones(PackedInt32Array([joint, 0, 0, 0]))
		surface.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		surface.set_normal(normals[index])
		surface.add_vertex(vertices[index] + center)
