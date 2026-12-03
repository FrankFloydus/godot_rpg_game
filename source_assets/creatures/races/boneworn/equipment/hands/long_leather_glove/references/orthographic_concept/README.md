# Boneworn long leather glove

[Front](front.png) is the owner-approved orthographic concept and the leather finish reference. It shows a single left glove seen from the dorsal side. The view is top-down relative to the hand, with four separated fingers and the thumb spread. It is the front in the Tripo object frame. The owner selected the exact PNG on 2026-12-03. It is the plain-leather checkpoint for the family and can guide the leather portion of an armored design.

| File | Dimensions | SHA-256 |
| --- | --- | --- |
| [Front](front.png) | 1254 × 1254 | `d25c0ca55f7c6148fedf6feb8e4c944d08cb5703f94aa86d154bb5c7a34587bf` |

## Reproduce the setup

The built-in ImageGen call used `transparent_background: false` and these two original image inputs in order. The tool reported no seed or model settings beyond its standard call. The archived bytes recover this exact approved result.

| Order | Image and role | SHA-256 |
| --- | --- | --- |
| 1 | [Native dorsal long-glove fit](../../../../../base_race/references/equipment_fit/long_gloves/left_back.png) sets camera direction, finger spacing, thumb spread and forearm direction. | `cffbb52dbb99b5222c6d9d2aef0994ac53de49a575ccbb84e6ab19aa6145b4b1` |
| 2 | Full native 512 × 512 decoded Skyrim SE Gloves diffuse, `textures/clothes/farmclothes03/glovesm_d.dds` in `Skyrim - Textures2.bsa`. Load the local PNG through the [diffuse index](../../../../../../../../../docs/art/references/skyrim-equipment-index.md#supplemental-leather-references). It sets warm brown color, broad fold shading, quiet grain and restrained wear. | `59b5662b6fc96fa91c9eeefc187fb2bfcb1c1e14475c2a61472769b67f30df9e` |

Submitted prompt

~~~text
One original Boneworn left leather glove, one view only. Match the first image's strict orthographic view from directly above the back of the hand, palm down. Same finger spacing, thumb spread and forearm direction. Show only that one glove, straight-on and centered on flat black, fingertips and cuff fully inside frame. Use the second image's exact material character for original artwork: semi-painted early-2010s game diffuse, dark warm umber leather with a few broad hand-painted fold shadows and subdued brown wear. Soft flat color like the in-game atlas printed onto the form, faint irregular grain, no shiny rim lighting. Simple forearm cuff and sparse painted seams. One dorsal view only; no palm view, no sheet, no paired objects, no camera tilt.
~~~

This checkpoint contains the front master. Create the perpendicular side and opposite palmar view as separate files when the owner requests the remaining views. Use the master as the portable leather reference when the optional local vanilla archive is unavailable. Follow the [equipment texture style guide](../../../../../../../../../docs/art/equipment-texture-style.md).
