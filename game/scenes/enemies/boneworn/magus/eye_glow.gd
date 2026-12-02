extends MeshInstance3D
## Draw a brief, depth-tested history of an eye socket's world motion.

const SAMPLE_INTERVAL := 1.0 / 75.0
const TRAIL_LIFE := 0.14
const MAX_LENGTH := 0.105
const HALF_WIDTH := 0.0075
const MIN_SEGMENT := 0.0012

@onready var _trail: MeshInstance3D = $MotionTrail

var _mesh := ImmediateMesh.new()
# XYZ is the sampled world position. W is its age in seconds.
var _samples: Array[Vector4] = []
var _last_position := Vector3.ZERO
var _has_last_position := false
var _boost := 0.0


func _ready() -> void:
	_trail.mesh = _mesh
	visibility_changed.connect(_refresh_visibility)
	_refresh_visibility()


func _refresh_visibility() -> void:
	var visible_now := is_visible_in_tree()
	set_process(visible_now)
	if not visible_now:
		_clear_history()


func _clear_history() -> void:
	_samples.clear()
	_mesh.clear_surfaces()
	_has_last_position = false
	_boost = 0.0
	set_instance_shader_parameter(&"motion_boost", 0.0)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_clear_history()
		return
	var eye := get_global_transform_interpolated()
	var scale_factor := eye.basis.z.length()
	var travel := _last_position.distance_to(eye.origin)
	if not _has_last_position or travel > scale_factor * MAX_LENGTH * 3.0:
		_clear_history()
		travel = 0.0
	_has_last_position = true
	_last_position = eye.origin

	var speed := travel / (delta * maxf(scale_factor, 0.001))
	_boost = lerpf(_boost, smoothstep(0.08, 0.90, speed), 1.0 - exp(-22.0 * delta))
	set_instance_shader_parameter(&"motion_boost", _boost)

	for index in _samples.size():
		_samples[index].w += delta
	while not _samples.is_empty() and _samples[0].w >= TRAIL_LIFE:
		_samples.pop_front()
	if _samples.is_empty() or _samples[-1].w >= SAMPLE_INTERVAL:
		_samples.append(Vector4(eye.origin.x, eye.origin.y, eye.origin.z, 0.0))

	var camera_pose := camera.get_global_transform_interpolated()
	var view := (camera_pose.origin - eye.origin).normalized()
	var facing := smoothstep(0.03, 0.52, eye.basis.z.normalized().dot(view))
	_draw_ribbon(eye.origin, camera_pose, scale_factor, facing)


func _draw_ribbon(origin: Vector3, camera_pose: Transform3D, scale_factor: float, facing: float) -> void:
	_mesh.clear_surfaces()
	if facing < 0.001 or _boost < 0.015 or scale_factor < 0.001:
		return
	var maximum_length := MAX_LENGTH * scale_factor
	var points := PackedVector3Array([origin])
	var ages := PackedFloat32Array([0.0])
	var distances := PackedFloat32Array([0.0])
	for index in range(_samples.size() - 1, -1, -1):
		var sample := _samples[index]
		var point := Vector3(sample.x, sample.y, sample.z)
		var length := points[-1].distance_to(point)
		if length < MIN_SEGMENT * scale_factor:
			continue
		var remaining := maximum_length - distances[-1]
		var fraction := minf(remaining / length, 1.0)
		points.append(points[-1].lerp(point, fraction))
		ages.append(lerpf(ages[-1], sample.w, fraction))
		distances.append(distances[-1] + length * fraction)
		if fraction < 1.0:
			break
	if points.size() < 2:
		return

	var local_from_world := _trail.get_global_transform_interpolated().affine_inverse()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in points.size():
		var point := points[index]
		var tangent := points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]
		var across := tangent.cross(camera_pose.origin - point).normalized()
		if across.is_zero_approx():
			across = camera_pose.basis.x.normalized()
		var age := ages[index] / TRAIL_LIFE
		var distance := distances[index] / maximum_length
		var width := across * HALF_WIDTH * scale_factor * lerpf(1.0, 0.27, maxf(age, distance))
		var opacity := facing * (1.0 - age) * (1.0 - distance) * lerpf(0.32, 0.95, _boost)
		_mesh.surface_set_color(Color(1.0, 1.0, 1.0, opacity))
		_mesh.surface_set_uv(Vector2(0.0, distance))
		_mesh.surface_add_vertex(local_from_world * (point - width))
		_mesh.surface_set_color(Color(1.0, 1.0, 1.0, opacity))
		_mesh.surface_set_uv(Vector2(1.0, distance))
		_mesh.surface_add_vertex(local_from_world * (point + width))
	_mesh.surface_end()
