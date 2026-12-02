@tool
extends RefCounted
## Deterministic damage exchange for the Workbench. Actors never enter the game tree.

const Damage := preload("res://script/combat/damage_resolution.gd")
const EnemyStats := preload("res://script/combat/enemy_stat_resolver.gd")
const HitEffects := preload("res://script/combat/hit_effects.gd")
const Items := preload("res://script/items/items.gd")
const Progression := preload("res://shared/catalogs/campaign/player_progression_records.tres")
const LevelScaling := preload("res://shared/catalogs/combat/enemy_scaling.tres")
const ELEMENTS := ["physical", "fire", "cold", "lightning", "poison", "necrotic"]
const KINDS := AbilityDelivery.Kind
const EPSILON := 0.00001
const MAX_EVENTS := 4096


class Combatant extends Node:
	var stats: Dictionary
	var enemy: bool
	var life: float
	var ward: float
	var time := 0.0
	var statuses: Dictionary = {}
	var on_effect: Callable

	func _init(values: Dictionary, is_enemy: bool) -> void:
		stats = values
		enemy = is_enemy
		life = float(values.get("life", 1.0))
		ward = float(values.get("ward", 0.0))

	func combat_ability_level() -> int:
		return maxi(1, int(stats.get("level", 1)))

	func combat_bleed_chance() -> float:
		return float(stats.get("bleed_chance", 0.0))

	func combat_bleed_damage_bonus() -> float:
		return float(stats.get("bleed_damage", 0.0))

	func has_combat_effect(id: String) -> bool:
		return statuses.has(id) and float(statuses[id].end) >= time - EPSILON

	func receive_combat_effect(effect: EffectDefinition, duration: float, potency: float,
			source: Node, context: Dictionary) -> bool:
		return on_effect.call(self, effect, duration, potency, source, context)


var _queue: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _warnings: PackedStringArray = []
var _rng := RandomNumberGenerator.new()
var _progression: Resource
var _enemy_scaling: Resource
var _time := 0.0
var _sequence := 0
var _queue_dirty := false


func simulate(player: Dictionary, enemy: Dictionary, actions: Array[Dictionary],
		options: Dictionary = {}) -> Dictionary:
	_queue.clear()
	_rows = []
	_warnings = PackedStringArray()
	_time = 0.0
	_sequence = 0
	_queue_dirty = false
	_rng.seed = int(options.get("seed", 1))
	_progression = options.get("progression", Progression)
	_enemy_scaling = options.get("enemy_scaling", LevelScaling)
	var actors := [Combatant.new(player, false), Combatant.new(enemy, true)]
	for fighter: Combatant in actors:
		fighter.on_effect = _apply_effect
	for index in actions.size():
		var action := actions[index]
		var side := int(action.get("side", index))
		if side in [0, 1]:
			_schedule_action(actors[side], actors[1 - side], action, float(options.get("distance", 4.0)))
	var limit := float(options.get("duration", 12.0))
	for _event_index in MAX_EVENTS:
		if _queue.is_empty():
			break
		if _queue_dirty:
			_queue.sort_custom(_precedes)
			_queue_dirty = false
		var event: Dictionary = _queue.pop_front()
		if float(event.time) > limit + EPSILON:
			break
		_time = event.time
		for fighter: Combatant in actors:
			fighter.time = _time
		_resolve(event)
	if _rows.size() >= MAX_EVENTS:
		_warn("The simulation reached its event limit.")
	var result := {"events": _rows, "warnings": _warnings,
		"player_life": actors[0].life, "enemy_life": actors[1].life,
		"player_ward": actors[0].ward, "enemy_ward": actors[1].ward}
	_queue.clear()
	for fighter: Combatant in actors:
		fighter.free()
	return result


func _schedule_action(source: Combatant, target: Combatant, action: Dictionary, distance: float) -> void:
	var kind: String = action.get("kind", "none")
	if kind == "none":
		return
	var start := float(action.get("start", 0.0))
	var element: String = action.get("type", "physical")
	var amount := float(action.get("amount", 0.0))
	var event := {"source": source, "target": target, "type": element, "raw": amount,
		"label": "Direct damage", "tick": false, "needs_source": true}
	if kind == "direct":
		_schedule(event, start)
		return
	if kind == "dot":
		event["label"] = "Custom damage over time"
		event["start_dot"] = Vector2(float(action.duration), float(action.interval))
		_schedule(event, start)
		return
	var ability := action.get("ability") as AbilityDefinition
	if ability == null:
		return
	element = ability.primary_damage_type()
	event["type"] = element
	event["label"] = ability.display_name if not ability.display_name.is_empty() else String(ability.id)
	event["ability"] = ability
	var attribute := ability.scaling_attribute if ability.scaling_attribute != "default" else String(source.stats.get("attribute", "strength"))
	var attribute_factor := 1.0 if source.enemy else float(_progression.damage_multiplier(int(source.stats.get(attribute, 0))))
	var base_damage := float(source.stats.get("base_damage", 0.0))
	event["raw"] = ability.damage_amount(base_damage) if source.enemy \
		else ability.damage_amount(0.0, base_damage * attribute_factor)
	var windup := ability.cast_windup_seconds()
	if source.enemy and windup > 0.0:
		var binding := action.get("binding") as EnemyAbilityBinding
		var binding_scale := binding.windup_scale if binding != null else 1.0
		var windup_scale: float = _enemy_scaling.windup_multiplier(source.combat_ability_level())
		windup = maxf(minf(0.35, windup), windup * windup_scale * binding_scale)
	var release := start + windup
	var delivery := ability.delivery
	var profile := ability.runtime_profile()
	if delivery != null and not delivery.on_impact.is_empty():
		_warn("%s models its primary damage. Child impact actions require a world simulation." % event.label)
	match ability.delivery_kind():
		KINDS.MELEE_SWEEP, KINDS.AREA, KINDS.DASH, KINDS.WEAPON_MELEE, KINDS.WEAPON_STAFF:
			_schedule(event, release)
		KINDS.PROJECTILE:
			var speed := float(profile.get("speed", 0.0))
			if source.enemy:
				speed *= _enemy_scaling.projectile_speed_multiplier(source.combat_ability_level())
			event["flight_time"] = distance / speed if speed > 0.0 else 0.0
			_schedule(event, release)
			if speed <= 0.0 or float(profile.get("projectile_gravity", 0.0)) > 0.0:
				_warn("%s uses estimated projectile timing." % event.label)
		KINDS.TARGET_BEAM:
			event["life_return"] = delivery.beam_life_return_percent
			_schedule_ticks(event, release, delivery.beam_duration, delivery.beam_tick_interval, false)
		KINDS.GROUND_BARRAGE:
			for index in clampi(int(profile.get("meteor_count", 0)), 0, MAX_EVENTS):
				_schedule(event, release + float(profile.get("impact_warning", 0.0)) +					+ float(profile.get("meteor_interval", 1.0)) * index)
		_:
			_warn("%s uses a delivery this simulator cannot resolve." % event.label)


func _schedule_ticks(event: Dictionary, start: float, duration: float, interval: float, partial: bool) -> void:
	interval = maxf(0.01, interval)
	var tick_state := event.get("tick_state", {}) as Dictionary
	var elapsed := 0.0
	for _index in MAX_EVENTS:
		var next := elapsed + interval
		if next > duration + EPSILON and not partial:
			break
		next = minf(next, duration)
		if next <= elapsed + EPSILON:
			break
		_schedule(event.merged({"raw": float(event.raw) * (next - elapsed), "tick": true,
			"tick_state": tick_state}, true), start + next)
		elapsed = next


func _schedule(event: Dictionary, time: float) -> void:
	if _queue.size() >= MAX_EVENTS:
		_warn("The simulation reached its event limit.")
		return
	_sequence += 1
	_queue.append(event.merged({"time": time, "sequence": _sequence}, true))
	_queue_dirty = true


func _schedule_status_tick(event: Dictionary) -> void:
	var state: Dictionary = event.tick_state
	var effect: EffectDefinition = state.effect
	var interval := maxf(0.01, effect.tick_interval)
	var delay := minf(maxf(0.0, interval - float(state.pending_time)), float(state.end) - _time)
	_schedule(event, _time + delay)


static func _precedes(first: Dictionary, second: Dictionary) -> bool:
	return int(first.sequence) < int(second.sequence) if first.time == second.time else first.time < second.time


func _resolve(event: Dictionary) -> void:
	var source := event.source as Combatant
	var target := event.target as Combatant
	if target.life <= 0.0 or (source.life <= 0.0 and event.needs_source):
		return
	if event.has("flight_time"):
		var flight_time := float(event.flight_time)
		event.erase("flight_time")
		event.needs_source = false
		_schedule(event, _time + flight_time)
		return
	if event.has("start_dot"):
		var timing: Vector2 = event.start_dot
		event.erase("start_dot")
		event["needs_source"] = false
		_schedule_ticks(event, _time, timing.x, timing.y, true)
		return
	if event.has("status_id"):
		if not is_same(target.statuses.get(event.status_id), event.tick_state):
			return
		var state: Dictionary = event.tick_state
		var accrued := _status_accrual(state)
		var expires := _time >= float(state.end) - EPSILON
		# Player ailments preserve the partial interval when a replacement
		# preset has a shorter tick interval than the previous one.
		var remainder := 0.0
		if not target.enemy and not expires:
			var interval := maxf(0.01, float(state.effect.tick_interval))
			remainder = maxf(0.0, accrued.x - floorf((accrued.x + EPSILON) / interval) * interval)
		state.pending_time = remainder
		state.pending_damage = remainder * float(state.potency)
		event.raw = maxf(0.0, accrued.y - float(state.pending_damage))
		state.accrual_time = _time
		if not expires:
			_schedule_status_tick(event)
	var raw := float(event.raw)
	var scaled := raw
	if not event.has("effect"):
		raw *= maxf(0.0, 1.0 + float(source.stats.get("outgoing_percent", 0.0)) * 0.01)
		scaled = raw * _level_factor(source, target)
	var mitigated := _mitigate(target, event, scaled)
	var amount := Damage.tick(mitigated, event.tick_state) if event.tick else Damage.hit(mitigated)
	var absorbed := minf(target.ward, amount)
	var lost := minf(target.life, amount - absorbed)
	target.ward -= absorbed
	target.life -= lost
	var healed := minf(maxf(0.0, float(source.stats.life) - source.life),
		lost * float(event.get("life_return", 0.0)) * 0.01)
	source.life += healed
	_rows.append({"time": _time, "source": _name(source), "target": _name(target),
		"label": event.label, "type": event.type, "kind": "Tick" if event.tick else "Hit",
		"raw": raw, "scaled": scaled, "mitigated": mitigated, "resisted": scaled - mitigated,
		"final": amount, "ward": absorbed, "life_lost": lost, "life": target.life, "life_return": healed})
	var landed := lost if target.enemy else float(amount)
	if event.has("ability") and target.life > 0.0:
		HitEffects.apply_ability_on_hit(event.ability, target, landed if event.type == "physical" else 0.0,
			landed, source, {}, _rng, raw if event.type == "physical" else 0.0)
	if event.has("status_id") and _time >= float(event.tick_state.end) - EPSILON:
		target.statuses.erase(event.status_id)


func _mitigate(target: Combatant, event: Dictionary, scaled: float) -> float:
	var effect := event.get("effect") as EffectDefinition
	var element: String = event.type
	var damage := scaled
	if effect is BleedEffectDefinition:
		return effect.mitigate_tick(damage, float(target.stats.get("physical_dot_reduction", 0.0)))
	if effect != null and not target.enemy:
		return damage
	if element == "physical":
		damage = Items.physical_damage_after_armor(damage, float(target.stats.get("armor", 0.0)))
		if target.enemy and bool(target.stats.get("armored", false)):
			damage *= 0.70
	else:
		damage = Items.damage_after_resistance(damage, float(target.stats.get(element + "_resist", 0.0)))
	if target.has_combat_effect("shocked"):
		var shock := target.statuses.shocked.effect as ShockEffectDefinition
		if shock != null:
			damage *= shock.damage_taken_multiplier
	return damage


func _apply_effect(target: Combatant, effect: EffectDefinition, duration: float, potency: float,
		source: Combatant, context: Dictionary) -> bool:
	var id := String(effect.id)
	if target.enemy:
		var gap := _level_factor(source, target)
		if not effect.damage_type.is_empty():
			if effect is BleedEffectDefinition or not bool(context.get("potency_includes_level_gap", false)):
				potency *= gap
		elif not effect.beneficial:
			duration *= gap
			if duration < 0.05:
				return false
	var previous: Dictionary = target.statuses.get(id, {})
	var refreshing := target.has_combat_effect(id)
	if refreshing and not effect.replaces(float(previous.potency), potency):
		return false
	var accrued := Vector2.ZERO
	if refreshing and effect.deals_periodic_damage() and (not target.enemy or effect is BleedEffectDefinition):
		accrued = _status_accrual(previous)
	var state := {"effect": effect, "end": _time + duration, "potency": potency,
		"damage_remainder": previous.get("damage_remainder", 0.0) if refreshing else 0.0,
		"pending_time": accrued.x, "pending_damage": accrued.y, "accrual_time": _time}
	target.statuses[id] = state
	_rows.append({"time": _time, "source": _name(source), "target": _name(target),
		"label": "%s · %.2f s" % [effect.display_name, duration], "type": effect.damage_type, "kind": "Effect", "life": target.life})
	if effect.deals_periodic_damage():
		_schedule_status_tick({"source": source, "target": target, "tick": true, "needs_source": false,
			"label": effect.display_name, "type": effect.damage_type, "tick_state": state, "effect": effect,
			"status_id": id})
	return true


func _status_accrual(state: Dictionary) -> Vector2:
	var elapsed := maxf(0.0, minf(_time, float(state.end)) - float(state.accrual_time))
	return Vector2(float(state.pending_time) + elapsed, float(state.pending_damage) + elapsed * float(state.potency))


func _level_factor(source: Combatant, target: Combatant) -> float:
	var from := source.combat_ability_level()
	var to := target.combat_ability_level()
	return _progression.incoming_multiplier(from, to) if source.enemy else _progression.outgoing_multiplier(from, to)


func _warn(message: String) -> void:
	if not _warnings.has(message):
		_warnings.append(message)


static func _name(fighter: Combatant) -> String:
	return String(fighter.stats.get("name", "Enemy" if fighter.enemy else "Player"))
