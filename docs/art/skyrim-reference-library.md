# Skyrim reference library

The local authoring library uses the installed Skyrim Special Edition archives. Use it to study material treatment, anatomy, and construction for original assets. The game and repository source control use project-owned art. The extracted or rendered reference PNGs are Git-ignored. The [texture manifest](references/skyrim-textures.csv), [original mesh view manifest](references/skyrim-mesh-views.json), [equipment shape manifest](references/skyrim-equipment-mesh-views.json), and [expanded creature manifest](references/skyrim-creature-mesh-views.json) identify references by source archive member, dimensions, and checksum.

| Local PNG library under `texture_style_references/skyrim/png/` | Files | Use |
| --- | ---: | --- |
| [Item materials](../../texture_style_references/skyrim/png/materials/) | 118 | Equipment and item diffuse atlases by material, including exact PNGs used for earlier approved recipes. |
| [Equipment shapes](../../texture_style_references/skyrim/png/equipment_mesh_views/) | 95 | Native orthographic equipment renders, grouped by 24 item types. |
| [Environment textures](../../texture_style_references/skyrim/png/environment/textures/) | 115 | Native diffuse images for terrain, foliage and architecture, including 94 candidates for tileable texturing and 21 other atlas references. |
| [Creature diffuse and shape](../../texture_style_references/skyrim/png/creatures/) | 139 | 28 native diffuse maps and 111 orthographic studies across ten creature families. |
| [Environment shapes](../../texture_style_references/skyrim/png/environment/shapes/) | 55 | Orthographic shape studies rendered from actual installed NIF geometry and its materials. |
| [Equipment studies](../../texture_style_references/skyrim/png/studies/equipment/) | 8 | Optional comparison boards and material detail crops. |

## Equipment and item materials

Folders include iron, steel, other metals, leather, fur, cloth, wood, bone and horn, gems, glass, ceramics and paper. Full item atlases may mix surfaces. Use the region corresponding to the chosen material or a prepared detail crop.

- For worn **plain leather**, the [Gloves diffuse](../../texture_style_references/skyrim/png/materials/leather/equipment_plain_leather_gloves.png) contains dark fold valleys, muted contact lightening, rich brown midtones and subtle grain. The [original equipment reference index](references/skyrim-equipment-index.md#supplemental-leather-references) documents its source and long-cuff alternatives.
- For **weathered iron**, the [plate crop](../../texture_style_references/skyrim/png/studies/equipment/iron_plate_detail.png) shows broad mottling and edge transitions, and the [rivet crop](../../texture_style_references/skyrim/png/studies/equipment/iron_rivet_detail.png) shows painted contact shadows. Start from the approved project's own finish. Use the crops to calibrate the detail scale.
- For **steel and bronze**, use undecorated native faces as material inputs when the construction is covered by a separate image. The [steel face](../../texture_style_references/skyrim/png/studies/equipment/steel_quiet_face.png) comes from `textures/armor/steel/m/steelarmor.dds`, pixel box `(665, 1500, 830, 1830)`. The [bronze face](../../texture_style_references/skyrim/png/studies/equipment/bronze_quiet_face.png) comes from `textures/armor/dwarven/m/dwarvenarmor.dds`, pixel box `(139, 1249, 307, 1417)`. The node prefers these crops for the corresponding Steel Armor shoulder study and eligible bronze equipment or props when the study files are present.

The prop workflow uses `ingotgold01` for gold, `ingotsilver01` for silver, and the plain metal regions of `dwarvenmace` and `silverware` as native visual analogs for brass and pewter. The native [kettle diffuse](../../texture_style_references/skyrim/png/materials/metal/item_kettle.png) is restored from `Skyrim - Textures3.bsa`, member `textures/clutter/kettle01.dds`. Its painted contact and worn edges guide copper props. The requested copper color comes from the brief or a dedicated image supplied for pigment.

## Equipment shapes

Each category in `equipment_mesh_views/<category>/` contains 960 × 960 PNGs rendered in Blender Workbench from the installed mesh and its native diffuse. Choose the closest category, construction, material and viewing angle. Use the rendered mesh for proportions, panel construction and silhouettes. Pair it with the matching native diffuse for material palette, the scale of painted detail and baked contact where the construction calls for it. The [equipment shape manifest](references/skyrim-equipment-mesh-views.json) records the NIF, resolved diffuse files, camera, and any contextual crop.

The Steel Plate Boots and Steel Plate cuirass have same-asset shape and material references. The texture manifest identifies the cuirass source as `textures/armor/nordplate/nordplatem.dds`. [Steel Plate Boots diffuse](../../texture_style_references/skyrim/png/materials/steel/equipment_steel_plate_boots.png) · [Steel Plate cuirass diffuse](../../texture_style_references/skyrim/png/materials/steel/equipment_steel_plate_cuirass.png) · [Texture manifest](references/skyrim-textures.csv)

| Group | Category folders |
| --- | --- |
| Armor and clothing | `boots`, `chest`, `gloves`, `hat`, `helmet`, `hood`, `pants`, `robe`, `shield`, `shoulders` |
| Jewelry and headpieces | `amulet`, `circlet`, `ring` |
| Weapons and ammunition | `arrow`, `axe`, `battleaxe`, `bow`, `crossbow`, `dagger`, `greatsword`, `mace`, `staff`, `sword`, `warhammer` |

Most categories have four distinct items. Chest and pants have three. The boots folder also includes the Steel Plate Boots from a second angle. Crossbow includes the two distinct handheld meshes and an additional profile. Shoulders are upper-torso details of four metal cuirasses and the Imperial Light leather armor. Each shoulder study describes construction context for a separate item. Use the paired [Steel Armor diffuse](../../texture_style_references/skyrim/png/materials/steel/equipment_steel_armor.png) or [Imperial Light diffuse](../../texture_style_references/skyrim/png/materials/leather/equipment_imperial_light_armor.png) for the corresponding surface. Pants are lower-body details of three native outfits.

### Restore the equipment shape PNGs

Use the installed Skyrim Special Edition `Data` directory, Python with Pillow and lz4, and Blender 4.2 with PyNifly installed. From the repository root, run the [equipment shape restorer](../../tools/art/restore_skyrim_equipment_views.py).

~~~powershell
python tools/art/restore_skyrim_equipment_views.py --data-dir "<Skyrim Special Edition/Data>" --blender "<Blender 4.2/blender.exe>"
~~~

Pass `--category boots` to restore one category, or repeat `--category` to restore a subset. Pass `--pynifly-dir "<path to io_scene_nifly>"` when the add-on is installed outside Blender 4.2's default user add-ons directory. The script runs a separate background Blender, keeps existing valid PNGs, and stores extracted NIF and DDS files in a temporary directory. The local PNGs stay under `texture_style_references/skyrim/png/equipment_mesh_views/` and are excluded from Git.

## Environment textures

The group separates soil, mud, forest floor, grass and moss, snow, ice, sand and gravel, ash, natural rock, masonry and paving, plaster, roofing, timber, bark and foliage. Use `tile_candidate` rows in the manifest to find landscape samples. Check generated tiles in repeat. Foliage cards, trim and surface atlases help match material finish or placement. The collection covers ice and riverbed color. The node uses `coastbeach02` for fine sand, `coastbeach01` for sand with pebbles, and `coastoceanfloor01` for seabed sediment. Skyrim water flow and lookup maps are outside this diffuse selection.

## Environment shapes

Find doors, arches, columns, stairs, bridges, buildings, ruin pieces, timber assemblies, props, rocks and vegetation in the corresponding subfolders. The 800 × 800 images show isolated source meshes from an orthographic three-quarter angle. Use them to understand construction and scale. Produce the requested project asset in its own orthographic camera frame. Pair shape with a separately selected native diffuse as described in the [image reference workflow](image-reference-workflow.md).

## Creatures

`creatures/<family>/silhouette/` contains isolated 720 × 720 orthographic model studies. The new catalog adds 83 studies to the earlier 28. `creatures/<family>/diffuse/` contains native color textures. Across the two catalogs the 111 studies cover 95 distinct silhouette identifiers. The catalog labels reused bodies and outfit or presentation studies. The 14 aquatic references use the installed Fishing add-on.

| Family | Shape studies | Examples |
| --- | ---: | --- |
| Humanoid | 29 | 13 anatomy studies and 16 outfit and NPC studies. Includes Nord, Breton, Imperial, Redguard, Altmer, Dunmer, Bosmer, Orc, Argonian, Khajiit, Dremora, child and elder. |
| Wildlife | 16 | Ground animals with different builds, including bears, deer and wild boar. |
| Aquatic | 14 | Distinct fish models. |
| Arthropod | 13 | Spiders, chaurus, mudcrabs and other segmented anatomy. |
| Undead | 12 | Skeletons, draugr and spectral creatures. |
| Elemental | 9 | Atronachs and other magical body types. |
| Dragon | 8 | Dragon silhouettes and labeled native variants. |
| Construct | 5 | Dwemer automatons and other constructed body types. |
| Avian | 3 | Hawk, Bone Hawk and Chicken. |
| Floating | 2 | Adult netch and netch calf. |

Use the closest anatomy or race as the shape input. Outfit studies can clarify worn proportions and posture cues, and the same base body can appear under different outfits. Keep the requested orthographic camera and modeling pose. Humanoids use the neutral A-pose and other creatures use their own neutral rest stance. Where the catalog connects the shape to a native diffuse, use it for the material. [Creature pose guide](../project/game-guide.md#modeling-reference-views) · [Expanded creature manifest](references/skyrim-creature-mesh-views.json)

### Restore the expanded creature PNGs

Use Python with Pillow and lz4, Blender 4.2 with PyNifly, and the installed Skyrim Special Edition `Data` directory. Run the [creature shape restorer](../../tools/art/restore_skyrim_creature_views.py) from the repository root.

~~~powershell
python tools/art/restore_skyrim_creature_views.py --data-dir "<Skyrim Special Edition/Data>" --blender "<Blender 4.2/blender.exe>"
~~~

Pass `--category` or `--subject` to restore a subset. The restorer reconstructs the expanded catalog using archive members and temporary decoded textures. Keep only the rendered PNGs in the local reference tree. The original 28 studies retain their archive provenance in the [original mesh view manifest](references/skyrim-mesh-views.json).

## Restore the texture library

The owner can restore the native diffuse PNGs listed in the texture manifest from a Skyrim Special Edition installation. Use Python with Pillow and lz4 available. Run from the repository root with the installed game's `Data` path.

~~~powershell
python tools/art/restore_skyrim_reference_textures.py --data-dir "<Skyrim Special Edition/Data>"
~~~

The [restore command](../../tools/art/restore_skyrim_reference_textures.py) reads BSA members and decodes each top mip directly to PNG. It checks hashes and avoids overwriting existing different files. The archive retains the source DDS. No extracted DDS or NIF is needed in the media folders. The view and study PNGs can travel as a local reference copy. Use the [mesh provenance manifest](references/skyrim-mesh-views.json) to identify the source models if a new render is needed. The [board and crop builder](../../tools/art/build_skyrim_equipment_boards.py) can regenerate the comparison sheets and the native iron, steel and bronze crops from the local PNGs.
