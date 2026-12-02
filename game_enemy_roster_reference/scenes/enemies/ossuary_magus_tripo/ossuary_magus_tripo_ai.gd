extends "res://scenes/enemies/ossuary_magus/ossuary_magus_ai.gd"


func definition() -> Dictionary:
	var variant: Dictionary = super.definition().duplicate()
	variant["id"] = 56
	variant["name"] = "Ossuary Magus (Tripo)"
	variant["spawn_in_pool"] = false
	return variant
