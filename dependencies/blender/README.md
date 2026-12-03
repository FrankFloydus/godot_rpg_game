# Blender and Tripo authoring dependencies

These dependencies support asset creation. Godot runs from the published resources under `game/`. Use the Blender version required by the source asset and preserve any scene currently open in Blender.

| Dependency | Included in the checkout | Complete the installation |
| --- | --- | --- |
| MCP for Blender 2.2.4 | [Pinned MIT Python server, addon and dependency lock](mcp-for-blender/SOURCE.md) | Install the addon into the Blender version in use and register its server in Codex. |
| UVPackmaster 3.2.0 | [GPL Blender UI and Python source](uvpackmaster-3/uvpackmaster3/) with its [license](uvpackmaster-3/COPYING) | Install the Blender addon and obtain the compatible UVPackmaster 3 engine from the licensed account. Set its location in the addon's preferences. |
| Auto-Rig Pro 3.76.43 | [GPL Python source](auto-rig-pro-source/src/) with its [source license](auto-rig-pro-source/src/LICENSE.txt) and [package notice](auto-rig-pro-source/PACKAGE-LICENSE.txt) | Install the full vendor ZIP from the licensed account. The source copy supports audit and recovery. The installed extension also needs its vendor assets. |
| MACHIN3tools 1.10.1 DeusEx | Reinstall from the owner's private Blender profile archive or original vendor ZIP. | Confirm its menus and pies load in Blender 4.2. [Vendor installation guide](https://machin3.io/MACHIN3tools/docs/installation/) |
| Zen UV 4.5.2.14 | Reinstall from the owner's private Blender profile archive or original vendor ZIP. | Check its UV Editor panel and a test unwrap. Install the matching Zen UV Core separately when using Stack. [Zen UV installation guide](https://zenmastersteam.github.io/Zen-UV/latest/installation/) |
| RPG Diffuse Maps 1.3.0 | [Project add-on source and usage](rpg_diffuse_maps/README.md). | Package the source and install it in Blender 4.2. Verify the map previews and Studio Lighting on a disposable mesh. Install the [Painter companion](../substance_painter/README.md#install-on-windows) when returning textures from Substance 3D Painter. |
| AI Pipeline Workflow 0.3.3 | [Project add-on source and usage](ai_pipeline_workflow/README.md). | Package and install the add-on in Blender 4.2. Verify the local Codex ChatGPT login, set the project folder for art context and try one image request from Blender. |
| Tripo Studio MCP | The public endpoint and official setup below | Authorize the user's Tripo Studio account in the browser. The service runs remotely. |

Keep the full Auto-Rig Pro archive, the UVPackmaster engine installer and any license files in personal licensed storage outside the checkout. The addon and engine have separate licenses. [Auto-Rig Pro license](https://www.lucky3d.fr/auto-rig-pro/doc/license.html) · [UVPackmaster addon license](https://superhivemarket.com/products/uvpackmaster/docs) · [UVPackmaster engine downloads](https://uvpackmaster.com/for-blender/downloads/) · [UVPackmaster engine EULA](https://uvpackmaster.com/wp-content/uploads/Downloads/uvpm-engine-EULA-3.0.4.pdf)

## Restore the owner's Blender 4.2 profile after cloning

1. Install Blender 4.2 LTS on the new Windows machine. Transfer the owner-provided `blender-4.2-profile.zip` privately to `dependencies/blender/private/` or give the installer its path. This archive contains the restored `userpref.blend`, `startup.blend`, custom presets, and the enabled local add-on packages, including the installed MACHIN3tools DeusEx and Zen UV versions. The `private/` folder is Git-ignored. Keep backups that contain personal settings or licensed packages in private storage.
2. Save open work and close Blender on the destination. From the Git root run the command below with Python 3.10 or later. The installer stages and checks the archive before changing the profile and backs up any existing destination profile beside it. Apply the 4.2 profile to Blender 4.2 on Windows. [Blender user directories and portable installation](https://docs.blender.org/manual/en/4.2/advanced/blender_directory_layout.html)

```powershell
python -B ./dependencies/blender/blender_profile.py install ./dependencies/blender/private/blender-4.2-profile.zip
```

3. Open Blender normally and verify the theme, keymap, enabled add-ons and custom presets. Check MACHIN3tools and Zen UV in the viewport or UV Editor. Reconnect MCP in Codex for this checkout, confirm the new machine's UVPackmaster engine path, and complete any sign-in or license activation required by the owning tools. Local asset-library, executable and project paths in the restored profile may need to be pointed at their corresponding locations on the new machine. Use the setup steps below for missing packages, including the project add-on **RPG Diffuse Maps**.

To refresh the private bundle, save Blender preferences and capture the enabled module names as a JSON list from `bpy.context.preferences.addons.keys()`. Run `python -B ./dependencies/blender/blender_profile.py export <new-private-zip> --addon-list <private-json>`. Review what the exporter reports as supplied by Blender or installed separately.

## Set up Blender on a new Windows machine

1. Inspect the installed Blender version. Reuse an existing compatible and working addon. Obtain `uv` from its official installer if the terminal cannot find it.
2. From the Git root, use the commands below for MCP for Blender if its addon and connector are absent. Resolve the real Blender scripts/addons folder for the Blender version being set up. The example uses Blender 4.2.

```powershell
$mcpSource = (Resolve-Path 'dependencies/blender/mcp-for-blender').Path
$blenderAddons = Join-Path $env:APPDATA 'Blender Foundation/Blender/4.2/scripts/addons'
uv run --locked --project $mcpSource python -X utf8 -c "from blender_mcp.server import main; main()" install-addon --addons-dir $blenderAddons
codex mcp add blender -- uv run --locked --project $mcpSource mcp-for-blender
```

3. In Blender, enable **MCP for Blender** in Preferences, then start the server from its viewport sidebar panel. Open a new Codex session and use a scene-info read to verify the intended Blender instance. Keep the existing connector if it already reaches that instance.
4. Package the vendored UV add-on with the command below, then install the ZIP using **Preferences → Get Extensions → Install from Disk**. Enable **UVPackmaster3**. Point the addon to the separately installed compatible engine and run a test pack on a disposable mesh. Use the vendor bundle for a different version if the source asset calls for it.

```powershell
./dependencies/blender/Pack-UVPackmasterAddon.ps1
```

5. Install the full **Auto-Rig Pro** ZIP through **Install from Disk** and enable it. Check its panel and open the intended rig without saving changes for the initial verification. The specimen source tree can inform debugging of that version.
6. If the private profile archive is unavailable, install the owner's **MACHIN3tools DeusEx** and **Zen UV** vendor ZIPs via **Install from Disk**. Enable both and verify a normal operation from each in Blender. [MACHIN3tools vendor download](https://machin3.gumroad.com/l/MACHIN3tools) · [Zen UV vendor download](https://superhivemarket.com/products/zen-uv)

7. On a new clone, package RPG Diffuse Maps from the Git root. Install the printed ZIP from **Preferences > Get Extensions > Install from Disk**. Enable **RPG Diffuse Maps** in **Add-ons** and save preferences. Select a test mesh with a UV-aligned diffuse. Open **Diffuse Maps** in the 3D View sidebar and verify **Generate Maps**, the five map tabs, **Open Full Map**, and the three lights under **Studio Lighting**. [RPG Diffuse Maps guide](rpg_diffuse_maps/README.md)

```powershell
./dependencies/blender/Pack-RpgDiffuseMapsAddon.ps1
```

8. For the AI node editor, follow the [AI Pipeline Workflow installation guide](ai_pipeline_workflow/README.md#install-on-windows). Install it as a separate Blender add-on and confirm that **AI Pipeline Workflow** appears in the editor-type selector. Point **Project Folder** at this checkout to use its art guidance and references.

[MCP for Blender upstream](https://github.com/ahujasid/mcp-for-blender) · [Installing Blender add-ons](https://docs.blender.org/manual/en/4.2/editors/preferences/extensions.html) · [UVPackmaster setup](https://uvpackmaster.com/doc3/blender/3.1.0/10-uvpackmaster-setup/) · [Auto-Rig Pro documentation](https://www.lucky3d.fr/auto-rig-pro/doc/)

## Connect Tripo Studio

Use the [official Tripo Studio skill](https://github.com/Tripo-Developer/Tripo-Studio-MCP) if a Tripo workflow needs it. Its installation command requires Node.js 22.20 or newer. Configure the Studio connector and authorize it with the user's account. Reuse the existing `tripo` entry if it already points to Studio.

```powershell
npx skills add Tripo-Developer/Tripo-Studio-MCP --skill tripo-studio-mcp -a codex
codex mcp add tripo --url https://msapi.tripo3d.ai/mcp --oauth-client-id studio-codex
codex mcp login tripo
```

Verify access with a read-only list of models or tasks. A new generation or retry can use credits. Studio's web retry allowances apply on the web. Keep tokens and account-specific download links outside the repository. [Tripo Studio MCP guide](https://www.tripo3d.ai/product-doc/mcp/mcp-guide)
