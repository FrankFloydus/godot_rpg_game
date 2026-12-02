# Blender and Tripo authoring dependencies

These dependencies support asset creation. Godot runs from the published resources under `game/`. Use the Blender version required by the source asset and preserve any scene currently open in Blender.

| Dependency | Included in the checkout | Complete the installation |
| --- | --- | --- |
| MCP for Blender 2.2.4 | [Pinned MIT Python server, addon and dependency lock](mcp-for-blender/SOURCE.md) | Install the addon into the Blender version in use and register its server in Codex. |
| UVPackmaster 3.2.0 | [GPL Blender UI and Python source](uvpackmaster-3/uvpackmaster3/) with its [license](uvpackmaster-3/COPYING) | Install the Blender addon and obtain the compatible UVPackmaster 3 engine from the licensed account. Set its location in the addon's preferences. |
| Auto-Rig Pro 3.76.43 | [GPL Python source](auto-rig-pro-source/src/) with its [source license](auto-rig-pro-source/src/LICENSE.txt) and [package notice](auto-rig-pro-source/PACKAGE-LICENSE.txt) | Install the full vendor ZIP from the licensed account. The source copy supports audit and recovery. The installed extension also needs its vendor assets. |
| Tripo Studio MCP | The public endpoint and official setup below | Authorize the user's Tripo Studio account in the browser. The service runs remotely. |

Keep the full Auto-Rig Pro archive, the UVPackmaster engine installer and any license files in personal licensed storage outside the checkout. The addon and engine have separate licenses. [Auto-Rig Pro license](https://www.lucky3d.fr/auto-rig-pro/doc/license.html) · [UVPackmaster addon license](https://superhivemarket.com/products/uvpackmaster/docs) · [UVPackmaster engine downloads](https://uvpackmaster.com/for-blender/downloads/) · [UVPackmaster engine EULA](https://uvpackmaster.com/wp-content/uploads/Downloads/uvpm-engine-EULA-3.0.4.pdf)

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

[MCP for Blender upstream](https://github.com/ahujasid/mcp-for-blender) · [Installing Blender add-ons](https://docs.blender.org/manual/en/4.2/editors/preferences/extensions.html) · [UVPackmaster setup](https://uvpackmaster.com/doc3/blender/3.1.0/10-uvpackmaster-setup/) · [Auto-Rig Pro documentation](https://www.lucky3d.fr/auto-rig-pro/doc/)

## Connect Tripo Studio

Use the [official Tripo Studio skill](https://github.com/Tripo-Developer/Tripo-Studio-MCP) if a Tripo workflow needs it. Its installation command requires Node.js 22.20 or newer. Configure the Studio connector and authorize it with the user's account. Reuse the existing `tripo` entry if it already points to Studio.

```powershell
npx skills add Tripo-Developer/Tripo-Studio-MCP --skill tripo-studio-mcp -a codex
codex mcp add tripo --url https://msapi.tripo3d.ai/mcp --oauth-client-id studio-codex
codex mcp login tripo
```

Verify access with a read-only list of models or tasks. A new generation or retry can use credits. Studio's web retry allowances apply on the web. Keep tokens and account-specific download links outside the repository. [Tripo Studio MCP guide](https://www.tripo3d.ai/product-doc/mcp/mcp-guide)
