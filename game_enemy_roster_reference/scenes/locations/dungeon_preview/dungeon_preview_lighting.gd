@tool
extends RefCounted
## Places practical lights after checking occupied space and views from reachable routes.

const Rooms = preload("res://scenes/locations/dungeon_preview/dungeon_preview_rooms.gd")
const SCONCE := preload("res://shared/world/props/lighting/sconce/crypt_forged_sconce.glb")
const BRAZIER := preload("res://shared/world/props/lighting/brazier/crypt_forged_brazier.glb")
const VOTIVES := preload("res://shared/world/props/floor_votives/floor_votive_cluster.tscn")
const FLAME := preload("res://shared/world/effects/fire/torch_flame.tscn")
const COALS := preload("res://shared/world/effects/fire/coal_bed.tscn")

const EYE_HEIGHT := 1.56
const BODY_CLEARANCE := 0.33
const SCONCE_SCALE := 0.76
const BRAZIER_SCALE := 0.87
const TORCH_MOUNT_HEIGHT := 2.33
const SPOT_ANGLE := 43.0
const SCONCE_BOUNDS := AABB(Vector3(-0.237, 1.828, -0.386), Vector3(0.472, 0.576, 0.622))
const BRAZIER_BOUNDS := AABB(Vector3(-0.374, 0.0, -0.352), Vector3(0.748, 1.26, 0.704))
const VOTIVE_BOUNDS := AABB(Vector3(-0.228, 0.0, -0.115), Vector3(0.456, 0.28, 0.282))
const FUNERARY_VIGIL := {"kind": "sconce", "count": 1, "color": Color("e9bd9a"), "energy": 7.3,
	"range": 8.4, "attenuation": 1.22, "spot": true, "accent": Color("e3c4a9c4")}

const PROFILES := {
	"Torch passage": {"kind": "sconce", "count": 2, "color": Color("eec2a0"), "energy": 2.55,
		"range": 5.6, "attenuation": 1.55, "spot": false, "accent": Color("f1decac4")},
	"Ash brazier": {"kind": "brazier", "count": 1, "color": Color("e5a47c"), "energy": 3.45,
		"range": 5.65, "attenuation": 1.75, "spot": false, "accent": Color("e6c7b1c4")},
	"Votive pools": {"kind": "votives", "count": 2, "color": Color("ddba93"), "energy": 1.65,
		"range": 3.8, "attenuation": 1.9, "spot": false, "accent": Color.WHITE},
	"Cold vigil": {"kind": "brazier", "count": 1, "color": Color("a1adb9"), "energy": 3.95,
		"range": 5.9, "attenuation": 1.45, "spot": false, "accent": Color("8c9eadbb")},
	"Gutter flame": {"kind": "sconce", "count": 1, "color": Color("d6ad8f"), "energy": 4.7,
		"range": 5.5, "attenuation": 1.45, "spot": true, "accent": Color("dec4b2be")},
}

const THEME_PROFILES := {
	"burial": ["Votive pools", "Votive pools", "Cold vigil"],
	"reliquary": ["Cold vigil", "Torch passage", "Votive pools"],
	"ossuary": ["Votive pools", "Votive pools", "Gutter flame"],
	"gaol": ["Gutter flame", "Gutter flame", "Torch passage"],
	"collapse": ["Ash brazier", "Gutter flame", "Ash brazier"],
	"vigil": ["Torch passage", "Ash brazier", "Cold vigil"],
}


static func add_room_lights(room: Dictionary, doors: Dictionary, target: Node3D,
		wall_height: float = 3.2, obstacles: Array[AABB] = [], socket_seed: int = 0,
		passages: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["crypt lighting", socket_seed, room.id, room.level, room.rect])
	var options: Array = THEME_PROFILES.get(String(room.get("theme", "")), PROFILES.keys())
	var profile_name: String = options[rng.randi_range(0, options.size() - 1)]
	var profile: Dictionary = PROFILES[profile_name]
	var focus_direction: Vector3 = room.get("focus_direction", Vector3.ZERO)
	var focused := focus_direction != Vector3.ZERO
	if focused:
		profile_name = "Funerary vigil"
		profile = FUNERARY_VIGIL
	var fixtures: Array[Dictionary] = []
	var solids: Array[AABB] = []
	var result := {"profile": profile_name, "fixtures": fixtures, "bounds": solids}
	var cells: Array[Vector2i] = []
	cells.assign(room.cells)
	cells.sort()
	if cells.is_empty():
		return result

	var floor_y: float = room.level * Rooms.DECK_HEIGHT
	var interior: Dictionary[Vector2i, bool] = {}
	for cell in cells:
		interior[cell] = true
	var observers := _approaches(cells, room.get("center", cells[0]), doors, passages, floor_y, obstacles)
	var sites := _lighting_sites(cells, interior, doors, passages, floor_y, wall_height, profile.kind,
		obstacles, observers, rng)
	if sites.is_empty() and profile.kind != "sconce":
		# Large fittings can run out of clear floor sockets. Keep the profile's color and falloff.
		sites = _lighting_sites(cells, interior, doors, passages, floor_y, wall_height, "sconce",
			obstacles, observers, rng)
	if sites.is_empty():
		return result
	var focus: Vector3 = room.get("illumination_focus", Vector3.INF)
	if focus.is_finite():
		for site in sites:
			if focused:
				site.aim = focus
			var focus_score := _focus_score(site, focus, profile, interior, obstacles)
			if is_zero_approx(focus_score):
				site.erase("aim")
			if focused:
				var front := focus_direction.dot(focus.direction_to(site.emitter))
				focus_score *= lerpf(0.38, 4.0, smoothstep(-0.08, 0.80, front))
			site.score += focus_score
	sites.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return first.score > second.score)
	var group := Node3D.new()
	group.name = "Room%02dLighting" % int(room.id)
	target.add_child(group)
	for site in sites:
		if fixtures.size() >= int(profile.count):
			break
		if not _fits_with_fixtures(site, fixtures):
			continue
		_place_fixture(group, site, profile, fixtures.size())
		fixtures.append(site)
		if site.kind == "brazier":
			solids.append(site.bounds)
	return result


static func _fits_with_fixtures(candidate: Dictionary, fixtures: Array[Dictionary]) -> bool:
	var emitter: Vector3 = candidate.emitter
	for fixture in fixtures:
		var occupied: AABB = fixture.bounds
		var bounds: AABB = candidate.bounds
		if emitter.distance_squared_to(fixture.emitter) < 6.25 \
				or occupied.intersects_segment(candidate.observer, emitter) != null \
				or bounds.intersects_segment(fixture.observer, fixture.emitter) != null:
			return false
	return true


static func _approaches(cells: Array[Vector2i], center: Vector2i, doors: Dictionary,
		passages: Dictionary, floor_y: float, obstacles: Array[AABB]) -> Array[Vector3]:
	var clear: Dictionary[Vector2i, bool] = {}
	for cell in cells:
		var point := _position(cell, floor_y + EYE_HEIGHT)
		var body := AABB(point - Vector3(BODY_CLEARANCE, EYE_HEIGHT, BODY_CLEARANCE),
			Vector3(BODY_CLEARANCE * 2.0, 1.68, BODY_CLEARANCE * 2.0))
		if not _overlaps(body, obstacles, 0.01):
			clear[cell] = true
	var route: Array[Vector2i] = []
	var visited: Dictionary[Vector2i, bool] = {}
	if clear.has(center):
		visited[center] = true
		route.append(center)
	for cell: Vector2i in doors:
		if clear.has(cell) and not visited.has(cell):
			visited[cell] = true
			route.append(cell)
	if route.is_empty():
		return []
	var front := 0
	while front < route.size():
		var from_cell := route[front]
		front += 1
		for heading: Vector2i in Rooms.CARDINAL:
			var next := from_cell + heading
			if not clear.has(next) or visited.has(next):
				continue
			var from := _position(from_cell, floor_y + 0.1)
			var to := _position(next, floor_y + 1.62)
			var lane := AABB(from.min(to), (from - to).abs()).grow(BODY_CLEARANCE)
			if _overlaps(lane, obstacles):
				continue
			visited[next] = true
			route.append(next)
	# Start with the actual entry and marked routes so they receive the highest visibility score.
	var eyes: Array[Vector3] = []
	for cell in route:
		if cell == center or doors.has(cell) or passages.has(cell):
			eyes.append(_position(cell, floor_y + EYE_HEIGHT))
	for cell in route:
		if not (cell == center or doors.has(cell) or passages.has(cell)):
			eyes.append(_position(cell, floor_y + EYE_HEIGHT))
	return eyes


static func _lighting_sites(cells: Array[Vector2i], interior: Dictionary, doors: Dictionary,
		passages: Dictionary, floor_y: float, wall_height: float, kind: String, obstacles: Array[AABB],
		observers: Array[Vector3], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	for cell in cells:
		if doors.has(cell) or (kind != "sconce" and passages.has(cell)):
			continue
		for normal: Vector2i in Rooms.CARDINAL:
			if interior.has(cell + normal):
				continue
			var site := _fixture_site(cell, normal, floor_y, wall_height, kind)
			if _overlaps(site.bounds, obstacles, 0.07) or _overlaps(site.glow_bounds, obstacles, 0.10):
				continue
			var seen := 0
			var score := rng.randf_range(0.0, 1.25)
			var best := -INF
			for index in observers.size():
				var eye := observers[index]
				var gap: Vector3 = eye - (site.emitter as Vector3)
				var distance := gap.length()
				if distance < 0.90 or distance > 8.0 or gap.dot(-Vector3(normal.x, 0, normal.y)) < 0.4:
					continue
				if not _sees_fixture(eye, site.emitter, interior, obstacles):
					continue
				seen += 1
				var priority := 2.8 - distance * 0.16 - float(index) * 0.045
				if priority > best:
					best = priority
					site.observer = eye
			if seen > 0:
				site.approach_cells = seen
				site.score = score + best + 0.32 * mini(seen, 8)
				sites.append(site)
	return sites


static func _fixture_site(cell: Vector2i, normal: Vector2i, floor_y: float, wall_height: float,
		kind: String) -> Dictionary:
	var outward := Vector3(normal.x, 0, normal.y)
	# The authored sconce backing reaches into local -Z, with the bowl centered over its origin.
	var rotation := atan2(-outward.x, -outward.z)
	var basis := Basis(Vector3.UP, rotation)
	var anchor := _position(cell, floor_y)
	var mesh_scale := 1.0
	var local_bounds := VOTIVE_BOUNDS
	var emitter_offset := Vector3(0, 0.35, 0)
	match kind:
		"brazier":
			anchor += outward * 0.42
			local_bounds = BRAZIER_BOUNDS
			mesh_scale = BRAZIER_SCALE
			emitter_offset.y = 1.24
		"sconce":
			mesh_scale = SCONCE_SCALE if wall_height > 1.0 else 0.44
			var height := minf(wall_height - 0.24, 1.94)
			var mount_distance := 0.907 - mesh_scale * 0.386
			anchor += outward * mount_distance + Vector3.UP * (height - mesh_scale * TORCH_MOUNT_HEIGHT)
			local_bounds = SCONCE_BOUNDS
			emitter_offset.y = TORCH_MOUNT_HEIGHT + 0.22
		_:
			anchor += outward * 0.69
	var model := Transform3D(basis.scaled(Vector3.ONE * mesh_scale), anchor)
	var emitter := model * emitter_offset
	var bounds := model * local_bounds
	return {"kind": kind, "model": model, "emitter": emitter, "bounds": bounds,
		"glow_bounds": AABB(emitter - Vector3(0.14, 0.08, 0.14), Vector3(0.28, 0.23, 0.28))}


static func _sees_fixture(eye: Vector3, emitter: Vector3, interior: Dictionary, obstacles: Array[AABB]) -> bool:
	for obstacle in obstacles:
		if obstacle.grow(0.045).intersects_segment(eye, emitter) != null:
			return false
	return _inside_room_segment(eye, emitter, interior)


static func _focus_score(site: Dictionary, focus: Vector3, profile: Dictionary,
		interior: Dictionary, obstacles: Array[AABB]) -> float:
	var emitter: Vector3 = site.emitter
	var front := focus
	var nearest := emitter.distance_squared_to(focus)
	var reaches_kit := true
	# The first solid in the focus socket is the visible face of the intended prop.
	# A nearer solid in a different socket would shade that face.
	var focus_cell := _horizontal_cell(focus)
	for obstacle in obstacles:
		var hit: Variant = obstacle.grow(0.025).intersects_segment(emitter, focus)
		if hit == null:
			continue
		var distance_squared := emitter.distance_squared_to(hit)
		if distance_squared < nearest:
			front = hit
			nearest = distance_squared
			reaches_kit = _horizontal_cell(obstacle.get_center()) == focus_cell
	var radius: float = profile.range
	if not reaches_kit or nearest >= radius * radius or not _inside_room_segment(emitter, front, interior):
		return 0.0
	var falloff := pow(1.0 - sqrt(nearest) / radius, float(profile.attenuation))
	if profile.spot:
		var alignment := _spot_direction(site).dot(emitter.direction_to(front))
		falloff *= smoothstep(cos(deg_to_rad(SPOT_ANGLE)), 0.91, alignment)
	# Favor a lit front or side from the selected approach without requiring one exact view.
	var observer: Vector3 = site.observer
	var facing := focus.direction_to(observer).dot(focus.direction_to(emitter))
	return 5.8 * sqrt(falloff) * lerpf(0.55, 1.0, (facing + 1.0) * 0.5)


static func _inside_room_segment(first: Vector3, last: Vector3, interior: Dictionary) -> bool:
	# A sightline can cross an excluded tile around an L-shaped or recessed room.
	var divisions := maxi(1, ceili(first.distance_to(last) * 5.0))
	for index in range(1, divisions):
		if not interior.has(_horizontal_cell(first.lerp(last, float(index) / divisions))):
			return false
	return true


static func _horizontal_cell(point: Vector3) -> Vector2i:
	return Vector2i(roundi(point.x / Rooms.CELL_WIDTH), roundi(point.z / Rooms.CELL_WIDTH))


static func _overlaps(bounds: AABB, obstacles: Array[AABB], margin: float = 0.0) -> bool:
	for obstacle in obstacles:
		if bounds.intersects(obstacle.grow(margin)):
			return true
	return false


static func _position(cell: Vector2i, y: float) -> Vector3:
	return Vector3(cell.x * Rooms.CELL_WIDTH, y, cell.y * Rooms.CELL_WIDTH)


static func _place_fixture(group: Node3D, site: Dictionary, profile: Dictionary, index: int) -> void:
	var model: Transform3D = site.model
	var source: PackedScene = SCONCE
	match String(site.kind):
		"brazier": source = BRAZIER
		"votives": source = VOTIVES
	var fixture := source.instantiate() as Node3D
	fixture.name = "%s%d" % [String(site.kind).capitalize(), index + 1]
	fixture.transform = model
	group.add_child(fixture)
	if site.kind == "votives":
		# The smallest votives use a single emitter each. Keep sparks and smoke for the larger fires.
		var embedded_light := fixture.get_node("Candlelight") as OmniLight3D
		embedded_light.free()
		for child in fixture.get_children():
			if child is Node3D and child.has_node("FlameTongues"):
				_trim_candle_flame(child)
	else:
		var fire_height := TORCH_MOUNT_HEIGHT if site.kind == "sconce" else 1.14
		var coals := COALS.instantiate() as Node3D
		coals.position = Vector3(0.0, fire_height - 0.012, 0.0)
		coals.scale = Vector3.ONE * (0.95 if site.kind == "sconce" else 1.35)
		fixture.add_child(coals)
		var flame := FLAME.instantiate() as Node3D
		flame.position = Vector3(0.0, fire_height, 0.0)
		flame.scale = Vector3.ONE * (0.69 if site.kind == "sconce" else 0.94)
		fixture.add_child(flame)
		for child in flame.get_children():
			if child is GPUParticles3D:
				child.set_instance_shader_parameter("flame_tint", profile.accent)
		if site.kind == "sconce":
			flame.get_node("Smoke").free()

	var light: Light3D
	if profile.spot:
		var spot := SpotLight3D.new()
		spot.spot_angle = SPOT_ANGLE
		spot.spot_range = profile.range
		spot.spot_attenuation = profile.attenuation
		spot.spot_angle_attenuation = 0.85
		light = spot
	else:
		var omni := OmniLight3D.new()
		omni.omni_range = profile.range
		omni.omni_attenuation = profile.attenuation
		light = omni
	light.name = "%sPool" % fixture.name
	light.light_color = profile.color
	light.light_energy = float(profile.energy) * (1.0 if index == 0 else 0.73)
	# Each room has one shadow-casting key light. Secondary practicals fill locally.
	light.shadow_enabled = index == 0 and site.kind != "votives"
	light.distance_fade_enabled = true
	light.distance_fade_begin = 85.0
	light.distance_fade_shadow = 18.0
	light.distance_fade_length = 18.0
	light.position = site.emitter
	group.add_child(light)
	if profile.spot:
		light.basis = Basis.looking_at(_spot_direction(site))
	if site.has("aim"):
		# A little same-source spill reads on the masonry above the aimed spotlight.
		var spill := OmniLight3D.new()
		spill.name = "SconceSpill"
		spill.light_color = profile.color
		spill.light_energy = 0.70
		spill.omni_range = 4.2
		spill.omni_attenuation = 1.55
		spill.position = light.position
		group.add_child(spill)


static func _spot_direction(site: Dictionary) -> Vector3:
	var aim: Vector3 = site.get("aim", site.observer - Vector3.UP * (EYE_HEIGHT - 0.22))
	return (site.emitter as Vector3).direction_to(aim)


static func _trim_candle_flame(flame: Node3D) -> void:
	var tongues := flame.get_node("FlameTongues") as GPUParticles3D
	tongues.amount = 5
	flame.get_node("Embers").free()
	flame.get_node("Smoke").free()
