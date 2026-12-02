# Natural dungeon surfaces

[Natural Materials](../../game/scenes/locations/natural_dungeon/materials/natural_materials.gd) supplies metre-scaled palettes to the three playable natural environments. Each opaque surface uses the [terrain shader](../../game/scenes/locations/natural_dungeon/materials/natural_terrain.gdshader) with paired 1024 × 1024 albedo and normal maps with wrap-safe relief, diffuse lighting, roughness `1.0`, and zero specular. The world-space triplanar projections preserve detail at curves and combine slow color variation with a slight sampling warp. Stone layer orientation follows world up. Use the same materials on continuous floor, banks and cliff meshes at game scale.

| Surface | Authoring input |
| --- | --- |
| Damp limestone | Original ImageGen albedo of grey water-eroded limestone with smoky and olive mineral staining |
| Cave scree | Original ImageGen albedo of compressed mineral silt with small soft-grey pebbles and dark shale flakes |
| Sandstone | Original ImageGen albedo of worn natural strata in muted rusty sienna and gray ochre |
| Canyon silt | Original ImageGen albedo of weathered ochre dust, thin shale fragments, and alluvial wash streaks |
| Peat mud | Original ImageGen albedo of dark silt, small dull shale fragments and decayed sedge |
| Fen moss | Leaf litter swatch from the lower right of [fungus surface](../../game/shared/materials/grounded/fungus_surface.png), graded toward moss |
| Fen bark | Fibre swatch from the lower left of [fungus surface](../../game/shared/materials/grounded/fungus_surface.png) and aged timber from the upper left of [prop materials](../../game/shared/materials/prop_materials.png) |

Generate or paint original 1:1, orthographic, full-bleed albedos, with uniform diffuse lighting. Keep natural variation at several scales and carry texel detail to the edge. Developed stone, soil, and wood should read as parts of the same low-saturation matte palette as the project's [creature materials](../../game/shared/materials/creature_materials.png). The five new inputs used the built-in ImageGen tool. Before export, resize to 1024², remove the smooth edge mismatch with a periodic Laplacian decomposition, and grade levels for the practical light. The paired normal encodes negative wrapped central gradients of band-limited luminance, with the X and Y slopes in R and G. Keep the albedo in sRGB and normal sampling linear. The import settings supply mipmaps and VRAM compression for both.

`cave_shell` blends limestone walls into scree floors using vertex `COLOR.r`. Use `0.0` on the walls and roof and `1.0` along the main floor. `swamp_ground` uses the same channel for mud and moss. Use `0.0` at wet ground and raise the channel over the dry shoulders. Grass, bark and standalone mud ignore vertex colors. The separate [fen water shader](../../game/scenes/locations/natural_dungeon/materials/fen_water.gdshader) keeps the peat surface visible through waves whose scale and direction follow world coordinates. Place the surface above flooded ground and verify shallow-bank transitions and visibility at eye level in Forward+.

## Original ImageGen prompts

Each prompt generated one square source albedo with the built-in ImageGen tool. The filename under each heading is the processed map used by Godot.

### Damp limestone

[Limestone albedo](../../game/scenes/locations/natural_dungeon/materials/limestone_albedo.png)

```text
Generate ONE square seamless tileable game PBR **albedo** map, flat orthographic 1:1 scan of natural damp steel-grey limestone cavern wall, for an original dark fantasy first person game. Full coverage edges, continuous solid stone: softly rounded thin water-eroded strata at varying diagonals, smeared mineral discolorations, subtle smoky ash and sediments, mica pinholes, crack cut-outs along fissures only. Realistic material photograph/hand-cleaned texture asset at plausible 2.8 meter coverage. Matte warm-cool mottled grey with restrained olive and sienna in recesses. Bright enough for in-game relighting, neutral diffuse light and minimal baked light and depth cue. Unique rich detail at close/small/medium scales without obvious repeated clusters. No geometry silhouette, no wall blocks, no grout, no cobbles, no floor/sky, no view perspective, no shadows, no highlights, no frame, no symbols, no text. Four consistent tileable edges, avoid dark edges or central composition. One standalone full-bleed square texture.
```

### Cave scree

[Cave scree albedo](../../game/scenes/locations/natural_dungeon/materials/cave_scree_albedo.png)

```text
Generate ONE seamlessly repeatable square dark fantasy game terrain material albedo photograph template. Flat true aerial view directly down on undisturbed limestone cave floor scree and fine compressed mineral mud, full edge-to-edge surface only. Mixture of tiny charcoal gravel fragments and dusty warm gray tiny rounded pebbles, darkest weathered gray limestone bed with smaller silt smears and occasional medium flat damp shale flakes partially buried. Rich but very quiet detail, no enormous chunks, no stones arranged purposefully, no ground blocks, no paving joints, no leaves, no foliage, no slopes or walls, no light or highlights from any direction. Muted weathered midtone gray taupe with intermittent dark receding spots. 1:1 square four tileable edges, neutral diffuse albedo, actual believable material scan.
```

### Sandstone

[Sandstone albedo](../../game/scenes/locations/natural_dungeon/materials/sandstone_albedo.png)

```text
Generate ONE square tileable color albedo game texture, a literal flat orthographic scan of naturally layered deeply weathered canyon sandstone rock for an original first-person dark fantasy game. Entire frame is uninterrupted coherent stone, thin irregular horizontal rusty sienna and gray ochre sedimentary layers trace across width, alternating dark basalt-stained streaks and lighter warm grey worn bands; intermittent small chipped crust, dry dust, wrinkles and fine pores. Brown earth tone and mottled ochre palette, subdued desaturated and substantial, convincingly eroded rock from nature, textured realism without repeating regular equal stripe spacing. Physically plausible photograph-based albedo without ambient occlusion or light/shiny wet looking highlights baked in. No landscape, no cliff edge, no structures, no repeating brick or rectangle geometry, no emblems or framing. Content continues uniformly to edges; game tile, natural seamless four edges. One full coverage 1:1 image.
```

### Canyon silt

[Canyon silt albedo](../../game/scenes/locations/natural_dungeon/materials/canyon_silt_albedo.png)

```text
Generate ONE seamlessly repeatable square PBR game terrain color texture. Direct top-down perfectly orthographic macro scan of a dry natural canyon floor made of dark ochre and stone-gray weathered sandstone dust, small angular shale and thin flat fragments partly embedded into orange-brown alluvial silt. Some gentle wash streaks almost like mineral brush marks running diagonally, very subtle graded angular grains. Keep contrast mostly intermediate, muted burnt ochre/carbon palette. Material continuously fills entire image and all edges and every region same detail scale. No sand dunes, no large rocks, no directional shadows, no tracks, no vegetation, no building, no background, no perspective; neutral flat light, diffuse albedo tile only. Original dark fantasy game ground material, one square standalone image.
```

### Peat mud

[Peat mud albedo](../../game/scenes/locations/natural_dungeon/materials/peat_mud_albedo.png)

```text
Generate ONE seamless square game PBR color albedo texture of DARK PEATY NATURAL MARSH MUD viewed completely straight down, full edge to edge, for an original dark fantasy FPS. Heavy gray umber-black river silt, small dull rusty brown crushed shale gravel, scattered tiny decomposed sedge stalk fragments, quiet soot and tidal bacteria discolorations, a few very subtle green-brown moss traces. Rich authentic hand-scanned photo detail, softly warped irregular texture, muted palette. Flat lighting with no photo directional shadows, no reflection, no visible water surface, no large rocks or cracks, no banks or horizon, no object or grass tufts, no text or framing. Texture continuous and tileable in both axes; diverse irregular granular detail. Map RGB needs embedded muted but readable midtones in cool forest lighting. This is a color texture to project across 2–3m of terrain, not a render.
```
