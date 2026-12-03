# Boneworn painted iron workflow

## Style checkpoint

The [Spartan helmet concept](../spartan_concept/README.md) is the selected design. This earlier experiment remains useful for comparing the first accepted semi-painted iron direction and flat study.

The [front concept](front_base.png) and [flat diffuse study](flat_base.png) use semi-painted realistic metal with the appearance of an early-2010s game. The owner accepted this material direction and all five reviewers passed the period finish. Fastener depth remained open. The images are separate ImageGen studies. The flat image shows hypothetical islands for review and has no corresponding production UV layout.

| Preserved ImageGen PNG, 1254 × 1254 | SHA-256 |
| --- | --- |
| [`front_base.png`](front_base.png) | `19f4d81ba7a2b7c45b80caee68c46fae650e160087db924b7dcb831b3fa98d5b` |
| [`flat_base.png`](flat_base.png) | `28963deed90f1e73d1e086defa4b3b28086b5e5805ea2a913272cb6c7264079b` |

The built-in ImageGen tool generated each image from one input, `texture_style_references/skyrim/png/materials/iron/equipment_ancient_nord_armor.png` in the [equipment reference collection](../../../../../../../../../docs/art/references/skyrim-equipment-index.md). Input order was that single file. Transparent background was off. The exact prompts are below. Restore the archived bytes to recover the exact images. Rerunning the recipe can yield a different image.

## Repeat the workflow

1. Choose the surface type and known delivery parts. Select one strong full-size diffuse for the base look and a native-resolution detail sample for a targeted revision. Use the complete [equipment reference boards](../../../../../../../../../docs/art/references/skyrim-equipment-index.md#imagegen-reference-boards) for breadth when comparing the visual language across equipment. Use the relevant undecorated regions for material copying by style. Preserve an original silhouette, ornament and texture artwork.
2. Keep the generation brief. State the single intended change, the role of each image, the output view and the fixed aspects. When the task is to develop a texture, pair the helmet concept with a square flat diffuse study. Compare both at full resolution, at matched zoom, and at gameplay size before generating more views.
3. Judge plate shading by where it is painted. Keep the overall diffuse quiet. Place small, varied scratches and pitting around actual wear, with real-looking changes of scale. Require dark contact immediately at rivet seats and under overhangs, fading into the iron. A tiny uneven gray face and shallow normal-map relief can describe the fastener on a continuous plate. Avoid detached highlights, outline rings, broad halos, star-shaped marks and shadow beyond the edge of atlas islands. When a real UV texture exists, use a localized mask for the detail pass so the approved surrounding color can stay byte-identical.
4. Inspect the exact candidate against the selected native fit and material references. Include the flat study when requested. Check geometry fidelity, diffuse continuity and period finish separately. For a texture-only edit, compare outside the affected regions to catch drift. Keep prior checkpoints and record why a new candidate was selected. Follow the [current equipment style workflow](../../../../../../../../../docs/art/equipment-texture-style.md).
5. For each accepted checkpoint, keep the original PNGs, ordered reference paths and SHA-256 hashes, exact prompt and known settings, plus the reviewer and owner decision. For an original production mesh, keep the latest UV layout and material maps with the source asset and verify the shallow details in neutral shading.

## Source input checksums

Paths below are relative to the [equipment collection](../../../../../../../../../docs/art/references/skyrim-equipment-index.md). The four board files are recreated by its reference builder with Pillow 11.0.0 and Segoe UI. The plate detail uses `maledraugrarmor.png` at pixel bounds `(350, 110, 885, 350)`. The fastener detail uses `maledraugrgauntlets.png` at `(486, 295, 635, 430)`. Both crops use native pixels over RGB 48, 48, 48.

| Input | SHA-256 |
| --- | --- |
| `texture_style_references/skyrim/png/materials/iron/equipment_ancient_nord_armor.png` | `5f56ab0aa823ebb2f8830ce4ac0c997714c6fc49194f3e1e0702f3a53ad42751` |
| `texture_style_references/skyrim/png/materials/iron/equipment_ancient_nord_gauntlets.png` | `166fd458ca69c6877e069a36e3880d0ce19d604ad0110f3a39497aa740c4d245` |
| `texture_style_references/skyrim/png/studies/equipment/board_01.png` | `9b10883642cbe627e0a4939c482b91dc992682b6a669e221f12e5629054241d2` |
| `texture_style_references/skyrim/png/studies/equipment/board_02.png` | `b193cb81b233cba7583f4cba7aba741af4da19628f27adcb6dbe6c892f2171a5` |
| `texture_style_references/skyrim/png/studies/equipment/iron_plate_detail.png` | `5710b60224391b5873c0b78051e4306fb6aa8a04ea3f6a1f5de2bd584f312839` |
| `texture_style_references/skyrim/png/studies/equipment/iron_rivet_detail.png` | `45a6e80fda37d3cb47d8e92233b6800e0633624f0ead1abb2aa605784a8dbf82` |

## Decisions recorded during review

| Attempt | Decision |
| --- | --- |
| [Three-atlas front](../vanilla_diffuse_study/front.png) | Six reviews averaged 7.2/10 for period style. The design read as original. Cloudy fine wear covered too much of the metal. |
| Two boards with all 56 maps and the full Draugr diffuse | The group improved material context. Concept-to-atlas transfer carried a uniform looping grain and geometric facet lighting into the texture. |
| Sole full-size Draugr diffuse with direct prompt | Accepted for the semi-painted iron direction. Rivet relief and oversized pale chips remained open. |
| Local rivet and contact-shadow revisions | The outlines, rounded heads or repeated light stamps each missed the shallow painted reference. Full-frame regeneration also changed approved plate grain outside the rivet areas. No revised pair cleared five approvals. |
| Full asset atlas with the style and rivet references | Rejected when source spirals and other recognizable ornaments appeared. |
| Undecorated plate and rivet crops | Original surface treatment improved. The front moved the rivets to the crown and the flat study had cast shadows outside its islands. The pair was rejected. |

## Exact prompt for the style checkpoint front

```text
Generami un'immagine simile a questa. Parti esattamente dallo stile di questa texture al 100% e crea un elmo originale. Voglio la stessa finitura dipinta da texture diffuse di un videogioco del 2011: il ferro grigio-blu delle fasce sopra, le ombre scure dipinte negli incastri e le piccole sbeccature chiare irregolari, con la stessa scala e naturalezza. Prendi il modo in cui sono dipinti il metallo e i rivetti. L'elmo deve avere un design originale Boneworn, senza riprendere i motivi o le forme dell'armatura nell'immagine.

Mostra soltanto un elmo di ferro vuoto, frontale ortografico, su fondo grigio uniforme. Calotta arrotondata continua, bordo frontale leggermente arcuato, unica apertura ampia sul volto, due guanciali semplici e corti, orlo posteriore basso. Due piccoli rivetti dipinti su ciascun guanciale. Metti profondità e usura nel colore come nel riferimento. Mantieni luce neutra da inventario del gioco, ombre scure e discrete variazioni del ferro da un punto all'altro. Evita la luce da studio, la grana fatta di filamenti ripetuti e le pieghe dipinte sulla calotta.
```

## Exact prompt for the style checkpoint diffuse

```text
Create a new square diffuse texture for a simple original open-face iron helmet. Make it look like it was painted by the same kind of 2011 video game texture artist, using the attached image as the sole visual reference. I want a flat game texture sheet like this reference. Paint original helmet parts on a solid charcoal-gray atlas background: one wide continuous crown, two cheek guards, a curved rim strip and dark inner iron. Keep the artwork and layout original.

Look at the blue-gray metal strips along the top of the reference. Paint that kind of uneven dark and light directly into the color map: short sharp pale chips, narrow ink-dark shading at overlaps, subtly brighter scraped spots, little cold metallic speckles in some areas and scattered very dark rust. Make the wear hand-placed and asymmetric, with the contrast and imperfect brush texture of the original reference. Paint the four small rivets into the cheek islands with a dark edge and a tiny off-center gray rub. This is flat painted color, with no studio lighting, rendered volume, fluorescent highlights, all-over grain pattern, copied ornaments, text or assembled helmet.
```
