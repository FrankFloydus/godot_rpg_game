extends RefCounted
## Field notes indexed by the combat catalogue's persistent archetype IDs.

const Catalog := preload("res://script/catalogs/enemy_catalog.gd")
const Affixes := preload("res://script/combat/enemy_affixes.gd")
const Statuses := preload("res://script/catalogs/status_catalog.gd")
const HitEffects := preload("res://script/combat/hit_effects.gd")

const FIELD_NOTES := {
	"thrall": {
		"lore": "The last gravediggers were buried with their work knives so they could keep the Undervault in order. They still tend the graves and mistake every living footstep for another body to lay out.",
	},
	"skeleton": {
		"lore": "The last shield watch was buried standing in the burial shafts. The sentinels still brace for the scrape of a boot on the stairs, then cut twice when a trespasser comes within reach.",
	},
	"ossuary_magus": {
		"lore": "The ossuary's readers burned forbidden names over their graves. Beneath their hoods the old coals still burn, and the cinders they call from above fall on the footprints of trespassers.",
	},
	"hound": {
		"lore": "The old kennel fed its hounds on offal from the burial kitchens. Even after the ovens cooled, the hounds kept their taste for warm meat.",
	},
	"spider": {
		"lore": "Embalmers bought its silk to bind the hands of the dead. A thread laid across a threshold now tells the crawlers exactly when supper has arrived.",
	},
	"ghoul": {
		"lore": "Prisoners left to starve in the crypt fed on the tongues of the dead. The grave flesh still festers between their teeth.",
	},
	"cultist": {
		"lore": "The acolytes kept one taper lit for every family that could pay. When the chapel burned, they took the flames with them into the burial chambers.",
	},
	"knight": {
		"lore": "Crypt guards swore to hold their posts until a bell released them. The bell was melted down, and the watch remains at its doors.",
	},
	"widow": {
		"lore": "The widows spin their webs with strips of winding cloth. Look closely and you can still read the names embroidered on the shrouds.",
	},
	"rat": {
		"lore": "Smugglers once traded maps of the drain tunnels for scraps of iron. Their marksmen remember the toll and collect it from behind a crossbow.",
	},
	"moth": {
		"lore": "Grave moths hatch in the oil of burial lamps. Their wings shed a stinging dust when they search for the warmth of a new flame.",
	},
	"husk": {
		"lore": "When the Mire flooded, its ferrymen tied themselves to the boat poles to keep from being swept away. Years later the poles came walking out of the water.",
	},
	"wraith": {
		"lore": "These mourners waited at the gate for bodies that never arrived. The frost on a lintel is often the first sign that a vigil is still being kept.",
	},
	"brute": {
		"lore": "The plague carts carried so many bodies that the wheels split under the weight. Something that had been riding beneath the corpses picked up a hook and dragged the load the rest of the way.",
	},
	"reaper": {
		"lore": "The executioners sealed their visors before each sentence so the condemned could see no human face. The last executioner died with his visor sealed and his work unfinished.",
	},
	"revenant": {
		"lore": "The wardens of the cinder chambers hammered copper rods into the stone to draw off storms. Their rods are still warm, and soot gathers wherever the wardens stop to rest.",
	},
	"thornback": {
		"lore": "Briar hedges kept scavengers away from the open graves. Over time the briars took root in the scavengers, who came back wearing thorns like armour.",
	},
	"golem": {
		"lore": "The first masons set the bones of their foremen inside the foundation stones. One of those stones broke loose and still tries to hammer the floor level.",
	},
	"cantor": {
		"lore": "The cantor's funeral hymn had as many verses as there were graves. He sang until the choir had no voices left, and kept singing after his own breath ran out.",
	},
	"fiend": {
		"lore": "The chalice of the lower chapel was filled with oil on the night the clergy fled. The thing that rose from the font still carries the cup and spills fire at its feet.",
	},
	"dread": {
		"lore": "The last lord of the vault ordered his knight to kneel until the dead were counted. His armour still bears the names, one scratched into the iron for each coffin that passed.",
	},
	"mire": {
		"lore": "The Censer carries a furnace across the drowned floors. Water cannot put it out. Where its fuel spills, even the lichen draws back.",
	},
	"bell_warden": {
		"lore": "At the last toll the sextons found the bell halfway to the crypt, with its ropes untied. The Warden still carries it, face down, so that the stone can hear it.",
	},
	"wax_brood": {
		"lore": "The lower chantry kept candles alight over its nameless dead. When the clergy sealed the door, pale creatures hatched in the warm wax and learned to carry their own flames.",
	},
	"hollow_standard": {
		"lore": "The shreds on this pole once marked the last rank at the gate. What follows the standard has forgotten the regiment's name and still remembers its orders.",
	},
	"burrower": {
		"lore": "Bones pressed into the vault's foundations started moving after the first flood. The Burrower follows the joins beneath the walkways and shoves its way up where the mortar gives.",
	},
	"grave_legate": {
		"lore": "The old commanders sent legates ahead with orders nobody could refuse. Something still blows the hollow horn when the battle is already underway.",
	},
	"grave_reclaimer": {
		"lore": "Embalmers kept a lamp burning until the last corpse stopped moving. This one tends the lamp by reversing the work, calling fallen bodies up to serve again.",
	},
	"scurrer": {
		"lore": "Scurrers lived on candle drippings and bone dust until they learned to hunt in packs. Their first mistake is easy to forgive. Their fifth bite comes before you can step away.",
	},
	"manymouth": {
		"lore": "There were seven names carved on the old choir stalls. Each mouth still turns at its name, but all of them cry out when the living draw near.",
	},
	"saltjaw_croaker": {
		"lore": "Saltjaw Croakers nest in the burial kitchens' brine vats. Their paired throat sacs swell in opposite turns, and the space between the splashes stays dry.",
	},
	"shroudback": {
		"lore": "Shroudbacks sleep under discarded winding cloth. Over the years the cloth hardens into a layered shell, which they draw over the soft tissue under their throats.",
	},
	"rattlewing": {
		"lore": "The bats that winter in the bell shafts have lost their eyes. Hollow spurs in their wings rattle before they skim low enough to scrape the flagstones.",
	},
	"saltblind_lamprey": {
		"lore": "Saltblind Lampreys swim up the drains beneath the old ossuary. When one seals its tail to the floor, dust and loose bone slide toward its mouth.",
	},
	"marrow_stilt": {
		"lore": "Marrow Stilts carry their soft bodies far above the damp. A stilt taps the ground in a staggered pattern before committing its weight to each pointed foot.",
	},
	"tallow_gastropod": {
		"lore": "Tallow Gastropods feed among the spent altar candles. Wax cakes along their skirts, and the grooves they drag across the stones can stay hot after they have gone.",
	},
	"suture_spindle": {
		"lore": "Embalmers drew thread from its discarded spines. A Spindle still snaps the live ones free when it feels footsteps through the stone.",
	},
	"lantern_polyp": {
		"lore": "The lights in the flooded chapels were once taken for votive lamps. They drift without a flame and leave a patch of black wherever their bladders fail to swell.",
	},
	"reliquary_tick": {
		"lore": "Old wax and fragments of reliquaries accrete on its back. It flicks loose shards when cornered, while the barbs beneath its mouth hold to living flesh.",
	},
	"cinder_urchin": {
		"lore": "Kiln tenders raked the cooling slag into long heaps. The heaps that crawled away still brought the heat with them, sealed between slabs on the creature's chest.",
	},
	"marrow_kite": {
		"lore": "Ossuary Shrikes pick the soft marrow from the split bones left by larger scavengers. Their loose quills are sharp enough to score the steps beneath the roost.",
	},
	"pallid_bell": {
		"lore": "It shelters in the dry pools below the undertakers' steps. When its canopy sounds, the limbs beneath it strike the stones to answer.",
	},
	"slag_millipede": {
		"lore": "Slag heaps hold their warmth for months below the old foundry. That is long enough for a brood to turn the cooling scoria into armour.",
	},
}

const ELITE_NOTES := {
	"armored": "Takes less Physical damage from hits.",
	"draining": "Landing a hit restores part of this enemy's maximum Life.",
	"enraged": "At 45% Life or below, it moves faster, attacks more quickly, and deals more damage.",
	"frozen": "Adds Cold attacks that can Chill you. Other available elements alternate with Cold.",
	"incendiary": "Adds Fire attacks that can Burn you, dealing damage over time.",
	"quick": "Moves faster and winds up its attacks more quickly.",
	"ravaging": "Its attacks deal more damage.",
	"renewing": "Recovers Life after a short time without taking damage. Hitting it interrupts the recovery.",
	"venomous": "Adds Poison attacks that can deal damage over time.",
	"volatile": "Its death leaves a red ring. A moment later, the corpse erupts for Fire damage and can Burn you.",
	"vital": "Has a larger maximum Life pool.",
}

const ELITE_ELEMENTS := {"frozen": "cold", "incendiary": "fire", "venomous": "poison", "volatile": "fire"}

const ELITE_ICONS := {
	"armored": preload("res://shared/ui/combat/icons/elite_armored.tres"),
	"draining": preload("res://shared/ui/combat/icons/elite_draining.tres"),
	"enraged": preload("res://shared/ui/combat/icons/elite_enraged.tres"),
	"frozen": preload("res://shared/ui/combat/icons/elite_frozen.tres"),
	"incendiary": preload("res://shared/ui/combat/icons/elite_incendiary.tres"),
	"quick": preload("res://shared/ui/combat/icons/elite_quick.tres"),
	"ravaging": preload("res://shared/ui/combat/icons/elite_ravaging.tres"),
	"renewing": preload("res://shared/ui/combat/icons/elite_renewing.tres"),
	"venomous": preload("res://shared/ui/combat/icons/elite_venomous.tres"),
	"volatile": preload("res://shared/ui/combat/icons/elite_volatile.tres"),
	"vital": preload("res://shared/ui/combat/icons/elite_vital.tres"),
}


static func entry_count() -> int:
	return Catalog.ARCHETYPES.size()


static func entry_ids() -> Array:
	return Catalog.ARCHETYPES.keys()


static func portrait_spec(id: int) -> Dictionary:
	return Catalog.ARCHETYPES.get(id, {})


static func portrait_texture(id: int) -> Texture2D:
	var scene_path := Catalog.scene_path(id)
	if scene_path.is_empty():
		return null
	var directory := scene_path.get_base_dir().path_join("portraits")
	var filename := "%d.png" % id
	var path := directory.path_join(filename)
	if not ResourceLoader.exists(path, "Texture2D"):
		path = directory.path_join("legacy").path_join(filename)
	return ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path, "Texture2D") else null


static func combat_ability(archetype_id: int, move: Variant, _unused_overrides: Dictionary = {}) -> Dictionary:
	var spec := portrait_spec(archetype_id)
	var loadout: Array = spec.get("abilities", [])
	var ability := move as AbilityDefinition if move is AbilityDefinition else _find_ability(loadout, String(move))
	if ability != null:
		var details := ability.combat_details()
		details["description"] = _ability_tooltip(ability, spec, _move_minimum_level(ability, _first_attack(loadout), spec))
		return details
	var key := String(move)
	if ELITE_NOTES.has(key):
		return {"id": key, "name": Affixes.AFFIX_NAMES[key], "description": ELITE_NOTES[key]}
	var effect := Statuses.get_effect(key)
	if effect != null:
		return {"id": key, "name": effect.display_name, "description": effect.tooltip_description()}
	var fallback := key.strip_edges().capitalize()
	return {"id": key, "name": fallback if not fallback.is_empty() else "Unknown Ability",
		"description": "No field notes are available for this ability."}


static func entry(id: int) -> Dictionary:
	var spec := portrait_spec(id)
	if spec.is_empty():
		return {}
	var notes: Dictionary = FIELD_NOTES[spec["family"]]
	var loadout: Array = spec.get("abilities", [])
	var first_attack := _first_attack(loadout)
	var attack_type := _damage_type(first_attack, spec)
	var behavior := Catalog.behavior_for(id)
	var position_style: String = behavior.get("positioning", "ranged" if spec.get("ranged", false) else "melee")
	var abilities: Array[Dictionary] = []
	var encountered := {}
	for ability: AbilityDefinition in loadout:
		if ability == null or encountered.has(ability.id):
			continue
		encountered[ability.id] = true
		abilities.append({
			"id": ability.id, "name": ability.display_name, "icon": ability.icon_key,
			"texture": ability.icon, "element": _damage_type(ability, spec),
			"tooltip": _ability_tooltip(ability, spec, _move_minimum_level(ability, first_attack, spec)),
		})
	var traits := _traits(loadout)
	traits.append_array(spec.get("traits", []))
	return {
		"id": id, "name": spec["name"], "family": spec["family"], "lore": notes["lore"],
		"min_depth": spec["level"], "ranged": position_style == "ranged", "attack_type": attack_type,
		"abilities": abilities, "traits": traits, "buffs": _elite_buffs(),
	}


static func _find_ability(loadout: Array, key: String) -> AbilityDefinition:
	for ability: AbilityDefinition in loadout:
		if ability != null and String(ability.id) == key:
			return ability
	var aliases := {
		"cobweb": AbilityDelivery.Kind.COBWEB,
		"cocoon": AbilityDelivery.Kind.COCOON,
		"thornback_guard": AbilityDelivery.Kind.THORNBACK_GUARD,
	}
	var kind := int(aliases.get(key, -1))
	for ability: AbilityDefinition in loadout:
		if ability != null and ability.delivery_kind() == kind:
			return ability
	return null


static func _is_ordinary_attack(ability: AbilityDefinition) -> bool:
	return ability.delivery_kind() not in [
		AbilityDelivery.Kind.COBWEB, AbilityDelivery.Kind.COCOON, AbilityDelivery.Kind.THORNBACK_GUARD,
	]


static func _first_attack(loadout: Array) -> AbilityDefinition:
	for ability: AbilityDefinition in loadout:
		if ability != null and _is_ordinary_attack(ability):
			return ability
	return null


static func _move_minimum_level(ability: AbilityDefinition, first_attack: AbilityDefinition, spec: Dictionary) -> int:
	if _is_ordinary_attack(ability) and first_attack != null and ability.id != first_attack.id:
		return int(spec.get("additional_moves_level", 3))
	return 1


static func _damage_type(ability: AbilityDefinition, spec: Dictionary) -> String:
	if ability != null and not ability.damage_type.is_empty():
		return ability.damage_type
	return spec.get("type", "physical")


static func _ability_tooltip(ability: AbilityDefinition, spec: Dictionary, minimum_level: int) -> String:
	var lines := PackedStringArray()
	if not ability.description.is_empty():
		lines.append(ability.description + "\n")
	_add_execution_details(lines, ability, spec)
	if ability.mana_cost > 0.0:
		lines.append("Cost %.1f Mana" % ability.mana_cost)
	if ability.cooldown > 0.0:
		lines.append("Cooldown %.2f s" % ability.cooldown)
	for application: Dictionary in HitEffects.ability_effect_details(ability):
		var effect := application.effect as EffectDefinition
		if effect == null or application.chance <= 0.0 or application.duration <= 0.0 or application.strength_multiplier <= 0.0:
			continue
		var chance := String.num(application.chance, 2).trim_suffix(".0")
		var effect_level: int = application.minimum_caster_level
		var level_requirement := " · Caster Level %d+" % effect_level if effect_level > 1 else ""
		if application.condition_effect != null and application.target_condition != EffectApplication.TargetCondition.ALWAYS:
			var condition_name: String = application.condition_effect.display_name
			level_requirement += (" · Target has " if application.target_condition == EffectApplication.TargetCondition.HAS_EFFECT
				else " · Target lacks ") + condition_name
		if effect is BleedEffectDefinition:
			lines.append("On Physical hit · %s%% chance to Bleed%s" % [chance, level_requirement])
			lines.append(effect.tooltip_description())
			continue
		var trigger := "On Physical hit" if application.physical_only or effect.requires_physical_hit() \
			else ("On damaging hit" if application.damaging_hit_only else "On hit")
		var duration := String.num(application.duration, 2).trim_suffix(".0")
		lines.append("%s · %s · %s%% for %s s%s" % [
			trigger, effect.display_name, chance, duration, level_requirement,
		])
		if effect is DamageOverTimeEffectDefinition and effect.hit_damage_percent > 0.0:
			var percent_damage := String.num(effect.hit_damage_percent * float(application.strength_multiplier), 2).trim_suffix(".0")
			lines.append("Deals %s%% of hit damage over its duration" % percent_damage)
	if minimum_level > 1:
		lines.append("Available from Enemy Level %d" % minimum_level)
	return "\n".join(lines)


static func _add_execution_details(lines: PackedStringArray, ability: AbilityDefinition, spec: Dictionary) -> void:
	var profile := ability.runtime_profile()
	if ability.delivery_kind() == AbilityDelivery.Kind.COCOON:
		lines.append("Hatches in %.2f s · %.0f%% of maximum Life" % [
			float(profile.get("hatch_seconds", 0.0)), float(profile.get("health_fraction", 0.0)) * 100.0,
		])
		return
	if ability.delivery_kind() == AbilityDelivery.Kind.THORNBACK_GUARD:
		lines.append("Reflection lasts %.2f s" % float(profile.get("duration", 0.0)))
		return
	match String(ability.id):
		"kindle_brood":
			lines.append("Hatching range %.2f m · Windup %.2f s" % [
				float(profile["start"]), ability.windup,
			])
			return
		"waxling_flare":
			lines.append("Blast radius %.2f m · Fuse at least %.2f s" % [
				float(profile["flare_radius"]), ability.windup,
			])
			return
		"raise_the_levy":
			lines.append("Invocation range %.2f m · Windup %.2f s" % [
				float(profile["start"]), ability.windup,
			])
			return
		"raise_the_fallen":
			lines.append("Revival range %.2f m · Windup %.2f s" % [
				float(profile["revival_range"]), ability.windup,
			])
			return
	var shape := String(profile.get("shape", ""))
	var reach := float(profile.get("reach", 0.0))
	if reach > 0.0:
		if shape == "disc":
			lines.append("Radius %.2f m" % reach)
		elif shape == "ray" or ability.delivery_kind() == AbilityDelivery.Kind.COBWEB:
			lines.append("Firing range %.2f m" % float(profile.get("start", reach)))
		else:
			lines.append("Reach %.2f m" % reach)
	if profile.has("second"):
		lines.append("Second shot after %.2f s" % float(profile["second"]))
	var melee := ability as MeleeAbilityDefinition
	if melee != null and melee.double_slash_chance > 0.0:
		lines.append("%s%% chance of a second slash after %.2f s" % [
			String.num(melee.double_slash_chance, 2), melee.follow_up_delay,
		])
	var windup := ability.cast_windup_seconds()
	var timing := "Base windup %.2f s" % windup if windup > 0.0 else "Instant"
	if ability.recovery > 0.0:
		timing += " · Base recovery %.2f s" % ability.recovery
	lines.append(timing)
	if ability.delivery_kind() == AbilityDelivery.Kind.COBWEB or not spec.has("damage"):
		return
	var damage := float(spec["damage"]) * ability.damage_multiplier
	var hit_label := "Base hit"
	if profile.has("second"):
		hit_label = "Base hit per projectile"
	elif melee != null and melee.double_slash_chance > 0.0:
		hit_label = "Base hit per slash"
	elif profile.has("spread"):
		hit_label = "Base center hit"
	lines.append("%s %.1f %s damage" % [hit_label, damage, _damage_type(ability, spec).capitalize()])


static func _traits(loadout: Array) -> Array[Dictionary]:
	var traits: Array[Dictionary] = []
	var encountered := {}
	for ability: AbilityDefinition in loadout:
		if ability == null:
			continue
		for application: Dictionary in HitEffects.ability_effect_details(ability):
			var effect := application.effect as EffectDefinition
			if effect == null or application.chance <= 0.0 or application.duration <= 0.0 \
					or application.strength_multiplier <= 0.0 or encountered.has(effect.id):
				continue
			encountered[effect.id] = true
			var tooltip := effect.tooltip_description()
			if effect is BleedEffectDefinition:
				tooltip = "Deals Physical damage over time. See each ability for its Bleed chance, damage, and duration."
			traits.append({
				"name": effect.display_name,
				"icon": String(effect.id),
				"texture": effect.icon, "element": effect.damage_type,
				"tooltip": tooltip,
			})
	return traits


static func _elite_buffs() -> Array[Dictionary]:
	var buffs: Array[Dictionary] = []
	for affix: String in Affixes.AFFIX_NAMES:
		buffs.append({
			"name": Affixes.AFFIX_NAMES[affix], "icon": affix, "element": ELITE_ELEMENTS.get(affix, ""),
			"texture": ELITE_ICONS.get(affix),
			"tooltip": ELITE_NOTES[affix],
		})
	return buffs
