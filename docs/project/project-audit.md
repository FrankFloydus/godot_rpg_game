# Workspace, documentation, and portability audit

## Verified workspace

The Git root is `godot_rpg_game/`. The structural commit `383edd7` wraps the old committed tree under `game/` with the previous `main` commit as its parent. The workspace snapshot and its LFS objects are available on [`main`](https://github.com/FrankFloydus/godot_rpg_game/tree/main). The fast-forward retained the earlier commits.

The active runtime and the reference project have distinct project and data directory names. The launcher icon is [the blue shield and steel sword](../../game/project_icon.png). The [portable setup](portable-setup.md) records where to transfer checkpoints. The [Blender setup](../../dependencies/blender/README.md) records pinned addon sources and the licensed components installed separately.

An isolated Windows Godot 4.7 working-tree copy imported and started with a fresh cache and without `source_assets`. The reference project also imported and started separately. Before the rename, Training Ground, Life Drain, and Magus ranged combat returned **191, 80, and 29 checks** with zero failures. After the rename, Workbench validation, Training Ground, native AI integration, and Life Drain returned **38, 191, 25, and 80 checks** with zero failures.

An independent local clone of the workspace snapshot passed Git LFS hydration and integrity checks, matched the launcher icon and Boneworn source bytes, and imported and started in Godot 4.7 without diagnostics. After publication, the GitHub branch matched the local commit, the plan and decision indices matched their local blobs, and the launcher icon downloaded from GitHub with the same SHA-256.

All 85 unique relocated Blender files were inspected with scripts disabled for dependency discovery. The two base-race FBXs still import at 1.90 m with the neighboring 4K diffuse. The skinned handoff contains 65 deform bones and binds. The old Magus A-pose FBX loaded its embedded JPEG in Blender. Godot's probe emits an initial decode diagnostic before successfully reading that legacy embedded image. The A-pose package belongs to offline texturing. Substance Painter was outside this read-back.

## Machine-local references

| Where | Dependency or stored reference | Impact on the laptop |
| --- | --- | --- |
| Runtime scenes, resources, imports, and native manifests | Project-relative files. The audit found the active GLBs' external URIs resolve inside `game`. The bundled native DLLs support the tested Windows target. | The published runtime is self-contained with the checked Godot version. |
| [Vermintide animation research](../research/vermintide-animation-research.md) | Workstation Steam installation, unpacker, separate Vermintide Viewer checkout, Ghidra/Java, and local `%TEMP%` extraction outputs. | Needed only to reproduce that investigation. Workbench and the game use authored project assets. |
| [Motion reference workflow](../combat/weapon-motion-reference.md) | External viewer and extracted motion passed to the optional Python tool. Drive paths in its examples are illustrative. | Use the paths on the machine performing reference research. Original combat tests run from the project. |
| [Skyrim combat AI](../research/skyrim-combat-ai-audit.md), [reference game systems](../research/reference-game-systems.md), [Creation Kit audit](../research/creation-kit-authoring-audit.md) | Installed games or Creation Kit versions, decompiler scratch files, and a separate native AI source checkout. The `hearth-reference-expansion` scratch bundle is already absent. | Keep the findings and cited limitations. Restore separately only the evidence needed to rerun an investigation. |
| [Native AI addon](../../game/addons/godot-ai-system/README.md) | Rebuild and lab directions refer to the full upstream distribution, including C++ sources, `godot-cpp`, Python, SCons and the native compiler. | Only needed for native changes or addon demos. Record a portable upstream source origin and matching revision if native rebuilding will be needed during travel. |
| [Boneworn base](../../source_assets/creatures/races/boneworn/base_race/) and [archived Sentinel](../../source_assets/archive/pre_reset/creatures/ossuary_archer/) | Three missing workstation images named `concrete_hotspot_02.png`, `example_atlas.png`, and `hotspot.png` on old helper planes outside Blender scene collections. | Production material images are packed. Recover or remove the helper data after deciding whether those planes are useful. |
| [FBX handoffs](../../source_assets/creatures/races/boneworn/base_race/handoff/) | Legacy absolute provenance alongside the working relative diffuse path. The historical Magus A-pose also embeds its JPEG. | Relocation read-back succeeded. If another DCC reports missing media, point to the neighboring or embedded map and re-export the handoff. |

The safe candidates for removal from operational guidance are the old workstation paths and scratch-output locations. Keep the research conclusions, tool inputs and checks needed to reproduce them. External tools should accept explicit file or directory inputs. Preserve licensed third-party content according to its distribution terms.

## High-value gaps

| Priority | Finding | Where to verify or address it |
| --- | --- | --- |
| Before travel | Clone the published workspace branch on the target laptop and run the smoke checks. Runtime smoke coverage exists, with no checked-in release export presets or CI smoke workflow found. | [Portable setup](portable-setup.md) and [verification guide](engineering-and-verification.md). |
| Before the next native Boneworn enemy | The current Magus rig works with Bone Damage. The resolver handles several legacy name patterns. Its parser does not strip the native `DEF-` prefix, so preflight the supported dots and damage multipliers before registering a `DEF-` actor. | [Bone Damage profile](../../game/data/combat/enemy_bone_damage_profile.gd) and [enemy authoring](../ai/enemy-authoring.md). |
| Designer workflow | Workbench's asset and curve fields still use Godot editor pickers and Inspector fallbacks. Ground Barrage still shows Meteor-specific labels. Some tooltip fallbacks restate labels, and tests assert selected examples. Movement and Combat Footwork still use the scene Inspector. | [Workbench guide](../workbench/workbench-and-data.md), [asset picker](../../game/addons/rpg_workbench/workbench_asset_property.gd), [curve control](../../game/addons/rpg_workbench/workbench_curve_property.gd), and [ability schema](../../game/addons/rpg_workbench/workbench_ability_schema.gd). |
| AI and persistence coverage | The proposed 1/3/8/20-attacker matrix still needs repeatable tests for concurrency and fairness. SaveStore needs focused fixtures for corrupted-checkpoint fallback, preventing overwrites of newer saves, generation pruning, and interrupted preferences publication. Existing integration fixtures cover validly checksummed bad inventory, slots, and legacy behavior. | [AI research](../research/skyrim-combat-ai-audit.md#verification-plan), [SaveStore](../../game/script/save/save_store.gd), and [campaign fixtures](test-fixtures.md). |
| Art QA | The base rig has manual checks and temporary numerical probes. Preserve a reusable rig check for roll, FK/IK snap, hand curl, and bind exports. The embedded Blender guide still contains one old sentence describing an ankle-to-toe rigid foot. The current toe joints and external guide are authoritative. | [Humanoid rigging](../art/humanoid-rigging.md) and [UV and texture authoring](../art/uv-and-texture-authoring.md). |

## Codex workflows

Keep workspace structure and requirements in [AGENTS.md](../../AGENTS.md). Keep authored values, source paths, intentional exceptions, and evidence in the owning project guide. The [godot_rpg_game plugin and repository skill discovery](../../codex/README.md) distribute six workflows from a single maintained copy. Record changes to these procedures in the [documentation changelog](../CHANGELOG.md).

| Workflow | Status | Scope |
| --- | --- | --- |
| godot_rpg_game texturing | Available | Use the approved texture style and asset images, preserve accepted color, and verify UVs, texture reprojection, and exported maps. |
| UV layouts and automatic unwrap evaluation | Available | Use anatomical seams, measured chart distortion and density, packing checks, and exact export read-back. |
| Creature rigging | Available | Reuse the humanoid template where suitable and verify the deform skeleton, controls, bends, grips, sockets, and export for the asset's anatomy. |
| Blender animation | Available | Verify contacts, timing, cloth, and sockets in Blender and compare evaluated poses with Godot after export. |
| Workbench and gameplay authoring | Available | Trace Effect Items, cards, ability delivery and presentation, and owner bindings through edit, save, reload, and runtime validation. |
| GPU particles and VFX | Available | Inspect shared visual references and verify particle layers, contact, occlusion and fades in gameplay. |
| Godot asset publishing | Candidate for a shared verifier | Compare axes, scale, texture bindings, skeletons and animation paths across the published asset and owning scene. |
| Reference research and visual approval | Candidate workflow | Record reference provenance and run repeatable in-game visual checks while leaving the mouse free. |
