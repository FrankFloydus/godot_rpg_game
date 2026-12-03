# godot_rpg_game agent guide

## Start here

godot_rpg_game is a first-person dark fantasy action RPG built with Godot 4.7 and GDScript. Players manage their characters in Cinderhold Refuge and test combat in the Training Ground. Both locations use the same player, grid inventory, and equipment systems.

The project root contains [project.godot](../../game/project.godot). [scenes/game/main.tscn](../../game/scenes/game/main.tscn) composes the game and [scenes/game/main.gd](../../game/scenes/game/main.gd) coordinates session transitions. Work in this tree and identify the affected owner before editing. Start from the [workspace AGENTS.md](../../AGENTS.md). Open the domain guide listed below for each affected owner.

## Enemy roster reset

The active roster starts at ID 57 with the Boneworn Magus, a ranged caster available in Training Ground. The complete pre-reset [Godot reference project](../../game_enemy_roster_reference/project.godot) is a sibling directory. Browse its [enemy scenes](../../game_enemy_roster_reference/scenes/enemies/) and [model catalogue](../../game_enemy_roster_reference/MODEL_CATALOGUE.md) for visual, animation, and combat references. The reference has a separate Godot user-data directory for playtesting. Register new active enemies under [scenes/enemies](../ai/enemy-authoring.md). See the [creature registration workflow](../combat/combat-and-player.md#register-and-verify-a-creature).

## ImageGen concept art

Use the [image reference workflow](../art/image-reference-workflow.md) to route creature and environment concepts to anatomy, geometry and native diffuse PNGs. For 3D equipment and items, use the [equipment style](../art/equipment-texture-style.md) and [orthographic Tripo workflow](../art/equipment-production.md#prepare-orthographic-tripo-inputs) first. Use native item or anatomy fit views for proportions and a matching material plate for the finish. The creature references below serve creature art.

**For godot_rpg_game image generation or edits, pass the relevant files from the relevant [source_assets](../../source_assets/) owner as actual ImageGen image inputs.** Resolve the file paths and pass them through `referenced_image_paths`. In the prompt, say which image governs the design, pose, or texture. For a revision, also attach the current image as the edit target and describe the area to change.

| ImageGen input | What to use it for |
| --- | --- |
| [Boneworn Magus front](../../source_assets/creatures/races/boneworn/variants/magus/references/front.png) | Front A-pose, proportions, black-background framing, aged bone, blue-gray cloth and worn trim. |
| [Boneworn Magus left](../../source_assets/creatures/races/boneworn/variants/magus/references/left.png) | Side silhouette, hood and robe depth, and a relaxed hand with readable fingers. |
| [Boneworn Magus back](../../source_assets/creatures/races/boneworn/variants/magus/references/back.png) | Rear silhouette, layered robe, seam placement, fabric wear and torn hems. |

Use the [upscaled Magus views](../../source_assets/creatures/races/boneworn/variants/magus/references/upscaled/) when you need a close detail reference. Choose inputs for the asset and the task at hand.

### Rendering and materials

- Aim for the look of an original **2011 Skyrim-era real-time game asset**. Use natural proportions, a readable mid-poly silhouette, and modest facets at joints, folds, and contours. Keep godot_rpg_game designs original.
- Put most surface detail in a coarse, photo-derived diffuse texture. Establish broad material colors first, add medium-sized variations where surfaces rub or collect grime, then apply subdued grain. Keep bone wear, chipped paint, stained cloth, and metal oxidation localized. Use shallow normal detail and restrained highlights. Exclude painterly strokes, glossy photoreal finishes, and fine simulated fibers.
- Use one neutral key light and simple ambient fill. Keep dark material midtones visible at gameplay distance and confine pale wear to selected edges and patches. For environments, use a wide, eye-level gameplay view with clear access routes and ordinary raster lighting. Exclude cinematic grading, depth of field, and volumetric effects from asset plates.

### Modeling reference views

- **Creatures and props.** Show one complete subject on solid opaque black (`#000000`), with padding around all extremities and enough light to read the silhouette. Leave out the floor, cast shadows, scenery, reflections, text, and interface. Generate weapons and carried equipment as separate prop images. Use fitted medieval clothing and compact armor for shared rigs where the design allows it. Preserve requested garments such as the magus's full robe.
- **Humanoid front.** Use a straight-on orthographic A-pose. Center the head and torso, level the shoulders and pelvis, and mirror the steep downward arm angles with a slight elbow bend. Align wrists with forearms. Show empty hands edge-on with palms angled inward and fingers relaxed and close together. Keep the stance narrow with both feet flat, parallel, and pointing forward.
- **Humanoid side.** Rotate the view 90 degrees around the same pose. Match the front's canvas size, camera scale, and vertical landmarks, especially the head, waist, hands, and floor contact. Open the visible hand slightly so the thumb and all four fingers read individually. Keep the finger separation in the side view. Compare the views before using them together. For exact geometric alignment, render both orthographic views from the same 3D model.
- **Quadrupeds.** Use a balanced bilateral standing pose with each foot under its corresponding shoulder or hip, joints gently bent, and all feet flat on one plane. Keep the head and jaw at rest and the tail along the spine. Use a slightly elevated near-orthographic three-quarter view that shows all four feet, the joints, and the whole tail.

Describe the subject, its proportions, and two or three identifying features before generating. Review the result for cropping, pose, anatomy, material contrast, and fidelity to the input references. For a correction, target the specific issue and re-check the result. Keep new user-approved full-resolution inputs under the relevant owner in `source_assets` and record their roles in the authoring guide.

## Project layout

| Folder | What belongs there |
| --- | --- |
| [scenes](../../game/scenes/) | Game entry, enemies, player, items, locations, and UI screens. Keep each owner's scene, dedicated scripts, authored resource values, runtime meshes, textures, sounds, and animations together. |
| [data](../workbench/resource-schemas.md) | Reusable Godot `Resource` types that define authored properties, validation, and defaults. |
| [shared](shared-assets.md) | Assets and components used by several owners, including combat, equipment, audio, materials, props, UI, and cross-owner catalogues. |
| [script](runtime-scripts.md) | Services, saves, registries, import hooks, and other runtime and project code without a single scene owner. |
| [addons](../../game/addons/) · [docs](../) · [tests](../../game/tests/) · [tools](../../game/tools/) | Native extensions and Workbench, project guides, runnable checks, and authoring tools. |

Move `.uid` and `.import` files with their published assets. Keep every runtime dependency inside the project and check literal and constructed paths, including references inside GLBs. Let a clean Godot import regenerate `.godot/` cache files. The sibling [source_assets](../../source_assets/) directory holds Blender scenes, source meshes, references and handoffs for authoring.

## Important: keep documentation current in every change

The [root maintenance rule](../../AGENTS.md#required-documentation-maintenance) covers every project change. Update the owning guides and any affected skill, then record the changes in the [documentation changelog](../CHANGELOG.md).

## Find the owner

| Task | Read before editing |
| --- | --- |
| Running, testing, repository conventions, release checks, or cross-system changes | [Engineering and verification](engineering-and-verification.md) |
| Player movement, weapon motion, melee, casting, enemy AI, animation, hit feedback | [Combat and player](../combat/combat-and-player.md) |
| Adding or editing a creature, its rig, or its abilities | [Creature authoring and runtime registration](../combat/combat-and-player.md#register-and-verify-a-creature) · [Enemy asset owners](../ai/enemy-authoring.md) |
| Inventory, merchant or stash screens, HUD, title, cards, Training Ground UI | [UI and inventory](../ui/ui-and-inventory.md) |
| Workbench, balancing, loot data, definitions, adjustable properties | [Workbench and data](../workbench/workbench-and-data.md) |
| Authored locations and routes, world props, lighting, models, textures, VFX or audio assets | [World and assets](../art/world-and-assets.md) |
| Character slots, saves, character progression, deck and lifetime records | [Campaign and saves](../campaign/campaign-and-saves.md) |

[Model catalogue](../art/model-catalogue.md) tracks authored models and provenance. Use current code, resources, and the task brief to establish today's behavior.

## Run and check

Use **Godot 4.7, Windows x86-64, standard single-precision** for the bundled native addons. Launch [scenes/game/main.tscn](../../game/scenes/game/main.tscn) from the project. Forward+ is the baseline for graphics and visual acceptance. See [README](../../game/README.md) for setup.

From the project root, using Godot on PATH or the equivalent console executable:

~~~powershell
godot --headless --path . --import
godot --headless --path . --quit-after 4
godot --headless --path . --script res://tests/inventory_revision.gd
godot --path . --rendering-method forward_plus --script res://tests/inventory_appearance_render.gd
~~~

Import when assets or dependencies require it. Select the test matching the change. Open the normal user-facing path for changes involving visuals, input, authoring, scene wiring, or persistence. Check the Godot log for script errors as well as the exit code.

Visible automated tests must leave the desktop pointer free. Use a `--script` fixture or pass `-- --test-no-mouse-capture` on an automated direct-scene launch. Drive test input with synthetic events without moving the system cursor.

## Working contracts

- Do Blender work in the actual source scene open in the user's visible Blender window. Confirm the active file before editing, use Blender MCP when connected, and make changes and pose checks in that same visible scene. Never use a working copy or a background Blender session for editing. Open the intended source in the visible window before starting work and protect any unsaved edits already open.
- Export Blender-authored creatures and equipment to GLB before publishing to Godot. Keep their editable Blender files in the sibling [source_assets directory](../../source_assets/) grouped by owner. Keep Godot's Blender importer enabled for [Cinderhold's direct architecture source](../world/location-scenes.md#cinderhold-architecture). [GLB publishing workflow](../art/world-and-assets.md#publish-creature-and-equipment-glbs)
- Size bipeds to approximately 1.8 m from the floor to the top of the character in their Blender rest pose, unless the user specifies a different height. Apply the character and rig transforms in Blender and verify the resulting height in the inherited Godot scene.
- Keep authored UI layouts in editable PackedScenes. Bind runtime data and signals in scripts. Use the shared theme for general chrome and retain semantic feedback for gameplay states.
- Store tunable gameplay values in the existing owner resources and Workbench routes. Follow common inventory and save transactions. Keep generated IDs, authored record IDs, scene interfaces, and saved-state compatibility stable.
- Resolve targeting and collision in their owning coordinate space. Compare behavior under actual parent transforms, entry points, and lifecycle transitions where they matter.
- Reuse the existing project services and schemas. Preserve unrelated work and verify compatibility before changing core scene or addon interfaces.
- Publish Godot sources, ready-to-import assets, import settings, and required native dependencies with their notices. Keep local saves, caches, temporary creative work, external references, and credentials out of version control.

## Code Review Rules

- Flag a new control or property whose value changes in the editor but fails to save, reload, or affect gameplay. A preview alone covers only one step.
- Flag a state mutation that can partially succeed, strand a cursor item, double-pay a reward, or lose older saved data.
- Flag a world-space direction assigned to local-facing state where a rotated parent can redirect animation or traces.
- Flag visual changes justified only by a headless or Compatibility run when the affected experience uses Forward+.
- Flag behavior or paths that changed without updating their owning docs.

## Handoff

Summarize the outcome, important decisions, and verified checks. Give concrete limits on validation. Check local links and the final change set before reporting completion.
