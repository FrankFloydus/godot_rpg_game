@tool
extends EditorScenePostImport
## Keep the authored vault shape and batch static meshes after import.

const FLOOR_MESHES := {
	"West aisle, staggered slate courses": true,
	"East aisle, staggered slate courses": true,
	"West nave boundary, worn sandstone": true,
	"East nave boundary, worn sandstone": true,
	"South nave, broad slate flags": true,
	"North nave, broad slate flags": true,
	"Cut stone wind rose in the nave crossing": true,
}
const SECTION_METRES := 8.0


func _post_import(scene: Node) -> Object:
	var sections: Dictionary[Vector2i, Dictionary] = {}
	for child in scene.get_children():
		var instance := child as MeshInstance3D
		if instance == null or instance.mesh == null or instance.get_child_count() != 0:
			continue
		if _is_paving(instance):
			instance.free()
			continue
		_add_to_sections(instance, sections)
		instance.free()
	for key: Vector2i in sections:
		var section_mesh := ArrayMesh.new()
		for builder: SurfaceTool in sections[key].values():
			builder.commit(section_mesh)
		var section := MeshInstance3D.new()
		section.name = "VaultSection_%d_%d" % [key.x, key.y]
		section.mesh = section_mesh
		scene.add_child(section)
		section.owner = scene
	return scene


func _is_paving(instance: MeshInstance3D) -> bool:
	return FLOOR_MESHES.has(instance.name)


func _add_to_sections(instance: MeshInstance3D, sections: Dictionary[Vector2i, Dictionary]) -> void:
	var center := instance.transform * instance.get_aabb().get_center()
	var key := Vector2i(floori(center.x / SECTION_METRES), floori(center.z / SECTION_METRES))
	if not sections.has(key):
		sections[key] = {}
	var surfaces: Dictionary = sections[key]
	for index in instance.mesh.get_surface_count():
		var material := instance.get_active_material(index)
		var builder: SurfaceTool = surfaces.get(material)
		if builder == null:
			builder = SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			builder.set_material(material)
			surfaces[material] = builder
		builder.append_from(instance.mesh, index, instance.transform)
