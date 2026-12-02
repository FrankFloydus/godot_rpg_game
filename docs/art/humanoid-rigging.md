# Build and verify a humanoid rig

Use this guide to build a Blender rig bone by bone, adapt it to a new body, or check a change to an existing rig. Start with the [asset owner's source](../../source_assets/) open in the visible Blender session. Record the current body dimensions, mesh and armature transforms, bind pose, deform names and parents, and any animation or attachments already published. Use the same source scene for edits and pose review. The [Boneworn base rig](../../source_assets/creatures/races/boneworn/base_race/boneworm_2.0.blend) is the worked example. Its **N → Rig Controls** panel is described in the [asset guide](world-and-assets.md#boneworn-base-skeleton-rig).

## Start from a shared rig

For a standard humanoid, start with the [humanoid template in the rig library](../../source_assets/rig_library/README.md). Append its collection into the target source file, align the mesh, and check joint positions, rest axes and the runtime contract before binding. Keep a compatible bind when possible. For different proportions, fit the rig to the target and test retargeting. The Boneworn mesh is the anatomy reference and its rigid weights are specific to its bone islands.

For other body plans, use the matching family template once the rig library has one. Derive the new rig from the actual anatomy and support contacts when adding a family.

## Fit the deform skeleton

1. Establish units, floor, forward and anatomical sides before placing joints. Apply mesh and armature transforms before binding when building a new rig. On an existing skinned rig, measure bind and animation transforms before applying anything. Use the project height default or the height specified for that character.
2. Locate joint centers over the actual mesh in front, side and three-quarter views. Place the root at ground level, pelvis between the hip sockets, hips at the femoral heads, knees between the condyles and ankles between the malleoli. Fit spine, neck, jaw, shoulder, elbow and wrist to their own articulation. Place the jaw hinge near the rear of the mandible.
3. Give elbow and knee a small bend in the intended plane at rest. A chain close to straight has a poorly defined pole direction. Confirm both feet rest on the same floor and that the knee bias still points in the anatomical forward direction in profile.
4. Fix rest roll before adding constraints, skinning, or authoring animation. In Blender the bone's local +Y runs from head to tail. For hinge flexion about positive local X, align local +Z with the intended bend direction projected perpendicular to +Y. A small positive X rotation should then move the bone tip in that direction. Draw local axes and test both sides. Mirror the anatomy and test the sign of each movement. Eyeballing matching roll values is insufficient because left and right bones can have different rest bases.
5. Test each principal axis at small angles before fitting limits. Use the joint and adjoining geometry to set extension and flexion stops. On a rebinding task, preserve published names and rest matrices wherever possible. Changing roll alters the rest transform used by animation and retargeting. [Blender bone roll](https://docs.blender.org/manual/en/latest/animation/armatures/bones/editing/bone_roll.html) · [Godot skeleton retargeting](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/retargeting_3d_skeletons.html)

**Boneworn example.** The base stands **1.90 m** tall, faces **−Y** in Blender and uses **+X** for anatomical left. The knee and elbow flex around local X. From its small bind bend, the authored stops allow up to **135°** at the knee and **145°** at the elbow. Positive local X opens the jaw from **0° to 24°**. Refit these values on other bodies.

## Separate deformation, mechanics and controls

| Layer | What it owns | How to build it |
| --- | --- | --- |
| `DEF-` | Stable anatomical hierarchy, skin weights, and gameplay attachment references | Build the bind skeleton first. Keep it readable in isolation. Keep structural joints needed by the exported hierarchy, including the ground root. |
| `CTRL-` | Visible pose controls, custom properties and Actions | Match the rest frames of local rotation controls to the joints they drive. Expose translation on targets that need it. Place custom shapes where the animator can select them without covering the anatomy. |
| `MCH-` | IK chains, effective pole targets, pivot stacks, additive offsets and space references | Keep solver bones nondeforming and in appropriate Bone Collections. Drive `DEF-` from evaluated controls and solver outputs. Use each constraint's owner and target spaces deliberately. |

Build one limb at a time. Make the FK controls rotate down a parented chain. Give the IK solver an independent two-segment chain with a separate end-orientation result. Blend both into the matching deform rotations in compatible local frames. Verify exact FK and IK results at switch endpoints before tuning intermediate values. The pelvis carries the leg roots through both modes. Keep the end target available in a space that lets the animator move the pelvis over a planted foot.

Group controls by use. For example, show limb IK targets when the limb uses IK and keep an independently usable toe control in a shared collection. Test actual selection and visibility in both modes. A hide driver installed on an earlier mode-specific control can still hide it after moving it to a shared collection. Boneworn uses cyan for the left side, orange for the right side, and purple for the shared prop. Its neutral pose uses FK arms and IK legs.

B-Bone segments can add local arcs to the editable source. Confirm the deform mesh responds to each control. If the game needs that curved result, bake it into supported deform joints or an explicitly supported deformation format. A GLB bone transform track carries the joint transform.

## Weight the geometry

- **Rigid mesh pieces.** Assign the complete anatomical island to one deform bone at weight `1.0`. Keep the mandible, patella and articulated toe regions associated with their actual geometry. Compare visible shells against the intended neighboring bones before using nearest-joint assignment. Repeat the check on both sides.
- **Continuous surfaces.** Use a short normalized transition across the true bend and keep the rigid sections away from the hinge. Inspect the skin under flexion, twist and the transition between poses. Blend only where the mesh is meant to flex. On Boneworn the fused middle and distal pieces of the ring and little fingers need a small two-bone transition.
- **Check isolation.** Rotate one joint, keep its parent fixed, and measure evaluated vertices. Confirm the expected patch moves, the other side stays fixed, and weight sums are valid. Inspect connecting faces and contact seams as well as vertices. Separately test shape when an exporter splits vertices at UV or normal boundaries.

## Calibrate the poles and match IK/FK

1. Measure the knee or elbow offset from the line joining chain root and end. Use that offset to place the pole in its bend plane. Fall back to the authored bend direction near a straight limb, expressed in the current root frame. Set and test the solver's pole angle for each limb and side. That angle depends on the bone rolls and placement.
2. Check the stock IK pose at the bind target before posing. Move the end target up, forward, sideways and near full reach. Rotate the whole actor and repeat. Keep the unpinned limb lengths fixed unless stretch is part of the rig design. For Boneworn, a visible knee pole drives an effective pole positioned farther forward and nearer hip height. Check the effective pole as well as the animator's widget.
3. Before switching, snapshot the evaluated deform matrices and end points in a common pose space. Set receiving FK matrices parent-first, reevaluating after each relevant parent move. For receiving IK, place the end target and solve the pole from the saved bend plane. Respect the current target space and the transformations that act between the visible control and the effective output. With a foot roll active, use `desired_output @ (current_control.inverted() @ current_output).inverted()` for the receiving foot control, with all matrices expressed in the same space. Match toe orientation separately when the foot modes use different toe contributions.
4. Reevaluate after the switch. Compare positions, orientations and segment lengths with the snapshot. Roll back both the switch and receiving channels when the pose cannot be reproduced. A stretched pin pose may exceed fixed-length FK. Release the pin or move into reach before trying again. Key the receiving controls and the switch at the handoff so the saved Action reproduces the pose.

**Boneworn example.** Match at a switch endpoint. The embedded `Boneworn Match IK-FK.py` rejects a match outside **0.5 mm** and **0.20°**, and restores the original pose on failure. Its optional limb assistance and pin settings can change the effective controls. Test with these features neutral first, then test the combinations an Action uses. **World** space holds a control against ground-root motion within the armature. Test object transforms separately. [Blender Studio snap controls](https://studio.blender.org/tools/addons/cloudrig/rig-ui)

## Build hands that pose and hold props

1. Fit independent metacarpals from the carpal region to each knuckle. Follow with proximal, middle and distal joints for the four long fingers. Use an opposing thumb base and two phalanges. Put each joint at the hinge in the mesh. Use the actual phalanx ends to distinguish a long palm from long fingers.
2. If a palm shape needs to change, preserve the joint surfaces around the shaft ends while adjusting the shaft. Move each complete phalanx chain and its geometry with the knuckle. Preserve relative phalanx lengths and the distal thumb's hinge while adjusting its length.
3. Calibrate curl per digit from the actual mesh. Keep independent local rotation available. Set additive poses on hidden offsets so curl, spread, palm cup and manual finger controls can be composed. Give the thumb time to clear the index finger and then oppose the other digits. Scrub the entire fist from open to closed and back. Inspect palm, knuckle and thumb-side views and compare triangle intersections around the tighter finger joints.
4. For contact fitting, place a closed prop or world-space grip proxy against the palm. Use its evaluated geometry and outward normals. A usable grasp has the thumb opposite the other contacting fingers and no digit surface penetrating the prop or its neighbors. Check a narrow handle and a shape that exercises a different contact pattern. Retest after moving the wrist or prop.

**Boneworn example.** The index, middle and ring knuckles moved **18 mm** toward the wrist. The little knuckle moved **12 mm** toward the wrist and **1 mm** outward. The distal thumbs are about **35 mm** long. The rebuilt **Quick Fist** uses a separate opposition path for each thumb. **Auto Grip** takes a closed mesh as **Grip Target**, fits one hand, writes the existing finger controls and clears that hand's additive sliders on success. Key those controls for animation. Refit after moving the prop relative to the hand. The fit is an authoring operation. [Boneworn hand controls](world-and-assets.md#boneworn-base-skeleton-rig)

## Fit patellae and foot contact

Treat the patella as its own rigid island on an exposed skeleton when the knee needs a visible change of orientation. Fit its pivot and travel against the femoral condyles. Boneworn parents `DEF-patella` to the femur and uses a shin reference to drive a partial rotation. A small translation follows the joint surface. Check both knees in profile at several angles, including deeper flexion, for a floating cap, penetration or collapse.

Measure the heel contact, ball hinge, projected toe tip, and inside and outside sole edges in the foot control's coordinate frame. The visible heel widget can sit behind the heel for selection. The pivots that move the mesh stay at their respective anatomical or floor contacts. Feed the final pivot-stack result to the leg's ankle IK target. At default values this result should coincide with the foot placement control.

| Control or motion | Check in the posed mesh |
| --- | --- |
| Negative **Heel Roll** | Rearfoot rocks back on the heel contact. |
| Positive **Heel Roll** or **Ball Roll** | Heel rises around the ball while articulated toes can remain planted. |
| **Heel Lift** | The foot rocks past the ball around the forward toe contact. |
| **Toe Flex** or IK **Toe Tap** | The toes rotate about their base while the ankle stays put. |
| **Bank**, **Heel Swivel**, **Toe Swivel** | The sole rocks or yaws around the selected edge or contact. |

On Boneworn, `DEF-toe.L/R` are rigid phalanx groups parented to their matching `DEF-foot`. The latter carry heel and metatarsals. **Toe Flex** uses the diamond `CTRL-foot_tip.L/R` in both FK and IK. Sweep **Heel Roll** from **−40° to 65°** and **Heel Lift** from **0° to 75°** with a reachable ankle. Check actual sole and toe positions for floor penetration or slide. Repeat on the other side and with combined roll, bank and toe flex. Switch both ways with roll active and check the toe pose after each snap. [Blender Studio foot roll](https://studio.blender.org/tools/addons/cloudrig/cloudrig-types#limb-biped-leg)

## Verify the handoff and game import

1. Restore the documented default pose and control values. Save and reopen the source. Check the skin's rest bounds, the default control visibility, and neutral alignment. Keep authoring widgets, props used for fit, alternate palettes and comparison copies out of the selected game export.
2. Publish the runtime body and any separate equipment through the [GLB workflow](world-and-assets.md#publish-creature-and-equipment-glbs). Keep Blender import disabled in Godot. Export supported deform joints and bake evaluated animation when publishing clips. Preserve the approved clip timing and sample rate. Include any required exported socket and verify its parent and orientation across several poses.
3. Read back the exact published file in a clean Godot import. Check one body where expected, material and texture resolution, floor, height, facing, names and parentage, skin binds and any animation tracks. Compare the same moments in Blender and Godot. Measure feet, jaw, toe and other independently weighted patches using isolated test rotations. For a live actor, verify socket and animation behavior in the inherited scene and inspect the same poses in Forward+.
4. Record the applied transforms, source and export locations, and checks actually run in the [model catalogue](model-catalogue.md). Separate observations on the authoring rig from outcomes of the engine test. Check the import log as well as the command exit code. [Engineering and verification](../project/engineering-and-verification.md)

**Boneworn FBX handoff.** The [offline package](../../source_assets/creatures/races/boneworn/base_race/handoff/) includes one neutral mesh-only FBX and one skinned FBX with **65 deform joints and binds**. Both share the same body, `AtlasUV` and relative diffuse path. The validated FBX export stages the mesh and rig together with **180° yaw about Blender Z**, uses Y up and −Z forward with meter unit metadata, and disables leaf bones and animation baking. Godot 4.7 read both at **1.90 m** facing **−Z**. Keep this offline handoff separate from the published runtime GLBs.
