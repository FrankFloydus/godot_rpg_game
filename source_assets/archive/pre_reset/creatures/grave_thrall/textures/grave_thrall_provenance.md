# Grave Thrall texture sources

The revision uses the project's existing Grave Thrall body, painted face UVs, and eleven-bone armature. The shoulder joints, waist, boot cuffs, rear skull recess, and knife fit are editable in the [Blender source](../grave_thrall.blend). The model exports to [the runtime GLB](../../../../../../game_enemy_roster_reference/scenes/enemies/grave_thrall/models/grave_thrall.glb) with its four original rig clips and packed albedo textures.

| Image | Role |
| --- | --- |
| [Materials](grave_thrall_materials.png) | ImageGen swatches for cloth, leather, skin, and pitted iron |
| [Tunic](grave_thrall_tunic.png) | ImageGen paint input for the frayed linen, dark repair, belt, and buckle |
| [Face](grave_thrall_face.png) | ImageGen repaint of the project's prior face texture, retaining the facial UV landmarks |
| [Rear skull](grave_thrall_skull_damage.png) | ImageGen albedo of red brain folds with dried blood worked into the fractured skull rim |
| [Torso bake](grave_thrall_baked.png) | 1024 × 1024 wrapped tunic and skin albedo |
| [Head bake](grave_thrall_head_wrap.png) | 2048 × 1024 continuous albedo. The face feathers into an irregular lateral edge. The posterior surface is exposed from crown to nape. |

Use the packed torso and head bakes in Blender. Place surface detail for the tunic and belt in the torso albedo. The shoulder joins use a two-dimensional UV chart inside the torso bake. The flats and narrow edges of the knife use separate projections into the iron swatch. Keep the head as one weighted surface and preserve the frontal UV landmarks and repeat seam when revising the exposed bone or brain. The shallow recess is built into the existing head mesh. Use Blender to export an animated GLB with skins and embedded images, then check the Training Ground spawn, knife attack, rear, and both three-quarter views in Forward+. The shared [Training roster and Bestiary portrait](../../../../../../game_enemy_roster_reference/scenes/enemies/grave_thrall/portraits/0.png) is captured from the imported character.

## ImageGen prompts

### Materials

> Game production albedo texture atlas for an original weathered medieval dark-fantasy crypt thrall. A single perfect square image divided at the exact horizontal and vertical midpoint into four equal edge-to-edge square material swatches (no lines, gutter, padding, text, frames, shadows, bevel or material spheres). Orthographic straight-on evenly lit flat color map, no reflections, no directional shading. Upper left: midnight gray and cool charcoal woven linen with tight realistic coarse weave, soot, soft worn lint, faint dirt and tonal breakup, no seams or folds. Upper right: muted oxblood-brown old leather, almost desaturated, creased fine grain and worn surface, no stitching or straps. Lower left: dry mottled grey umber skin for an ancient human undead, subtle dark mottling, pores, fine wrinkles, neither pink nor bloody, a perfectly flat continuous macro skin swatch, no human features. Lower right: dark brown-black hammered historic iron with close fine weathered pitting and subdued dusty edge-colored silver scratches, no actual edges or objects. Make these close-up true texture surfaces rather than illustrations. All four independent usable swatches, fine even texture frequency, detail to edges, no symbols, no graphics. Original palette, physically plausible surface colors.

### Tunic brief

> Square seamless cylindrical garment map with a worn open collar, rough ash-brown rotted linen, irregular dark wear and one darker flat repair. Full-width dark greasy belt in the lower 12% with a thin dark centered buckle. Front at x50%, back seam at the edges, even flat diffuse color with dirt and fibers. Exclude white stitches, X-lacing, and symbols.

### Face

> Edit the referenced square painted front face diffuse texture for use as the existing UV map of an original gritty medieval crypt thrall. Preserve exact pixel positions, scale, symmetry and framing of the existing ears, eyes/pupils, eye openings, nostrils, nose tip, mouth/lips, jaw outline, chin and forehead. The texture must still cover the entire image with skin-toned edge colors extending continuously; no borders, backdrop, hair, text, cutouts, or changed head pose. Replace the smooth soft brown paint with subtle dry ash-gray taupe skin, visible aged pores, natural fine forehead and under-eye creases, mottled desaturation and subtle deep cool-grey shadows under the eyes and cheekbones. Make the stare unnervingly lifeless with muted grey irises in the exact original positions, without glow. Matte physical albedo, almost flat even texture lighting, no deep harsh directional shadows, no blood or gore. This is an aligned color map covering the exact same UV surface, not a portrait composition.

### Rear skull base

> An original dark fantasy game texture albedo for the ENTIRE back half of the head of an ancient fictional undead crypt thrall. Orthographic rear cranial surface laid flat as a UV texture map filling the entire square. This is a full posterior cranium with NO intact scalp in the rear, no face, no ears, no hair, no neck, no full head floating against a backdrop, no frame. Material extends to all four edges. At the crown and along the left, right, and lower thirds, bone with dirty muted ivory and slate-beige, dry pitting, crooked hairline fractures and broken rough irregular edges. In the middle an asymmetric wide irregular open cranial cavity occupying about 60 percent of width and 65 percent of height, with large readable desiccated charcoal-burgundy and muted dark umber brain folds. Exposed brain folds are not wound blobs, paint both hemispheres with recognizable compact gyri in quiet muted brown, weathered charcoal in the sulci. Ivory cracked exposed skull surface completely surrounds and extends far below the cavity into the lower rear of the skull. Bone surface runs full bleed behind the main forms; no flesh coloured border. Muted, old and dry, no bright red, no liquid, no blood, no text. Low-key gritty videogame art, spare but anatomically convincing, coarse directional-neutral diffuse color without cast shadows or specular highlights. Folds and jagged border read from gameplay distance. Square dense full-bleed bitmap.

### Rear skull color and staining

The shipped rear albedo is this edit of the original map. Reproject it into the same posterior section of the head wrap and keep the face pixels outside the lateral blend. The exported GLB embeds the exact head bake.

> Edit the supplied fictional undead video game rear-cranium albedo map. Preserve the square full-bleed UV framing, exact cavity silhouette and location, existing folds, fractured skull rim, and bone edges. Keep the texture orthographic, flat and unlit, with matte historically weathered bone. Change the brain tissue from earthy brown to noticeably redder deep carmine and oxblood, with muted wine-red midtones and burgundy shadows. Keep the existing folds readable. Add irregular dried blood grunge and rusty crimson staining along the inner rim, into cracks and pores, with a few broken dried dark-red smears extending onto the adjacent beige bone. Leave much of the outer skull dull ivory for contrast. No dripping, pools, splatter outside the texture or glossy highlights. No new objects, character face, backdrop, labels or borders. The result is an aligned texture map to be baked onto the same original Grave Thrall model.
