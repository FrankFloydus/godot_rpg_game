extends RefCounted
## World-space path shared by projectile aiming, clearance queries, and flight.

const MAX_CLEARANCE_CURVE_ERROR := 0.015


static func flight_time(origin: Vector3, target: Vector3, speed: float, gravity: float) -> float:
	if speed <= 0.0:
		return -1.0
	var offset := target - origin
	if gravity <= 0.0:
		return offset.length() / speed
	# Solve for the lower positive value of t² in |offset - acceleration * t² / 2|² = speed² * t².
	var speed_term := speed * speed - gravity * offset.y
	var discriminant := speed_term * speed_term - gravity * gravity * offset.length_squared()
	if speed_term <= 0.0 or discriminant < 0.0:
		return -1.0
	return sqrt(2.0 * offset.length_squared() / (speed_term + sqrt(discriminant)))


static func launch_velocity(origin: Vector3, target: Vector3, speed: float, gravity: float) -> Vector3:
	if speed <= 0.0:
		return Vector3.ZERO
	if origin.is_equal_approx(target):
		return Vector3.FORWARD * speed
	if gravity <= 0.0:
		return origin.direction_to(target) * speed
	var duration := flight_time(origin, target, speed, gravity)
	if duration <= 0.0:
		return Vector3.ZERO
	return (target - origin) / duration + Vector3.UP * (0.5 * gravity * duration)


static func position_at(origin: Vector3, velocity: Vector3, gravity: float, time: float) -> Vector3:
	return origin + velocity * time + Vector3.DOWN * (0.5 * gravity * time * time)


static func clearance_points(origin: Vector3, velocity: Vector3, gravity: float, target: Vector3) -> PackedVector3Array:
	if gravity <= 0.0:
		return PackedVector3Array([origin, target])
	var duration := flight_time(origin, target, velocity.length(), gravity)
	if duration < 0.0:
		return PackedVector3Array()
	# A parabola departs from its chord by g * dt² / 8 at the midpoint.
	var segment_time := sqrt(8.0 * MAX_CLEARANCE_CURVE_ERROR / gravity)
	var segment_count := maxi(4, ceili(duration / segment_time))
	var samples := PackedVector3Array([origin])
	for index in range(1, segment_count):
		samples.append(position_at(origin, velocity, gravity, duration * float(index) / segment_count))
	samples.append(target)
	return samples
