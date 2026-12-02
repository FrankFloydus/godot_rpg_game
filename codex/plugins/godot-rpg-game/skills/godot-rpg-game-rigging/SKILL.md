---
name: godot-rpg-game-rigging
description: Build, adapt, repair, and verify native Blender rigs for godot_rpg_game creatures. Use for humanoid template reuse or nonhumanoid rigs, deform bones and weights, IK and FK controls, hand and prop grips, knee and foot articulation, or a rigged model handoff to Godot.
---

# godot_rpg_game rigging

## Find the source

- Resolve the working checkout with `git rev-parse --show-toplevel` from the task workspace. Confirm that it contains `game/project.godot` and `source_assets/`. Treat the paths in this skill as relative to that Git root. Read its `AGENTS.md` and the nearest owner instructions.
- Use `docs/art/humanoid-rigging.md` for joint placement, roll, weights, control architecture, and numerical checks. Use `source_assets/README.md` to locate the owning .blend, and `docs/art/world-and-assets.md` for publishing and handoff. For enemy scene or ragdoll work, use `docs/ai/enemy-authoring.md`.
- Confirm the actual source, active armature, mesh, rest position, scale and current pose in the user's visible Blender window. Use Blender MCP when connected. Protect unsaved edits before changing files. Make edits and check poses in that visible source. Use isolated scenes only for export read-back and verification.

## Choose the rig architecture

- **Humanoid.** For a standard humanoid, start with the **Humanoid Rig** Collection from `source_assets/rig_library/humanoids/humanoid_base_rig.blend`. Read `source_assets/rig_library/README.md`, append a local copy into the actual character source, and compare the mesh's proportions, centers, axes and runtime contract. Keep bind and names when they match and refit the affected landmarks when they differ. Record the template revision. Treat the base pose and 65 deform joints as the starting skeleton and the Boneworn mesh as a worked anatomy reference.
- **Nonhumanoid.** Read the rig library and use a family template when its joint layout and contacts fit. When building a new family, identify the ground or motion root, main body segments, appendage bases, articulation axes and support contacts. Give each load-bearing limb its own pole and reach envelope if it needs IK. Use parented FK for tails, wings, feelers and other chains that need independent local arcs. Check closure, folding or traction in motion. Fit shell hinges and foot contacts on a segmented body and make sure the physical body graph has a connected root. Use archive rigs as anatomy examples.
- Build the stable anatomical `DEF-` hierarchy and normalized skin first. Use `CTRL-` for animator-facing controls and `MCH-` for solver outputs, space frames and additive poses. Keep helpers nondeforming and organize them in Bone Collections. Preserve published deform names, hierarchy, bind matrices, socket frames and Action bindings during revisions unless the task changes that contract.

## Fit and test deformations

- Locate pivots on the mesh in multiple views. In Blender, local +Y follows head to tail. Align roll to a measured bend plane, then rotate one axis at a time on both sides to verify its sign. Give two-bone chains a small rest bend. Calibrate each IK pole in that plane and test near full extension and after the actor rotates.
- Put disconnected rigid skeletal islands on their anatomical joints at full weight. Apply a short normalized blend across bends in continuous skin or fused pieces. In a frozen parent pose, rotate one joint and compare the affected vertices and adjoining faces with the intended region. Check the opposite side for spill.
- For IK/FK matching, take evaluated deform matrices before the switch. Solve the receiving controls in the actual parent and space frames, accounting for effective poles, foot roll outputs and other active offsets. Reevaluate endpoints, orientations and limb lengths. Restore the original channels if the receiving mode cannot reproduce a pinned or overextended pose. Key receiving controls and the switch for an animated handoff.
- Fit metacarpals and phalanges to the silhouette. Verify local curl moves toward the palm on both hands. Check an open-to-closed fist through intermediate poses, with the thumb clearing the index before opposing the fingers. Use triangle-level clearance for grips and inspect palm, back and thumb-side views. Boneworn Auto Grip is a one-shot fit to a closed target. It writes the existing finger controls and clears additive hand sliders on that hand. Key the fitted controls and refit after repositioning the prop.
- Measure heel, ball, toe and sole-edge pivots in the foot frame. Keep the selection widget separate from the actual contact pivot. Verify rearfoot roll over planted toes, toe flex with a fixed ankle, and left and right bank and swivel. Sweep reach and floor contact through the usable range, then test snapping with active roll. Confirm shared toe controls appear in FK and IK. On the Boneworn, patellae and toe groups have their own rigid weighted joints. Refit patella tracking to the condyles and check flexion in profile.

## Publish and verify the requested deliverable

- For a pose or source-only task, leave the named result in the visible .blend and check it there. For a game export, publish a GLB under the owning `game/` package. Export the intended meshes, deform hierarchy, supported skin and sockets. Bake evaluated joints for Actions and keep timing consistent with their runtime consumer. Exclude control widgets, solver bones, fit props and palette copies. Blender B-Bone curves require a supported bake to reproduce their curved deformation in the engine.
- Keep any requested offline FBX plus its relative texture package together in the owner's handoff folder. Verify scale, facing, root and bind pose, bone names and counts, attachment paths and material resolution on the exact staged export. The Boneworn static handoff has zero bones and the skinned handoff contains the same body with 65 deform bones.
- For runtime changes, import with Blender disabled in an isolated or clean Godot 4.7 project. Check the import log, instantiate the normal model or actor entry point, and compare the same poses and socket transforms across Blender and Godot. Use Forward+ for visual acceptance and follow `docs/project/engineering-and-verification.md` to keep automated tests from capturing the desktop pointer. Record the verified source, export and checks in the owning documentation.
