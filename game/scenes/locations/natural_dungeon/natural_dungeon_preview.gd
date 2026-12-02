extends Node3D
## Runs disposable natural layouts with the same first-person controller as the game.

signal exit_requested

const Playtest := preload("res://shared/world/playtest/dungeon_preview_playtest.gd")
const Materials := preload("res://scenes/locations/natural_dungeon/materials/natural_materials.gd")
const ReturnPortal := preload("res://shared/world/portals/return_portal.tscn")
const Pointer := preload("res://script/services/game_pointer.gd")
const BIOME_NAMES := ["Limestone Caverns", "Drowned Fen", "Splitstone Canyon"]
const BUILDERS := [
	preload("res://scenes/locations/natural_dungeon/cavern_builder.gd"),
	preload("res://scenes/locations/natural_dungeon/fen_builder.gd"),
	preload("res://scenes/locations/natural_dungeon/canyon_builder.gd"),
]
const EXIT_DISTANCE := 3.2

@export_enum("Limestone Caverns", "Drowned Fen", "Splitstone Canyon") var starting_biome := 0
@export_range(-2147483648, 2147483647, 1) var layout_seed := 731
@export var open_selector_on_start := true
@export var environments: Array[Environment] = []

var embedded := false
var site: Dictionary = {}
var active_biome := -1
var explorer: CharacterBody3D
var _generated: Node3D
var _portal: Node3D
var _materials: Dictionary
var _building := false
var _rng := RandomNumberGenerator.new()

@onready var _selector: Control = %Selector
@onready var _seed_input: SpinBox = %Seed
@onready var _status: Label = %Status
@onready var _hud: Control = %ExplorationHUD
@onready var _location: Label = %Location
@onready var _prompt: Label = %Prompt
@onready var _sun: DirectionalLight3D = $Sun
@onready var _environment: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	_rng.randomize()
	_seed_input.value = layout_seed
	if embedded:
		_randomize_seed()
	%NewSeed.pressed.connect(_randomize_seed)
	%Leave.pressed.connect(_leave)
	%Resume.pressed.connect(_resume_exploration)
	%Resume.hide()
	%Leave.text = "Return to Cinderhold" if embedded else "Close Preview"
	%Caverns.pressed.connect(_request_expedition.bind(0))
	%Fen.pressed.connect(_request_expedition.bind(1))
	%Canyon.pressed.connect(_request_expedition.bind(2))
	_materials = Materials.create()
	_show_selector()
	if not open_selector_on_start:
		_request_expedition.call_deferred(starting_biome)


func start_expedition(biome: int, seed_value: int) -> bool:
	if biome < 0 or biome >= BUILDERS.size():
		return false
	var builder: GDScript = BUILDERS[biome]
	# Prepare the new site before clearing the currently playable one.
	var next_site := Node3D.new()
	next_site.name = "GeneratedSite"
	var next_layout: Dictionary = builder.build(next_site, seed_value, _materials)
	var route: PackedVector3Array = next_layout.get("route", PackedVector3Array())
	if route.size() < 2 or not next_layout.has_all(["spawn", "facing", "exit"]):
		next_site.free()
		return false
	if is_instance_valid(_generated):
		remove_child(_generated)
		_generated.queue_free()
	_generated = next_site
	add_child(_generated)
	site = next_layout
	active_biome = biome
	layout_seed = seed_value
	_seed_input.value = seed_value
	_apply_atmosphere(biome)
	var facing: Vector3 = site["facing"]
	facing.y = 0.0
	var heading := Basis.looking_at(facing.normalized()) if facing.length_squared() > 0.001 else Basis.IDENTITY
	var spawn: Vector3 = site["spawn"]
	explorer = Playtest.spawn(_generated, Transform3D(heading, spawn + Vector3.UP * 0.08))
	explorer.set_water_volume(site.get("water_volume"))
	var camera := explorer.get_node("Neck/Camera3D") as Camera3D
	camera.far = 250.0
	_set_exploration_lamp()
	_place_exit(route)
	_location.text = "%s  ·  Seed %d" % [BIOME_NAMES[biome], seed_value]
	%Resume.show()
	_resume_exploration()
	return true


func _request_expedition(biome: int) -> void:
	if _building:
		return
	_building = true
	_status.text = "Generating %s…" % BIOME_NAMES[biome]
	_set_menu_enabled(false)
	# Let the selector draw its loading state before building terrain and collision.
	await get_tree().process_frame
	await get_tree().process_frame
	var success := start_expedition(biome, int(_seed_input.value))
	_building = false
	_set_menu_enabled(true)
	_status.text = "" if success else "The layout could not be generated. Try a different seed."


func _set_menu_enabled(enabled: bool) -> void:
	for button: Button in [%Caverns, %Fen, %Canyon, %NewSeed, %Resume, %Leave]:
		button.disabled = not enabled
	_seed_input.editable = enabled


func _show_selector() -> void:
	_selector.show()
	_hud.hide()
	if is_instance_valid(explorer):
		explorer.gameplay_enabled = false
		explorer.velocity = Vector3.ZERO
	Pointer.set_gameplay_aim(false)
	%Caverns.grab_focus()


func _resume_exploration() -> void:
	if not is_instance_valid(explorer):
		return
	_selector.hide()
	_hud.show()
	Pointer.set_gameplay_aim(true)
	explorer.gameplay_enabled = true


func _randomize_seed() -> void:
	_seed_input.value = _rng.randi_range(1, 2147483647)


func _leave() -> void:
	if embedded:
		exit_requested.emit()
	else:
		get_tree().quit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or _building:
		return
	if event.physical_keycode == KEY_F1 or event.keycode == KEY_F1 or event.is_action_pressed("ui_cancel"):
		if _selector.visible:
			_resume_exploration()
		else:
			_show_selector()
		get_viewport().set_input_as_handled()
	elif not _selector.visible and (event.physical_keycode == KEY_E or event.keycode == KEY_E):
		if _can_use_exit():
			_status.text = "Expedition reached its exit."
			_show_selector()
			get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(explorer) or _selector.visible:
		return
	if explorer.global_position.y < -18.0:
		var facing: Vector3 = site["facing"]
		explorer.place_at(site["spawn"] + Vector3.UP * 0.08, atan2(-facing.x, -facing.z))
		_set_exploration_lamp()
	_prompt.text = "E   Finish expedition" if _can_use_exit() else ""


func _set_exploration_lamp() -> void:
	var lamp := explorer.get_node("Neck/Camera3D/PlayerLamp") as OmniLight3D
	lamp.light_energy = 0.72 if active_biome == 0 else 0.0
	lamp.omni_range = 10.0
	lamp.omni_attenuation = 1.3


func _can_use_exit() -> bool:
	if not is_instance_valid(_portal) or not is_instance_valid(explorer):
		return false
	var aim: Transform3D = explorer.get_aim_transform()
	var offset := _portal.global_position + Vector3.UP * 1.2 - aim.origin
	return offset.length_squared() < EXIT_DISTANCE * EXIT_DISTANCE and -aim.basis.z.dot(offset.normalized()) > 0.58


func _place_exit(route: PackedVector3Array) -> void:
	_portal = ReturnPortal.instantiate() as Node3D
	_portal.name = "ExpeditionExit"
	_portal.position = site["exit"]
	var back := route[route.size() - 2] - _portal.position
	back.y = 0.0
	if back.length_squared() > 0.001:
		_portal.basis = Basis.looking_at(back.normalized(), Vector3.UP, true)
	var label := _portal.get_node("WorldLabel") as Label3D
	label.text = "Expedition exit"
	label.position.y = 2.45
	_generated.add_child(_portal)


func _apply_atmosphere(biome: int) -> void:
	if biome < environments.size():
		_environment.environment = environments[biome]
	_sun.visible = biome != 0
	_sun.rotation_degrees = Vector3(-62.0, -37.0, 0.0) if biome == 2 else Vector3(-49.0, 34.0, 0.0)
	_sun.light_color = Color(0.97, 0.95, 0.90) if biome == 2 else Color(0.95, 0.96, 0.91)
	_sun.light_energy = 1.04 if biome == 2 else 0.86
