extends RefCounted
## Geometry for an authored base, shared by first-person equipment and ground loot.

const Gear := preload("res://script/items/bases.gd")
const DIRECTORY := "res://scenes/items/equipment"

static var _scenes: Dictionary[String, PackedScene] = {}


static func scene_for(base_id: String, type: String) -> PackedScene:
	if base_id.is_empty():
		return null
	for base: Dictionary in Gear.BASES:
		if base.get("id") != base_id or base.get("type") != type:
			continue
		if _scenes.has(base_id):
			return _scenes[base_id]
		var base_directory := DIRECTORY.path_join(base_id)
		var path := base_directory.path_join(base_id + ".glb")
		if not ResourceLoader.exists(path, "PackedScene"):
			path = base_directory.path_join(base_id + ".tscn")
		if ResourceLoader.exists(path, "PackedScene"):
			var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
			if scene != null:
				_scenes[base_id] = scene
			return scene
		break
	return null
