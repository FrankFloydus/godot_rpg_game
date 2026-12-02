extends SceneTree
## Exercises weapon sweeps against Godot physics shapes independent of enemy AI.

const MeleeSweep = preload("res://scenes/player/melee_sweep.gd")
const WeaponRoles = preload("res://shared/equipment/combat/weapon_roles.gd")
const WeaponView = preload("res://scenes/player/weapon_view.gd")
const AttackAnimation = preload("res://script/combat/attack_animation.gd")
const WEAPONS := ["unarmed", "sword_1h", "mace_1h", "axe_1h", "sword_2h", "mace_2h", "axe_2h", "staff"]
const EDGED_BASES := {
	"sword_1h": "oath_blade", "axe_1h": "grave_hatchet", "axe_2h": "tithe_cleaver", "sword_2h": "vigil_greatsword",
}
const TRACE_SAMPLES := 18
const MACE_CLIPS := {
	&"light": &"light_right", &"light_2": &"light_left",
	&"heavy": &"heavy_right", &"heavy_2": &"heavy_left",
}

class Target extends StaticBody3D:
	func aim_point() -> Vector3:
		return global_position

var _world := Node3D.new()
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	var center := _target(Vector3(0.02, 1.2, -1.75))
	var right := _target(Vector3(1.02, 1.2, -1.55))
	var left := _target(Vector3(-0.86, 1.2, -1.78))
	var rear := _target(Vector3(0.0, 1.2, 1.0))
	var distant := _target(Vector3(20.0, 1.2, -3.16))
	var behind_wall := _target(Vector3(40.0, 1.2, -1.75))
	var wall := _target(Vector3(40.0, 1.2, -0.96), 1, Vector3(2.8, 2.0, 0.17))
	var prop := _target(Vector3(60.0, 1.2, -1.42), 1)
	var blade_target := _target(Vector3(80.0, 1.5, -1.72))
	var mace_wall := _target(Vector3(87.0, 1.5, -1.0), 1, Vector3(2.0, 0.5, 0.12))
	prop.add_to_group(&"breakable_props")
	# Bodies enter the physics space before the sweep is sampled.
	await physics_frame
	await process_frame
	await physics_frame
	await process_frame

	var sword := _sweep("sword_1h", 0.0)
	var hits := _hit_bodies(sword)
	_check(hits == [center, left, right] or hits == [center, right, left],
		"The sword catches both flanks once and resolves the aimed enemy first")
	_check(not hits.has(rear) and sword.terrain_contact().is_empty(),
		"The swept volume leaves enemies behind the player and empty terrain alone")
	if not sword.contacts().is_empty():
		var hit := sword.contacts()[0]
		_check(Vector3(hit.point).distance_to(center.global_position) < 0.34
			and Vector3(hit.direction).x < -0.1,
			"The aimed enemy receives a local contact and right-to-left swing direction")
	_check(_hit_bodies(_sweep("mace_1h", 20.0)).is_empty()
		and _hit_bodies(_sweep("sword_2h", 20.0)) == [distant],
		"The longsword can reach a target outside the one-handed mace's strike")
	var occluded := _sweep("sword_2h", 40.0)
	_check(not _hit_bodies(occluded).has(behind_wall) and occluded.terrain_contact().get("rid") == wall.get_rid(),
		"A solid wall prevents damage and supplies terrain impact coordinates")
	var impact := occluded.terrain_contact()
	_check(Vector3(impact.get("point", Vector3.INF)).is_equal_approx(Vector3(40.0, 1.5, -0.875))
		and Vector3(impact.get("normal", Vector3.ZERO)).dot(Vector3.BACK) > 0.99,
		"The contact stays near the aim on the front face when the swing reaches it")
	var prop_attack := _sweep("axe_1h", 60.0)
	_check(_hit_bodies(prop_attack) == [prop] and prop_attack.terrain_contact().is_empty(),
		"A breakable receives one contact separate from ordinary terrain")
	_test_blade_motion(blade_target)
	_test_mace_terrain_window(mace_wall)
	await _test_authored_attacks()

	_world.free()
	print("godot_rpg_game melee sweep: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_blade_motion(target: Target) -> void:
	var view := Transform3D(Basis.IDENTITY, Vector3(target.position.x, target.position.y, 0.0))
	var space := _world.get_world_3d().direct_space_state
	var heel := view.origin + Vector3.FORWARD * 0.7
	var tip := view.origin + Vector3.FORWARD * 1.86
	var blade := PackedVector3Array([heel, tip])
	var thrust := MeleeSweep.new("sword_1h", false, RID(), view)
	thrust.trace_blade(space, view,
		PackedVector3Array([heel + Vector3.BACK * 0.7, tip + Vector3.BACK * 0.7]), blade)
	var cut := MeleeSweep.new("sword_1h", false, RID(), view)
	cut.trace_blade(space, view,
		PackedVector3Array([heel + Vector3.RIGHT * 0.7, tip + Vector3.RIGHT * 0.7]), blade)
	if _hit_bodies(thrust) != [target] or _hit_bodies(cut) != [target]:
		_check(false, "Both authored blade paths reach the same contact target")
		return
	var thrust_contact := WeaponRoles.contact("sword_1h", "funeral_rapier", false, thrust.contacts()[0])
	var cut_contact := WeaponRoles.contact("sword_1h", "funeral_rapier", false, cut.contacts()[0])
	_check(not WeaponRoles.can_sever(thrust_contact) and WeaponRoles.can_sever(cut_contact),
		"The moving blade trace distinguishes an axial thrust from an edged swing")


func _test_mace_terrain_window(wall: Target) -> void:
	var view := Transform3D(Basis.IDENTITY, Vector3(wall.position.x, wall.position.y, 0.0))
	var space := _world.get_world_3d().direct_space_state
	var heel := view.origin + Vector3(0.0, -0.09, -0.55)
	var tip := view.origin + Vector3(0.0, 0.09, -0.55)
	var motion := Vector3.FORWARD * 0.46
	var previous := PackedVector3Array([heel, tip])
	var current := PackedVector3Array([heel + motion, tip + motion])

	var active := MeleeSweep.new("mace_2h", false, RID(), view)
	active.trace_blade(space, view, previous, current, true)
	_check(active.terrain_contact().get("rid") == wall.get_rid(),
		"The mace head stops on a centered solid strike")

	var chamber := MeleeSweep.new("mace_2h", false, RID(), view)
	chamber.trace_blade(space, view, previous, current, true, 1.1)
	_check(chamber.terrain_contact().is_empty(), "The same overlap before Terrain Start does not stop the mace")

	var side_view := view.translated(Vector3.LEFT * 3.0)
	var outside := MeleeSweep.new("mace_2h", false, RID(), side_view)
	outside.trace_blade(space, side_view, previous, current, true)
	_check(outside.terrain_contact().is_empty(), "A solid overlap outside the mace gameplay aim cone does not stop it")

	# Keep the same physical collision and move the aim. The head must enter
	# the visible part of the cut before the wall can stop it.
	for offset: Vector3 in [Vector3.ZERO, Vector3.DOWN * 0.5, Vector3.LEFT * 0.75]:
		var aim := view.translated(offset)
		var mace := MeleeSweep.new("mace_2h", false, RID(), aim)
		mace.trace_blade(space, aim, previous, current, true)
		_check(mace.terrain_contact().is_empty() == (offset != Vector3.ZERO),
			"The mace cut accepts the centered overlap and rejects the high or wide overlap (%s)" % offset)

	# The active head can have cleared both faces of a thin wall before
	# Terrain Start. Recover the near face only during an approaching cut.
	var past_wall := PackedVector3Array([heel + Vector3.FORWARD * 0.7, tip + Vector3.FORWARD * 0.7])
	var deeper := PackedVector3Array([past_wall[0] + motion, past_wall[1] + motion])
	var occluded_head := MeleeSweep.new("mace_2h", false, RID(), view)
	occluded_head.trace_blade(space, view, past_wall, deeper, true, 0.5)
	var obstruction := occluded_head.terrain_contact()
	_check(obstruction.get("rid") == wall.get_rid() and float(obstruction.get("fraction", -1.0)) >= 0.5
		and absf(float(Vector3(obstruction.get("point", Vector3.INF)).z) + 0.94) < 0.001,
		"An armed mace cut resolves the visible near face even if the head has already passed through")
	var pulling_back := MeleeSweep.new("mace_2h", false, RID(), view)
	pulling_back.trace_blade(space, view, deeper, past_wall, true)
	_check(pulling_back.terrain_contact().is_empty(), "An occluded mace head moving away from cover does not stop")

	var charged := MeleeSweep.new("mace_2h", true, RID(), view)
	charged.trace_blade(space, view, past_wall, deeper, true, 0.0, 1.1)
	_check(charged.terrain_contact().is_empty(), "An approaching charged cut cannot stop before Impact")
	charged.trace_blade(space, view, deeper, past_wall, true, 0.0, 0.5)
	var charged_hit := charged.terrain_contact()
	_check(charged_hit.get("rid") == wall.get_rid() and float(charged_hit.get("fraction", 0.0)) >= 0.5
		and Vector3(charged_hit.get("normal", Vector3.ZERO)).dot(Vector3.BACK) > 0.99,
		"The charged cut uses the tracked near face once Impact arrives, even at the turn of the arc")

	var past_cover := MeleeSweep.new("mace_2h", true, RID(), view)
	past_cover.trace_blade(space, view, past_wall, deeper, true, 0.0, 1.1)
	past_cover.trace_blade(space, view, deeper, previous, true, 0.0, 1.0)
	_check(past_cover.terrain_contact().is_empty(), "A charged cut whose Impact pose has cleared cover does not stop")

	var back_face := MeleeSweep.new("mace_2h", true, RID(), view)
	back_face.trace_blade(space, view, past_wall, current, true)
	_check(back_face.terrain_contact().is_empty(), "A fresh charged contact cannot stop on a wall's exit face")


func _test_authored_attacks() -> void:
	var weapon_view := WeaponView.new()
	for socket_name: StringName in [&"MainHand", &"OffHand"]:
		var socket := Node3D.new()
		socket.name = socket_name
		weapon_view.add_child(socket)
	_world.add_child(weapon_view)
	weapon_view.set_process(false)
	var targets := {}
	for index in WEAPONS.size():
		var weapon: String = WEAPONS[index]
		if weapon == "staff":
			continue
		var origin := Vector3(100.0 + float(index) * 14.0, 1.5, 0.0)
		var covered_origin := origin + Vector3.RIGHT * 6.0
		var target_distance := 1.24 if weapon == "unarmed" else 1.53
		var target_offset := Vector3(0.0, -0.08, -target_distance)
		var target_size := Vector3(0.45, 0.66, 0.33)
		var target := _target(origin + target_offset, 4, target_size)
		_target(covered_origin + target_offset, 4, target_size)
		var wall := _target(covered_origin + Vector3.FORWARD * (target_distance - 0.35), 1,
			Vector3(2.8, 2.0, 0.12))
		targets[weapon] = {"origin": origin, "target": target, "cover_origin": covered_origin,
			"wall": wall}
	await physics_frame
	await process_frame
	await physics_frame

	var timings := {}
	for weapon: String in WEAPONS:
		var is_sword := weapon == "sword_1h"
		weapon_view.rebuild(weapon, "normal", "", "normal", "oath_blade" if is_sword else "")
		var authored := {}
		timings[weapon] = authored
		var has_alternating_three := EDGED_BASES.has(weapon) and not is_sword
		var is_maul := weapon == "mace_2h"
		if is_maul:
			_check_mace_clip_library(weapon_view)
		if weapon.begins_with("axe_"):
			_check_axe_ready_pose(weapon_view, weapon)
		for heavy: bool in [false, true]:
			var expected_stages := 3 if has_alternating_three else 2
			if is_maul:
				expected_stages = 3 if heavy else 4
			elif is_sword:
				expected_stages = 3 if heavy else 4
			var lane := "%s %s" % [weapon, "charged" if heavy else "light"]
			var tip_travel := PackedVector3Array()
			var impact_directions := PackedVector3Array()
			var clip_names: Array[StringName] = []
			for stage in range(1, expected_stages + 1):
				var name_key := &"heavy_down" if is_maul and heavy and stage == 3 \
					else weapon_view.attack_clip_name(heavy, stage)
				var animation := weapon_view.attack_animation(heavy, stage, name_key)
				var clip_label := "%s %s" % [weapon, name_key]
				if not clip_names.has(name_key):
					clip_names.append(name_key)
				var timing := AttackAnimation.read(animation) as AttackAnimation
				if not _check(timing != null and animation.has_marker(AttackAnimation.IMPACT)
						and timing.trace_start < timing.impact and timing.impact < timing.trace_end
						and timing.trace_end <= timing.input_buffer and timing.input_buffer < timing.length,
						"%s keeps ordered and editable Trace, Impact, and Buffer markers" % clip_label):
					continue
				authored[name_key] = timing
				if weapon == "sword_2h":
					_check(animation.has_marker(AttackAnimation.TERRAIN_START)
						and is_equal_approx(animation.get_marker_time(AttackAnimation.TERRAIN_START), timing.impact),
						"%s starts solid contact at its authored Impact marker" % clip_label)
				if weapon == "staff":
					continue
				var fixture: Dictionary = targets[weapon]
				var aim := Transform3D(Basis.IDENTITY, fixture.origin)
				var covered_aim := Transform3D(Basis.IDENTITY, fixture.cover_origin)
				var open_sweep := _sweep_authored_clip(weapon_view, weapon, heavy, name_key, timing, aim)
				var covered_sweep := _sweep_authored_clip(weapon_view, weapon, heavy, name_key, timing, covered_aim)
				var contacts := open_sweep.take_contacts()
				if _check(contacts.size() == 1 and contacts[0].target == fixture.target
						and open_sweep.take_contacts().is_empty(), "%s hits a frontal target only once" % clip_label):
					impact_directions.append(contacts[0].direction)
					if EDGED_BASES.has(weapon):
						_check_edged_contact(weapon_view, weapon, name_key, heavy, contacts[0], aim)
				_check(covered_sweep.take_contacts().is_empty()
					and covered_sweep.terrain_contact().get("rid") == fixture.wall.get_rid(),
					"%s produces a wall contact and cannot reach through cover" % clip_label)
				var blade_start := weapon_view.sample_blade(name_key, timing.trace_start, aim)
				var blade_end := weapon_view.sample_blade(name_key, timing.trace_end, aim)
				tip_travel.append(blade_end[1] - blade_start[1])
				if has_alternating_three:
					_check_strike_endpoints(clip_label, stage, blade_start[1] - aim.origin, blade_end[1] - aim.origin)
				elif is_maul and not heavy:
					var descending := stage >= 3
					var travel: Vector3 = tip_travel[-1]
					_check(travel.y < -0.85 if descending else absf(travel.x) > 1.0,
						"%s follows its authored %s cut" % [clip_label, "descending" if descending else "lateral"])
			_check(clip_names.size() == expected_stages, "%s has %d distinct chain stages" % [lane, expected_stages])
			if is_sword:
				_check_sword_cut_directions(lane, heavy, tip_travel, impact_directions)
			elif has_alternating_three:
				_check_three_strike_directions(lane, tip_travel, impact_directions)
			elif is_maul and not heavy:
				_check(tip_travel.size() == 4 and tip_travel[0].x * tip_travel[1].x < -0.01
					and tip_travel[2].x * tip_travel[3].x < -0.01,
					"The maul's lateral and descending lights each travel in both directions")
			elif weapon != "staff":
				_check(tip_travel.size() == expected_stages and tip_travel[0].x * tip_travel[1].x < -0.01,
					"%s follows through from opposing sides across the chain (%s)" % [lane, tip_travel])
				_check(impact_directions.size() == expected_stages and impact_directions[0].x * impact_directions[1].x < -0.01,
					"%s reports the opposite impact direction on its follow-up (%s)" % [lane, impact_directions])
				if is_maul:
					_check(tip_travel.size() == 3 and tip_travel[2].y < -0.85 and absf(tip_travel[2].x) < 0.22
						and impact_directions.size() == 3 and impact_directions[2].y < -0.50 \
						and absf(impact_directions[2].x) < 0.28,
						"The maul overhead's head path and contact drive downward through the center (%s, %s)"
						% [tip_travel, impact_directions])
	weapon_view.free()
	for family: String in ["mace", "axe"]:
		for clip: StringName in [&"light", &"light_2", &"heavy", &"heavy_2"]:
			var one: AttackAnimation = timings[family + "_1h"].get(clip)
			var two_clip: StringName = MACE_CLIPS[clip] if family == "mace" else clip
			var two: AttackAnimation = timings[family + "_2h"].get(two_clip)
			_check(one != null and two != null and two.length > one.length * 1.15
				and two.impact > one.impact and two.length - two.trace_end > one.length - one.trace_end,
				"Two-handed %s %s spends more time on anticipation and recovery" % [family, two_clip])


func _check_mace_clip_library(weapon_view: WeaponView) -> void:
	var model := weapon_view.get_node("MainHand").get_child(0)
	var animator := model.get_node("AnimationPlayer") as AnimationPlayer
	var clips := animator.get_animation_list()
	clips.sort()
	_check(clips == PackedStringArray(["RESET", "charge_down", "charge_left", "charge_right", "guard", "guard_break",
		"guard_hit", "guard_raise", "heavy_down", "heavy_left", "heavy_right", "idle", "light_down_left",
		"light_down_right", "light_left", "light_right"]),
		"The mace has one ready pose and a canonical set of guard motions, directional swings, and charges")
	var pose := model.get_node("Pose") as Node3D
	var arms := model.get_node("PreviewArmRig") as PreviewTwoHandRig
	var rest := pose.transform
	animator.play(&"idle")
	animator.seek(0.0, true, true)
	_check(pose.transform.is_equal_approx(rest), "The equipped mace starts in the same close pose as its idle")
	animator.play(&"RESET")
	animator.seek(0.0, true, true)
	_check(pose.transform.is_equal_approx(rest), "The mace scene resets to the canonical ready pose")
	for light in [&"light_left", &"light_right", &"light_down_left", &"light_down_right"]:
		animator.play(light)
		animator.seek(0.0, true, true)
		var begins_at_ready := pose.transform.is_equal_approx(rest)
		animator.seek(animator.get_animation(light).length, true, true)
		_check(begins_at_ready and pose.transform.is_equal_approx(rest),
			"%s starts and settles at the mace's actual ready pose" % light)
	for side in ["left", "right", "down"]:
		var charge := StringName("charge_" + side)
		animator.play(charge)
		animator.seek(0.0, true, true)
		_check(pose.transform.is_equal_approx(rest), "The %s charge starts at the mace's ready pose" % side)
		var windup := animator.get_animation(charge)
		if side == "down":
			animator.seek(windup.get_marker_time(&"Heavy Ready"), true, true)
			for hand in [^"RightWrist", ^"LeftWrist"]:
				var wrist := pose.get_node(hand) as Node3D
				var rise := (pose.transform * wrist.position).y - (rest * wrist.position).y
				_check(rise > 0.35, "The overhead visibly lifts %s before manual readiness" % hand)
		animator.seek(windup.length, true, true)
		var chamber := pose.transform
		var chamber_sleeve_weight := arms.left_sleeve_solve_weight
		var release := StringName("heavy_" + side)
		animator.play(release)
		animator.seek(0.0, true, true)
		_check(pose.transform.is_equal_approx(chamber), "The %s charge joins its release at the chamber pose" % side)
		var strike := animator.get_animation(release)
		if side == "down":
			_check(chamber_sleeve_weight < 0.45 and
				is_equal_approx(arms.left_sleeve_solve_weight, chamber_sleeve_weight),
				"The overhead keeps the tucked support sleeve through the charge-to-release join")
			animator.seek(strike.get_marker_time(&"Trace Start"), true, true)
			_check(is_equal_approx(arms.left_sleeve_solve_weight, 1.0),
				"The overhead restores the full support sleeve solve by the active cut")
		animator.seek(strike.length, true, true)
		_check(pose.transform.is_equal_approx(rest), "The %s release settles back into ready" % side)
	_check_mace_striking_faces(animator, pose)


func _check_mace_striking_faces(animator: AnimationPlayer, pose: Node3D) -> void:
	# Measured on Quarry Maul after the equipped geometry's quarter-turn.
	const HEAD_CENTER := Vector3(0.0, 0.917233, -0.002)
	const STRIKES := [&"light_left", &"light_right", &"light_down_left", &"light_down_right",
		&"heavy_left", &"heavy_right", &"heavy_down"]
	for strike: StringName in STRIKES:
		var timing := AttackAnimation.read(animator.get_animation(strike)) as AttackAnimation
		if timing == null:
			continue
		animator.play(strike)
		animator.seek(timing.trace_start, true, true)
		var side := 0.0
		var smallest_alignment := 1.0
		for step in range(17):
			var at := lerpf(timing.trace_start, timing.trace_end, float(step) / 16.0)
			animator.seek(at - 0.004, true, true)
			var before := pose.transform * HEAD_CENTER
			animator.seek(at + 0.004, true, true)
			var after := pose.transform * HEAD_CENTER
			animator.seek(at, true, true)
			var across_shaft := (after - before).slide(pose.basis.y.normalized()).normalized()
			var alignment := pose.basis.z.normalized().dot(across_shaft)
			if step == 0:
				side = signf(alignment)
			smallest_alignment = minf(smallest_alignment, alignment * side)
		_check(smallest_alignment > 0.90,
			"%s leads with the same narrow striking face throughout the trace window" % strike)
		if strike in [&"light_left", &"heavy_left"]:
			var lowest := INF
			var rise := 0.0
			for step in range(17):
				var at := lerpf(timing.trace_start, timing.trace_end + 0.14, float(step) / 16.0)
				animator.seek(at, true, true)
				var height := (pose.transform * HEAD_CENTER).y
				lowest = minf(lowest, height)
				rise = maxf(rise, height - lowest)
			_check(rise < 0.08, "%s sweeps left and brakes without lifting the head" % strike)


func _check_axe_ready_pose(weapon_view: WeaponView, weapon: String) -> void:
	var model := weapon_view.get_node("MainHand").get_child(0)
	var pose := model.get_node("Pose") as Node3D
	var animator := model.get_node("AnimationPlayer") as AnimationPlayer
	animator.play(&"idle")
	animator.seek(0.0, true, true)
	# Both meshes' cutting edges extend along the weapon's local positive X.
	var edge := pose.global_basis.x.normalized()
	_check(pose.global_position.x > 0.0 and edge.x < -0.10,
		"%s holds its blade facing inward in the ready pose (%s)" % [weapon, edge])


func _check_edged_contact(weapon_view: WeaponView, weapon: String, clip: StringName, heavy: bool,
		contact: Dictionary, aim: Transform3D) -> void:
	var hit := WeaponRoles.contact(weapon, EDGED_BASES[weapon], heavy, contact)
	_check(not Vector3(contact.blade_axis).is_zero_approx() and WeaponRoles.can_sever(hit),
		"%s %s registers its moving edge contact as a cut" % [weapon, clip])
	weapon_view.sample_blade(clip, contact.fixture_time, aim)
	var pose := weapon_view.get_node("MainHand").get_child(0).get_node("Pose") as Node3D
	var leading_edge := pose.global_basis.x.normalized().dot(Vector3(contact.direction))
	if weapon.begins_with("sword_"):
		# The blade is sharpened on both sides, so either edge can lead a cut.
		leading_edge = absf(leading_edge)
	_check(leading_edge > 0.1,
		"%s %s leads the physical impact with its visible cutting edge (%.3f at %.3fs)" \
		% [weapon, clip, leading_edge, contact.fixture_time])


func _check_sword_cut_directions(lane: String, heavy: bool, travel: PackedVector3Array,
		directions: PackedVector3Array) -> void:
	var count := 3 if heavy else 4
	if not _check(travel.size() == count and directions.size() == count,
			"%s measures each authored cut and its actual contact direction" % lane):
		return
	_check(travel[0].x < -0.65 and travel[1].x > 0.65
		and absf(travel[0].y) < 0.5 * absf(travel[0].x)
		and absf(travel[1].y) < 0.5 * absf(travel[1].x)
		and directions[0].x < -0.35 and directions[1].x > 0.35,
		"%s opens with lateral left and right cuts (%s, contacts %s)" % [lane, travel, directions])
	if heavy:
		_check(travel[2].y < -0.70 and absf(travel[2].x) < 0.35
			and directions[2].y < -0.55 and absf(directions[2].x) < 0.35,
			"%s third cut and contact travel down (%s, %s)" % [lane, travel[2], directions[2]])
	else:
		_check(travel[2].x < -0.45 and travel[3].x > 0.45 and travel[2].y < -0.45 and travel[3].y < -0.45
			and directions[2].x < -0.2 and directions[3].x > 0.2
			and directions[2].y < -0.2 and directions[3].y < -0.2,
			"%s third and fourth contacts cut diagonally down left and right (%s, contacts %s)"
			% [lane, travel, directions])


func _check_three_strike_directions(lane: String, tip_travel: PackedVector3Array,
		impact_directions: PackedVector3Array) -> void:
	_check(tip_travel.size() == 3 and tip_travel[0].x > 0.65 and tip_travel[1].x < -0.65,
		"%s sweeps left-to-right and then right-to-left over the active window (%s)" % [lane, tip_travel])
	_check(impact_directions.size() == 3 and impact_directions[0].x > 0.35 and impact_directions[1].x < -0.35,
		"%s applies the corresponding direction on each side hit (%s)" % [lane, impact_directions])
	_check(tip_travel.size() == 3 and tip_travel[2].y < -0.75 and absf(tip_travel[2].x) < 0.32,
		"%s ends in a strong vertical stroke with little sideways travel (%s)" % [lane, tip_travel])
	_check(impact_directions.size() == 3 and impact_directions[2].y < -0.55 and absf(impact_directions[2].x) < 0.35,
		"%s reports a predominantly downward third contact (%s)" % [lane, impact_directions])


func _check_strike_endpoints(clip: String, stage: int, start: Vector3, finish: Vector3) -> void:
	if stage < 3:
		var sign := 1.0 if stage == 1 else -1.0
		_check(start.x * sign < -0.30 and finish.x * sign > 0.30,
			"%s crosses the view from its own side (%s to %s)" % [clip, start, finish])
	else:
		_check(start.y > 0.32 and finish.y < -0.28 and maxf(absf(start.x), absf(finish.x)) < 0.35,
			"%s begins above the view center and finishes below it (%s to %s)" % [clip, start, finish])


func _sweep_authored_clip(weapon_view: WeaponView, weapon: String, heavy: bool,
		clip: StringName, timing: AttackAnimation, aim: Transform3D) -> MeleeSweep:
	var sweep := MeleeSweep.new(weapon, heavy, RID(), aim)
	var space := _world.get_world_3d().direct_space_state
	var previous := weapon_view.sample_blade(clip, timing.trace_start, aim)
	var previous_time := timing.trace_start
	for sample in range(1, TRACE_SAMPLES + 1):
		var at := lerpf(timing.trace_start, timing.trace_end, float(sample) / TRACE_SAMPLES)
		var current := weapon_view.sample_blade(clip, at, aim)
		sweep.trace_blade(space, aim, previous, current)
		if EDGED_BASES.has(weapon):
			for contact in sweep.contacts():
				if not contact.has("fixture_time"):
					contact.fixture_time = lerpf(previous_time, at, contact.fraction)
		previous = current
		previous_time = at
	return sweep


func _sweep(weapon: String, x: float) -> MeleeSweep:
	var view := Transform3D(Basis.IDENTITY, Vector3(x, 1.5, 0.0))
	var sweep := MeleeSweep.new(weapon, false, RID(), view)
	for tick in range(1, 10):
		sweep.sample(_world.get_world_3d().direct_space_state, view,
			MeleeSweep.CONTACT_WINDOW * (1.0 - float(tick) / 9.0))
	return sweep


func _hit_bodies(sweep: MeleeSweep) -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	for contact in sweep.contacts():
		bodies.append(contact.target)
	return bodies


func _target(point: Vector3, layer := 4, size := Vector3(0.34, 0.46, 0.30)) -> Target:
	var actor := Target.new()
	actor.collision_layer = layer
	actor.collision_mask = 0
	if layer == 4:
		actor.add_to_group(&"enemies")
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	actor.add_child(collision)
	actor.position = point
	_world.add_child(actor)
	return actor


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS  " + description)
	else:
		_failures += 1
		push_error("FAIL  " + description)
	return condition
