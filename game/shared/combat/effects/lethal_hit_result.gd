class_name LethalHitResult
extends RefCounted
## Definitive outcome of the single hit that defeated an enemy.

enum Kind { PENDING, ORDINARY, SEVERANCE, HEAD_BURST }

signal resolved(result: LethalHitResult)

var kind: Kind:
	get:
		return _kind

var target: Node3D
var source: Node3D
var point: Vector3
var weapon_type: StringName
var motion: StringName
var overkill: float
var _kind := Kind.PENDING


func _init(victim: Node3D, attacker: Node3D, hit_point: Vector3, contact: Dictionary,
		excess_damage: float) -> void:
	target = victim
	source = attacker
	point = hit_point
	weapon_type = StringName(contact.get("weapon_type", ""))
	motion = StringName(contact.get("motion", ""))
	overkill = excess_damage


func is_brutal() -> bool:
	return kind in [Kind.SEVERANCE, Kind.HEAD_BURST]


func resolve_severance(severed: bool) -> void:
	resolve(Kind.SEVERANCE if severed else Kind.ORDINARY)


func resolve(outcome: Kind) -> void:
	if _kind != Kind.PENDING or outcome == Kind.PENDING:
		return
	_kind = outcome
	resolved.emit(self)
