@tool
extends VBoxContainer
## Edits the Workbench draft through typed controls shared by records and linked editors.

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const Schema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")
const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Help := preload("res://addons/rpg_workbench/workbench_property_help.gd")
const Preview := preload("res://addons/rpg_workbench/workbench_preview.gd")
const Footprint := preload("res://addons/rpg_workbench/workbench_footprint.gd")
const CurveGraph := preload("res://addons/rpg_workbench/workbench_curve_editor.tscn")
const Values := preload("res://addons/rpg_workbench/workbench_value_editor.gd")
const CueRuntime := preload("res://script/combat/ability_presentation_runtime.gd")
const EffectItems := preload("res://addons/rpg_workbench/workbench_effect_items.tscn")

signal property_edited(key: String)

var _changed := Callable()
var _open_reference := Callable()
var _root: Object
var _excluded_properties: PackedStringArray
var _footprint: Control
var _terms := PackedStringArray()
var _content: VBoxContainer
var _no_results: Label
var _ownership: Dictionary[int, bool]
var _application_owner: Object
var _show_shared_effect_chance := false


func build(draft: Object, changed: Callable, open_reference := Callable(),
		excluded_properties := PackedStringArray(), application_owner: Object = null) -> void:
	_root = draft
	_changed = changed
	_open_reference = open_reference
	_excluded_properties = excluded_properties
	_ownership = {draft.get_instance_id(): true}
	_footprint = null
	_application_owner = application_owner
	_show_shared_effect_chance = draft is EffectDefinition and _can_edit_shared_effect_chance(draft)
	_clear(self)
	add_theme_constant_override("separation", 14)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	add_child(_content)
	_no_results = Label.new()
	_no_results.text = "No matching properties"
	_no_results.theme_type_variation = &"WorkbenchMuted"
	add_child(_no_results)
	if draft is Curve:
		_build_properties(_content, draft, _ownership)
		var graph := CurveGraph.instantiate()
		graph.configure("Offset", "Value", "Controls the value sampled at each offset.")
		graph.show_curve(draft)
		graph.curve_committed.connect(_replace_root_curve.bind(draft))
		_mark(graph, "Curve")
		_content.add_child(graph)
	else:
		_build_properties(_content, draft, _ownership)
	_apply_filter()


func set_filter(query: String) -> void:
	_terms = _normalize(query).split(" ", false)
	_apply_filter()


func show_numeric_value(key: String, value: Variant) -> void:
	for node in _content.find_children("*", "", true, false):
		if node is Values and node.get_meta(&"workbench_property", "") == key:
			node.show_numeric_value(value)
			return


func set_sections_expanded(expanded: bool) -> void:
	if _content == null:
		return
	for child: Node in _content.find_children("*", "Button", true, false):
		if child.has_meta(&"workbench_fold"):
			(child as Button).set_pressed_no_signal(expanded)
	_apply_filter()


func _build_properties(parent: VBoxContainer, object: Object, ownership: Dictionary[int, bool]) -> void:
	var group_name := "General"
	var prefix := ""
	var scope := parent
	var has_group := false
	for property: Dictionary in object.get_property_list():
		var usage := int(property.usage)
		var key := str(property.name)
		if (usage & PROPERTY_USAGE_GROUP) != 0:
			group_name = key
			if object is EffectDefinition and key == "Status defaults" \
					and object.archetype != EffectDefinition.Archetype.STATUS:
				group_name = "Application defaults"
			prefix = str(property.hint_string)
			has_group = false
			continue
		if (usage & PROPERTY_USAGE_SUBGROUP) != 0:
			group_name = key
			prefix = str(property.hint_string)
			has_group = false
			continue
		if object == _root and key in _excluded_properties:
			continue
		var legacy_profile := object is AbilityDefinition and key == "execution_profile" \
			and not _profile_keys(object).is_empty()
		if not legacy_profile and ((usage & PROPERTY_USAGE_EDITOR) == 0 or not _is_authored_property(object, property)):
			continue
		if not prefix.is_empty() and not key.begins_with(prefix):
			group_name = "General"
			prefix = ""
			has_group = false
		if not has_group:
			scope = parent if object is EffectApplication and group_name == "General" else _section(parent, group_name, true)
			has_group = true
		_add_property(scope, object, property, ownership)


func _is_authored_property(object: Object, property: Dictionary) -> bool:
	var key := str(property.name)
	if object is AbilityDefinition:
		if key in ["action_key", "execution_profile"]:
			return false
		if key == "windup" and object.cast_mode == AbilityDefinition.CastMode.INSTANT:
			return false
	elif object is AbilityCue:
		if key == "sound" and object.sound_mode != AbilityCue.Mode.OVERRIDE:
			return false
		if key in ["visual", "visual_lifetime"] and object.visual_mode != AbilityCue.Mode.OVERRIDE:
			return false
	elif object is EffectDefinition:
		if not _shared_effect_has_property(object, key):
			return false
	elif object is EffectApplication:
		if key == "chance" and not object.override_chance:
			return false
		if key == "condition_effect" and object.target_condition == EffectApplication.TargetCondition.ALWAYS:
			return false
		if object.effect != null and key in ["weapon_damage_multiplier", "caster_damage_multiplier", "lethal_impact"]:
			return object.effect.archetype == EffectDefinition.Archetype.DAMAGE
		if object.effect != null and key == "charges":
			return object.effect.archetype == EffectDefinition.Archetype.WEAPON_DAMAGE_BONUS
	if (int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
		return true
	if object is Node or object.get_script() != null:
		return false
	return key not in ["script", "resource_name", "resource_local_to_scene", "resource_path", "resource_scene_unique_id"]


func _shared_effect_has_property(effect: EffectDefinition, key: String) -> bool:
	var archetype := effect.archetype
	var status := archetype == EffectDefinition.Archetype.STATUS
	match key:
		"chance":
			return status or (effect == _root and _show_shared_effect_chance)
		"duration", "beneficial", "on_applied_fx", "while_active_fx", "enemy_while_active_fx", "on_end_fx", \
		"movement_speed_multiplier", "damage_taken_multiplier", "hit_damage_percent", "application_rule", \
		"attack_speed_bonus_percent", "damage_bonus_percent", "minimum_caster_level":
			return status
		"stacking":
			return status or archetype in [EffectDefinition.Archetype.WEAPON_DAMAGE_BONUS,
				EffectDefinition.Archetype.DAMAGE_REDUCTION]
		"damage_type":
			return archetype == EffectDefinition.Archetype.DAMAGE or (status and _supports_periodic_damage(effect))
		"tick_interval":
			return status and effect.deals_periodic_damage()
		"summon_scene":
			return archetype == EffectDefinition.Archetype.SUMMON_ACTORS
	return true


func _can_edit_shared_effect_chance(effect: EffectDefinition) -> bool:
	if effect.archetype == EffectDefinition.Archetype.STATUS:
		return true
	if effect.is_built_in():
		return _application_owner is CardDefinition
	var used_by_card := false
	for record: Dictionary in Catalog.related_records(effect.resource_path):
		var source := ResourceLoader.load(record.path)
		if source is AbilityDefinition:
			return false
		if source is CardDefinition and _uses_effect(source.effect_applications, effect.resource_path):
			used_by_card = true
	return used_by_card


static func _uses_effect(items: Array[EffectApplication], path: String) -> bool:
	return items.any(func(item: EffectApplication) -> bool:
		return item != null and item.effect != null and item.effect.resource_path == path)


static func _supports_periodic_damage(effect: EffectDefinition) -> bool:
	return effect.get_script() == EffectDefinition or effect is DamageOverTimeEffectDefinition


static func _status_behavior(effect: EffectDefinition) -> String:
	if effect is ChillEffectDefinition:
		return "Movement slow"
	if effect is ShockEffectDefinition:
		return "Increased damage taken"
	if effect is BleedEffectDefinition:
		return "Periodic Physical damage from a landed Physical hit"
	if effect is DamageOverTimeEffectDefinition:
		return "Periodic damage from the triggering hit"
	if effect is EnrageEffectDefinition:
		return "Attack damage and speed bonus"
	if effect is DreadEffectDefinition:
		return "Sprint lock from a landed Physical hit"
	if effect.id == &"rooted":
		return "Movement lock"
	if effect.id == &"stunned":
		return "Tag for the stun system"
	if effect.deals_periodic_damage():
		return "Periodic damage using this application's potency"
	return "Timed tag for status conditions"


func _add_property(parent: VBoxContainer, object: Object, property: Dictionary,
		ownership: Dictionary[int, bool]) -> void:
	var key := str(property.name)
	var value: Variant = object.get(key)
	var help := Help.for_property(object, key, "", property)
	var title := Help.property_label(key)
	if object is EffectApplication and key == "minimum_caster_level":
		title = "Minimum level"
	if object is EffectApplication and key == "caster_damage_multiplier" and _application_owner is AbilityImpactAction:
		title = "Primary hit multiplier"
		help = "Multiply the primary hit's base damage and add it to this impact application's flat damage."
	if object is EffectDefinition and key == "chance" and object.archetype != EffectDefinition.Archetype.STATUS:
		help = "Default application chance for cards. A card's Effect Item can override this percentage."
	var read_only := key == "id" or (int(property.usage) & PROPERTY_USAGE_READ_ONLY) != 0
	if object is EffectDefinition and key == "archetype" and object.get_script() != EffectDefinition:
		read_only = true
		help = "This specialized Status defines its own gameplay behavior. Create a new Magic Effect for a different archetype."
	var write := func(next: Variant) -> void:
		if not read_only and object.get(key) != next:
			object.set(key, next)
			_commit()
			property_edited.emit(key)
			if (object is AbilityDefinition and key in ["cast_mode", "delivery", "presentation"]) \
					or (object is AbilityDelivery and key in ["kind", "area_shape"]) \
					or (object is AbilityImpactAction and key == "kind") \
					or (object is AbilityCue and key in ["event", "sound_mode", "visual_mode"]) \
					or (object is EffectDefinition and key in ["archetype", "damage_type"]) \
					or (object is EffectApplication and key in ["target_condition", "override_chance"]):
				_rebuild.call_deferred()
	if object is AbilityDefinition and key == "execution_profile":
		_add_profile(parent, object, help, write, read_only)
		return
	if object is AbilityDefinition and key == "delivery":
		_add_delivery(parent, object, property, help, write, read_only)
		return
	if object is AbilityDefinition and key == "presentation_overrides":
		_add_phase_cues(parent, object)
		return
	if key == "effect_applications" or (object is AbilityImpactAction and key == "effects"):
		var items := EffectItems.instantiate()
		parent.add_child(items)
		_mark(items, "Effect items Magic Effect " + help)
		items.call("build", value, write, func() -> void:
			_commit()
			property_edited.emit(key),
			_open_reference, read_only, func(effect: EffectDefinition) -> bool:
				return _effect_item_compatible(object, effect), object)
		return
	if object is AbilityDefinition or object is EffectDefinition:
		if Help.PRESENTATION.has(key):
			title = Help.PRESENTATION[key][1]
		if key == "hit_fx":
			title = "Fallback hit visual"
			help = "Visual for a confirmed hit when the Impact phase inherits its default visual."
		var choices := _choices(key)
		if not choices.is_empty():
			if object is EffectDefinition and key == "damage_type":
				choices = choices.duplicate()
				choices[""] = "None" if object.archetype == EffectDefinition.Archetype.STATUS else "Choose damage type"
			_add_value(parent, key, title, help, value, write, {"choices": choices, "read_only": read_only}, object, ownership)
			return
	var info := property.duplicate()
	info["read_only"] = read_only
	if object is EffectApplication and object.effect != null and key == "duration" \
			and object.effect.archetype == EffectDefinition.Archetype.SUMMON_ACTORS:
		info["hint_string"] = "0.01,60,0.01,or_greater,suffix:s"
	if object is EffectApplication and object.effect != null and key == "magnitude":
		match object.effect.archetype:
			EffectDefinition.Archetype.STATUS:
				var uses_preset: bool = value == -1.0
				var ticks_damage: bool = object.effect.deals_periodic_damage()
				var preset_help := "Use the shared Status behavior's potency. Turn off to set a nonnegative potency for this application."
				if ticks_damage and object.effect.get_script() == EffectDefinition:
					preset_help = "Turn off to set the damage per second for this periodic Status."
				_add_value(parent, "use_preset_magnitude", "Use preset magnitude",
					preset_help,
					uses_preset, func(inherit: bool) -> void:
						write.call(-1.0 if inherit else maxf(0.0, object.effect.on_hit_potency(0.0)))
						_rebuild.call_deferred(),
					{"read_only": read_only}, object, ownership)
				if uses_preset:
					return
				info["hint_string"] = "0,200,0.01,or_greater"
				if ticks_damage:
					title = "Damage per second"
					help = "Damage per second before mitigation. The shared Tick Interval controls how often a fraction is applied."
				elif object.effect is ChillEffectDefinition:
					title = "Movement slow"
					help = "Fraction of movement speed removed while Chilled. Enter 0.32 for 32% slower movement."
				elif object.effect is ShockEffectDefinition:
					title = "Damage taken increase"
					help = "Extra fraction of hit damage taken while Shocked. Enter 0.22 to increase hit damage taken by 22%."
				else:
					help = "Nonnegative potency for this Status application."
			EffectDefinition.Archetype.SUMMON_ACTORS:
				info["hint_string"] = "1,50,1,or_greater,suffix:actors"
				help = "Whole number of actors this application summons."
			EffectDefinition.Archetype.DAMAGE:
				info["hint_string"] = "0,200,0.01,or_greater"
				help = "Flat damage before any caster or equipped-weapon bonus on this application."
				if _application_owner is AbilityDefinition:
					help = "Flat damage before scaling, defenses, or level difference."
					if _application_owner.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM:
						help = "Flat damage per second of channeling before scaling, defenses, or level difference."
			EffectDefinition.Archetype.DAMAGE_REDUCTION:
				info["hint_string"] = "0,1,0.01"
				help = "Fraction of incoming damage prevented while the effect is active."
	if int(property.type) == TYPE_OBJECT and property.hint_string == "Curve":
		info["curve_details"] = Help.CURVE_PROPERTIES.get(key, ["Offset", "Value", help])
		if object is LethalImpactProfile and key == "launch_velocity_curve":
			info["curve_factory"] = LethalImpactProfile.default_launch_curve
	_add_value(parent, key, title, help, value, write, info, object, ownership)
	if object is EffectDefinition and key == "archetype" and object.archetype == EffectDefinition.Archetype.STATUS:
		_add_value(parent, "status_behavior", "Status behavior",
			"Gameplay behavior supplied by this Status definition. Timed tags can be checked by other Effect Items.",
			_status_behavior(object), Callable(), {"read_only": true}, object, ownership)


func _effect_item_compatible(owner: Object, effect: EffectDefinition) -> bool:
	if owner is AbilityImpactAction:
		return effect.archetype in AbilityImpactAction.EFFECT_ARCHETYPES
	if owner is AbilityDefinition:
		return effect.archetype in AbilityDefinition.EFFECT_ARCHETYPES
	return true


func _add_value(parent: VBoxContainer, key: String, title: String, help: String, value: Variant,
		write: Callable, info: Dictionary, object: Object, ownership: Dictionary[int, bool]) -> void:
	var editor := Values.new()
	parent.add_child(editor)
	editor.build(key, title, help, value, write, info, object, _open_reference,
		_build_properties, ownership, _apply_filter)


func _add_delivery(parent: VBoxContainer, ability: AbilityDefinition, property: Dictionary,
		help: String, write: Callable, read_only: bool) -> void:
	var group := _section(parent, "Delivery", true, "delivery", help)
	var chooser := MenuButton.new()
	chooser.text = "Choose delivery type"
	chooser.disabled = read_only
	chooser.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Fields.describe_control(chooser, "Choose delivery type",
		"Create a delivery owned by this ability. Shared records keep their settings.")
	var popup := chooser.get_popup()
	for kind: int in AbilityDelivery.Kind.values():
		if kind not in [AbilityDelivery.Kind.AUTO, AbilityDelivery.Kind.CUSTOM]:
			popup.add_item(AbilityDelivery.Kind.keys()[kind].capitalize(), kind)
	popup.id_pressed.connect(func(kind: int) -> void:
		if ability.delivery != null and int(ability.delivery.kind) == kind:
			return
		var profile := ability.runtime_profile()
		var next := AbilityDelivery.from_profile(kind as AbilityDelivery.Kind, profile)
		var previous := ability.delivery
		if previous == null or previous.kind == AbilityDelivery.Kind.AUTO:
			previous = AbilityDelivery.from_profile(ability.delivery_kind(), profile)
		var remaining := ability.execution_profile.duplicate(true)
		for key: String in previous.profile_keys():
			remaining.erase(key)
		for key: String in next.profile_keys():
			remaining.erase(key)
		ability.execution_profile = remaining
		write.call(next))
	group.add_child(chooser)
	var info := property.duplicate()
	info["read_only"] = read_only
	info["has_creator"] = true
	_add_value(group, "delivery", "Delivery record", help, ability.delivery, write, info, ability, _ownership)
	if ability.delivery != null:
		var shape := str(ability.runtime_profile().get("shape", ""))
		if shape in ["arc", "disc", "lane", "ray", "ring", "beam"]:
			var diagram := VBoxContainer.new()
			_mark(diagram, "Delivery footprint targeting reach")
			group.add_child(diagram)
			_footprint = Footprint.new()
			diagram.add_child(_footprint)
			_footprint.show_profile(ability.runtime_profile())


func _add_phase_cues(parent: VBoxContainer, ability: AbilityDefinition) -> void:
	var group := _section(parent, "Cues by phase", true, "presentation_overrides",
		"Choose sound and visual sources for the events this ability produces.")
	for event: int in AbilityCue.Event.values():
		if _offers_phase(ability, event as AbilityCue.Event):
			_add_cue_phase(group, ability, event as AbilityCue.Event)


func _offers_phase(ability: AbilityDefinition, event: AbilityCue.Event) -> bool:
	var kind := ability.delivery_kind()
	match event:
		AbilityCue.Event.WINDUP:
			return ability.cast_mode != AbilityDefinition.CastMode.INSTANT
		AbilityCue.Event.FLIGHT:
			return kind in [AbilityDelivery.Kind.PROJECTILE, AbilityDelivery.Kind.GROUND_BARRAGE, AbilityDelivery.Kind.WEAPON_STAFF]
		AbilityCue.Event.WARNING:
			return kind in [AbilityDelivery.Kind.GROUND_BARRAGE, AbilityDelivery.Kind.AREA, AbilityDelivery.Kind.DASH] \
				or not str(ability.runtime_profile().get("floor_warning", "")).is_empty()
		AbilityCue.Event.CHANNEL_LOOP:
			return kind in [AbilityDelivery.Kind.GROUND_BARRAGE, AbilityDelivery.Kind.THORNBACK_GUARD] \
				or ability.cast_mode == AbilityDefinition.CastMode.CHANNEL
	return true


func _add_cue_phase(parent: VBoxContainer, ability: AbilityDefinition, event: AbilityCue.Event) -> void:
	var index := _cue_index(ability, event)
	var local_cue: AbilityCue = ability.presentation_overrides[index] if index >= 0 else null
	var projectile := ability.delivery.projectile if ability.delivery != null else null
	var fallback := projectile.flight_cue if projectile != null and event == AbilityCue.Event.FLIGHT else null
	var resolved := CueRuntime.resolve(ability, event, fallback)
	var phase_label := AbilityCue.label(event)
	var group := _section(parent, phase_label, index >= 0 or resolved != null,
		str(AbilityCue.Event.keys()[event]).to_lower(),
		"Sound and VFX played during %s." % phase_label.to_lower())
	var sound: RPGSoundCue = resolved.sound if resolved != null else null
	var visual: PackedScene = resolved.visual if resolved != null else null
	var sound_mode := int(local_cue.sound_mode) if local_cue != null else int(AbilityCue.Mode.INHERIT)
	var visual_mode := int(local_cue.visual_mode) if local_cue != null else int(AbilityCue.Mode.INHERIT)
	var effective_visual_mode := int(resolved.visual_mode) if resolved != null else int(AbilityCue.Mode.INHERIT)
	if effective_visual_mode == AbilityCue.Mode.INHERIT:
		visual = _fallback_visual(ability, event)
	_add_cue_channel(group, ability, event, "sound", "Sound", sound_mode, sound, "RPGSoundCue",
		resolved.sound_mode if resolved != null else AbilityCue.Mode.INHERIT)
	_add_cue_channel(group, ability, event, "visual", "Visual", visual_mode, visual, "PackedScene",
		effective_visual_mode)
	if visual_mode == AbilityCue.Mode.OVERRIDE and event in [AbilityCue.Event.RELEASE, AbilityCue.Event.IMPACT,
			AbilityCue.Event.END, AbilityCue.Event.INTERRUPTED]:
		_add_value(group, "visual_lifetime", "Visual lifetime",
			"Seconds to show the detached visual after this event.", local_cue.visual_lifetime,
			_write_cue.bind(ability, event, "visual_lifetime"),
			{"type": TYPE_FLOAT, "minimum": 0.05, "maximum": 30.0, "step": 0.05, "unit": "s"}, ability, _ownership)


func _fallback_visual(ability: AbilityDefinition, event: AbilityCue.Event) -> PackedScene:
	var delivery := ability.delivery
	if delivery != null and delivery.kind == AbilityDelivery.Kind.GROUND_BARRAGE:
		match event:
			AbilityCue.Event.WARNING: return delivery.warning_scene
			AbilityCue.Event.FLIGHT: return delivery.meteor_scene
			AbilityCue.Event.IMPACT: return delivery.impact_scene
	if event == AbilityCue.Event.FLIGHT and delivery != null and delivery.projectile != null:
		var projectile := delivery.projectile
		return projectile.flight_visual if projectile.flight_visual != null else projectile.scene
	return ability.hit_fx if event == AbilityCue.Event.IMPACT else null


func _add_cue_channel(parent: VBoxContainer, ability: AbilityDefinition, event: AbilityCue.Event, key: String,
		title: String, mode: int, effective: Resource, accepted_type: String, resolved_mode: int) -> void:
	_add_value(parent, key + "_mode", title + " source",
		"Inherit the preset or game cue, override it for this ability, or choose None to suppress it.", mode,
		_write_cue.bind(ability, event, key + "_mode"),
		{"choices": {AbilityCue.Mode.INHERIT: "Inherit", AbilityCue.Mode.OVERRIDE: "Override", AbilityCue.Mode.NONE: "None"}},
		ability, _ownership)
	if mode == AbilityCue.Mode.OVERRIDE or effective != null:
		var source_help := "This asset comes from a linked cue or a built-in phase cue." if resolved_mode == AbilityCue.Mode.OVERRIDE \
			else "This phase uses the asset supplied by the delivery or the hit fallback."
		_add_value(parent, key, title if mode == AbilityCue.Mode.OVERRIDE else "Inherited " + title.to_lower(),
			"Override asset for this ability." if mode == AbilityCue.Mode.OVERRIDE else source_help,
			effective, _write_cue.bind(ability, event, key),
			{"type": TYPE_OBJECT, "hint": PROPERTY_HINT_RESOURCE_TYPE, "hint_string": accepted_type,
				"read_only": mode != AbilityCue.Mode.OVERRIDE}, ability, _ownership)
	elif mode == AbilityCue.Mode.INHERIT:
		var fallback := Label.new()
		fallback.text = ("The preset suppresses this %s." if resolved_mode == AbilityCue.Mode.NONE
			else "No preset %s. This phase uses any game default.") % title.to_lower()
		fallback.theme_type_variation = &"WorkbenchMuted"
		Fields.describe_control(fallback, title, "Choose Override to assign an asset or None to silence this phase.")
		_mark(fallback, title + " inherited preset")
		parent.add_child(fallback)


func _cue_index(ability: AbilityDefinition, event: AbilityCue.Event) -> int:
	for index in ability.presentation_overrides.size():
		var cue := ability.presentation_overrides[index]
		if cue != null and cue.event == event:
			return index
	return -1


func _write_cue(value: Variant, ability: AbilityDefinition, event: AbilityCue.Event, property: String) -> void:
	var index := _cue_index(ability, event)
	var cues := ability.presentation_overrides.duplicate()
	var cue := AbilityCue.new()
	if index >= 0:
		var current: AbilityCue = cues[index]
		cue = (current.duplicate() if current.is_built_in() else current.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)) as AbilityCue
	cue.event = event
	cue.set(property, value)
	if cue.sound_mode == AbilityCue.Mode.INHERIT and cue.visual_mode == AbilityCue.Mode.INHERIT:
		if index >= 0:
			cues.remove_at(index)
	elif index >= 0:
		cues[index] = cue
	else:
		cues.append(cue)
	ability.presentation_overrides = cues
	_commit()
	if property in ["sound_mode", "visual_mode"]:
		_rebuild.call_deferred()


func _add_profile(parent: VBoxContainer, ability: AbilityDefinition, help: String, write: Callable,
		read_only: bool) -> void:
	var title := "Hit shape and targeting" if ability.delivery == null else "Additional behavior settings"
	var box := _section(parent, title, true, "execution_profile", help)
	_rebuild_profile(box, ability, write, read_only)


func _profile_keys(ability: AbilityDefinition) -> Array[String]:
	var profile := ability.execution_profile
	if ability.delivery == null:
		return [] if profile.is_empty() else Schema.keys(profile, Schema.is_ground_barrage(ability))
	var managed := ability.delivery.profile_keys()
	var extras: Array[String] = []
	for key: String in profile:
		if key not in managed:
			extras.append(key)
	return extras


func _rebuild_profile(box: VBoxContainer, ability: AbilityDefinition, write: Callable, read_only: bool) -> void:
	_clear(box)
	var barrage := Schema.is_ground_barrage(ability)
	var profile := ability.execution_profile
	var targeting: Array[String] = []
	var dimensions: Array[String] = []
	var behavior: Array[String] = []
	var shape_keys := Schema.shape_fields(profile, barrage)
	for key: String in _profile_keys(ability):
		if key in ["shape", "start", "floor_warning"]:
			targeting.append(key)
		elif key in shape_keys:
			dimensions.append(key)
		else:
			behavior.append(key)
	var footprint := Footprint.new() if ability.delivery == null else null
	var edit := func(next: Variant, key: String) -> void:
		var current := ability.execution_profile
		var updated := current.duplicate(true)
		if key in ["shape", "floor_warning"] and next is String and next.is_empty():
			updated.erase(key)
		else:
			updated[key] = StringName(next) if current.get(key) is StringName and next is String else next
		if key == "shape":
			for old_key: String in Schema.SHAPE_FIELDS.get(str(current.get("shape", "")), []):
				if old_key not in Schema.SHAPE_FIELDS.get(next, []):
					updated.erase(old_key)
			for new_key: String in Schema.SHAPE_FIELDS.get(next, []):
				if not updated.has(new_key):
					updated[new_key] = _profile_default(new_key, barrage)
		write.call(updated)
		if key == "shape":
			_rebuild_profile.call_deferred(box, ability, write, read_only)
		elif is_instance_valid(footprint):
			footprint.show_profile(updated)
	_add_profile_group(box, "Targeting", targeting, ability, edit, barrage, read_only)
	if footprint != null:
		var diagram := VBoxContainer.new()
		_mark(diagram, "Hit area footprint targeting reach")
		box.add_child(diagram)
		diagram.add_child(footprint)
		footprint.show_profile(profile)
	_add_profile_group(box, "Shape dimensions", dimensions, ability, edit, barrage, read_only)
	_add_profile_group(box, "Ability behavior", behavior, ability, edit, barrage, read_only)
	_apply_filter()


func _add_profile_group(parent: VBoxContainer, title: String, keys: Array[String], ability: AbilityDefinition,
		edit: Callable, barrage: bool, read_only: bool) -> void:
	if keys.is_empty():
		return
	var group := _section(parent, title, true)
	for key: String in keys:
		var field := Schema.field(key, barrage)
		var label: String = field[0] if not field.is_empty() else Help.property_label(key)
		var help := Schema.field_help(key, barrage)
		var value: Variant = ability.execution_profile.get(key, _profile_default(key, barrage))
		var info: Dictionary = {"read_only": read_only, "type": typeof(value)}
		match key:
			"shape":
				label = "Hit shape"
				info["choices"] = Schema.SHAPES
				info["read_only"] = read_only or barrage
				if barrage:
					help = "The runtime defines this ability's shape. Use Shape dimensions to adjust its coverage."
			"floor_warning":
				label = "Floor warning"
				info["choices"] = Schema.WARNINGS
			"projectile_style":
				info["choices"] = Schema.PROJECTILE_STYLES
		if not field.is_empty() and (value is int or value is float or value is Vector2):
			info["minimum"] = field[6] if field.size() > 6 else 0.0
			info["maximum"] = field[5] if field.size() > 5 else 1000.0
			info["step"] = field[4] if field.size() > 4 else 0.01
			info["unit"] = field[2]
		_add_value(group, key, label, help, value, edit.bind(key), info, ability, _ownership)


func _profile_default(key: String, barrage: bool) -> Variant:
	var field := Schema.field(key, barrage)
	return field[3] if not field.is_empty() else ""


func _choices(key: String) -> Dictionary:
	match key:
		"damage_type":
			return Schema.DAMAGE_TYPES
		"icon_key":
			return Schema.ICONS
	return {}


func _replace_root_curve(next: Curve, draft: Curve) -> void:
	draft.clear_points()
	for index in next.point_count:
		draft.add_point(next.get_point_position(index), next.get_point_left_tangent(index),
			next.get_point_right_tangent(index), next.get_point_left_mode(index), next.get_point_right_mode(index))
	_commit()


func _commit() -> void:
	if is_instance_valid(_footprint) and _root is AbilityDefinition:
		_footprint.show_profile(_root.runtime_profile())
	if _changed.is_valid():
		_changed.call()


func _rebuild() -> void:
	if is_instance_valid(_root) and not is_queued_for_deletion():
		build(_root, _changed, _open_reference, _excluded_properties, _application_owner)


func _section(parent: Control, title: String, expanded: bool, key := "", help := "") -> VBoxContainer:
	var container := VBoxContainer.new()
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.add_theme_constant_override("separation", 7)
	_mark(container, "%s %s" % [title, key])
	parent.add_child(container)
	var header := Button.new()
	header.theme_type_variation = &"WorkbenchDisclosure"
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.toggle_mode = true
	header.set_pressed_no_signal(expanded)
	header.set_meta(&"workbench_fold", true)
	Fields.describe_control(header, title, help if not help.is_empty() else "Show or hide the settings in %s." % title)
	container.add_child(header)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	container.add_child(body)
	container.set_meta(&"workbench_body", body)
	container.set_meta(&"workbench_header", header)
	container.set_meta(&"workbench_title", title)
	header.toggled.connect(func(_open: bool) -> void: _apply_filter())
	return body


func _apply_filter() -> void:
	if _content != null and _no_results != null:
		_no_results.visible = not _filter_branch(_content, false)


func _filter_branch(node: Node, parent_match: bool) -> bool:
	var has_fields := false
	var searchable := node.has_meta(&"workbench_match")
	var this_match := parent_match or (searchable and _matches(node.get_meta(&"workbench_match")))
	for child: Node in node.get_children():
		if not child.has_meta(&"workbench_filter_leaf"):
			has_fields = _filter_branch(child, this_match) or has_fields
	var match_found := this_match or has_fields
	if searchable and node is Control:
		node.visible = match_found
	if node.has_meta(&"workbench_body"):
		var header: Button = node.get_meta(&"workbench_header")
		var body: Control = node.get_meta(&"workbench_body")
		var opened := not _terms.is_empty() or header.button_pressed
		body.visible = opened
		header.text = ("▾  " if opened else "▸  ") + str(node.get_meta(&"workbench_title"))
	return match_found


func _matches(value: String) -> bool:
	var searchable := _normalize(value)
	for term: String in _terms:
		if not term in searchable:
			return false
	return true


func _normalize(value: String) -> String:
	return value.to_lower().replace("_", " ").replace("/", " ").strip_edges()


func _mark(control: Control, text: String) -> void:
	control.set_meta(&"workbench_match", text)


func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
