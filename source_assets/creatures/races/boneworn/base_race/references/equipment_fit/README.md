# Boneworn equipment fit references

These 1600 × 1600 orthographic PNGs capture the native [Boneworn base mesh and rig](../../boneworm_2.0.blend) for designing modular clothing, armor, and accessories. The source rig measures 1.90 m in its neutral authoring pose. The plates use the same neutral background and the Yellow Ivory material.

| Set | Orthographic frame width | Landmarks and intended use |
| --- | ---: | --- |
| [Full body](full_body/) | 2.200 m | Shoulder, wrist, hip, knee and floor alignment for robes and full outfits. |
| [Head](head/) | 0.410 m | Skull, jaw and neck for helmets, hats and hoods. |
| [Shoulders](shoulders/) | 0.765 m | Clavicles, shoulder joints and upper arms for pauldrons. |
| [Torso](torso/) | 0.750 m | Rib cage, spine and waist for cuirasses, mail and jackets. |
| [Left hand](hand/) | 0.353 m | Palm, back and thumb-side views in the same extended, fanned pose for gloves, cuffs and gauntlets. The thumb-side view is oblique to show the thumb joint, spacing and finger depths. |
| [Long gloves](long_gloves/) | 0.610 m | Fingertips to just above the elbow for long gloves, bracers and gauntlets. Uses the same hand pose and angles as the close-ups. |
| [Legs](legs/) | 1.315 m | Pelvis, thighs, knees and lower legs for trousers and greaves. |
| [Feet](feet/) | 0.450 m | Ankle, heel and toes for shoes and short boots. |
| [Tall boots](tall_boots/) | 0.820 m | Entire foot, calf, kneecap and the lower thigh for boots reaching the knee. |

## Use in Tripo

1. Select the set for the garment. Use the full-body views first when the piece spans several regions, such as a long robe.
2. Design the garment over the reference views. Keep its silhouette, openings, camera angles and placement consistent across views.
3. Generate one informative orthographic master first. After the owner approves it and asks for the remaining views, prepare three separate orthographic files of the garment alone for Tripo. Use front, side, and back with matching pose, pixel size, framing, and object scale. Use the dorsal, palm-down top as the glove’s front-facing design view.
4. Provide the local path of the downloaded mesh. The agent fits it to the real rig and continues through the [equipment production workflow](../../../../../../../docs/art/equipment-production.md).

Each set shares an orthographic framing scale across its views. The full body and body detail sets use front, anatomical left, and back. Detail sets use a closer framing than the full body. Keep corresponding landmarks aligned within a set when editing the images.

The [Boneworn iron helmet concept](../equipment_concepts/iron_helmet/README.md) shows a garment reference generated from the head plates for a Tripo mesh.
