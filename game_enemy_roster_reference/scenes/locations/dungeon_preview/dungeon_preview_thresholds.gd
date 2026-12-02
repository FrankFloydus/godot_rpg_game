@tool
extends RefCounted
## Dressed stone around the existing aperture, expressed as unit box transforms.

const CLEAR_HALF_WIDTH := 0.46
const JOINT := 0.006


static func stones(base: Vector3, direction: Vector3i, opening_width: float,
		opening_height: float, wall_height: float, variant: int) -> Array[Transform3D]:
	var frame: Array[Transform3D] = []
	if wall_height < opening_height or opening_width < 1.40:
		return frame
	var normal := Vector3(direction).normalized()
	var portal := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), base)
	var half_width := opening_width * 0.5
	var broad := opening_width >= 2.0
	var style := posmod(variant, 3)
	var flat := style == 0 and not broad
	var rise := 0.23 if flat else (0.47 if broad else 0.37)
	var spring := opening_height - rise
	var arch_start := half_width - 0.16 if flat else CLEAR_HALF_WIDTH + 0.027
	var arch_end := half_width + (0.10 if broad else 0.076)
	var headroom := wall_height - opening_height

	for side in [-1.0, 1.0]:
		_append_jamb(frame, portal, side, half_width, spring, broad, style)
		var divisions := 2 if flat else (5 if broad else 4)
		for index in divisions:
			var first := float(index) / float(divisions)
			var last := float(index + 1) / float(divisions)
			var profile := 1.0 if flat else (1.65 if style == 2 else 2.2)
			var a := _soffit(arch_start, arch_end, opening_height, rise, profile, first)
			var b := _soffit(arch_start, arch_end, opening_height, rise, profile, last)
			_append_arch_stone(frame, portal, side, a, b, wall_height, style)
			# Bed the carving into the lintel and existing jamb instead of leaving a hole behind it.
			var fill_end := minf(b.x, half_width)
			var fill_top := minf(opening_height + 0.025, wall_height)
			if fill_end > a.x and fill_top > a.y + 0.012:
				var fill_bottom := a.y + 0.012
				var fill_center := Vector2(side * (a.x + fill_end) * 0.5, (fill_top + fill_bottom) * 0.5)
				_append_box(frame, portal, fill_center,
					Vector3(fill_end - a.x + 0.002, fill_top - fill_bottom, 0.214))

	if headroom > 0.012:
		var crown_height := minf(headroom, 0.208 if flat else 0.17)
		var crown_width := arch_start * 2.0 + 0.14
		_append_box(frame, portal, Vector2(0.0, opening_height + crown_height * 0.5),
			Vector3(crown_width, crown_height, 0.428 if flat else 0.382))
		if not flat and crown_height >= 0.10:
			var boss_width := 0.32 if broad else 0.24
			_append_box(frame, portal, Vector2(0.0, opening_height + crown_height * 0.58),
				Vector3(boss_width, crown_height * 0.82, 0.456))
	return frame


static func _append_jamb(frame: Array[Transform3D], portal: Transform3D, side: float,
		half_width: float, spring: float, broad: bool, style: int) -> void:
	var toe_width := 0.30 if broad else 0.23
	var toe_height := 0.18 if broad else 0.13
	var cap_height := 0.17 if broad else 0.13
	_append_box(frame, portal, Vector2(side * (half_width + toe_width * 0.5), toe_height * 0.5),
		Vector3(toe_width, toe_height, 0.446))
	var courses := 5 if broad else 4
	var course_height := (spring - toe_height - cap_height) / float(courses)
	for course in courses:
		var depth := 0.388 if (course + style) % 2 == 0 else 0.352
		var width := toe_width * (0.86 if (course + style) % 2 == 0 else 0.95)
		var center_y := toe_height + course_height * (float(course) + 0.5)
		_append_box(frame, portal, Vector2(side * (half_width + width * 0.5), center_y),
			Vector3(width, course_height - JOINT, depth))
	var cap_inset := 0.072 if broad else 0.056
	var width := toe_width + cap_inset
	_append_box(frame, portal, Vector2(side * (half_width - cap_inset + width * 0.5), spring - cap_height * 0.38),
		Vector3(width, cap_height * 1.20, 0.44))


static func _soffit(start: float, finish: float, height: float, rise: float, shape: float, t: float) -> Vector2:
	return Vector2(lerpf(start, finish, t), height - rise * pow(t, shape))


static func _append_arch_stone(frame: Array[Transform3D], portal: Transform3D, side: float,
		a: Vector2, b: Vector2, wall_height: float, style: int) -> void:
	var span := b - a
	var tangent := span.normalized()
	var outward := Vector2(-tangent.y, tangent.x)
	var length := span.length() + 0.006
	var midpoint := (a + b) * 0.5
	var available := wall_height - midpoint.y - absf(tangent.y) * length * 0.5
	var thickness := minf(0.19 if style == 2 else 0.155, available / outward.y)
	if thickness <= 0.015:
		return
	var center := midpoint + outward * (thickness * 0.5)
	center.x *= side
	_append_box(frame, portal, center, Vector3(length, thickness, 0.405), tangent.angle() * side)


static func _append_box(frame: Array[Transform3D], portal: Transform3D,
		center: Vector2, size: Vector3, angle := 0.0) -> void:
	var stone := Transform3D(Basis(Vector3.BACK, angle).scaled_local(size), Vector3(center.x, center.y, 0.0))
	frame.append(portal * stone)
