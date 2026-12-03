# RPG Painter Bridge

RPG Painter Bridge connects Blender 4.2 with Substance 3D Painter 11.0.3. A saved Blender asset supplies one evaluated mesh and its active UV atlas. Painter builds a project with an editable **Blender Base** fill layer. Returned textures are available for review on the original mesh in Blender.

## Install on Windows

1. Install [RPG Diffuse Maps](../blender/rpg_diffuse_maps/README.md#install-on-another-pc) 1.3.0 in Blender 4.2.
2. Run the installer from the repository root in PowerShell.

   ~~~powershell
   ./dependencies/substance_painter/Install-RpgPainterBridge.ps1
   ~~~

   The installer resolves the Windows Documents known folder, including redirected Documents locations. It installs the package under `plugins/rpg_painter_bridge` and the automatic launcher under `startup/rpg_painter_bridge_startup.py`, both inside `Documents/Adobe/Adobe Substance 3D Painter/python`. It prints the installed package path. For an alternate Painter profile, point `-PainterPythonRoot` at its `python` directory. Use `-WhatIf` to check the destination.

3. Open Substance 3D Painter normally. **RPG Diffuse Maps** appears in the main menu once the companion starts. If Painter is already running, refresh the plugin list and enable **rpg_painter_bridge** under **Python**, or reopen Painter. Use that Python menu to disable the bridge for the current session or reload it after updating. [Adobe Python menus](https://experienceleague.adobe.com/en/docs/substance-3d-painter/using/interface/main-menu/plugins-menu) · [Adobe Python plugin locations](https://experienceleague.adobe.com/en/docs/substance-3d-dev/painter-python/tutorials/load-external-python-plugins)

## Send an asset to Painter

1. Save the Blender asset and select its mesh in Object Mode. Confirm the active material and atlas under **Diffuse Maps**. All faces in the evaluated mesh must use the material served by this atlas.
2. Under **Diffuse Maps > Painter Bridge**, choose **Send to Substance Painter**. Set **Painter Resolution** to a supported power of two such as 2048. Enter 0 to use Blender's **Save Resolution** when it is a square power of two. The bridge records the FBX, Base Color, normal, roughness, metallic and occlusion alongside the asset.
3. With the companion enabled, Painter receives the local request and creates or opens the asset's `.spp`. If Painter was closed when you sent, the request waits for the companion to start. Use **Refresh Painter Status** in Blender to check a request or **RPG Diffuse Maps > Process Blender Requests** in Painter to process it when ready. Check the texture set and **Blender Base** after the project opens, then add paint and effect layers above it. For an open project with unsaved edits, save the work in Painter before it processes a pending request.

Sending the same mesh and UV layout again can update **Blender Base** while preserving the upper layers. A different evaluated mesh or UV layout needs a new Painter project so existing strokes stay paired with the surface they were painted on. Set a distinct **Filename Prefix** in Blender's **Output Settings** for such a handoff. [Adobe project API](https://experienceleague.adobe.com/en/docs/substance-3d-dev/painter-python/api/substancepainter-package/project) · [Adobe fill layer API](https://experienceleague.adobe.com/en/docs/substance-3d-dev/painter-python/api/substancepainter-package/layerstack-module/layers-and-effects/fill)

## Return maps to Blender

1. In Painter, use **RPG Diffuse Maps > Send Maps to Blender** on the linked project. Save the `.spp` normally to keep changes to the editable layers.
2. In Blender, select the same asset and choose **Load Painter Preview** under **Painter Bridge**. Compare the returned texture set under **Studio Lighting**.
3. When the result is approved, use **Apply Painter Maps** to assign the versioned images to the material. Save the `.blend` to keep the assignment. Publish the approved runtime assets through the [Godot GLB workflow](../../docs/art/world-and-assets.md#publish-creature-and-equipment-glbs).

Painter exports Base Color as sRGB. Treat the OpenGL `+Y` normal and the scalar channels as data. The bridge sends AO as a fill channel and returns the authored AO channel. Painter can still bake geometry AO into its mesh maps for smart masks. Importing the same occlusion into both would compound it when an export preset uses Painter's combined AO. [Painter AO channels](https://experienceleague.adobe.com/en/docs/substance-3d-painter/using/painting/advanced-channel-painting/ambient-occlusion-painting) · [Painter output maps](https://experienceleague.adobe.com/en/docs/substance-3d-painter/using/export/export-window/output-templates)

## Files and verification

The asset's `painter/<prefix>/` directory owns the `.spp`, versioned FBX and PNG inputs, and versioned return textures. Keep the approved return alongside the project if the Blender material links to it. The local queue lives under `%LOCALAPPDATA%/GodotRPGGame/PainterBridge/v1`. The source UVs and original maps are preserved through the handoff.

Verify one round trip with a single-material fixture such as the Boneworn Spartan Iron Helmet. Send at 2K, check that Painter's base layer aligns on the seams and shows the normal in the expected direction, then add one identifiable paint stroke above it. Return the result and find that stroke under Blender's studio lighting. Re-send the unchanged base and check that the upper layer survives. Check the source files and the links to the versioned return before applying it.

Run the [Blender bridge regression](../../tools/art/test_blender_painter_bridge.py) from the Git root to verify the mailbox, asset-relative map links, temporary preview, saved material, and rejection of changed UVs. The fixture uses a temporary Blender project and substitutes a return package. For a live Painter check, also exercise project creation, layer edits, and return export through the menus above.

~~~powershell
blender --background --factory-startup --python-exit-code 1 --python tools/art/test_blender_painter_bridge.py
~~~
