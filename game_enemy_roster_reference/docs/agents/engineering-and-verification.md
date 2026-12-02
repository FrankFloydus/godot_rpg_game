# Engineering and verification

Use this guide when a task crosses owners or needs a repeatable test, a native visual check, or a clean-checkout validation. Start with the [root agent guide](../../AGENTS.md) and the nearest scoped AGENTS.md.

## Runtime and toolchain

- [project.godot](../../project.godot) identifies Godot 4.7, Forward+, 2D HDR, canvas stretch, and the enabled Workbench plugin. It declares the project main scene and the Services autoload.
- The checked-in GDExtensions provide Windows x86-64 single-precision debug and release DLLs. Other library entries in a manifest do not prove that this checkout ships those binaries. Qualify an additional platform by confirming all required libraries and running it. [AI manifest](../../addons/godot-ai-system/godot-ai-system.gdextension) · [Inventory manifest](../../addons/godot-spatial-inventory/godot-spatial-inventory.gdextension) · [Dismemberment manifest](../../addons/godot-dismemberment/godot-dismemberment.gdextension)
- Use the Windows console executable when scripting Godot so diagnostics and exit status reach the shell. The commands below use the name godot as a shortcut for your installed 4.7 executable.
- `.gdignore` keeps authoring-only Blender directories outside runtime imports. Source directories can live inside an owner package or the shared tree. Follow the world and asset guide before changing a mesh, scene import, or material. [Shared source marker](../../shared/authoring/.gdignore) · [Enemy art and motion handoff](world-and-assets.md#enemy-art-and-motion-handoff)
- Keep .uid and .import sidecars alongside authored sources where Godot creates them. Keep the generated .godot cache and extension hot-reload copies outside the staged source tree. [Ignore rules](../../.gitignore)

## Composition and ownership

| Surface | Entry point | Regression boundary |
| --- | --- | --- |
| Session, scene lifetime, modal input and engine time scale | [Game scene](../../scenes/game/main.tscn) and [controller](../../scenes/game/main.gd) | The title, hub and Training Ground must enter and leave through their production paths. |
| Global service lookup | [Services autoload](../../script/services/game_services.gd) | A service is registered by the composing scene and released with its scope. |
| Data tuning and editor integration | [Workbench](../../addons/rpg_workbench) and [definitions](../../data) | Separate draft editing, persistent save, and the live consumer. |
| Character and practice session state | [Systems](../../script) and [campaign guide](campaign-and-saves.md) | Save/reopen restores actual behavior and ownership. |
| Runtime presentation | [UI guide](ui-and-inventory.md) and [authored scenes](../../scenes/ui) | Opening the scene in the editor and opening it in gameplay both show the expected layout. |
| First-person input and combat | [Player](../../scenes/player) and [combat guide](combat-and-player.md) | Timing, transforms, damage, and VFX stay aligned after ordinary gameplay transitions. |

Avoid a second mutable copy of save state, item ownership, active location state, or editable settings. Use the existing typed resource and signal APIs. Derived render state can be rebuilt from the owner and must refresh after the owning state changes. Keep private testing hooks out of the normal runtime unless the existing Training Ground or Workbench already owns that function.

For complex changes, find the user-visible outcome and list the involved owners, stable inputs or saved data, and observable acceptance criteria. Read scenes as well as scripts since scene values can override exported defaults. Trace an affected value from its authoring entry to its actual runtime use. When delegating, give each agent disjoint files or clear read-only roles, and integrate their work through a single coordinated edit.

## Commands from the project root

~~~powershell
godot --version
godot --headless --path . --import
godot --headless --path . --quit-after 4
godot --headless --path . --script res://tests/integration.gd
godot --path . --rendering-method forward_plus --script res://tests/inventory_appearance_render.gd
~~~

Import a fresh checkout and reimport when changed assets or addons need it. The short quit-after invocation checks project startup, not a full playthrough. Each test script is run separately. Some probes require a real window or GPU, and a headless run might skip the assertion of interest. Read the test for prerequisites and inspect the output summary. Treat Godot script, resource-load, and assertion errors as failures even if the executable returns zero.

Run the smallest set of tests that covers the behavior and its interacting owners. For a first publication or a dependency change, also verify a clean import because an existing .godot cache can conceal missing sources or binary dependencies. Large seeded balance sweeps are useful when tuning outcomes or proving distribution changes. Report their sample size, seed, and covered conditions if citing the results.

## Choose checks by changed behavior

| Change | Start with | Expand if needed |
| --- | --- | --- |
| UI state, inventory, or focus | [Inventory interaction](../../tests/inventory_revision.gd) and [UI presentation](../../tests/ui_presentation.gd) | [Native appearance](../../tests/inventory_appearance_render.gd), [stash](../../tests/stash_inventory.gd), [cards](../../tests/deck_cards.gd) |
| Scene bindings, player input and Training Ground | [Training Ground](../../tests/training_ground.gd) and [combat input](../../tests/player_combat_input.gd) | [Timeline editing](../../tests/combat_timeline_editing.gd), [weapon timelines, sword directions, and combo wraparound](../../tests/weapon_family_animation.gd), [facing at different headings](../../tests/enemy_attack_facing.gd) |
| Mouse-directed charged attacks | [Combat input](../../tests/player_combat_input.gd) in Forward+ and [campaign integration](../../tests/integration.gd) | Check that the first flick selects without moving aim. Verify all three Quarry Maul gestures, rejected down gestures, and ordinary mouse look after selection and at full charge with the wind-up still latched. Check one cast on RMB release along current aim, modal cancellation, the LMB light chain, and Classic controls. Reopen Settings in a fresh session with an isolated preferences file. |
| Solo one-handed sword cadence | [Weapon family animation](../../tests/weapon_family_animation.gd) and [combat input](../../tests/player_combat_input.gd) | Test an expired tap, buffered taps through the wrap, and a tap followed by a fresh hold. Release before the light cutoff, in the release buffer window, and after readiness. Check automatic release, one Mana spend, and guard cancellation of a buffered release. In Forward+, watch the follow-through and weapon, arm, and camera handoff. |
| Original Quarry Maul attacks | [Combat input](../../tests/player_combat_input.gd), [melee sweep](../../tests/melee_sweep.gd), and [hit shake](../../tests/weapon_hit_shake.gd). The combat-input fixture checks the uninterrupted clip-end link on swings with clear arcs and checks physical contacts in separate cases. | Verify the ready and charge joins and the same narrow cap leading throughout each trace window. Check that both right-to-left lateral swings keep the head level through the cut and brake. Replay the four linked lights and three charge silhouettes in Forward+. With **W + LMB**, check that the support sleeve end stays out of view through the high brace and release entry. Check a downward trace, a one-hit overhead on an enemy, a manual release into the close pillar, and a pitch-led stop. Test both strafe directions, the off-axis graze, and Down Left sleeve clearance. |
| Authored attack cameras and animated flail | [Flail and weapon camera](../../tests/flail_and_weapon_camera.gd) | Check grip, elbow, and head travel through repeated spins. Confirm the third slot shares the same held poses as the other two, then check the overhead release after two taps with a real target. Release at multiple phases. In Forward+, watch the joins, compare loose head travel and roll while walking, sprinting, and braking, and check camera motion against a fixed landmark. |
| Calibrated ready poses and paired daggers | [Weapon family animation](../../tests/weapon_family_animation.gd) and [dual wield](../../tests/dual_wield.gd) | Inspect the equipped grips, blade silhouettes, and skinned sleeves at level and at 45° down in Forward+. Run four paired taps through the wrap, both heavies, and a release before readiness. Verify both blade sweeps on a real target. |
| Damage, effects or actor lifetime | [Combat impact](../../tests/combat_impact.gd) and [creature abilities](../../tests/creature_abilities.gd) | [Projectile reuse](../../tests/enemy_projectile_pool.gd), [ragdoll](../../tests/enemy_ragdoll.gd), effect-specific tests |
| Ossuary skeleton combat and animation | [Sentinel](../../tests/ossuary_sentinel.gd) and [Magus](../../tests/ossuary_magus.gd) with `--headless --fixed-fps 60`. Append `-- --archetype=56` for the Tripo rig. The Magus fixture checks the bolt origins, channel poses, turn toward the player, fixed warning locations, cadence, and interruption. | Spawn all three through **Training Ground → F1 → Enemy** in Forward+. Compare the palm release and the staff-tip release. Watch both hands on the Tripo Magus's staff during Gravefall, then strafe to check the turn. The first rock should land on its warning and the next warning should mark the new position. [Move checks](combat-and-player.md#ossuary-skeletons) |
| Navigation, geometry, props, or water | [Training Ground](../../tests/training_ground.gd) and [breakable props](../../tests/breakable_props.gd) | Check the affected location in Forward+ at player eye height. |
| Dungeon layout, dressing, and traversal study | [Dungeon preview geometry](../../tests/dungeon_preview_geometry.gd) | Reroll [Dungeon Preview](../../scenes/locations/dungeon_preview/dungeon_preview.tscn). Check wall features in fully reserved rooms, separated features in large rooms, and clearance and light visibility from the **F6** player in Forward+. |
| Persistence, rewards or scene lifecycle | [Campaign integration](../../tests/integration.gd) and [Training Ground](../../tests/training_ground.gd) | [Supply interactions](../../tests/inventory_supplies.gd), [deck cards](../../tests/deck_cards.gd) |
| Graphics effects | [Tune Camera Feedback live](world-and-assets.md#tune-the-camera-scene-effects) in Forward+. Compare the sky, a textured surface, and the HUD with each effect toggled. | Edit Pixel Size while paused, resize the game, and check that switching away from the player camera restores the original 3D scale. Save an edit and launch a fresh game to verify the authored values. |
| Focus-loss pause | In the Training Ground, switch focus with **Pause on focus loss** on and off. Check whether combat advances and confirm **Esc** still opens Pause in either mode. | Change the setting through **Settings → General**, restart using the same isolated preferences, and verify that the checkbox and behavior return together. |
| Workbench records and linked resources | Open the Workbench from its editor toolbar and use **Enemies → Ossuary Magus → Abilities → Gravefall → Edit**. Use **Filter properties** and edit a field on an isolated copy. | Save, reload, and confirm the parent selection survives the linked window. Open the same source through **Abilities**, hover the field and value for their descriptions, and check its actual cast in a fresh game. See [Workbench verification](workbench-and-data.md). |
| Typed ability deliveries and cues | [Projectile pooling](../../tests/enemy_projectile_pool.gd), [per-use effect applications](../../tests/ability_effect_applications.gd), and [Magus](../../tests/ossuary_magus.gd). | In Workbench edit and save an isolated delivery, audition a cue, and open the linked projectile or VFX scene. In Forward+ check the release, flight, per-hit or per-tick effects, and cleanup when the cast is interrupted. [Ability authoring](workbench-and-data.md#author-abilities) |

Run `godot --headless --fixed-fps 60 --path . --script res://tests/new_creature_roster.gd` for the six Undervault creatures at IDs 29–34 and seven deeper vault creatures at IDs 36, 37, and 40–44. The fixture enters the Training Ground with an isolated character, spawns through the F1 cards, checks the Bestiary and skinned textured rigs, and observes each move through the live attack driver. For the deeper vault creatures, it checks contacts and escapes under a rotated encounter parent, observes projectiles, and resets an active windup. Bladder Eclipse and Cinder Crown remain the deeper vault moves with floor warnings. Append `-- --creature-id=36` to focus on Suture Spindle. In a Forward+ window, pass `--capture-dir=<existing-directory>` after the same separator to save windup and contact frames from the live arena. The [projectile pool fixture](../../tests/enemy_projectile_pool.gd) checks collision, mesh switching, and successive reuse.

When changing roster membership, compare the live Bestiary and Training Ground against the ordered active IDs in [EnemyCatalog](../../script/catalogs/enemy_catalog.gd). Check which cards appear on both sides of an ID gap and use an isolated older character to verify discovery filtering. [Save compatibility](campaign-and-saves.md#bestiary-discoveries)

The [ragdoll fixture](../../tests/enemy_ragdoll.gd) spaces every registered actor across a synthetic floor. Floor depth is derived from the last spawn row so corpses can settle as the roster grows. Use `--fixed-fps 60` for its simulated lifetime check and inspect its output for errors.

Use [Natural Expeditions](../../tests/natural_dungeon_preview.gd) for the native biome selector, deterministic and varied seeds, terrain clearance, and first-person traversal. Run `godot --headless --path . --fixed-fps 60 --script res://tests/natural_dungeon_preview.gd`. A Forward+ run with `-- --capture-dir=<existing-directory>` records the selector and sample first-person views. Check the actual hub portal separately when changing its session boundary.

### Native visual and input checks

1. Open the actual production screen, room, or weapon under the renderer that the user reported. Preserve the relevant game state, viewport size, and input sequence.
2. Verify what is visibly drawn and what receives input. Include a narrow viewport if layout and fit are affected. Exercise rebuild, close and reopen, and state switches if those could change layout or temporal effects.
3. Inspect the capture or record pixel samples when appearance is quantitative. Interpret HDR texture readback in the right color space. UI colors can be encoded for display while the viewport readback is linear.
4. Check the game log and summarize the verified platform, renderer, and scenario. A code review, a mockup, and a headless fixture cover different parts of the feature.

Run the [weapon motion reference audit](weapon-motion-reference.md) before the rendered check when authoring from a batch of external motion references. Use the reported target animation markers to locate that clip's phase samples in the recording.

For Vermintide 2 references, verify the installed action, controller and clip before sampling. The guide includes native Ghidra analysis for behavior that runs inside the engine. [Vermintide 2 animation research](vermintide-animation-research.md)

For inventory, procedural layout, progression, and world materials, verify the local executable or data snapshot and keep observed behavior separate from inference. [Reference game systems research](reference-game-systems.md)

### Save and editor checks

- Use scratch saves and isolated authoring fixtures for destructive or persistent trials. Never point a fixture at the user's live slot directory.
- Verify old data when changing a schema. Exercise load, action, save, reload, and blocked or failed transitions.
- For exported data, inspect the exact property edited, whether the Workbench marks the intended source dirty, the bytes written by **Save**, the reloaded record, and the in-game observation. Respect timing or restart requirements of the owning system.
- For runtime asset edits, keep the authored source and its imported representation in sync. Reimport in a clean cache before concluding a resource identifier or dependency path is portable.

## Documentation requirements

Apply [the root maintenance rule](../../AGENTS.md#important-keep-documentation-current-in-every-change) in the same task as each change. Keep instructions concise in AGENTS.md and put detailed explanation in the topic guide. Put required commands and constraints up front, then add owner paths, symptoms, and verification that an agent can execute. Use headings that let readers load one topic without reading everything. Use relative links and refer to source code for exact constants.

A new owner, removed file, altered input, schema migration, revised asset pipeline, or changed test invocation should be traceable from the topical guide. State current behavior. Preserve historical experiments in their own plan or report and distinguish past evidence from current qualification. Check links when moving or deleting files.

These guides use compact repository and scoped instructions backed by linked references, following [OpenAI's AGENTS.md guidance](https://developers.openai.com/codex/guides/agents-md) and [Codex best practices](https://developers.openai.com/codex/learn/best-practices).

## Review before publishing

1. Review the complete staged change set for the authorized scope. Check for user-specific saves, logs, credentials, copied reference materials, generated import caches, and temporary native libraries.
2. Run the relevant tests against the final inputs. Review the changed docs alongside the code. When Git is available, use git diff --check for changed text and git diff --cached --check for the staged text in scope.
3. Preserve required addon notices and runtime binaries. Verify a clean checkout when publishing or altering import/build dependencies. Keep original user resources when reproducing persistence failures.
4. Push only to the requested remote and branch and verify the published ref. Record concrete limitations, exact test commands when useful, and any verification that could not run.
