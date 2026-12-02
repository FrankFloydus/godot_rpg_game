@tool
extends Node3D
## Simulates the hanging first-person chain and resolves the authored head path for combat.

const LINK_LENGTH := 0.06
const HEAD_EYE_OFFSET := 0.08
const STEP := 1.0 / 120.0
const MAX_STEPS := 12
const SOLVER_PASSES := 24
const GRAVITY := 9.81
const LINK_DAMPING := 0.967
const HEAD_DAMPING := 0.979
# The forged head outweighs one link by roughly sixteen to one.
const HEAD_INVERSE_MASS := 0.064
const ANCHOR_RESPONSE := 16.0
const ANCHOR_MAX_LAG := 0.041
const MOVEMENT_RESPONSE := 9.0
const MAX_MOVEMENT_ACCELERATION := 3.3
const MAX_STEP_TRAVEL := 0.035
const GUIDED_EXIT_SPEED := 1.2
const RESET_DISTANCE := 0.85

@onready var _anchor := $ChainAnchor as Marker3D
@onready var _head := $Head as Node3D
@onready var _trace_root := $Head.get_node_or_null("TraceRoot") as Marker3D
@onready var _trace_tip := $Head.get_node_or_null("TraceTip") as Marker3D

var _links: Array[Node3D] = []
var _points := PackedVector3Array()
var _previous_points := PackedVector3Array()
var _rendered_points := PackedVector3Array()
var _input_anchor := Vector3.ZERO
var _filtered_velocity := Vector3.ZERO
var _step_remainder := 0.0


func _ready() -> void:
	for child in $Links.get_children():
		if child is Node3D:
			_links.append(child)


func reset_chain() -> void:
	_points.clear()
	_previous_points.clear()
	_rendered_points.clear()
	_step_remainder = 0.0


## Guide position is the desired head centre in this model's local coordinates.
## The simulation frame keeps world up and removes presentation moves of the whole weapon.
## During the active sweep, use full guide weight so the rendered head and contact guides agree.
func update_chain(delta: float, guide_local: Vector3, guided: bool, guide_blend := 1.0,
		world_to_frame := Transform3D.IDENTITY, body_velocity := Vector3.ZERO) -> void:
	if _links.is_empty():
		return
	var model_to_frame := world_to_frame * global_transform
	var anchor := model_to_frame * _anchor.position
	var scale_factor := model_to_frame.basis.y.length()
	if _points.is_empty() or _points[0].distance_squared_to(anchor) > RESET_DISTANCE * RESET_DISTANCE:
		_initialize_points(anchor, scale_factor)
		_filtered_velocity = body_velocity
	var weight := clampf(guide_blend, 0.0, 1.0) if guided else 0.0
	var direction := _direction_or(guide_local - _anchor.position, Vector3.DOWN)
	if weight == 1.0:
		_filtered_velocity = body_velocity
		_apply_guide(anchor, model_to_frame.basis * direction, delta)
	else:
		_advance_physics(anchor, scale_factor, body_velocity, delta)
	_render_chain(model_to_frame, direction, weight)


## Samples the tensioned contact pose without changing the live simulation or rendering.
func contact_geometry(model_transform: Transform3D, guide_local: Vector3) -> PackedVector3Array:
	var direction := _direction_or(guide_local - _anchor.position, Vector3.DOWN)
	var reach := float(_links.size()) * LINK_LENGTH + HEAD_EYE_OFFSET
	var head := model_transform * Transform3D(_segment_basis(direction), _anchor.position + direction * reach)
	var root := head * (_trace_root.position if _trace_root != null else Vector3.DOWN * 0.095)
	var tip := head * (_trace_tip.position if _trace_tip != null else Vector3.UP * 0.105)
	return PackedVector3Array([root, tip, root, tip, head.basis.z.normalized()])


func _initialize_points(anchor: Vector3, scale_factor: float) -> void:
	_points.resize(_links.size() + 2)
	_points[0] = anchor
	for index in range(1, _points.size()):
		_points[index] = _points[index - 1] + Vector3.DOWN * _length_at(index) * scale_factor
	_previous_points = _points.duplicate()
	_rendered_points = _points.duplicate()
	_input_anchor = anchor
	_step_remainder = 0.0


func _advance_physics(anchor: Vector3, scale_factor: float, body_velocity: Vector3, delta: float) -> void:
	var elapsed := clampf(delta, 0.0, STEP * MAX_STEPS)
	if elapsed == 0.0:
		_input_anchor = anchor
		return
	var until_first_step := STEP - _step_remainder
	_step_remainder += elapsed
	var steps := mini(floori(_step_remainder / STEP + 0.000001), MAX_STEPS)
	_step_remainder = maxf(_step_remainder - float(steps) * STEP, 0.0)
	var follow := 1.0 - exp(-ANCHOR_RESPONSE * STEP)
	var velocity_follow := 1.0 - exp(-MOVEMENT_RESPONSE * STEP)
	for step in steps:
		var fraction := (until_first_step + float(step) * STEP) / elapsed
		var incoming := _input_anchor.lerp(anchor, clampf(fraction, 0.0, 1.0))
		# Filter the haft bob and use resolved body acceleration to give starts and stops weight.
		var offset := (_points[0] - incoming) * (1.0 - follow)
		var velocity_step := (body_velocity - _filtered_velocity) * velocity_follow
		_filtered_velocity += velocity_step
		var drag := (velocity_step / STEP).limit_length(MAX_MOVEMENT_ACCELERATION)
		var acceleration := Vector3.DOWN * GRAVITY - drag
		_integrate(incoming + offset.limit_length(ANCHOR_MAX_LAG * scale_factor), scale_factor, acceleration)
	_input_anchor = anchor


func _integrate(anchor: Vector3, scale_factor: float, acceleration: Vector3) -> void:
	_points[0] = anchor
	for index in range(1, _points.size()):
		var point := _points[index]
		var damping := HEAD_DAMPING if index == _points.size() - 1 else LINK_DAMPING
		var velocity_step := (point - _previous_points[index]).limit_length(MAX_STEP_TRAVEL) * damping
		_previous_points[index] = point
		_points[index] += velocity_step + acceleration * STEP * STEP
	for pass_index in SOLVER_PASSES:
		for index in range(1, _points.size()):
			var relative := _points[index] - _points[index - 1]
			var correction := relative - _direction_or(relative, Vector3.DOWN) * _length_at(index) * scale_factor
			var near_mass := 0.0 if index == 1 else 1.0
			var far_mass := HEAD_INVERSE_MASS if index == _points.size() - 1 else 1.0
			var share := correction / (near_mass + far_mass)
			_points[index - 1] += share * near_mass
			_points[index] -= share * far_mass


func _apply_guide(anchor: Vector3, aim: Vector3, delta: float) -> void:
	_step_remainder = 0.0
	_input_anchor = anchor
	_points[0] = anchor
	for index in range(1, _points.size()):
		_points[index] = _points[index - 1] + aim * _length_at(index)
		var movement := (_points[index] - _rendered_points[index]) * (STEP / delta) if delta > 0.0 else Vector3.ZERO
		_previous_points[index] = _points[index] - movement.limit_length(GUIDED_EXIT_SPEED * STEP)


func _render_chain(model_to_frame: Transform3D, guide: Vector3, weight: float) -> void:
	var frame_to_model := model_to_frame.affine_inverse()
	var down := (frame_to_model.basis * Vector3.DOWN).normalized()
	var right := (frame_to_model.basis * Vector3.RIGHT).slide(down).normalized()
	var hanging := Basis(right, down, right.cross(down))
	var physical_start := _anchor.position
	var previous := _anchor.position
	_rendered_points[0] = model_to_frame * previous
	for index in range(1, _points.size()):
		var direction := guide
		if weight < 1.0:
			# Fit each link to its simulated point at the current handle. The drawn
			# guide blend never feeds back into the next partial simulation step.
			direction = _direction_or(frame_to_model * _points[index] - physical_start, down)
			physical_start += direction * _length_at(index)
			if weight > 0.0:
				var turn := Quaternion(direction, guide)
				direction = Quaternion.IDENTITY.slerp(turn, weight) * direction
		var endpoint := previous + direction * _length_at(index)
		_rendered_points[index] = model_to_frame * endpoint
		# Give the hanging links a well-defined roll even when they point straight down.
		var basis := _segment_basis(direction) if weight == 1.0 else Basis(Quaternion(down, direction)) * hanging
		if weight > 0.5 and weight < 1.0:
			var twist := basis.x.signed_angle_to(_segment_basis(direction).x, direction)
			basis = basis.rotated(direction, twist * smoothstep(0.5, 1.0, weight))
		if index <= _links.size():
			if index % 2 == 0:
				basis *= Basis(Vector3.UP, PI * 0.5)
			_links[index - 1].transform = Transform3D(basis, (previous + endpoint) * 0.5)
		else:
			_head.transform = Transform3D(basis, endpoint)
		previous = endpoint


func _length_at(index: int) -> float:
	return LINK_LENGTH if index <= _links.size() else HEAD_EYE_OFFSET


static func _direction_or(vector: Vector3, fallback: Vector3) -> Vector3:
	return vector.normalized() if vector.is_finite() and not vector.is_zero_approx() else fallback


static func _segment_basis(direction: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, direction))
