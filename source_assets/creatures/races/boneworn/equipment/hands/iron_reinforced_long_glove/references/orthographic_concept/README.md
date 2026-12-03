# Boneworn iron-reinforced long glove

The [dorsal master](front.png) shows an original left glove in worn dark brown leather, with a tapered iron plate on the back of the hand and two short staggered splints on a stitched mid-forearm cuff. The view looks straight down on the dorsal surface with the thumb to the right. It uses the project's [semi-painted equipment style](../../../../../../../../../docs/art/equipment-texture-style.md).

## ImageGen recipe

Generated 2026-12-03 with the built-in ImageGen tool using the prompt below, four local image files passed through `referenced_image_paths` in the recorded order, and `transparent_background: false`. The output is the original 1254 × 1254 RGB PNG. Its SHA-256 is `97225100f08509495d1e6fd7d636be1e1120a50ebbd567728c42b075c7e2c004`. Owner review is pending.

| Order | Submitted file and role | Dimensions | SHA-256 |
| --- | --- | --- | --- |
| 1 | [Native Boneworn dorsal fit plate](../../../../../base_race/references/equipment_fit/long_gloves/left_back.png) for pose, finger proportions, thumb clearance and cuff length | 1600 × 1600 | `cffbb52dbb99b5222c6d9d2aef0994ac53de49a575ccbb84e6ab19aa6145b4b1` |
| 2 | `boneworn_glove_leather_detail.png` for dark brown leather, broad folds and fine grain | 275 × 225 | `b5dec091eb668a04cb2624148fec86b1c9183c9b6a125eb81b0ad57fc6126437` |
| 3 | `boneworn_glove_cuff_detail.png` for cuff stitching and edge abrasion | 161 × 278 | `7d62dfcc224ddee1331c936cc82b78070cf556c4053ea3fbdeaf2b1a1e707c23` |
| 4 | `iron_rivet_detail.png` for cool iron, restrained oxidation, wear and rivet contact | 149 × 135 | `45a6e80fda37d3cb47d8e92233b6800e0633624f0ead1abb2aa605784a8dbf82` |

Inputs 2–4 live in `texture_style_references/skyrim/png/studies/equipment/`. Restore the local lossless base-mip atlases using the [reference index](../../../../../../../../../docs/art/references/skyrim-equipment-index.md). Their DDS entries are in `Skyrim - Textures2.bsa`. Crop coordinates are measured from the top left as `(left, top, right, bottom)`, with right and bottom exclusive.

| Input | Source entry | Crop |
| --- | --- | --- |
| 2 | `textures/clothes/farmclothes03/glovesm_d.dds` | `(215, 25, 490, 250)` |
| 3 | `textures/armor/studded/studdedarmor_male_body_d.dds` | `(1026, 965, 1187, 1243)` |
| 4 | `textures/armor/draugr/maledraugrgauntlets.dds` | `(486, 295, 635, 430)` |

To reproduce inputs 2 and 3, open their matching PNGs via the member paths in the [texture manifest](../../../../../../../../../docs/art/references/skyrim-textures.csv) with Pillow 11.0.0, use `atlas.crop(box).save(output_path)` on the native RGBA images, and use the exact output names above. Input 4 uses the [reference builder](../../../../../../../../../tools/art/build_skyrim_equipment_boards.py), which composites the crop over RGB `(48, 48, 48)` and writes an optimized PNG. Check the SHA-256 values before rerunning. Use the archived PNG to recover this exact concept.

### Exact submitted prompt

```text
Concept originale di equipaggiamento Boneworn, nello stile realistico semi-dipinto dei giochi dei primi anni 2010. Mostra un solo guanto sinistro vuoto in vista dorsale ortografica, palmo verso il basso, dita in alto e pollice a destra.

Immagine 1: copia solo la posa e le proporzioni native, con quattro dita lunghe ben separate e il pollice libero. Il polsino termina a metà tra polso e gomito, circa a y=955 sulla tavola da 1600 px (lunghezza dal polso pari a circa metà della distanza polso–punta del medio). Immagine 2: cuoio bruno molto scuro, pieghe ampie alle nocche, grana fine e abrasione localizzata. Immagine 3: solo cuciture e usura del bordo del polsino. Immagine 4: solo finitura del ferro, grigio carbone freddo, lieve ossidazione bruna e bordi irregolarmente consumati.

Cuoio come materiale dominante. Disegno originale con una piastrina dorsale affusolata a spigoli smussati e due corte stecche longitudinali sfalsate sul polsino, in ferro sottile con piccoli rivetti quasi a filo. Lascia dita e piega del polso in cuoio flessibile. Oggetto isolato, interamente inquadrato, centrato con margini su grigio uniforme e luce morbida neutra. Nessun osso visibile, ornamento, testo o vista aggiuntiva.
```

## Review

The dorsal silhouette shows five separate digits, a clear thumb web and a cuff about half the fingertip-to-wrist length. The target cuff edge on the native plate is about y955, between the wrist near y650 and the elbow near y1260. At full size the leather shows compression folds and worn edges, and the cooler iron shows localized oxidation. At 256 px the silhouette, dorsal plate and staggered splints remain legible. Physical fit and finger flexion require a mesh on the native rig.
