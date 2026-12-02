@tool
extends RefCounted
## Presentation for the fields consumed by the ability runtime and specialized AI.

const SHAPES := {
	"": "Defined by ability or weapon",
	"arc": "Melee arc",
	"disc": "Circle",
	"ring": "Ring",
	"lane": "Straight lane",
	"ray": "Projectile",
	"projectile": "Projectile (legacy)",
}
const WARNINGS := {"": "Use ability default", "always": "Show a floor warning"}
const PROJECTILE_STYLES := {"": "Default projectile", "shell_shard": "Shell shard", "silk_needle": "Silk needle"}
const DAMAGE_TYPES := {
	"": "Default", "physical": "Physical", "fire": "Fire", "cold": "Cold",
	"lightning": "Lightning", "poison": "Poison",
}
const ICONS := {
	"": "Default", "arrow": "Arrow", "bolt": "Bolt", "briar_guard": "Briar guard",
	"cobweb": "Cobweb", "cocoon": "Cocoon", "cut": "Cut", "doublet": "Double shot",
	"enrage": "Enrage", "fan": "Fan", "pounce": "Pounce", "slam": "Slam",
	"sweep": "Sweep", "venom": "Venom",
}
const SHAPE_FIELDS := {
	"": [],
	"arc": ["start", "reach", "arc"],
	"disc": ["start", "reach", "offset"],
	"ring": ["start", "reach", "inner_radius"],
	"lane": ["start", "reach", "width"],
	"ray": ["start", "reach", "speed"],
	"projectile": ["start", "reach", "speed"],
}
const FIELDS := {
	"start": ["AI start range", "Farthest distance from the target where the enemy may start the move. Hit reach controls the area that can deal damage.", "m", 2.1, 0.01],
	"reach": ["Hit reach", "Maximum distance covered by the attack. For a circle or ring this is the outer radius.", "m", 2.25, 0.01],
	"arc": ["Arc half-angle", "Degrees to either side of the caster's facing. A setting of 45° creates a 90° sweep.", "°", 45.0, 0.1, 180.0],
	"offset": ["Center offset", "How far ahead of the caster to place the circle's center.", "m", 0.0, 0.01],
	"inner_radius": ["Inner safe radius", "The ring cannot hit targets closer to the center than this distance.", "m", 1.0, 0.01],
	"width": ["Lane half-width", "Distance from the center line to one edge. The full lane is twice as wide.", "m", 0.55, 0.01],
	"dash_speed": ["Dash speed", "Speed at which the caster moves along a committed dash lane.", "m/s", 6.0, 0.05],
	"speed": ["Projectile speed", "Travel speed of a projectile or the motion speed used by a scripted ranged release.", "m/s", 10.0, 0.1],
	"projectile_gravity": ["Projectile gravity", "Downward acceleration during flight. Zero gives a straight path.", "m/s²", 0.0, 0.01, null, 0.0],
	"spread": ["Projectile spread", "Angular separation used when this move launches projectiles across a fan.", "°", 0.0, 0.1, 180.0],
	"second": ["Follow-up shot delay", "Time after the first shot before the same cast releases the second one.", "s", 0.0, 0.01],
	"attack_cost": ["Encounter pressure cost", "Multiplies the attack coordination budget spent on this move. Higher costs leave less room for other enemies to attack at the same time.", "×", 1.0, 0.01],
	"arm_delay": ["Trap arming delay", "Time after the snare lands before it can trigger.", "s", 0.75, 0.01],
	"lifetime": ["Trap lifetime", "How long an untriggered snare stays on the floor.", "s", 6.0, 0.05],
	"trigger_radius": ["Trap trigger radius", "Distance from the snare center at which a target steps onto it.", "m", 0.78, 0.01],
	"impact_radius": ["Surface bite radius", "Distance from the burrow exit within which the creature's surface attack deals damage.", "m", 1.17, 0.01],
	"minimum_distance": ["Minimum start distance", "Closest distance at which the caster chooses this move.", "m", 3.25, 0.01],
	"rise_seconds": ["Minimum surfacing tell", "Shortest authored time between the exit warning and the bite. Escape timing can extend it.", "s", 0.27, 0.01],
	"arm_distance": ["Fuse trigger range", "Distance from the target at which the pursuer stops and starts its fuse.", "m", 1.02, 0.01],
	"wake_seconds": ["Wake-up duration", "Time before the pursuer starts moving toward its target.", "s", 0.41, 0.01],
	"chase_seconds": ["Chase limit", "Maximum pursuit time before the unarmed fuse expires.", "s", 2.8, 0.01],
	"chase_speed": ["Chase speed", "Ground speed while closing on the target.", "m/s", 2.72, 0.01],
	"flare_radius": ["Flare radius", "Radius of the detonation and its floor warning.", "m", 1.42, 0.01],
	"channel_duration": ["Channel duration", "How long the committed beam persists and can hit targets in its lane.", "s", 1.58, 0.01],
	"tick_interval": ["Damage tick interval", "Seconds between consecutive damage checks while channeling.", "s", 0.27, 0.01],
	"duration": ["Active duration", "How long the guard or scripted effect remains active after casting.", "s", 3.0, 0.01],
	"first_delay": ["First-use delay", "Seconds after engagement before the enemy can first use this ability.", "s", 3.0, 0.01],
	"hatch_seconds": ["Hatch time", "Time before the cocoon hatches if the player does not destroy it.", "s", 4.0, 0.01],
	"health_fraction": ["Cocoon Life fraction", "Cocoon maximum Life divided by the creature's maximum Life. 0.34 is 34%.", "×", 0.34, 0.01],
	"revival_range": ["Revival search radius", "Distance the caster can search for an eligible fallen ally.", "m", 6.0, 0.01],
	"heavy": ["Use charged weapon strike", "Use the equipped weapon's charged attack animations, profile, and strike rules.", "", false],
	"meteor_count": ["Meteor count", "Number of separate ground marks and meteors in each barrage.", "", 10, 1.0, null, 1.0],
	"meteor_interval": ["Meteor interval", "Seconds between ground marks. The first mark appears as soon as the spell begins.", "s", 1.0, 0.01, null, 0.10],
	"impact_warning": ["Impact warning", "Seconds between each ground mark and its meteor impact. The warning can be as long as the meteor interval.", "s", 0.78, 0.01, null, 0.05],
	"guard_range": ["Shield guard range", "Farthest distance at which the shield user considers entering guard.", "m", 2.42, 0.01, null],
	"guard_half_angle": ["Shield guard half-angle", "Degrees to either side of the caster's facing that the raised shield protects.", "°", 56.0, 0.1, 90.0],
	"strike_seconds": ["Strike duration", "Time used to play the strike clip, including its authored impact marker.", "s", 0.88, 0.01, null, 0.10],
	"lateral_offset": ["Impact separation from center", "Sideways distance from the center to each of the paired impact circles.", "m", 1.4, 0.01, null],
	"minimum_forward": ["Minimum forward offset", "Closest distance ahead of the caster at which it places the paired impacts.", "m", 1.1, 0.01, null],
	"front_guard_angle": ["Frontal protection half-angle", "Degrees to either side of the caster's facing covered by its brace.", "°", 57.0, 0.1, 89.0],
	"front_protection": ["Frontal Physical reduction", "Fraction of incoming Physical damage absorbed during the brace. 0.58 absorbs 58%.", "×", 0.58, 0.01, 0.95],
	"first_footfall": ["First footfall distance", "Distance ahead of the caster to the first stamped circle.", "m", 1.08, 0.01, null],
	"step_spacing": ["Footfall spacing", "Distance ahead of each stamped circle to the next.", "m", 0.82, 0.01, null],
	"footfall_lateral": ["Footfall side offset", "Distance each stamped circle alternates to the left or right of the route.", "m", 0.58, 0.01, null],
	"footfall_radius": ["Footfall radius", "Radius of one stamped damage circle.", "m", 0.43, 0.01, null],
	"advance_per_step": ["Advance per step", "How far the caster moves forward on each footfall.", "m", 0.43, 0.01, null],
	"procession_time": ["Procession duration", "Time used to play the sequence of authored footfall markers.", "s", 0.96, 0.01, null, 0.10],
	"pool_seconds": ["Pool lifetime", "Total time the burning lane can deal damage after release.", "s", 2.85, 0.01, null],
	"tick_multiplier": ["Pool tick damage multiplier", "Each repeat tick deals this fraction of the damage applied when the pool first opens.", "×", 0.36, 0.01, null],
	"recoil_speed": ["Recoil speed", "Backward impulse speed at the start of the move's recovery.", "m/s", 4.0, 0.01, null],
	"minimum_start": ["Minimum start distance", "Closest distance at which the caster chooses the move.", "m", 3.0, 0.01, null],
	"shadow_offset": ["Safe pocket offset", "X is lateral offset, alternating sides per cast. Y is the forward offset from the warning center.", "m", Vector2(0.82, 0.30), 0.01, null, null],
	"shadow_radius": ["Safe pocket radius", "Distance from the safe pocket's center within which the area attack cannot hit.", "m", 0.73, 0.01, null],
	"mouth_forward": ["Launch forward offset", "Distance ahead of the caster used for the projectile's launch point.", "m", 0.57, 0.01, null],
	"mouth_height": ["Launch height fraction", "Projectile launch height divided by the caster's body height.", "×", 0.59, 0.01, null],
	"low_aim": ["First shot aim offset", "Vertical offset of the first shot relative to its target.", "m", -0.57, 0.01, null, null],
	"high_aim": ["Follow-up aim offset", "Vertical offset of the follow-up shot relative to its target.", "m", 0.22, 0.01, null, null],
	"cheek_spacing": ["Launch side offset", "Distance from the caster's center to its off-center shot origin.", "m", 0.26, 0.01, null],
	"tether_damage_multiplier": ["Tether damage multiplier", "Scales the tether's follow-up damage from the original hit.", "×", 0.92, 0.01, null],
	"tether_reach": ["Tether reach", "Farthest distance at which the tether stays connected.", "m", 3.15, 0.01, null],
	"tether_seconds": ["Tether duration", "Time the tether must stay connected before it deals follow-up damage.", "s", 1.03, 0.01, null, 0.08],
	"break_angle": ["Clamp break angle", "Angle to either side of the caster's facing used to place the clamp's inner seam.", "°", 40.0, 0.1, null, null],
	"crown_rotation": ["Crown rotation", "Angle by which the caster turns the crown attack, alternating sides on consecutive casts.", "°", 18.0, 0.1, null, null],
}
const METEOR_REACH := ["Meteor impact radius", "Radius of each meteor's own red warning circle and damage area, centered at its marked floor position.", "m", 1.25, 0.01, null, 0.10]


static func is_ground_barrage(ability: AbilityDefinition) -> bool:
	return ability.delivery_kind() == AbilityDelivery.Kind.GROUND_BARRAGE


static func field(key: String, barrage := false) -> Array:
	return METEOR_REACH if barrage and key == "reach" else FIELDS.get(key, [])


static func field_help(key: String, barrage := false) -> String:
	match key:
		"shape":
			return "Defines where the attack can hit and which dimensions can be tuned. The ability's behavior may own a fixed shape."
		"floor_warning":
			return "Shows the attack area during enemy windup and locks its position. Block Policy can override the standard rule for blocking a marked hit."
		"projectile_style":
			return "Visual model used by the shared hostile projectile."
	var details := field(key, barrage)
	return details[1] if not details.is_empty() else "Authored value read by this ability's script."


static func shape_fields(profile: Dictionary, barrage := false) -> Array:
	return ["start", "reach"] if barrage else SHAPE_FIELDS.get(str(profile.get("shape", "")), [])


static func keys(profile: Dictionary, barrage := false) -> Array[String]:
	var shown: Array[String] = ["shape"]
	var shape := str(profile.get("shape", ""))
	for key: String in shape_fields(profile, barrage):
		shown.append(key)
	if profile.has("floor_warning") or not barrage and not shape.is_empty():
		shown.append("floor_warning")
	for key: String in FIELDS:
		if profile.has(key) and key not in shown:
			shown.append(key)
	for key: String in profile:
		if key not in shown:
			shown.append(key)
	# These stationary lane scripts use reach and width, not stored projectile velocity.
	if shape == "lane":
		shown.erase("speed")
	return shown
