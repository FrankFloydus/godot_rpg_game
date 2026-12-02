extends RefCounted
## Active card effects use simulation time, including the card hand's slow motion.

signal display_changed

const Archetype := EffectDefinition.Archetype

var _active: Dictionary[StringName, Dictionary] = {}


func apply(application: EffectApplication, card: CardDefinition) -> void:
	var effect := application.effect
	var magnitude := application.resolved_magnitude()
	var duration := application.resolved_duration()
	if effect.archetype not in [Archetype.WEAPON_DAMAGE_BONUS, Archetype.DAMAGE_REDUCTION] or duration <= 0.0:
		return
	if _active.has(effect.id) and not effect.replaces(float(_active[effect.id].magnitude), magnitude):
		return
	_active[effect.id] = {
		"effect": effect, "card": card, "magnitude": magnitude, "remaining": duration,
		"charges": application.charges,
	}
	display_changed.emit()


func advance(delta: float) -> void:
	var changed := false
	for id in _active.keys():
		var entry := _active[id]
		var remaining := maxf(0.0, float(entry.remaining) - delta)
		changed = changed or ceili(remaining) != ceili(entry.remaining)
		if remaining <= 0.0:
			_active.erase(id)
		else:
			entry.remaining = remaining
	if changed:
		display_changed.emit()


func attack_multiplier() -> float:
	var multiplier := 1.0
	for entry: Dictionary in _active.values():
		if entry.effect.archetype == Archetype.WEAPON_DAMAGE_BONUS:
			multiplier += float(entry.magnitude)
	return multiplier


func weapon_landed() -> void:
	var changed := false
	for id in _active.keys():
		var entry := _active[id]
		if entry.effect.archetype != Archetype.WEAPON_DAMAGE_BONUS or int(entry.charges) <= 0:
			continue
		entry.charges -= 1
		if entry.charges == 0:
			_active.erase(id)
		changed = true
	if changed:
		display_changed.emit()


func incoming_multiplier() -> float:
	var multiplier := 1.0
	for entry: Dictionary in _active.values():
		if entry.effect.archetype == Archetype.DAMAGE_REDUCTION:
			multiplier *= 1.0 - clampf(float(entry.magnitude), 0.0, 1.0)
	return multiplier


func active_statuses() -> Array[Dictionary]:
	var statuses: Array[Dictionary] = []
	for entry: Dictionary in _active.values():
		var card: CardDefinition = entry.card
		var charges := int(entry.charges)
		statuses.append({
			"id": StringName("card_" + String(entry.effect.id)),
			"name": card.display_name, "description": card.description,
			"card_art": card.art_index, "beneficial": true, "remaining": entry.remaining,
			"charges": charges if charges > 0 else -1,
		})
	return statuses


func snapshot() -> Dictionary:
	return {"active": _active.duplicate(true)}


func restore(saved: Dictionary) -> void:
	var active: Dictionary = saved.get("active", {})
	_active.assign(active.duplicate(true))
	display_changed.emit()
