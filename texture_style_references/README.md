# Image reference library

Use the [project image-reference workflow](../docs/art/image-reference-workflow.md) to choose inputs for equipment, creatures, environment concepts, and tileable textures. The [equipment texture style guide](../docs/art/equipment-texture-style.md) defines the common diffuse-first finish.

The [approved Boneworn glove](../source_assets/creatures/races/boneworn/equipment/hands/long_leather_glove/references/orthographic_concept/README.md) and [approved iron helmet](../source_assets/creatures/races/boneworn/base_race/references/equipment_concepts/iron_helmet/spartan_concept/README.md) are project-owned leather and iron examples. Keep each approved master, its source inputs and its recipe with the asset owner in [source_assets](../source_assets/README.md).

Use the [approved plate finish studies](../source_assets/equipment/shared/references/plate_finish/README.md) to calibrate a new metal finish on the same cuirass. The base plate controls construction and camera. Each metal uses its own material sources.

The `exec-*.png` files in this directory are retained comparison images. For an approved asset master and its input history, use the reference folder linked from the owning asset.

The optional [categorized Skyrim PNG library](../docs/art/skyrim-reference-library.md) covers item materials, creature silhouettes and diffuse maps, environmental surfaces, and native mesh shape studies. The category folders contain PNG media. The manifests stay in `docs/art/references/`. The agent uses the [reference selector](../tools/art/select_image_references.py) for routine work and restores missing PNGs from the owner's installed copy when needed. Use original artwork in the game.

For equipment, [`skyrim/png/equipment_mesh_views/`](skyrim/png/equipment_mesh_views/) holds **95 orthographic PNGs in 24 item categories**. Pair the appropriate shape study with the matching diffuse under [`skyrim/png/materials/`](skyrim/png/materials/). The [equipment shape catalog](../docs/art/skyrim-reference-library.md#equipment-shapes) explains the crossbow, metal and leather shoulder, and pants coverage and how to restore the local Git-ignored images.

For creatures, [`skyrim/png/creatures/`](skyrim/png/creatures/) holds **111 orthographic studies across ten families** and **28 native diffuse maps**. The [creature catalog](../docs/art/skyrim-reference-library.md#creatures) distinguishes anatomy, race and outfit studies and documents how to restore the expanded set.

Put particle texture examples in [VFX references](../vfx_references/README.md).
