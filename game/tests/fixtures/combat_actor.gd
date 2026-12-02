extends "res://shared/combat/enemies/enemy.gd"
## Shared combat controller with a capsule in place of authored creature art.

const Model := preload("res://shared/combat/enemies/enemy_model.gd")
const FIXTURE_NAME := "Combat Fixture"

var uses_ranged_attacks := false
var aim_height := 1.83


func definition() -> Dictionary:
	return {"id": -1, "name": FIXTURE_NAME, "part": "", "proper_name": true, "height": aim_height,
		"ranged": uses_ranged_attacks}


static func new_actor(is_ranged := false) -> CharacterBody3D:
	var actor := (load("res://tests/fixtures/combat_actor.gd") as GDScript).new() as CharacterBody3D
	actor.uses_ranged_attacks = is_ranged
	actor.base_life = 8.0
	actor.base_attack_damage = 2.0
	actor.base_move_speed = 3.0

	var capsule := CapsuleShape3D.new()
	capsule.height = 2.06
	capsule.radius = 0.36
	var body := CollisionShape3D.new()
	body.name = "BodyCollision"
	body.position.y = capsule.height * 0.5
	body.shape = capsule
	actor.add_child(body)

	var model := Model.new()
	model.name = "Model"
	actor.add_child(model)
	var ability := attack(AbilityDelivery.Kind.PROJECTILE if is_ranged else AbilityDelivery.Kind.MELEE_SWEEP)
	actor.ability_loadout = [ability] as Array[AbilityDefinition]
	return actor


static func mount(owner: Node3D, player: Node3D, point: Vector3, level := 1) -> CharacterBody3D:
	var actor: CharacterBody3D = new_actor()
	var rng := RandomNumberGenerator.new()
	rng.seed = 10235
	actor.setup(player, level, "normal", rng)
	actor.position = point
	owner.add_child(actor)
	actor.set_physics_process(false)
	return actor


static func attack(kind: AbilityDelivery.Kind) -> AbilityDefinition:
	var ability := AbilityDefinition.new()
	ability.id = StringName("fixture_attack_%d" % kind)
	ability.display_name = "Fixture attack"
	ability.description = "Deterministic attack for combat integration tests."
	ability.damage_type = "physical"
	ability.windup = 0.35
	ability.damage_multiplier = 1.12
	ability.stun_buildup = 14.0
	var delivery := AbilityDelivery.new()
	delivery.kind = kind
	ability.delivery = delivery
	match kind:
		AbilityDelivery.Kind.MELEE_SWEEP:
			delivery.start_range = 1.5
			delivery.reach = 2.04
			delivery.half_angle = 45.0
		AbilityDelivery.Kind.PROJECTILE:
			delivery.start_range = 12.6
			delivery.reach = 13.0
			delivery.projectile_speed = 15.0
		AbilityDelivery.Kind.AREA:
			delivery.start_range = 3.15
			delivery.reach = 2.74
			delivery.forward_offset = 0.67
			delivery.floor_warning = true
			ability.cast_mode = AbilityDefinition.CastMode.WINDUP
			ability.windup = 0.7
			ability.knockback_speed = 5.65
		AbilityDelivery.Kind.CUSTOM:
			ability.damage_multiplier = 0.0
			ability.execution_profile = {"shape": "ray", "reach": 6.5, "start": 5.2, "speed": 10.0}
	return ability
