# AI Pipeline Workflow

AI Pipeline Workflow adds an image-generation graph to Blender 4.2. The **Generate Image** node sends a prompt, an optional edit image and ordered references to the built-in ImageGen tool in the locally installed Codex CLI. The add-on uses the existing ChatGPT login and its usage limits. Install it as a separate add-on for local use under your own account. [Codex App Server](https://learn.chatgpt.com/docs/app-server)

## Install on Windows

1. Install the Codex CLI for the same Windows account running Blender. Sign in with ChatGPT in a terminal, then use `codex login status` to verify the login. [Codex CLI](https://learn.chatgpt.com/docs/cli)
2. Package the add-on in PowerShell from the checkout root.

   ~~~powershell
   ./dependencies/blender/Pack-AiPipelineWorkflowAddon.ps1
   ~~~

   The script prints the ZIP path. Use the `-OutputPath` option to name a new ZIP when installing an update.
3. In Blender, open **Edit → Preferences → Get Extensions**, choose **Install from Disk** and select the ZIP. Check that **AI Pipeline Workflow** is enabled in **Add-ons**. [Blender add-on installation](https://docs.blender.org/manual/nb/4.2/editors/preferences/extensions.html)

## Generate or revise an image

1. Use the editor-type selector to open **AI Pipeline Workflow**. Select **New**, then add **Add → Image → Generate Image**.
2. Select **Edit Prompt** to write or edit a multiline prompt in a separate Blender **Text Editor** window. Describe the requested output and identify what each image is for.
3. Use **Edit Image** for the single image to revise. Use **Add → Image → Image References** and **Add Reference** to collect material, fit or shape examples. The image picker opens files, **Role** describes each image and the arrows change the top-to-bottom order. Connect the collection to **References** on **Generate Image**. To create a new image from examples, leave **Edit Image** empty.
4. Set **Count** to the number of options to compare. The default is 1. Choose **Generate** to send the prompt and inputs. The node shows progress while Blender stays available. **Cancel** interrupts the active request.
5. For multiple candidates, the add-on builds a numbered review sheet on the **Grid** output. Use **Choose Candidate** to set **Image** to the individual full-resolution result. Use **View Grid** for the comparison and **View Image** to inspect the candidate in a separate **Image Editor** window.

To revise the current result, choose **Use as Input** to pin it as **Edit Image** while keeping the reference collection. Adjust the prompt and choose **Generate** when ready. **Clear Pinned Image** restores the connected edit image, if present. To return to a new generation from the prompt and references alone, clear the pin and disconnect **Edit Image**.

Each candidate is generated independently with the same project guidance and reference roles. An orthographic concept contains one complete asset in each candidate. In **Equipment**, **3D Prop** or **Environment Asset**, **View: Recommended** follows a three-quarter view and crop explicitly requested in the brief. For a new three-quarter **3D Prop**, automatic selection attaches finish references and the prompt supplies the original form. Connect an explicit shape reference when the brief needs one. The **Image** socket references the selected packed Blender image. The **Grid** is for comparison. Use the individual candidate for a revision or a Tripo view. Save the `.blend` to retain the graph, its prompt and its output, or use **Image → Save As** in the Image Editor to export a standalone PNG. The last successful image stays available if a later request fails or is cancelled.

## Use the project context

In the add-on preferences, set **Project Folder** to the checkout root that contains `AGENTS.md` and `docs/`. You can also select the `docs/` folder itself. The project context resolves it to the checkout root.

- **Equipment**, **3D Prop**, **Creature** and **Environment Asset** select relevant project guidance and matching reference files for a modeling concept. The [root image rules](../../../AGENTS.md#ai-pipeline-image-rules) set one orthographic subject on solid opaque black (#000000) by default. An explicit brief can change the background or framing. Set **View** to **Recommended**, **Front**, **Side**, **Back** or **Top** for orthographic framing. With an edit image, **Recommended** keeps that framing. Request one master view first and follow the project's approval workflow before generating the other views. Humanoids use the modeling A-pose, and nonhumanoids use their neutral species rest stance.
- **Tileable Texture** requests one square, seamless diffuse viewed from directly overhead.
- **Custom** uses the prompt and the images you supply.

Use **Subject** and **Material** to guide lookup. When **Material** is blank, a clear material named in the prompt can fill in the selection. The node interprets plate or piastra as steel for plate equipment unless the brief specifies another metal. For Equipment, it uses a textured 3D study from the matching item category and prefers the original diffuse from that same model when it is indexed. For **3D Prop**, brass, copper, gold, silver and pewter have specific native reference roles. **ottone** and **peltro** work in the prompt or Material field. For **Tileable Texture**, fine sand, pebbly coastal sand and fine seabed sediment resolve to different native diffuse references. For Creature, it prioritizes matching anatomy, race and variants from the expanded local catalog and attaches a linked diffuse when one is available. If an Equipment request has zero usable references, attach a suitable image or restore a matching project reference before generating. The resulting Blender image records the filenames of the references submitted with the prompt.

Turn off **Project References** when the appearance test requires an exact set of manually supplied images. The node then sends **Edit Image** and the connected **References** in their given order. The selected workflow still loads the project art guidance. Existing graphs use project-selected images by default.

Each **Generate** reads the [root visual defaults](../../../AGENTS.md#imagegen-visual-defaults) and applicable sections of the [material generation brief](../../../docs/art/material-generation-brief.md) from **Project Folder**. The node combines the request, brief and numbered image roles into one prompt for Codex to forward to ImageGen. Save changes to these rules and generate again to apply them.

Follow the [project image-reference workflow](../../../docs/art/image-reference-workflow.md) for fit, material and shape inputs. For edits, identify the part to change and the proportions, colors and framing to preserve. Check the returned image against the approved references before using it as a production master.

Use single still images loaded from disk, packed images or still images generated in Blender. The request uses the guidance selected for the deliverable and snapshots of the attached images. Saved PNG inputs keep their original bytes. Other supported stills and in-memory edits are sent as PNG snapshots. Codex accepts up to five input images per request, including **Edit Image**. Explicit references take priority in the order you provide them. Project-selected references fill the remaining slots. Identical images occupy one slot, keeping the earlier role. The node reports project references omitted when the slots are full. Each packed output records the submitted art guidance, reference roles and SHA-256 values for the exact PNGs sent.

## Verify the workflow

Use a disposable `.blend` and a Codex account with ImageGen available. Generate one image and open it in the Image Editor. Try multiple candidates, check the review grid and select a full-resolution image on the **Image** output. Try one revision using **Use as Input** and an ordered reference collection. Save and reopen the graph and verify that the packed result still opens. For project artwork, check the selected inputs and result against the project's camera, material and approval rules. [Codex ImageGen](https://learn.chatgpt.com/docs/image-generation)
