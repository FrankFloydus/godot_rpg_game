extends RefCounted
## Builds the walkable shell from the same placements used by the preview meshes.

const FLOOR_BATCHES := ["floor", "upper_floor", "corridor"]
const FACE_BATCHES := [
	"wall_face", "wall_return", "door_return", "wall_cap", "ceiling", "stair_wall_face", "stair_ceiling",
]
const BOX_BATCHES := ["wall", "threshold_stone", "socket_solid"]
const WORLD_LAYER := 1


static func add_geometry(target: Node3D, batches: Dictionary, stairs: Array = [],
		cell_width: float = 2.0, deck_height: float = 4.8) -> StaticBody3D:
	var faces := PackedVector3Array()
	for batch: String in FLOOR_BATCHES:
		for tile: Transform3D in batches.get(batch, []):
			# Tile tops meet edge to edge without any interior vertical faces.
			_add_quad(faces, tile.origin + tile.basis.y * 0.5, tile.basis.z, tile.basis.x)
	for batch: String in FACE_BATCHES:
		for plane: Transform3D in batches.get(batch, []):
			_add_quad(faces, plane.origin, plane.basis.x, plane.basis.y)
	for batch: String in BOX_BATCHES:
		for solid: Transform3D in batches.get(batch, []):
			_add_box(faces, solid)
	if stairs.is_empty():
		for tread: Transform3D in batches.get("stair", []):
			_add_box(faces, tread)
	else:
		for stair: Dictionary in stairs:
			_add_ramp(faces, stair.lower, stair.upper, cell_width, deck_height)
	if faces.is_empty():
		return null

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = "PreviewCollision"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.add_child(collider)
	target.add_child(body)
	return body


static func _add_ramp(faces: PackedVector3Array, lower: Vector3i, upper: Vector3i,
		cell_width: float, deck_height: float) -> void:
	var dimensions := Vector3(cell_width, deck_height, cell_width)
	var lower_center := Vector3(lower) * dimensions
	var upper_center := Vector3(upper) * dimensions
	var heading := Vector3(upper.x - lower.x, 0.0, upper.z - lower.z).normalized()
	var landing_half_width := heading * (cell_width * 0.5)
	var start := lower_center + landing_half_width
	var finish := upper_center - landing_half_width
	# The collision ramp joins the deck surfaces at both edges beneath the rendered steps.
	var width := Vector3.UP.cross(heading) * cell_width
	_add_quad(faces, (start + finish) * 0.5, finish - start, width)


static func _add_box(faces: PackedVector3Array, box: Transform3D) -> void:
	var x := box.basis.x
	var y := box.basis.y
	var z := box.basis.z
	_add_quad(faces, box.origin + x * 0.5, y, z)
	_add_quad(faces, box.origin - x * 0.5, z, y)
	_add_quad(faces, box.origin + y * 0.5, z, x)
	_add_quad(faces, box.origin - y * 0.5, x, z)
	_add_quad(faces, box.origin + z * 0.5, x, y)
	_add_quad(faces, box.origin - z * 0.5, y, x)


static func _add_quad(faces: PackedVector3Array, center: Vector3, span: Vector3, rise: Vector3) -> void:
	var a := center - (span + rise) * 0.5
	var b := a + span
	var c := b + rise
	var d := a + rise
	faces.append_array([a, c, b, a, d, c])
