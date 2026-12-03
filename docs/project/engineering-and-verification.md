# Engineering and verification

Use this guide when a task crosses owners or needs a repeatable test, a native visual check, or a clean-checkout validation. Start with the [root agent guide](../../AGENTS.md) and open the domain guide it lists for the affected owner.

## Runtime and toolchain

- [project.godot](../../game/project.godot) identifies Godot 4.7, Forward+, 2D HDR, canvas stretch, and the enabled Workbench plugin. It declares the project main scene and the Services autoload.
- The checked-in GDExtensions provide Windows x86-64 single-precision debug and release DLLs. Other library entries in a manifest do not prove that this checkout ships those binaries. Qualify an additional platform by confirming all required libraries and running it. [AI manifest](../../game/addons/godot-ai-system/godot-ai-system.gdextension) · [Inventory manifest](../../game/addons/godot-spatial-inventory/godot-spatial-inventory.gdextension) · [Dismemberment manifest](../../game/addons/godot-dismemberment/godot-dismemberment.gdextension)
- Use the Windows console executable when scripting Godot so diagnostics and exit status reach the shell. The commands below use the name `godot` for the installed 4.7 console executable. Use its actual file path when it is outside `PATH`. [Portable setup](portable-setup.md)
- Godot imports the published models and textures, including Cinderhold's [direct Blender architecture source](../world/location-scenes.md#cinderhold-architecture). Install Blender and configure **Editor Settings → Filesystem → Import → Blender → Blender Path** before a clean editor import. Most editable scenes, source meshes, references and artist handoffs live in the sibling [source_assets directory](../../source_assets/). The runtime files and their dependencies live under `res://`. Use `.gdignore` for any authoring notes or tools kept inside the project. [GLB publishing workflow](../art/world-and-assets.md#publish-creature-and-equipment-glbs)
- Keep `.uid` and `.import` sidecars alongside their published files where Godot creates them. Keep the generated .godot cache and extension hot-reload copies outside the staged source tree. [Ignore rules](../../.gitignore)

## Composition and ownership

| Surface | Entry point | Regression boundary |
| --- | --- | --- |
| Session, scene lifetime, modal input and engine time scale | [Game scene](../../game/scenes/game/main.tscn) and [controller](../../game/scenes/game/main.gd) | The title, hub and Training Ground must enter and leave through their production paths. |
| Global service lookup | [Services autoload](../../game/script/services/game_services.gd) | A service is registered by the composing scene and released with its scope. |
| Data tuning and editor integration | [Workbench](../../game/addons/rpg_workbench) and [definitions](../../game/data) | Separate draft editing, persistent save, and the live consumer. |
| Character and practice session state | [Systems](../../game/script) and [campaign guide](../campaign/campaign-and-saves.md) | Save/reopen restores actual behavior and ownership. |
| Runtime presentation | [UI guide](../ui/ui-and-inventory.md) and [authored scenes](../../game/scenes/ui) | Opening the scene in the editor and opening it in gameplay both show the expected layout. |
| First-person input and combat | [Player](../../game/scenes/player) and [combat guide](../combat/combat-and-player.md) | Timing, transforms, damage, and VFX stay aligned after ordinary gameplay transitions. |

Avoid a second mutable copy of save state, item ownership, active location state, or editable settings. Use the existing typed resource and signal APIs. Derived render state can be rebuilt from the owner and must refresh after the owning state changes. Keep private testing hooks out of the normal runtime unless the existing Training Ground or Workbench already owns that function.

Use a [task brief](../plans/README.md#write-a-task-brief) to identify the intended outcome, owning files, write scope, and acceptance evidence. For changes that span milestones, use an [execution plan](../plans/TEMPLATE.md) to record the baseline, compatibility constraints, and checks actually run. Read scenes as well as scripts since scene values can override exported defaults. Trace an affected value from its authoring entry to its actual runtime use. When delegating, give each agent disjoint files or clear read-only roles, and integrate their work through a single coordinated edit.

## Commands from the project root

~~~powershell
godot --version
godot --headless --path . --import
godot --headless --path . --quit-after 4
godot --headless --path . --script res://tests/integration.gd
godot --path . --rendering-method forward_plus --script res://tests/inventory_appearance_render.gd
~~~

Import a fresh published checkout and reimport when changed assets or addons need it. If the first Windows scan fails to register native classes, open the editor once or run `godot --headless --editor --path . --quit-after 180` before retrying. The bundled addon README's native build and lab commands use the full upstream source distribution. The short quit-after invocation checks project startup, not a full playthrough. Each test script is run separately. Some probes require a real window or GPU, and a headless run might skip the assertion of interest. Read the test for prerequisites and inspect the output summary. Treat Godot script, resource-load, and assertion errors as failures even if the executable returns zero.

Visible automated tests must leave the desktop pointer free. Godot launches through `--script` use the [gameplay pointer policy](../../game/script/services/game_pointer.gd) to preserve synthetic aiming while leaving the OS mouse visible and unlocked. For an automated direct-scene launch without `--script`, append `-- --test-no-mouse-capture`. Keep that argument on temporary visual probes and use local input events instead of moving the desktop pointer. An ordinary interactive launch retains the game's first-person mouse controls.

Run the smallest set of tests that covers the behavior and its interacting owners. For a first publication or a dependency change, also verify a clean import because an existing .godot cache can conceal missing sources or binary dependencies. Large seeded balance sweeps are useful when tuning outcomes or proving distribution changes. Report their sample size, seed, and covered conditions if citing the results.

## Choose checks by changed behavior

| Change | Start with | Expand if needed |
| --- | --- | --- |
| UI state, inventory, or focus | [Inventory interaction](../../game/tests/inventory_revision.gd) and [UI presentation](../../game/tests/ui_presentation.gd) | [Native appearance](../../game/tests/inventory_appearance_render.gd), [stash](../../game/tests/stash_inventory.gd), [cards](../../game/tests/deck_cards.gd) |
| Scene bindings, player input and Training Ground | [Training Ground](../../game/tests/training_ground.gd) and [combat input](../../game/tests/player_combat_input.gd) | [Weapon timelines, sword directions, and combo wraparound](../../game/tests/weapon_family_animation.gd) |
| Mouse-directed charged attacks | [Combat input](../../game/tests/player_combat_input.gd) in Forward+ and [campaign integration](../../game/tests/integration.gd) | Check that the first flick selects without moving aim. Verify all three Quarry Maul gestures, rejected down gestures, and ordinary mouse look after selection and at full charge with the wind-up still latched. Check one cast on RMB release along current aim, modal cancellation, the LMB light chain, and Classic controls. Reopen Settings in a fresh session with an isolated preferences file. |
| Solo one-handed sword cadence | [Weapon family animation](../../game/tests/weapon_family_animation.gd) and [combat input](../../game/tests/player_combat_input.gd) | Test an expired tap, buffered taps through the wrap, and a tap followed by a fresh hold. Release before the light cutoff, in the release buffer window, and after readiness. Check automatic release, one Mana spend, and guard cancellation of a buffered release. In Forward+, watch the follow-through and weapon, arm, and camera handoff. |
| Original Quarry Maul attacks | [Combat input](../../game/tests/player_combat_input.gd), [melee sweep](../../game/tests/melee_sweep.gd), and [hit shake](../../game/tests/weapon_hit_shake.gd). The combat-input fixture checks the uninterrupted clip-end link on swings with clear arcs and checks physical contacts in separate cases. | Verify the ready and charge joins and the same narrow cap leading throughout each trace window. Check that both right-to-left lateral swings keep the head level through the cut and brake. Replay the four linked lights and three charge silhouettes in Forward+. With **W + LMB**, check that the support sleeve end stays out of view through the high brace and release entry. Check a downward trace, a one-hit overhead on an enemy, a manual release into the close pillar, and a pitch-led stop. Test both strafe directions, the off-axis graze, and Down Left sleeve clearance. |
| Authored attack cameras and animated flail | [Flail and weapon camera](../../game/tests/flail_and_weapon_camera.gd) | Check grip, elbow, and head travel through repeated spins. Confirm the third slot shares the same held poses as the other two, then check the overhead release after two taps with a real target. Release at multiple phases. In Forward+, watch the joins, compare loose head travel and roll while walking, sprinting, and braking, and check camera motion against a fixed landmark. |
| Calibrated ready poses and paired daggers | [Weapon family animation](../../game/tests/weapon_family_animation.gd) and [dual wield](../../game/tests/dual_wield.gd) | Inspect the equipped grips, blade silhouettes, and skinned sleeves at level and at 45° down in Forward+. Run four paired taps through the wrap, both heavies, and a release before readiness. Verify both blade sweeps on a real target. |
| Bone Damage, Brutal Kill, hit stop and ragdoll | [Bone Damage](../../game/tests/enemy_bone_damage.gd), [Combat Impact](../../game/tests/combat_impact.gd), and [Magus Death Handoff](../../game/tests/magus_death_handoff.gd) | Check different weapons and hit regions, the confirmed lethal outcome, and pose-to-ragdoll handoff during stagger and stun. |
| Directional damage feedback | [Magus Life Drain](../../game/tests/magus_life_drain.gd) | Check Ward-only and Life-losing ticks, blocked ticks, and bearing after turning. |
| Simulators | [Scaling](../../game/tests/workbench_scaling_simulator.gd), [Combat](../../game/tests/workbench_combat_simulator.gd), and [Loot](../../game/tests/workbench_loot_simulator.gd) | Verify live formula parity, authored ability and inline actions, timed mitigation, and seeded loot output. |
| Damage, effects or actor lifetime | [Combat impact](../../game/tests/combat_impact.gd) and [effect applications](../../game/tests/ability_effect_applications.gd) | [Projectile reuse](../../game/tests/enemy_projectile_pool.gd) and effect-specific tests |
| Navigation, geometry, props, or water | [Training Ground](../../game/tests/training_ground.gd) and [breakable props](../../game/tests/breakable_props.gd) | Check the affected location in Forward+ at player eye height. |
| Enemy hit reactions and equipment sockets | [Training Ground](../../game/tests/training_ground.gd) checks above-waist reactions in locomotion, Stagger, and timed stun. It also checks the separate staff's native left-hand socket and its axes in Idle and full bolt extension. | In Forward+, check each incoming direction during a walk, follow the stagger-to-stun handoff, and compare the equipment tip and roll with the same Blender pose. |
| Boneworn Magus ranged combat | [Training Ground](../../game/tests/training_ground.gd) verifies target-relative strafing behind a pillar, release at `0.7322 s`, and aim at a moved player collision shape. [Magus ranged combat](../../game/tests/magus_ranged_combat.gd) checks seeded hold, strafe and retreat windows, two hits during continuous player approach, skull-level cover, the sampled arc, and pooled gravity state. [Life Drain](../../game/tests/magus_life_drain.gd) covers the single equipped ability and the full roster. | Enable **Show Ability Traces** and compare the two bolts in Forward+. Move behind cover during a cast and inspect the trajectory from muzzle through climb, descent, and contact. [Ballistic playtest](../combat/combat-and-player.md#author-and-check-ballistic-projectiles) |
| Dungeon layout, dressing, and traversal study | [Dungeon preview geometry](../../game/tests/dungeon_preview_geometry.gd) | Reroll [Dungeon Preview](../../game/scenes/locations/dungeon_preview/dungeon_preview.tscn). Check wall features in fully reserved rooms, separated features in large rooms, and clearance and light visibility from the **F6** player in Forward+. |
| Persistence, rewards or scene lifecycle | [Campaign integration](../../game/tests/integration.gd) and [Training Ground](../../game/tests/training_ground.gd) | [Supply interactions](../../game/tests/inventory_supplies.gd), [deck cards](../../game/tests/deck_cards.gd) |
| Graphics effects | [Tune Camera Feedback live](../art/world-and-assets.md#tune-the-camera-scene-effects) in Forward+. Compare the sky, a textured surface, and the HUD with each effect toggled. | Edit Pixel Size while paused, resize the game, and check that switching away from the player camera restores the original 3D scale. Save an edit and launch a fresh game to verify the authored values. |
| Focus-loss pause | In the Training Ground, switch focus with **Pause on focus loss** on and off. Check whether combat advances and confirm **Esc** still opens Pause in either mode. | Change the setting through **Settings → General**, restart using the same isolated preferences, and verify that the checkbox and behavior return together. |
| Workbench records and linked resources | Open **Workbench → Enemies** to verify the active roster and access to shared combat settings. Open **Abilities** to edit a reusable record. | Link a resource, save, reload, and confirm the parent selection survives the linked editor. See [Workbench verification](../workbench/workbench-and-data.md). |
| Typed ability deliveries and cues | [Projectile pooling](../../game/tests/enemy_projectile_pool.gd), [per-use effect applications](../../game/tests/ability_effect_applications.gd), and [Effect Item authoring](../../game/tests/effect_item_authoring.gd) for shared card and spell effects, Workbench references, and flat damage through a real projectile. | In Workbench edit and save an isolated delivery, audition a cue, and open the linked projectile or VFX scene. In Forward+ check the release, flight, per-hit or per-tick effects, and cleanup when the cast is interrupted. [Ability authoring](../workbench/workbench-and-data.md#author-abilities) |


The [pre-reset reference project](../../game_enemy_roster_reference/project.godot) preserves the old roster and its original verification fixtures. It uses a separate Godot user-data directory. Run archetype-specific checks from the reference project root.

When changing roster membership, compare the live Bestiary and Training Ground against the ordered active IDs in [EnemyCatalog](../../game/script/catalogs/enemy_catalog.gd). The [Training Ground fixture](../../game/tests/training_ground.gd) checks empty entry from the title and Cinderhold, empty reentry after returning to Cinderhold, manual Magus spawning, retired-ID rejection, and the other F1 tabs. In Forward+, close range and break line of sight to check how the manually spawned Magus steps back or repositions before firing. Use an isolated older character to verify that retired discovery IDs round-trip without appearing in the active Bestiary. [Save compatibility](../campaign/campaign-and-saves.md#bestiary-discoveries)


Use [Natural Expeditions](../../game/tests/natural_dungeon_preview.gd) for the native biome selector, deterministic and varied seeds, terrain clearance, and first-person traversal. Run `godot --headless --path . --fixed-fps 60 --script res://tests/natural_dungeon_preview.gd`. A Forward+ run with `-- --capture-dir=<existing-directory>` records the selector and sample first-person views. Check the actual hub portal separately when changing its session boundary.

### Native visual and input checks

1. Open the actual production screen, room, or weapon under the renderer that the user reported. Preserve the relevant game state, viewport size, and input sequence.
2. Verify what is visibly drawn and what receives input. Include a narrow viewport if layout and fit are affected. Exercise rebuild, close and reopen, and state switches if those could change layout or temporal effects.
3. Inspect the capture or record pixel samples when appearance is quantitative. Interpret HDR texture readback in the right color space. UI colors can be encoded for display while the viewport readback is linear.
4. Check the game log and summarize the verified platform, renderer, and scenario. A code review, a mockup, and a headless fixture cover different parts of the feature.

Run the [weapon motion reference audit](../combat/weapon-motion-reference.md) before the rendered check when authoring from a batch of external motion references. Use the reported target animation markers to locate that clip's phase samples in the recording.

For Vermintide 2 references, verify the installed action, controller and clip before sampling. The guide includes native Ghidra analysis for behavior that runs inside the engine. [Vermintide 2 animation research](../research/vermintide-animation-research.md)

For inventory, procedural layout, progression, and world materials, verify the local executable or data snapshot and keep observed behavior separate from inference. [Reference game systems research](../research/reference-game-systems.md)

### Save and editor checks

- Use scratch saves and isolated authoring fixtures for destructive or persistent trials. Never point a fixture at the user's live slot directory.
- Open Blender 4.2, including additional validation windows, with the user's normal profile and enabled add-ons. Use the existing session via Blender MCP when it has the intended file open. For a separate launch, inherit the normal environment and omit `--factory-startup` and overrides of `BLENDER_USER_CONFIG` or `BLENDER_USER_RESOURCES`. Put temporary outputs in a separate directory and avoid preference saves, factory resets, and changes to other open scenes during tests. Verify the profile and requested add-on in the actual session if anything looks different.
- Verify old data when changing a schema. Exercise load, action, save, reload, and blocked or failed transitions.
- For exported data, inspect the exact property edited, whether the Workbench marks the intended source dirty, the bytes written by **Save**, the reloaded record, and the in-game observation. Respect timing or restart requirements of the owning system.
- For runtime GLB asset edits, re-export the authored model, preserve its `.import` settings and dependent scene paths, and reimport the checked-in GLB. For Cinderhold architecture edits, save the project's `.blend` and let Godot refresh the scene using its import sidecar. Verify portability from a clean Godot cache with Blender configured.

## Documentation requirements

Apply [the root maintenance rule](../../AGENTS.md#required-documentation-maintenance) in the same task as each change. Check affected guides, skill workflows, examples, and verification. Record each changed document in the [documentation changelog](../CHANGELOG.md). Keep instructions concise in AGENTS.md and put detailed explanation in the topic guide. Put required commands and constraints up front, then add owner paths, symptoms, and verification that an agent can execute. Use headings that let readers load one topic without reading everything. Use relative links and refer to source code for exact constants.

Use the [project subagent registry](../../codex/agents/README.md) to give delegated work a clear owner, a bounded write scope, and an observable check. The integrator verifies the combined result.

A new owner, removed file, altered input, schema migration, revised asset pipeline, or changed test invocation should be traceable from the topical guide. State current behavior. Preserve historical experiments in their own plan or report and distinguish past evidence from current qualification. Check links when moving or deleting files.

Record choices that establish or change a durable contract in the [architecture decision register](../decisions/README.md). Link the relevant owner guide and a check that demonstrates the decision still holds.

These guides use compact repository and scoped instructions backed by linked references, following [OpenAI's AGENTS.md guidance](https://developers.openai.com/codex/guides/agents-md) and [Codex best practices](https://developers.openai.com/codex/learn/best-practices).

## Review before publishing

1. Review the complete staged change set for the authorized scope. Check for user-specific saves, logs, credentials, copied reference materials, generated import caches, and temporary native libraries.
2. Run the relevant tests against the final inputs. Review the changed docs alongside the code. When Git is available, use git diff --check for changed text and git diff --cached --check for the staged text in scope.
3. Preserve required addon notices and runtime binaries. Verify a clean checkout when publishing or altering import/build dependencies. Keep original user resources when reproducing persistence failures.
4. Push only to the requested remote and branch and verify the published ref. For code commits on `main`, verify the [release tag and project ZIP](releases.md). Record concrete limitations, exact test commands when useful, and any verification that could not run.
