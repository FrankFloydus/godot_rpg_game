extends RefCounted

const RECORDS := preload("res://shared/catalogs/equipment/legendary_records.tres")

static var DROPS: Array[Dictionary]:
	get:
		return RECORDS.legendaries
