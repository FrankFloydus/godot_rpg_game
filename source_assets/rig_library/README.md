# Shared Blender rig library

Start here when rigging a new creature. Pick a template by joint layout, contact pattern, and motion. The library stores reusable authoring rigs. The character's source owns its mesh, fitted rig, weights, Actions, and publishing settings.

| Family | Template | Use |
| --- | --- | --- |
| Humanoids | [Humanoid Base Rig](humanoids/humanoid_base_rig.blend) | Standard bipeds with humanoid joints, hands, jaw, and foot contacts. Derived from the [Boneworn reference](../creatures/races/boneworn/base_race/boneworm_2.0.blend). |
| Arachnids | [Spider Base Rig](arachnids/spider_base_rig.blend) | Eight independent IK legs, body controls and two 60 fps locomotion Actions. [Spider authoring and reuse](arachnids/README.md) |

Add family directories such as `quadrupeds/` or `winged/` when a reusable rig for that family is ready. Give each new template a source and owner, a rig revision, supported anatomy, a neutral pose, and a successful import and deformation check on a representative creature.

## Reuse the humanoid rig

1. In the new character's visible Blender file, align the mesh to its neutral pose, ground plane and forward axis. Use **File → Append** and select the **Humanoid Rig** Collection from the library. Save the fitted copy under the character's source folder.
2. Record the library revision used and compare the actual shoulders, hips, knees, elbows, wrists, fingers, jaw and foot contacts with the template. If the rest frames already fit, keep the bind and transfer or author weights. For different proportions, fit the joints, rolls, poles, controls and sockets. Verify retargeting on a representative Action before reusing animation.
3. Run a joint isolation check, a reach and IK/FK check, a hand pose and a foot contact check on the fitted mesh. Use the included rig tools where applicable. When publishing the character, export deform bones, required sockets and the bound mesh through the [GLB workflow](../../docs/art/world-and-assets.md#publish-creature-and-equipment-glbs).

Use library links and overrides for shots that need updates from the same finished character. Append for a new character whose bind and deform setup are owned by that file. [Project rigging guide](../../docs/art/humanoid-rigging.md) · [Blender Link and Append](https://docs.blender.org/manual/en/4.2/files/linked_libraries/link_append.html)

## Humanoid template 1.0.0

The asset opens in a neutral pose with FK arms and IK legs. The collection includes the armature, its custom shapes, and four embedded Text blocks for the guide and rig tools. To display the custom panel, open `Boneworn Rig UI.py` in Blender's Text Editor, review the project-owned script and use **Run Script**. The embedded guide describes the snap and Auto Grip tools.

In Blender 4.2, both reopening the template and appending only the collection in a clean scene preserved all 65 deform bones and their rest transforms. Both ankle IK targets, both toe flex controls, both Quick Fist drivers and all eight IK/FK snap operations were checked in the neutral rig. The Auto Grip panel registered successfully. Check grip contact and skin deformation after fitting and weighting the character mesh.
