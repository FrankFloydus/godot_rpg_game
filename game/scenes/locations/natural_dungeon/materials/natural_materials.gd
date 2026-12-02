extends RefCounted
## Builds the shared metre-scaled surface palette for the natural dungeon studies.

const TerrainShader := preload("res://scenes/locations/natural_dungeon/materials/natural_terrain.gdshader")
const WaterShader := preload("res://scenes/locations/natural_dungeon/materials/fen_water.gdshader")
const BASE_PATH := "res://scenes/locations/natural_dungeon/materials/"


static func create() -> Dictionary:
	var cave_rock := _terrain("limestone", Color(0.83, 0.87, 0.94), Vector2(3.2, 2.8), 0.78)
	var cave_floor := _terrain("cave_scree", Color(0.84, 0.82, 0.78), Vector2(2.6, 2.6), 0.53)
	var canyon_rock := _terrain("sandstone", Color(0.78, 0.90, 0.98), Vector2(4.3, 2.65), 0.72)
	var canyon_floor := _terrain("canyon_silt", Color(0.79, 0.91, 0.98), Vector2(3.1, 3.1), 0.56)
	var swamp_mud := _terrain("peat_mud", Color(0.76, 0.78, 0.70), Vector2(2.7, 2.7), 0.54)
	var swamp_grass := _terrain("fen_moss", Color(0.79, 0.88, 0.70), Vector2(1.9, 1.9), 0.64)
	var swamp_bark := _terrain("fen_bark", Color(0.84, 0.83, 0.77), Vector2(1.15, 2.1), 0.73)
	var swamp_water := ShaderMaterial.new()
	swamp_water.shader = WaterShader
	return {
		"cave_rock": cave_rock,
		"cave_floor": cave_floor,
		"cave_shell": _blend(cave_rock, cave_floor),
		"canyon_rock": canyon_rock,
		"canyon_floor": canyon_floor,
		"swamp_mud": swamp_mud,
		"swamp_grass": swamp_grass,
		"swamp_bark": swamp_bark,
		"swamp_water": swamp_water,
		"swamp_ground": _blend(swamp_mud, swamp_grass),
	}


static func _terrain(key: String, tint: Color, tile_metres: Vector2, relief: float) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = TerrainShader
	surface.set_shader_parameter("stone_color", _load_texture(key + "_albedo.png", Color(0.48, 0.46, 0.40)))
	surface.set_shader_parameter("stone_normal", _load_texture(key + "_normal.png", Color(0.5, 0.5, 1.0)))
	surface.set_shader_parameter("tone", tint)
	surface.set_shader_parameter("tile_metres", tile_metres)
	surface.set_shader_parameter("relief", relief)
	return surface


static func _blend(base: ShaderMaterial, cover: ShaderMaterial) -> ShaderMaterial:
	var surface := base.duplicate() as ShaderMaterial
	surface.set_shader_parameter("blend_cover", true)
	surface.set_shader_parameter("cover_color", cover.get_shader_parameter("stone_color"))
	surface.set_shader_parameter("cover_normal", cover.get_shader_parameter("stone_normal"))
	surface.set_shader_parameter("cover_tone", cover.get_shader_parameter("tone"))
	surface.set_shader_parameter("cover_tile_metres", cover.get_shader_parameter("tile_metres"))
	surface.set_shader_parameter("cover_relief", cover.get_shader_parameter("relief"))
	return surface


static func _load_texture(filename: String, fallback: Color) -> Texture2D:
	var path := BASE_PATH + filename
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	# Script-only geometry fixtures can build a scene before its first texture import.
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGB8)
	image.fill(fallback)
	return ImageTexture.create_from_image(image)
