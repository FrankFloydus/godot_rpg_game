# Model catalogue

Checked entries were revised or deliberately retained after verification in their normal game scene. The art target is grounded, matte dark fantasy at the game's retro prototype fidelity. Earlier revisions remain available in project history.

## Archived enemy roster

The Boneworn Magus is registered for Training Ground combat with two Necrotic Bolts and Life Drain. The separate Enemy Roster Reference project holds the old prefabs, Blender rigs, Godot imports, portraits, and provenance. [Boneworn Magus actor](../../game/scenes/enemies/boneworn/magus/boneworn_magus_enemy.tscn) · [Archived project](../../game_enemy_roster_reference/project.godot) · [Archived model catalogue](../../game_enemy_roster_reference/MODEL_CATALOGUE.md#enemy-prefabs)

## Enemy sources in progress

- **Shared humanoid rig** is the [Humanoid Rig library template](../../source_assets/rig_library/humanoids/humanoid_base_rig.blend). Append its Collection to standard humanoid sources and fit it to the target body before binding. [Rig library](../../source_assets/rig_library/README.md)
- **Shared spider rig** is the [Spider Base Rig library template](../../source_assets/rig_library/arachnids/spider_base_rig.blend). The Collection fits eight legs and the library includes the slow walk and run Actions. [Spider rig authoring](../../source_assets/rig_library/arachnids/README.md)
- **Boneworn base skeleton** is the [weighted Boneworn source](../../source_assets/creatures/races/boneworn/base_race/boneworm_2.0.blend) and the original model used to build the shared humanoid rig. It rests at 1.90 m with applied scale. `Boneworn - Yellow Ivory` is the skinned body. Pale Ivory and Olive Ivory are material references in the same scene. Each palette uses one material slot and all three share `AtlasUV`. [Boneworn rig controls](world-and-assets.md#boneworn-base-skeleton-rig)

  - The [mesh-only FBX](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K.fbx) supplies the neutral body for Substance Painter. The [skinned FBX](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K_Rig.fbx) includes the same body and 65 `DEF-` bones in bind pose for Godot, including a joint for each patella and each set of toes. Both face Godot −Z at identity and reference the same [yellow ivory diffuse](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K_Diffuse.png) by relative path. The Blender source contains the native IK/FK controls and the **Rig Controls** panel for snapping, reference spaces, props, joint pins, foot roll, hand poses, automatic body assistance and B-Bone arcs. The skinned FBX carries the deform joint transforms. Blender evaluates the B-Bone segment curves in the editable source.
  - The [pale ivory](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K_Diffuse_Pale.png), yellow ivory and [olive ivory](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K_Diffuse_Olive.png) atlases are all 4096 × 4096. Load the chosen palette as Base Color. The three diffuse variants transfer the approved pre-unwrap colors from the original 4K atlases onto the rebuilt UVs. The transfer preserves authored grain, dental marks, contact shading and orbital and nasal texture. New closure faces blend into the retained surface at their rims.
  - The UVPackmaster 3 layout covers 73.2% of the tile. The facial island includes both orbital rims and floors. The other skull seams run behind the cranium and around the inner mandible. Bone seams favor recessed and medial surfaces. The head has about 2.5 times the median linear texel density of the body. The geometry has zero open or non-manifold edges. The UV audit found zero interior overlaps, flipped triangles or zero-area triangles. Check the UV grid head-on at the nasal bridge and both dental arcs, then check the textured skull, ribs and iliac crests before replacing these paired exports.
  - The working materials use Base Color with roughness 1 and specular and metallic at 0. The separate [4096 × 4096 normal map](../../source_assets/creatures/races/boneworn/base_race/handoff/Boneworn_Base_Atlas4K_Normal.png) is baked in OpenGL tangent space against the exported `AtlasUV` and works with all three diffuse palettes. It carries the crown and alveolar relief, cranial sutures and fine bone pores. Import it as OpenGL Normal in Substance Painter or use Non-Color for the image in Blender.

- **Boneworn Magus** publishes a [skinned GLB with animations](../../game/scenes/enemies/boneworn/magus/models/boneworn_magus.glb), an [inherited Godot scene](../../game/scenes/enemies/boneworn/magus/magus.tscn), and an [external matte material](../../game/scenes/enemies/boneworn/magus/materials/boneworn_magus.tres) with the [replacement diffuse](../../game/scenes/enemies/boneworn/magus/textures/boneworn_magus_basecolor.jpg) and [normal map](../../game/scenes/enemies/boneworn/magus/textures/normal.png). The [Auto-Rig Pro Blender source](../../source_assets/creatures/races/boneworn/variants/magus/boneworn_magus.blend) uses the replacement mesh and UVs from [magus alt.glb](<../../source_assets/creatures/races/boneworn/variants/magus/meshes/magus alt.glb>). The Blender rig has compact individual finger controls, including ten independently weighted fingertip controls, and four robe controls. Blender posing checks covered finger articulation, bilateral strides, and knee bends. In Godot 4.7 Forward+, verify one skinned body with a skeleton and a rest height of 1.800 m. The [Substance Painter ID map](<../../source_assets/creatures/races/boneworn/variants/magus/substance/magus alt_id.png>) uses the same UVs as the body.
- **Necro Staff** publishes a [handle-rooted GLB with a skull socket](../../game/scenes/enemies/boneworn/magus/models/boneworn_magus_staff.glb), an [inherited Godot scene](../../game/scenes/enemies/boneworn/magus/necro_staff.tscn), and an [external material](../../game/scenes/enemies/boneworn/magus/materials/necro_staff.tres) with a [runtime diffuse](../../game/scenes/enemies/boneworn/magus/textures/necro_staff_basecolor.jpg). Its [standalone Blender source](../../source_assets/creatures/races/boneworn/variants/magus/boneworn_magus_staff.blend) was built from [necro staff.glb](<../../source_assets/creatures/races/boneworn/variants/magus/meshes/necro staff.glb>). The local staff and exported `Socket_NecroStaff` follow `staff_carry`. The ordinary poses use the left-hand grip. The independent Godot staff's handle-rooted scene is instanced at identity under the socket. Its `bolt_origin` bone marks the center of the skull ornament for Necrotic Bolt. [Authoring workflow](world-and-assets.md#boneworn-magus-staff-rig)
- **Life Drain** has a separate windup and looping channel in the visible Magus Blender source. The channel extends the right arm with an open palm and subtle finger and wrist motion. Godot imports the new clips and the palm's `life_drain_origin` bone. [Animation source workflow](world-and-assets.md#boneworn-magus-staff-rig)
- The Magus uses the source's four authored hit Actions over its walking poses in Godot. Forward+ Training Ground checks exercised all four directions during movement. Runtime pose checks also covered the split upper-body deform roots, lower-body continuity, and the staff attachment during recoil. [Hit response](../combat/combat-and-player.md#damage-statuses-and-feedback)
- The Magus source includes **Stagger**, a full-body in-place stumble with alternating catch steps, and **Stunned_Loop**, a planted forward bend with a slow upper-spine turn. The [ragdoll profile](../../game/scenes/enemies/boneworn/magus/boneworn_magus_ragdoll.tres) defines 15 connected physical bodies for the same inherited model. [Animation source workflow](world-and-assets.md#boneworn-magus-staff-rig) · [Ragdoll setup](../workbench/workbench-and-data.md#preview-and-tune-an-enemy-ragdoll)
- The Magus uses the eight walk Actions published in its runtime GLB. The pure side and forward diagonal clips cross in front, and the back diagonals cross behind. The six strafe clips use revised robe panel weights and curves with an inset calf-opening liner in the body mesh. A Godot 4.7 Forward+ Training Ground spawn verified the six imported loops, all four animated panels, the external body material, and the staff socket. The Training Ground and combat impact fixtures passed after import, including cover strafing and thigh and shin cuts. The red eye cores and motion ribbons remain part of the inherited visual scene and switch off on death. [Magus presentation and animation checks](world-and-assets.md#boneworn-magus-staff-rig)
- The [Magus A-pose FBX](<../../source_assets/creatures/races/boneworn/variants/magus/substance/magus alt_A-pose.fbx>) supplies the skinned body and deform skeleton in bind pose for external authoring.

## Imported models

- [x] [Oathbound skeleton ally](../../game/scenes/items/cards/oathbound_three/allied_skeleton.tscn) · [Skinned sword mesh and motion](../../game/scenes/items/cards/oathbound_three/models/oathbound_skeleton.glb) · [Blender source](../../source_assets/allies/oathbound_three/oathbound_skeleton.blend)
- [x] [coffer body](../../game/scenes/locations/hub/props/stash/coffer_body.glb)
- [x] [coffer lid](../../game/scenes/locations/hub/props/stash/coffer_lid.glb)
- [x] [coffer keyhole](../../game/scenes/locations/hub/props/stash/coffer_keyhole.glb)
- [x] [hammered coins](../../game/scenes/items/pickups/coins/coins.glb)
- [x] [warded treasure key](../../game/scenes/items/consumables/treasure_key/treasure_key.glb)
- [x] [Scribe's Seal](../../game/scenes/items/consumables/unveiling_scroll/unveiling_scroll.glb) · [Blender source](../../source_assets/items/consumables/unveiling_scroll/unveiling_scroll.blend)
- [x] [13 crafting-material pickups](../../game/scenes/items/pickups/monster_parts/monster_parts.glb)
- [x] [fletched enemy arrow](../../game/shared/combat/effects/projectiles/models/fletched_arrow.glb)
- [x] [mara](../../game/scenes/locations/hub/merchants/mara/mara.glb) · Worn wool, bound seams and layered work clothes. [Blender source](../../source_assets/environments/cinderhold/merchants/mara/Mara.blend)
- [x] [masonry forge](../../game/scenes/locations/hub/merchants/mara/masonry_forge.glb) · Soot on the hearth stone, worked iron, fitted tongs and quench basin.
- [x] [provisioner stall](../../game/scenes/locations/hub/merchants/brother_orun/provisioner_stall.glb) · Fitted oak boards, sewn cloth, earthenware and apothecary tools.
- [x] [ash urn debris](../../game/shared/world/props/breakables/urn/ash_urn_debris.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [ash urn intact](../../game/shared/world/props/breakables/urn/ash_urn_intact.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [clay jar debris](../../game/shared/world/props/breakables/pottery/clay_jar_debris.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [clay jar intact](../../game/shared/world/props/breakables/pottery/clay_jar_intact.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [crate debris](../../game/shared/world/props/breakables/crate/crate_debris.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [crate intact](../../game/shared/world/props/breakables/crate/crate_intact.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [floor votives](../../game/shared/world/props/floor_votives/floor_votives.glb) · Revised edge wear, fractures, wax, or surface materials.
- [x] [amulet](../../game/shared/equipment/models/amulet.glb)
- [x] [boots](../../game/shared/equipment/models/boots.glb)
- [x] [chest](../../game/shared/equipment/models/chest.glb)
- [x] [gloves](../../game/shared/equipment/models/gloves.glb)
- [x] [helm](../../game/shared/equipment/models/helm.glb)
- [x] [ring](../../game/shared/equipment/models/ring.glb)
- [x] [axe 1h](../../game/scenes/items/weapon_families/axe_1h/axe_1h.glb)
- [x] [axe 2h](../../game/scenes/items/weapon_families/axe_2h/axe_2h.glb)
- [x] [focus](../../game/scenes/items/weapon_families/focus/focus.glb)
- [x] [mace 1h](../../game/scenes/items/weapon_families/mace_1h/mace_1h.glb)
- [x] [Two-handed mace view rig](../../game/scenes/items/weapon_families/mace_2h/mace_2h.glb) · The [Blender grip source](../../source_assets/equipment/weapon_families/mace_2h/quarry_maul_grip.blend) holds both fitted leather gloves, the bound sleeves, and a shaft fit guide.
- [x] [orb](../../game/scenes/items/weapon_families/orb/orb.glb)
- [x] [shield](../../game/scenes/items/weapon_families/shield/shield.glb)
- [x] [staff](../../game/scenes/items/weapon_families/staff/staff.glb)
- [x] [sword 1h](../../game/scenes/items/weapon_families/sword_1h/sword_1h.glb)
- [x] [sword 2h](../../game/scenes/items/weapon_families/sword_2h/sword_2h.glb)
- [x] [unarmed](../../game/scenes/items/weapon_families/unarmed/unarmed.glb)
- [x] [Left card grip](../../game/scenes/player/first_person/left_card_arm.glb) · [Blender source](../../source_assets/player/first_person/left_card_arm.blend)

## Base-specific held items

Each listed base uses its own mesh in first person and as ground loot. The portrait depicts the same base. Legendary rolls use the mesh and portrait of their canonical base.

| Family | Base models and portraits |
| --- | --- |
| One-handed swords | [Oath Blade](../../game/scenes/items/equipment/oath_blade/oath_blade.glb) · [Icon](../../game/scenes/items/equipment/oath_blade/oath_blade.png)<br>[Chapel Sabre](../../game/scenes/items/equipment/chapel_sabre/chapel_sabre.glb) · [Icon](../../game/scenes/items/equipment/chapel_sabre/chapel_sabre.png)<br>[Funeral Rapier](../../game/scenes/items/equipment/funeral_rapier/funeral_rapier.glb) · [Icon](../../game/scenes/items/equipment/funeral_rapier/funeral_rapier.png) |
| Daggers | [Crypt Knife](../../game/scenes/items/equipment/crypt_knife/crypt_knife.glb) · [Icon](../../game/scenes/items/equipment/crypt_knife/crypt_knife.png)<br>[Vigil Dirk](../../game/scenes/items/equipment/vigil_dirk/vigil_dirk.glb) · [Icon](../../game/scenes/items/equipment/vigil_dirk/vigil_dirk.png)<br>[Mournsteel Stiletto](../../game/scenes/items/equipment/mournsteel_stiletto/mournsteel_stiletto.glb) · [Icon](../../game/scenes/items/equipment/mournsteel_stiletto/mournsteel_stiletto.png) |
| One-handed axes | [Grave Hatchet](../../game/scenes/items/equipment/grave_hatchet/grave_hatchet.glb) · [Icon](../../game/scenes/items/equipment/grave_hatchet/grave_hatchet.png)<br>[Sable Bearded Axe](../../game/scenes/items/equipment/sable_bearded_axe/sable_bearded_axe.glb) · [Icon](../../game/scenes/items/equipment/sable_bearded_axe/sable_bearded_axe.png)<br>[Ossuary Falx](../../game/scenes/items/equipment/ossuary_falx/ossuary_falx.glb) · [Icon](../../game/scenes/items/equipment/ossuary_falx/ossuary_falx.png) |
| One-handed maces | [Pilgrim Cudgel](../../game/scenes/items/equipment/pilgrim_cudgel/pilgrim_cudgel.glb) · [Icon](../../game/scenes/items/equipment/pilgrim_cudgel/pilgrim_cudgel.png)<br>[Verger Mace](../../game/scenes/items/equipment/verger_mace/verger_mace.glb) · [Icon](../../game/scenes/items/equipment/verger_mace/verger_mace.png)<br>[Bell-Iron Morningstar](../../game/scenes/items/equipment/bell_iron_morningstar/bell_iron_morningstar.glb) · [Icon](../../game/scenes/items/equipment/bell_iron_morningstar/bell_iron_morningstar.png) |
| One-handed flails | [Penitent Flail](../../game/scenes/items/equipment/penitent_flail/penitent_flail.tscn) · [Icon](../../game/scenes/items/equipment/penitent_flail/penitent_flail.png). The editable ash haft, six iron links, and flanged head supply ground loot and the first-person rig. The dedicated [flail glove](../../game/scenes/items/weapon_families/flail_1h/flail_glove.glb) retains the one-handed mace sleeve and bind rig. Its [Blender source](../../source_assets/equipment/weapon_families/flail_1h/flail_glove.blend) adds individual fingers and an opposing thumb curled around the shaft. |
| Two-handed swords | [Vigil Greatsword](../../game/scenes/items/equipment/vigil_greatsword/vigil_greatsword.glb) · [Icon](../../game/scenes/items/equipment/vigil_greatsword/vigil_greatsword.png)<br>[Reliquary Flamesword](../../game/scenes/items/equipment/reliquary_flamesword/reliquary_flamesword.glb) · [Icon](../../game/scenes/items/equipment/reliquary_flamesword/reliquary_flamesword.png)<br>[Gloam Zweihander](../../game/scenes/items/equipment/gloam_zweihander/gloam_zweihander.glb) · [Icon](../../game/scenes/items/equipment/gloam_zweihander/gloam_zweihander.png) |
| Two-handed axes | [Tithe Cleaver](../../game/scenes/items/equipment/tithe_cleaver/tithe_cleaver.glb) · [Icon](../../game/scenes/items/equipment/tithe_cleaver/tithe_cleaver.png)<br>[Cinderwood Greataxe](../../game/scenes/items/equipment/cinderwood_greataxe/cinderwood_greataxe.glb) · [Icon](../../game/scenes/items/equipment/cinderwood_greataxe/cinderwood_greataxe.png)<br>[Grave Bardiche](../../game/scenes/items/equipment/grave_bardiche/grave_bardiche.glb) · [Icon](../../game/scenes/items/equipment/grave_bardiche/grave_bardiche.png) |
| Two-handed maces | [Quarry Maul](../../game/scenes/items/equipment/quarry_maul/quarry_maul.glb) · [Icon](../../game/scenes/items/equipment/quarry_maul/quarry_maul.png)<br>[Charnel Mallet](../../game/scenes/items/equipment/charnel_mallet/charnel_mallet.glb) · [Icon](../../game/scenes/items/equipment/charnel_mallet/charnel_mallet.png)<br>[Vault Breaker](../../game/scenes/items/equipment/vault_breaker/vault_breaker.glb) · [Icon](../../game/scenes/items/equipment/vault_breaker/vault_breaker.png) |
| Staves | [Yew Crook](../../game/scenes/items/equipment/yew_crook/yew_crook.glb) · [Icon](../../game/scenes/items/equipment/yew_crook/yew_crook.png)<br>[Choir Rod](../../game/scenes/items/equipment/choir_rod/choir_rod.glb) · [Icon](../../game/scenes/items/equipment/choir_rod/choir_rod.png)<br>[Pale Vesper Staff](../../game/scenes/items/equipment/pale_vesper_staff/pale_vesper_staff.glb) · [Icon](../../game/scenes/items/equipment/pale_vesper_staff/pale_vesper_staff.png) |
| Foci | [Knot Talisman](../../game/scenes/items/equipment/knot_talisman/knot_talisman.glb) · [Icon](../../game/scenes/items/equipment/knot_talisman/knot_talisman.png)<br>[Penitent Censer](../../game/scenes/items/equipment/penitent_censer/penitent_censer.glb) · [Icon](../../game/scenes/items/equipment/penitent_censer/penitent_censer.png)<br>[Choirmaster's Reliquary](../../game/scenes/items/equipment/coro_reliquary/coro_reliquary.glb) · [Icon](../../game/scenes/items/equipment/coro_reliquary/coro_reliquary.png) |
| Orbs | [Clouded Sphere](../../game/scenes/items/equipment/clouded_sphere/clouded_sphere.glb) · [Icon](../../game/scenes/items/equipment/clouded_sphere/clouded_sphere.png)<br>[Mortuary Globe](../../game/scenes/items/equipment/mortuary_globe/mortuary_globe.glb) · [Icon](../../game/scenes/items/equipment/mortuary_globe/mortuary_globe.png)<br>[Starless Eye](../../game/scenes/items/equipment/starless_eye/starless_eye.glb) · [Icon](../../game/scenes/items/equipment/starless_eye/starless_eye.png) |
| Shields | [Riveted Buckler](../../game/scenes/items/equipment/riveted_buckler/riveted_buckler.glb) · [Icon](../../game/scenes/items/equipment/riveted_buckler/riveted_buckler.png)<br>[Wrought Heater](../../game/scenes/items/equipment/wrought_heater/wrought_heater.glb) · [Icon](../../game/scenes/items/equipment/wrought_heater/wrought_heater.png)<br>[Sealed Tower Shield](../../game/scenes/items/equipment/sealed_tower_shield/sealed_tower_shield.glb) · [Icon](../../game/scenes/items/equipment/sealed_tower_shield/sealed_tower_shield.png) |

The [weapon gallery](../../source_assets/equipment/shared/weapon_bases.blend), [buckler](../../source_assets/equipment/riveted_buckler/riveted_buckler.blend), [heater](../../source_assets/equipment/wrought_heater/wrought_heater.blend), and [tower shield](../../source_assets/equipment/sealed_tower_shield/sealed_tower_shield.blend) have editable Blender sources. The family scenes still supply the arm rigs, editable animation clips, and family trace markers.

## World scenes and authored model kits

- [x] [hub](../../game/scenes/locations/hub/hub.tscn)
- [x] [breakable crate](../../game/shared/world/props/breakables/crate/breakable_crate.tscn)
- [x] [breakable pottery](../../game/shared/world/props/breakables/pottery/breakable_pottery.tscn)
- [x] [breakable urn](../../game/shared/world/props/breakables/urn/breakable_urn.tscn)
- [x] [coal bed](../../game/shared/world/effects/fire/coal_bed.tscn) · Existing particle effect retained.
- [x] [floor votive cluster](../../game/shared/world/props/floor_votives/floor_votive_cluster.tscn)
- [x] [hub blacksmith](../../game/scenes/locations/hub/merchants/mara/hub_blacksmith.tscn)
- [x] [hub provisioner](../../game/scenes/locations/hub/merchants/brother_orun/hub_provisioner.tscn) · [Blender source](<../../source_assets/environments/cinderhold/merchants/brother_orun/Brother Orun.blend>)
- [x] [Cinderhold Refuge architecture](../../game/scenes/locations/hub/architecture/refuge_architecture.blend) · Groined bays, round piers, chancel platform and one floor quad. Original leaded windows, ironwork, chancel arch, effigy and draped standards recovered and fitted into the new shell. Direct import and structural stone at 2.2 meters per tile. [Editing and verification](../world/location-scenes.md#cinderhold-architecture)
- [x] [Earlier ruined vault](../../game/scenes/locations/hub/architecture/ruined_vault/hub_ruined_vault.tscn) · Retained asset and [Blender source](<../../source_assets/environments/cinderhold/ruined_vault/Cinderhold vault.blend>).
- [x] [portal vortex](../../game/shared/world/portals/portal_vortex.tscn) · Existing particle effect retained.
- [x] [torch flame](../../game/shared/world/effects/fire/torch_flame.tscn) · Existing particle effect retained.
- [x] [coins](../../game/scenes/items/pickups/coins/coins.tscn)
- [x] [gear loot](../../game/scenes/items/pickups/gear/gear_loot.tscn)
- [x] [monster part](../../game/scenes/items/pickups/monster_parts/monster_part.tscn) · Thirteen distinct models.
- [x] [return portal](../../game/shared/world/portals/return_portal.tscn)
- [x] [weapon loot](../../game/scenes/items/pickups/gear/weapon_loot.tscn)
- [x] [training ground](../../game/scenes/locations/training_ground/training_ground.tscn)
- [x] [cobweb silk](../../game/shared/combat/effects/cobweb/cobweb_silk.tscn)
- [x] [enemy projectile](../../game/shared/combat/effects/enemy_projectile.tscn)
- [x] [cobweb projectile](../../game/shared/combat/effects/cobweb/cobweb_projectile.tscn)
- [x] [staff arc](../../game/scenes/items/weapon_families/staff/effects/staff_arc.tscn)
- [x] [bleed application particles](../../game/shared/combat/effects/bleed_application_particles.tscn)
- [x] [stone strike chips and dust](../../game/shared/combat/effects/stone_impact.tscn)

## Training graphics

- [x] [Scenario-specific graphics](../../game/scenes/locations/training_ground/debug/training_ability_trace.gd)

## Additional architecture and Cinderhold fittings

- [x] [Crypt forged brazier](../../game/shared/world/props/lighting/brazier/crypt_forged_brazier.glb)
- [x] [Crypt forged sconce](../../game/shared/world/props/lighting/sconce/crypt_forged_sconce.glb)
- [x] [Dungeon Preview crypt fittings](../../game/scenes/locations/dungeon_preview/dungeon_preview_props.gd) · Original parametric coffins, grave markers, ossuary niches, wall shackles, broken masonry, altars, and bone piles. The socket catalogue also instantiates the existing vessel, brazier, and votive models.
- [x] [Dungeon holding bay](../../game/scenes/locations/dungeon_preview/dungeon_preview_gaol.gd) · Original fitted stonework and gate leaves with bolted, partly open, and breached variants.
- [x] [Dungeon vault bays](../../game/scenes/locations/dungeon_preview/dungeon_preview_vault_props.gd) · Original masonry surrounds and steps with built-in burial, reliquary, and ossuary arrangements using godot_rpg_game fittings and textures.
- [x] [Dungeon masonry thresholds](../../game/scenes/locations/dungeon_preview/dungeon_preview_thresholds.gd) · Seeded stone jambs, lintels, and segmented arches textured with the project's chiseled limestone.
- [x] [Dungeon wall fittings](../../game/scenes/locations/dungeon_preview/dungeon_preview_wall_fittings.gd) · Original procedural sealed tombs, vault ribs, restraint panels, damaged masonry, and votive and ossuary shelves in existing stone and iron textures.
- [x] [Dungeon floor features](../../game/scenes/locations/dungeon_preview/dungeon_preview_props.gd) · Original low bier, votive dais, and ruined foundation with reusable stone, coffin, and wax geometry for larger chambers.
- [x] [Arrival gate ironwork](../../game/scenes/locations/hub/architecture/fittings/arrival_gate_ironwork.glb)
- [x] [Cloister window](../../game/scenes/locations/hub/architecture/fittings/cloister_window.glb)
- [x] [Return gateway](../../game/scenes/locations/hub/architecture/fittings/return_gateway.glb)
- [x] [Sealed cloister recess](../../game/scenes/locations/hub/architecture/fittings/sealed_cloister_recess.glb)
- [x] [Training gateway](../../game/scenes/locations/hub/architecture/fittings/training_gateway.glb)
- [x] [Training ruin pillar](../../game/scenes/locations/training_ground/architecture/ruin_pillar/training_ruin_pillar.glb)
- [x] [Training ruin wall](../../game/scenes/locations/training_ground/architecture/ruin_wall/training_ruin_wall.glb)

## Additional shared visual owners

- [x] [Enemy ground telegraphs](../../game/shared/combat/effects/enemy_telegraph.tscn) · Retained gameplay warning.
- [x] [World impact particles](../../game/shared/combat/effects/stone_impact.tscn) · New GPU chips and dust.
- [x] [Card combat pulse](../../game/scenes/items/cards/effects/card_cast.gd) · Per-card radial effect.
- [x] [Engore blood and limb partition](../../game/shared/combat/effects/combat_impact.gd) · Original blood effects and native detached bodies.
- [x] [CrimsonCarnage camera feedback](../../game/scenes/player/effects/camera/camera_feedback.tscn).

## Authoring and verification

The catalogue links to published assets in their owning packages and to editable models in the sibling [source_assets directory](../../source_assets/). Godot loads project-local models and textures. Player weapon clips carry markers for the active hit window and the input buffer. [GLB publishing workflow](world-and-assets.md#publish-creature-and-equipment-glbs)

## Earlier runtime surface review

The audit found ten surfaces that sampled a single texel. The glove rebuild replaced two of them. A separate scan found five partially affected surfaces. Blender pieces with different UV layer names had exported their authored mapping into the secondary layer, while the albedo used the primary layer. The repairs restored that mapping wherever it was missing and normalized the wearable source layers. See the archived [runtime surface review](../../game_enemy_roster_reference/MODEL_CATALOGUE.md#earlier-runtime-surface-review) for the original enemy material rows and verification.

| Model | Repaired material and imported surface index | Original texture |
| --- | --- | --- |
| [Boots](../../game/shared/equipment/models/boots.glb) | Partial cracked hide, surface 0. Hammered iron, surface 1. Tarnished bronze, surface 3 | `prop_materials.png` |
| [Chest](../../game/shared/equipment/models/chest.glb) | Partial cracked hide, surface 0. Hammered iron, surface 1. Tarnished bronze, surface 2 | `prop_materials.png` |
| [Helm](../../game/shared/equipment/models/helm.glb) | Partial hammered iron, surface 0. Tarnished bronze, surface 2 | `prop_materials.png` |
| [Gloves](../../game/shared/equipment/models/gloves.glb) | Rebuilt with six mapped materials, including iron and brass | [Original Blender glove model](../../source_assets/equipment/shared/gloves.blend) |

Matched Vulkan captures verified the restored finishes on the six affected models. In the native texture sample, the eight restored flat surfaces each produced 73–111 unique texels from their original raster and the six rebuilt glove surfaces produced 68–113.

## Material reference study

The reference pass decoded 120 albedo DDS files from the local Skyrim Special Edition texture archives. It sampled 20 textures each from stonework, timber, cloth and leather, weapons and armour, creatures, and props. Chips and mineral weathering in masonry and the placement of seams and wear in cloth and leather informed the original godot_rpg_game materials. The new hub textures use the game's own stone and fabric sources. Skyrim image files were used for review.

## Surface authoring sources

The [Generation prompts and input textures](provenance/material-rework.md) record the local Skyrim Special Edition samples used as ImageGen references. The exported textures are original. The [Gravepath Belt Blender source](../../source_assets/equipment/shared/gravepath_belt.blend) uses a consistent painted UV layer across its leather, hammered iron, and flax stitching. Its export retains the authored bevels and adds a woven flax albedo. Review the [archived creature surface pass](../../game_enemy_roster_reference/MODEL_CATALOGUE.md#creature-surface-review--2026-11-25) for the former roster and verification results.
