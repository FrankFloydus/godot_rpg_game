extends SceneTree
## Verifies the direct Blender instance, architectural physics and published PBR sets.

const Main := preload("res://scenes/game/main.tscn")
const MATERIALS := "res://scenes/locations/hub/materials/"
const ARCH_SOURCE := "res://scenes/locations/hub/architecture/refuge_architecture.blend"
const ARCH_MATERIALS := {
	"Flagstone Floor": "refuge_flagstone",
	"Enclosing Walls": "refuge_wall_masonry",
	"Round Columns": "refuge_dressed_stone",
	"Recessed Doorway Arches": "refuge_dressed_stone",
	"Longitudinal Stone Arcades": "refuge_dressed_stone",
	"Arcade Spandrels": "refuge_wall_masonry",
	"Groined Vaults": "refuge_vault_masonry",
	"Crossing Ribs": "refuge_dressed_stone",
	"Vault Intersection Bosses": "refuge_dressed_stone",
	"Raised Spandrels between Vaults": "refuge_wall_masonry",
	"Chancel Steps": "refuge_dressed_stone",
	"Transverse Vault Arches": "refuge_dressed_stone",
	"Forged Torch Sconces": "refuge_wrought_iron",
}
const FLOOR_PROBES: Array[Vector3] = [
	Vector3(0, 0, 9.8), Vector3(0, 0, 4), Vector3(0, 0, -6),
	Vector3(-9, 0, -2), Vector3(9, 0, -2),
]

var _failures := 0


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var main := Main.instantiate() as Node3D
	main.set_script(null)
	main.get_node("Player").process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	var hub := main.get_node("ActiveWorld/Hub") as Node3D
	var architecture := hub.get_node_or_null("RefugeArchitecture") as Node3D
	_expect(architecture != null and architecture.scene_file_path == ARCH_SOURCE,
		"Hub references the Blender source directly")
	if architecture == null:
		await _finish(main)
		return
	for fixture_name: String in [
		"Reclaimed Side Windows", "Leaded Clerestory Windows", "Reclaimed Chancel Arch",
		"Chancel Draped Standards", "Reclaimed Arrival Grille", "Reclaimed Sealed Recesses",
		"Brine Watcher", "Brine Watcher Pedestal",
	]:
		var restored := architecture.get_node_or_null(fixture_name) as MeshInstance3D
		_expect(restored != null and restored.mesh.get_faces().size() > 0,
			"Reclaimed fixture " + fixture_name)

	var floor := architecture.get_node("Flagstone Floor") as MeshInstance3D
	_expect(floor.mesh.get_faces().size() == 6 and floor.mesh.get_aabb().size.y < 0.001,
		"The floor is a single flat quad")
	var floor_collision := floor.get_node("StaticBody3D")
	await physics_frame
	await physics_frame
	var space := hub.get_world_3d().direct_space_state
	for point in FLOOR_PROBES:
		var world_point := hub.to_global(point)
		var ray := PhysicsRayQueryParameters3D.create(world_point + Vector3.UP, world_point - Vector3.UP, 1)
		var hit := space.intersect_ray(ray)
		_expect(hit.get("collider") == floor_collision, "Walkable floor at %s" % point)

	var arch_center := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		hub.to_global(Vector3(0, 1.65, 11.5)), hub.to_global(Vector3(0, 1.65, 15.1)), 1))
	var arch_side := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		hub.to_global(Vector3(2.0, 1.65, 11.5)), hub.to_global(Vector3(2.0, 1.65, 15.1)), 1))
	_expect(not arch_center.is_empty() and not arch_side.is_empty()
		and (arch_center["position"] as Vector3).z - (arch_side["position"] as Vector3).z > 1.5,
		"The arch has a real passage into a masonry recess and a solid jamb")
	for side: float in [-1.0, 1.0]:
		for z: float in [-9.2, -3.6, 2.1, 7.8]:
			var cut := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				hub.to_global(Vector3(side * 14.0, 3.1, z)),
				hub.to_global(Vector3(side * 15.4, 3.1, z)), 1))
			_expect(cut.is_empty(), "Aperture through side masonry at %s %s" % [side, z])
	var masonry := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		hub.to_global(Vector3(-14.0, 3.1, 5.5)), hub.to_global(Vector3(-15.4, 3.1, 5.5)), 1))
	_expect(masonry.get("collider") == architecture.get_node("Enclosing Walls/StaticBody3D"),
		"Side masonry stays solid between adjacent windows")
	for x: float in [-5.85, 5.85]:
		var column := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			hub.to_global(Vector3(x, 1.2, -2)), hub.to_global(Vector3(x, 1.2, 0.1)), 1))
		_expect(column.get("collider") == architecture.get_node("Round Columns/StaticBody3D"),
			"The circular columns have solid collision")

	for mesh_name: String in ARCH_MATERIALS:
		var piece := architecture.get_node_or_null(mesh_name) as MeshInstance3D
		_expect(piece != null, "Structural mesh " + mesh_name)
		if piece == null:
			continue
		var id: String = ARCH_MATERIALS[mesh_name]
		var material_path := MATERIALS + id + "/" + id + ".tres"
		_expect(piece.get_active_material(0).resource_path == material_path,
			"The %s uses its external PBR material" % mesh_name)
		_check_map_set(load(material_path) as StandardMaterial3D, id)

	var glass := load(MATERIALS + "leaded_glass/leaded_glass.tres") as StandardMaterial3D
	_expect(glass.metallic == 1.0 and glass.metallic_texture != null,
		"The leaded glass keeps an authored metal mask")
	_expect(main.get_children().any(func(node: Node) -> bool: return node is Light3D),
		"Room light controls are exposed directly in Main")
	for fixture_name: String in [
		"RefugeTorchWestNorth", "RefugeTorchWestSouth",
		"RefugeTorchEastNorth", "RefugeTorchEastSouth",
	]:
		var fixture := main.get_node_or_null(fixture_name)
		_expect(fixture != null and fixture.get_node_or_null("TorchLight") is OmniLight3D,
			"Editable torch instance " + fixture_name)
	_expect(main.get_node_or_null("RefugeEnvironment") is WorldEnvironment,
		"The refuge environment is editable in Main")
	_expect(hub.find_children("*", "Light3D", true, false).is_empty(),
		"Non-torch lights are authored in Main")
	await _finish(main)


func _check_map_set(material: StandardMaterial3D, id: String) -> void:
	_expect(material != null, "PBR resource " + id)
	if material == null:
		return
	_expect(material.albedo_texture != null and material.normal_enabled
		and material.normal_texture != null and material.roughness_texture != null
		and material.ao_enabled and material.ao_texture != null, "Full map set on " + id)
	_expect(material.texture_repeat and material.uv1_scale.is_equal_approx(Vector3.ONE),
		"Preserves repeating meter-scale UVs on " + id)
	_expect(material.metallic == (1.0 if id == "refuge_wrought_iron" else 0.0),
		"Correct metal class on " + id)


func _finish(main: Node3D) -> void:
	print("Cinderhold: %d PBR architecture meshes, %d floor probes, %d failures." %
		[ARCH_MATERIALS.size(), FLOOR_PROBES.size(), _failures])
	main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
