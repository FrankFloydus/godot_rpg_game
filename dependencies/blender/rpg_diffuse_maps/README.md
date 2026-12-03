# RPG Diffuse Maps

RPG Diffuse Maps 1.3.0 is a local Blender 4.2 add-on for previewing and saving normal, roughness, metallic, occlusion and height maps from one UV-aligned diffuse. It uses NumPy bundled with Blender and Cycles for mesh occlusion. Use a single-UV-tile diffuse with unmodified UV coordinates.

## Install on another PC

Open PowerShell at the Git root. Run the package script and then choose **Edit > Preferences > Get Extensions > Install from Disk** in Blender 4.2. Select the ZIP printed by the script, normally `%TEMP%/rpg-diffuse-maps-1.3.0.zip`. Enable **RPG Diffuse Maps** under **Add-ons** and save Blender preferences. Verify that **Diffuse Maps** appears in the 3D View sidebar with a mesh selected in Object Mode. [Blender setup](../README.md) | [Blender 4.2 add-on installation](https://docs.blender.org/manual/en/4.2/editors/preferences/extensions.html)

```powershell
./dependencies/blender/Pack-RpgDiffuseMapsAddon.ps1
```

If the archive already exists and you need to rebuild it, pass `-OutputPath` with a new ZIP path.

## Preview on an asset

1. Save the `.blend` in the asset folder. In Object Mode select the mesh and material slot. Connect an Image Texture to **Base Color** on the active output's Principled BSDF. In **3D View > Sidebar (N) > Diffuse Maps > Source and Preview**, use **Diffuse Override** to choose a different source or **UV Override** to name its atlas. Check the detected image and UV names.
2. Select **Generate Maps** once. The **Normal**, **Roughness**, **AO**, **Metallic**, and **Height** tabs show their own maps and controls. In **Material** display mode, use the separate **Normal**, **Rough**, **Metallic**, and **AO** buttons to toggle each map. Each disabled channel uses its original material input. These toggles affect the viewport preview. Use **Restore Material** via the return-arrow icon to discard the full preview. Saving the `.blend` with a temporary preview restores the original material.
3. Use **Preview Resolution** in **Source and Preview**. **Match Output** uses the export resolution. **512**, **1K**, **2K**, and **4K** cap the longest edge and preserve aspect ratio. Roughness levels and curve edits update on the preview material through native Blender shader nodes while you drag. Image filters update a lower-resolution preview during editing and refresh at the selected preview resolution after a pause. Generate again after changing the source image, its pixels, or its UV assignment.
4. Choose **Open Full Map** from the active map tab to inspect it at the output dimensions in a separate Blender Image Editor window. Scroll to zoom, drag with the middle mouse button to pan, and press **Home** to fit the image. Enable **Tileable Diffuse** for images that repeat at the outer canvas boundary. Maintain UV island padding so image filters sample the intended surface.

## Set up studio lighting

Select the mesh in Object Mode and choose **Diffuse Maps > Studio Lighting > Add Studio Lighting**. The add-on fits neutral **Key**, **Fill**, and **Rim** area lights to the evaluated mesh bounds and orientation. It enables scene lighting for the active 3D viewport. For a second asset, select it and use **Fit Studio to Mesh**. The rig follows the new bounds and retains the edited lighting setup, with power and area scaled to suit the asset.

Choose **Key**, **Fill**, or **Rim** in the sidebar to change **Enabled**, **Power**, **Color**, light size and spread, diffuse and specular contribution, shadows, position, and rotation. Use **Aim at Target** after repositioning a light to point it back at the mesh center. Aim a light across the surface and toggle the generated channels one at a time to see what each map contributes to the material.

## Tune the maps

| Tab | Controls and effect |
| --- | --- |
| **Normal** | Review the default relief first. Balance **Normal Strength**, **Fine Detail**, **Medium Detail**, and **Broad Form**. Open **Relief Filters** for the band **Detail Radius**, **Edge Pinch**, **Soften**, **Sharpen**, and **Invert Relief**. The generator uses OpenGL `+Y` throughout preview and export for Blender and Godot. |
| **Roughness** | Choose **Local Detail**, **Diffuse Luminance**, or **Detail + Luminance**. Set **Base Roughness**, **Variation**, and optionally **Invert Response**. **Roughness Levels** remaps the signal with **Input Black**, **Input White**, **Midtone Gamma**, **Output Min**, and **Output Max**. Use **Detail Radius** and **Blur** to adjust the filter scale. Enable **Use Roughness Curve** under **Roughness Curve** to edit the response with Blender's native curve control. |
| **Metallic** | Start with **Uniform** at 0 for bone, leather, cloth or stone. For mixed materials use **Mask Image** with a UV-aligned grayscale texture, or choose **Diffuse Color** and set **Sample Color**, **Tolerance**, and **Softness**. Tune the mask with **Invert Mask**, **Midtone Gamma**, **Output Min**, and **Output Max**. Reserve white for exposed metal and use black for painted, rusty or dirt-covered areas. [Substance PBR guidelines](https://www.adobe.com/learn/substance-3d-designer/web/the-pbr-guide-part-2) |
| **AO** | **Diffuse Cavity** uses **Generate Cavity** to derive occlusion from image relief. **Mesh Bake** uses **Bake Mesh AO** for geometric self-occlusion. **Mesh + Cavity** uses **Bake and Blend AO** to combine the two. Tune cavity strength, spread, depth and directional influence as needed. For a mesh bake, set strength, ray distance, sample count and UV margin. Use **AO Gamma** and **AO Minimum** to finish any of the three results. The **AO** display toggle and **AO on Color** affect the viewport only. |
| **Height** | Choose **Relief Input** from luminance, an RGB channel, or saturation. Tune **Height Offset**, **Height Contrast**, and **Invert Relief**. Enable **Include in Save Maps** to export the height texture. |

Refresh baked AO from the AO tab after changing the geometry, atlas UVs, preview resolution, ray distance, samples, or bake margin. The Cycles bake uses the selected material's UVs and includes occluders on the same evaluated mesh. Separate objects, such as a helmet's reference skull, are outside that bake. [Cycles texture baking](https://docs.blender.org/manual/pt/4.2/render/cycles/baking.html) | [Blender Ambient Occlusion node](https://docs.blender.org/manual/en/latest/render/shader_nodes/input/ao.html)

The slider ranges show common working values. Type larger values directly where the setting has an open range, such as a normal detail gain. Normalized map values remain in 0–1, gamma stays positive, and Blender enforces the native limits for its light and bake properties.

## Save the map set

Set **Save Resolution** to **Match Diffuse** for native dimensions, or choose **1K**, **2K**, **4K**, or a custom longest side with the aspect ratio preserved. Preview size is independent of export size. **Save Maps** recalculates at the output resolution and performs the full Cycles bake for **Mesh Bake** and **Mesh + Cavity**.

The default location is `textures/` under the saved `.blend` folder. Choose **Relative Output Folder** for a different folder within the same asset. The tool derives the filename prefix from the diffuse or asset name. Use **Filename Prefix** to give a set a specific name. Existing outputs are protected unless **Replace Existing PNGs** is enabled.

| Suffix | PNG data |
| --- | --- |
| `_normal.png` | Linear RGB tangent-space normal in OpenGL `+Y`. |
| `_height.png` | Optional grayscale height for downstream material work. |
| `_roughness.png` | Linear grayscale roughness, where white is rougher. |
| `_metallic.png` | Linear grayscale metallic mask, where white is exposed metal. |
| `_ao.png` | Linear grayscale occlusion, where white is unoccluded. |
| `_orm.png` | Optional linear RGB with occlusion in red, roughness in green, and the same metallic map as the blue channel. |

All outputs are 8-bit data PNGs. In Blender, use **Non-Color** for these maps. With **Apply Saved Maps** enabled, the tool assigns an object-local material copy, links the saved normal, roughness and metallic maps, and keeps AO, optional height and optional ORM available in separate image nodes. Its image paths are relative to the `.blend`. Save the `.blend` to keep the attachment. For Godot, choose separate maps with `StandardMaterial3D` or the packed data texture with `ORMMaterial3D`. Packing can combine three texture reads when all three use common UVs and resolution. [Godot ORMMaterial3D](https://docs.godotengine.org/en/4.7/classes/class_ormmaterial3d.html) | [Khronos glTF channel semantics](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#materials)

## Refine in Substance 3D Painter

For a saved asset with one painted atlas, **Painter Bridge > Send to Substance Painter** stages the evaluated mesh and PBR images alongside the `.blend`. The [Painter companion](../../substance_painter/README.md) creates or opens the `.spp` and lays down an editable **Blender Base**. After exporting in Painter with **Send Maps to Blender**, use **Load Painter Preview** to compare the exported textures. **Apply Painter Maps** assigns the approved versioned return to the material. Save the `.blend` to persist that assignment.

## How the maps are derived

A single diffuse contains color and can already include painted shadows or wear. Different combinations of geometry, albedo, and light can produce the same image. Treat image-derived normal, roughness, and cavity as editable estimates. Use a high-to-low normal bake when the geometry is available and the relief must match it. A diffuse with existing occlusion can look doubly shaded when AO is multiplied on top. [The Bas-Relief Ambiguity](https://www.cs.jhu.edu/~ayuille1/PubsJournal/J52BelhumeurKriegmanYuille99.pdf)

The add-on combines three bands of image detail to estimate height and encodes the height gradient as a tangent-space normal. The roughness pass adjusts the material baseline from local contrast, luminance, or both, followed by levels and an optional curve. Color-based metallic selection is an editable mask tied to the chosen color, so check the result against the intended material boundaries. The cavity pass estimates depressions relative to their neighborhood, while the Cycles path evaluates ray occlusion on the mesh. Materialize and AwesomeBump are examples of adjustable image-to-material workflows. [Surface Gradient-Based Bump Mapping Framework](https://jcgt.org/published/0009/03/04/) | [Materialize](https://github.com/BoundingBoxSoftware/Materialize) | [AwesomeBump](https://github.com/kmkolasinski/AwesomeBump)

For the control design, the team reviewed Adobe Substance 3D Designer 13.1.1's local `resources/packages/bitmaptomaterial_2_light.sbs` as read-only XML and counted 30 exposed controls. RPG Diffuse Maps implements its own filters and uses Blender's native curve widget. It runs without a Substance installation or Adobe graph files. [Bitmap to Material Light](https://experienceleague.adobe.com/en/docs/substance-3d-designer/using/substance-graphs/nodes-reference-for-substance-graphs/node-library/material-filters/1-click/bitmap-to-material-light) | [Levels](https://experienceleague.adobe.com/en/docs/substance-3d-designer/using/substance-graphs/nodes-reference-for-substance-graphs/atomic-nodes/levels) | [Curve](https://experienceleague.adobe.com/en/docs/substance-3d-designer/using/substance-graphs/nodes-reference-for-substance-graphs/atomic-nodes/curve)

Cycles in Blender 4.2 reports a maximum of 128 samples per Ambient Occlusion shader evaluation. The mesh AO bake reports that native limit if a higher value is entered.

## Verify

Inspect **Material** under the studio lights and compare the effect of each map with its toggle. In the **Normal** tab, type `6` into **Medium Detail** and verify that the value stays at 6 and the generated normal changes. Use **Open Full Map** to review seams, metallic mask boundaries and high-frequency detail at the actual output resolution. Check the texture dimensions, file placement, relative material paths, and OpenGL normal convention. If you export ORM, verify that its three channels match the corresponding standalone maps. For a repeatable export and Blender readback check, run the fixture from the Git root with Blender 4.2 on PATH. [Integration fixture](../../../tools/art/test_blender_diffuse_maps.py)

```powershell
blender --background --factory-startup --python-exit-code 1 --python tools/art/test_blender_diffuse_maps.py
```
