extends Node
## Holds inactive projectiles for one floor or Training Ground. Reuse matches the authored scene.

const ProjectileScene := preload("res://shared/combat/effects/enemy_projectile.tscn")
const Flight := preload("res://shared/combat/effects/enemy_projectile.gd")
const POOL_NAME := &"EnemyProjectilePool"
const MAX_RETAINED := 32
const SCENE_KEY := &"rpg_projectile_scene"

var _available: Array[Node3D] = []


static func take(actors: Node, ability: AbilityDefinition = null) -> Node3D:
	var pool := actors.get_node_or_null(NodePath(POOL_NAME))
	if pool == null:
		pool = new()
		pool.name = POOL_NAME
		actors.add_child(pool)
	var scene := ProjectileScene
	if ability != null and ability.delivery != null and ability.delivery.projectile != null:
		var authored := ability.delivery.projectile.scene
		if authored != null and authored.can_instantiate():
			scene = authored
	return pool._take_shot(scene)


func _take_shot(scene: PackedScene) -> Node3D:
	for index in range(_available.size() - 1, -1, -1):
		var shot := _available[index]
		if shot.get_meta(SCENE_KEY) == scene:
			_available.remove_at(index)
			return _activate(shot)
	var instance := scene.instantiate()
	if not instance is Flight:
		if instance != null:
			instance.free()
		if scene != ProjectileScene:
			return _take_shot(ProjectileScene)
		return null
	instance.set_meta(SCENE_KEY, scene)
	return _activate(instance)


func _activate(projectile: Node3D) -> Node3D:
	projectile.recycler = _return_shot
	get_parent().add_child(projectile)
	return projectile


func _return_shot(projectile: Node3D) -> void:
	var actors := get_parent()
	if _available.size() >= MAX_RETAINED or actors == null or actors.is_queued_for_deletion():
		projectile.queue_free()
		return
	actors.remove_child(projectile)
	_available.append(projectile)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for projectile in _available:
			projectile.free()
		_available.clear()
