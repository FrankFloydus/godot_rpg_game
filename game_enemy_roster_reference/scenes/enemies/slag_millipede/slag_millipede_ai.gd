extends "res://shared/combat/enemies/enemy.gd"

const DEFINITION := {
	"id": 44,
	"name": "Slag Millipede",
	"level": 4,
	"family": "slag_millipede",
	"weapon": "scoria carapace",
	"height": 0.85,
	"width": 0.43,
	"scale": 1.0,
	"part": "iron_scale",
	"additional_moves_level": 1,
}


func definition() -> Dictionary:
	return DEFINITION


func _ready() -> void:
	super._ready()
	# The capsule lies along the spine. Keep its radius on the floor when rarity scales length.
	_living_hitbox_position = Vector3(0.0, _living_shape.radius, 0.15 * _size_multiplier)
	_hitbox.position = _living_hitbox_position

