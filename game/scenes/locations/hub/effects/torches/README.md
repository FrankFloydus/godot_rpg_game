# Cinderhold torch fire

The four refuge wall cups in [Main](../../../../game/main.tscn) instance [CinderholdTorchFlame](cinderhold_torch_flame.tscn). Seat the instance at the center of the fuel surface with local +Y up. Fit the coals inside the cup and position the flame root where it meets the fuel. The fixtures join the live Hub with the other members of `refuge_composition`.

| Layer | Authoring |
| --- | --- |
| **Flame** | One `GPUParticles3D` particle stays anchored at the fuel and draws an upright camera-facing quad. The [flipbook shader](cinderhold_flame_flipbook.gdshader) blends the baked fire frames in premultiplied linear space, applies the material’s `radiance_scale`, and fades the base at opaque geometry. Each fixture starts at its own animation phase. |
| **Embers** | A separate world-space GPU emitter throws a few charcoal grains. The process material sets the spread and drift. An age ramp dims the grains and shifts them from yellow-orange to red. |
| **CupCoals** | [An expanded bed of fragments](cinderhold_cup_coals.tscn) fills the cup. The [coal shader](cinderhold_coals.gdshader) leaves most of the surface dark, with residual heat in crevices. |
| **TorchLight** | One OmniLight3D casts light on the bowl and nearby masonry. Each instance has its own animation phase and a subtle energy variation around its authored value. |

Select a torch instance in Main to edit **Torch Light** and **Torch Shadows**. The light controls include color, energy, flicker, range, attenuation, local offset, specular, indirect energy, and cull mask. A flicker value of `0` keeps the light at its authored energy. The shadows group exposes enabled state, bias, normal bias and point-light projection mode.

## Bake the flipbook

Run the [fluid bake](authoring/bake_torch_volume.py) and [flipbook projection](authoring/render_torch_flipbook.py) from the Git root. The bake uses Blender 4.2 and its bundled NumPy. The projection uses Python with NumPy and Pillow. The bake creates the scratch directory and disposes of its simulation cache when it finishes.

```powershell
$torchBakePath = Join-Path $env:TEMP 'CinderholdTorchBake'
blender -b --factory-startup -t 12 --python-exit-code 1 --python game/scenes/locations/hub/effects/torches/authoring/bake_torch_volume.py -- "$torchBakePath"
python game/scenes/locations/hub/effects/torches/authoring/render_torch_flipbook.py "$torchBakePath/cinderhold_flame_volume.png" "$torchBakePath/cinderhold_flame_flipbook.png"
```

The bake solves a compact, pulsing fuel bed in a 132-cell Mantaflow domain, then selects a loop seam after warm-up. The projection integrates the flame density and heat from the `72 × 112 × 72` field into an orthographic 96-frame sequence at 24 fps. The grade uses the mass of hot gas above the fuel to grow and recede the white core while keeping the cooler crown amber. The source field covers `0.40 × 0.68 × 0.40 m` in Godot X/Y/Z order. Its lower edge sits `−0.035 m` below the mounting point. Keep the intermediate volume PNG in the scratch directory.

Publish the baked [cinderhold_flame_flipbook.png](cinderhold_flame_flipbook.png) from the scratch output folder. The `2176 × 5280` RGBA image contains an `8 × 12` time grid. Its `272 × 440` cells each hold a `240 × 408` image and a 16-pixel transparent gutter on all sides. The RGB channels store premultiplied linear radiance divided by three and encoded to sRGB. Alpha remains linear. Import it as a lossless Texture2D with mipmaps enabled and **Fix Alpha Border** and **Premult Alpha** disabled. The shader decodes the color with `source_color`, restores the original radiance, and caps mip sampling at level 3 to stay inside the gutter. Keep the shader's grid, controller's playback rate, and quad's size and placement aligned with the bake.

## Review in Cinderhold

Open Main in Forward+ and inspect the full four-second loop from point-blank range, normal player eye height, and an oblique angle. Look for an attached violet root, a white center that contracts to reveal gold, and a rolling amber tip with a readable dark-red edge. Inspect the close crop for an even silhouette during frame blends, then pan sideways to check that the quad stays upright and its fuel contact holds. Check the cup from above and below to confirm the coals are seated and occlude the flame base. Pan across two cups to check that their flame phases and light flicker differ. From the aisle, confirm that the light reveals the nearby masonry detail. To check light overrides, edit an instance in Main, save and reopen the scene.

The particle checks covered eight fixed phases at 1440p and a full loop in the live hub at 1080p. All four fixtures use the same lossless flipbook with distinct animation phases. The imported base mip matches the published PNG bytes and mip 3 preserves the transparent guards.

The owner's `fire3.mp4` guides the active silhouette, changing white center, violet base, and amber cap. The cave-lighting experiment guided the warm spill of a real torch in a dark stone interior. The Niagara tutorials informed the particle flipbook, independently tuned light, and cooling embers. GPU Gems guided the offline integration of the simulated gas fields into each frame. [University of Cantabria experiment video](https://www.youtube.com/watch?v=pSjfX0xy1UY) · [Experimental torch study](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0250497) · [Flame and light tutorial](https://www.youtube.com/watch?v=QhJx6UYsQLg) · [Smoke and embers tutorial](https://www.youtube.com/watch?v=6QiI_Vbem28) · [GPU Gems fluid rendering](https://developer.nvidia.com/gpugems/gpugems3/part-v-physics-simulation/chapter-30-real-time-simulation-and-rendering-3d-fluids)
