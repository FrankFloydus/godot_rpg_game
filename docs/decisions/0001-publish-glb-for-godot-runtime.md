# ADR 0001 — Publish GLB for the Godot runtime

## Status

Accepted. This record documents the existing publishing policy.

## Context

Artists edit Blender scenes, rigs, and textures in [source_assets](../../source_assets/README.md). A fresh checkout must import and run the [Godot project](../../game/project.godot) with Blender unavailable and without access to the authoring tree. Inherited Godot scenes depend on stable imported node, clip, material, and attachment names.

## Decision

Publish binary glTF (`.glb`) models under their owning packages in `game/`. Include the runtime textures, materials, scene wrappers, and Godot-generated `.import` and `.uid` sidecars where applicable. Keep all runtime dependencies addressable under `res://` and set `import/blender/enabled=false` in `game/project.godot`.

Keep the editable Blender files and offline handoffs in `source_assets/`. Export the runtime body and separately mounted equipment as distinct assets. Include the required deform joints and sockets, preserve bind transforms and scale, and exclude authoring controls and preview meshes. Follow the [asset publishing guide](../art/world-and-assets.md#publish-creature-and-equipment-glbs) for the export and import steps.

## Consequences

Game imports are independent of Blender, authoring add-ons, and the artist's filesystem. A source change that affects the game requires a fresh GLB export. Re-export to the established resource path and review any changed bindings in the owning scenes. Version the published package and its import settings. Godot regenerates `.godot/` from those inputs.

## Verification

From the Git root, run `godot --headless --path game --import` with a clean cache and Blender unavailable. Check the exit status and log for missing dependencies or import errors. Instantiate the inherited scene through the owning runtime entry point. For the changed asset, verify scale, facing, material bindings, skinning, clip paths and timing, and socket alignment in Forward+. Record the export and checks in the [model catalogue](../art/model-catalogue.md). See the [verification guide](../project/engineering-and-verification.md) for engine and test setup.
