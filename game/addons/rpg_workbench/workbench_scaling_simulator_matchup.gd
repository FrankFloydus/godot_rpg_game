@tool
extends PanelContainer

signal changed
signal remove_requested

const EnemyStats := preload("res://script/combat/enemy_stat_resolver.gd")
const Damage := preload("res://script/combat/damage_resolution.gd")
const RARITIES := ["normal", "magic", "rare"]

var _enemies: Array[Dictionary]
var _abilities: Array[Dictionary]

@onready var _enemy: OptionButton = %EnemySelect
@onready var _level: SpinBox = %EnemyLevel
@onready var _rarity: OptionButton = %RaritySelect
@onready var _attack: OptionButton = %AttackSelect


func _ready() -> void:
	_explain(_enemy, "Enemy", "Choose the creature's authored base stats and attack loadout.")
	_explain(_level, "Level", "Spawn level used for Life, damage, movement, timing, projectiles, and the level difference from the player.")
	_explain(_rarity, "Rarity", "Applies the fixed enemy rarity bonuses. Random affixes are excluded.")
	_explain(_attack, "Attack", "Choose the authored attack multiplier or a base attack at 1×. The selection applies to the enemy's damage against the player.")
	_explain(%EnemyLife, "Enemy Life", "Maximum Life after level and rarity. The multiplier compares it with the player's maximum Life.")
	_explain(%EnemyDamage, "Enemy base damage", "Scaled base attack damage after level and rarity, before the attack multiplier or the level difference from the player.")
	_explain(%OutgoingHit, "Player → enemy", "Estimated player hit after the attribute and outgoing level difference multipliers. The percentage is the amount of damage retained due to level difference alone.")
	_explain(%IncomingHit, "Enemy → player", "Estimated damage of the chosen attack after enemy level, rarity, and the incoming level difference multiplier. The percentage isolates level difference. Target beams show damage per second.")
	_enemy.item_selected.connect(_select_enemy)
	_level.value_changed.connect(func(_value: float) -> void: changed.emit())
	_rarity.item_selected.connect(func(_index: int) -> void: changed.emit())
	_attack.item_selected.connect(func(_index: int) -> void: changed.emit())
	%Remove.pressed.connect(func() -> void: remove_requested.emit())


func configure(enemies: Array[Dictionary], level: int, enemy_index: int) -> void:
	_enemies = enemies
	for enemy: Dictionary in _enemies:
		_enemy.add_item(enemy.name)
		_enemy.get_popup().set_item_tooltip(_enemy.item_count - 1, enemy.path)
	_enemy.select(enemy_index)
	_level.set_value_no_signal(level)
	_refresh_attacks()


func edit_level() -> void:
	_level.get_line_edit().grab_focus()
	_level.get_line_edit().select_all()


func evaluate(player: Dictionary, progression: Resource, scaling: Resource) -> String:
	var enemy: Dictionary = _enemies[_enemy.selected]
	var level := int(_level.value)
	var stats := EnemyStats.resolve(enemy.life, enemy.damage, enemy.speed, enemy.approach,
		level, RARITIES[_rarity.selected], [], scaling)
	var outgoing_factor: float = progression.outgoing_multiplier(player.level, level)
	var incoming_factor: float = progression.incoming_multiplier(level, player.level)
	var outgoing := Damage.hit(player.hit * outgoing_factor)
	var attack_damage: float = stats.attack_damage
	var continuous := false
	if _attack.selected > 0:
		var ability := _abilities[_attack.selected - 1]
		attack_damage = ability.definition.damage_amount(attack_damage)
		continuous = ability.continuous
	var incoming := attack_damage * incoming_factor
	var incoming_text := ("%.2f DPS" % incoming) if continuous else str(Damage.hit(incoming))
	%EnemyLife.text = "%.1f" % stats.life
	if float(player.life) > 0.0:
		%EnemyLife.text += " (%.2f×)" % (float(stats.life) / float(player.life))
	%EnemyDamage.text = "%.2f" % stats.attack_damage
	%OutgoingHit.text = "%d (%.1f%%)" % [outgoing, outgoing_factor * 100.0]
	%IncomingHit.text = "%s (%.1f%%)" % [incoming_text, incoming_factor * 100.0]
	%Movement.text = "Move %.2f m/s · Windup %.2f× · Recovery %.2f×" % [
		stats.move_speed, scaling.windup_multiplier(level), scaling.recovery_multiplier(level)]
	%Projectile.text = "Projectile speed %.2f× · Lead %.2f× · Lead cap %.2f m" % [
		scaling.projectile_speed_multiplier(level), scaling.projectile_lead_factor(level),
		scaling.projectile_lead_limit(level)]
	return "%s · Lv %d %s · %.1f Life · %d → enemy / %s → player" % [
		enemy.name, level, _rarity.get_item_text(_rarity.selected), stats.life, outgoing, incoming_text]


func _select_enemy(_index: int) -> void:
	_refresh_attacks()
	changed.emit()


func _refresh_attacks() -> void:
	_abilities = _enemies[_enemy.selected].abilities
	_attack.clear()
	_attack.add_item("Base attack")
	for ability: Dictionary in _abilities:
		_attack.add_item(ability.name)
		_attack.get_popup().set_item_tooltip(_attack.item_count - 1,
			"Use the saved Damage Effect Items for this ability.")
	_attack.select(0)


func _explain(control: Control, label: String, help: String) -> void:
	control.tooltip_text = help
	control.accessibility_name = label
	control.accessibility_description = help
	var caption := control.get_parent().get_node_or_null("Caption") as Label
	if caption != null:
		caption.tooltip_text = help
	if control is SpinBox:
		var line := (control as SpinBox).get_line_edit()
		line.tooltip_text = help
		line.accessibility_name = label
		line.accessibility_description = help
