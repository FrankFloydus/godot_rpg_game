# Original Skyrim equipment reference selection

This selection documents the 56 installed Skyrim SE diffuse maps used in the original two comparison boards. For today's categorized PNGs use the [library index](../skyrim-reference-library.md#equipment-and-item-materials). The [texture manifest](skyrim-textures.csv) maps archive members to their current local PNG paths. The original 56 PNG encodings were preserved during the local reorganization, alongside the exact six comparison boards and detail crops.

## Supplemental leather references

These supplemental maps sit outside the numbered 56-map board set. Their diffuse entries came from `Skyrim - Textures2.bsa`. The bound equipment models were checked in `Skyrim - Meshes0.bsa`. Restore the local PNGs with the [reference library instructions](../skyrim-reference-library.md#restore-the-texture-library).

| In-game item | Diffuse entry and local PNG | Base mip | Useful regions |
| --- | --- | --- | --- |
| Gloves, `000261C1` | `textures/clothes/farmclothes03/glovesm_d.dds` · [Local PNG](../../../texture_style_references/skyrim/png/materials/leather/equipment_plain_leather_gloves.png) | 512 × 512 | The two glove islands lie around x 204–509, y 5–418 and x 4–236, y 171–498. Study painted folds, dark finger webs, cuff compression and muted abrasion. |
| Leather Bracers, `00013921`, male atlas | `textures/armor/studded/studdedarmor_male_body_d.dds` · [Local PNG](../../../texture_style_references/skyrim/png/materials/leather/equipment_leather_bracers_male_atlas.png) | 2048 × 2048 | The principal bracer panel falls around x 691–1237, y 892–1311. Study painted edge wear, subdued stitching and the local contact darkening around fasteners. |
| Leather Bracers, `00013921`, female atlas | `textures/armor/studded/studdedarmorfem01_body_d.dds` · [Local PNG](../../../texture_style_references/skyrim/png/materials/leather/equipment_leather_bracers_female_atlas.png) | 2048 × 2048 | Use the female atlas for a second leather and cuff treatment. |

The pixel ranges are approximate atlas coordinates measured from the top left. Check the original-size image before choosing a tighter crop. Use Gloves as the primary reference for plain leather and add a Bracers crop for cuff construction when relevant. The Iron and Ancient Nord gauntlets in the numbered index provide secondary material samples for armored designs. Follow the project's [Boneworn glove concept workflow](../equipment-texture-style.md#start-a-boneworn-glove-concept).

## ImageGen reference boards

Optional comparison pages and native detail crops live in `texture_style_references/skyrim/png/studies/equipment/`. The [board builder](../../../tools/art/build_skyrim_equipment_boards.py) looks up the original 56 inputs in the shared manifest. Use Pillow 11.0.0 and Segoe UI to reproduce the original two 28-reference boards from the native PNGs. For routine authoring, use the matching material category or approved project reference.

## Extracted diffuse index

| # | Equipment | BSA | Diffuse entry | Base mip | Example NIF using the diffuse slot |
| --- | --- | --- | --- | --- | --- |
| 01 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/iron/m/bootsplate.dds` | 512 × 512 | `meshes/armor/iron/f/boots_0.nif` |
| 02 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/iron/m/cuirassplate.dds` | 2048 × 2048 | `meshes/armor/iron/male/cuirassheavy_0.nif` |
| 03 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/iron/m/gauntletsplate.dds` | 1024 × 1024 | `meshes/armor/iron/f/gauntlets_0.nif` |
| 04 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/iron/m/helmetplate.dds` | 512 × 512 | `meshes/armor/iron/f/helmet.nif` |
| 05 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/iron/m/helmetplate01.dds` | 512 × 512 | `meshes/armor/iron/demohelmet.nif` |
| 06 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/steel/m/steelarmor.dds` | 2048 × 2048 | `meshes/armor/steel/cuirass_0.nif` |
| 07 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/steel/m/steelboot.dds` | 1024 × 1024 | `meshes/armor/steel/boots_0.nif` |
| 08 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/steel/m/steelgauntlets.dds` | 1024 × 1024 | `meshes/armor/steel/gauntlets_0.nif` |
| 09 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/steel/m/steelhelmetheavy.dds` | 1024 × 1024 | `meshes/armor/steel/helmet_0.nif` |
| 10 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/steel/m/steelhelmetlite.dds` | 1024 × 1024 | `meshes/armor/steel/helmetlight_0.nif` |
| 11 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/draugr/maledraugrarmor.dds` | 2048 × 2048 | `meshes/armor/draugr/draugrarmormale_0.nif` |
| 12 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/draugr/maledraugrboots.dds` | 1024 × 1024 | `meshes/armor/draugr/draugrbootsmale_0.nif` |
| 13 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/draugr/maledraugrgauntlets.dds` | 1024 × 1024 | `meshes/armor/draugr/draugrgauntletsmale_0.nif` |
| 14 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/draugr/maledraugrhelmet.dds` | 1024 × 1024 | `meshes/armor/draugr/draugrhelmorcm_0.nif` |
| 15 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/draugr/femaledraugrhelmet.dds` | 1024 × 1024 | `meshes/armor/draugr/draugrhelmorcf.nif` |
| 16 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/imperial/m/cuirass.dds` | 2048 × 2048 | `meshes/armor/imperial/m/cuirassgnd.nif` |
| 17 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/imperial/m/gauntlets.dds` | 1024 × 1024 | `meshes/armor/imperial/m/gauntletsgnd.nif` |
| 18 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/imperial/m/helmet.dds` | 512 × 512 | `meshes/armor/imperial/f/helmet.nif` |
| 19 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/dwarven/m/dwarvenarmor.dds` | 2048 × 2048 | `meshes/armor/dwarven/dwarvenarmor_0.nif` |
| 20 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/dwarven/m/dwarvenhelmetmale.dds` | 512 × 512 | `meshes/armor/dwarven/dwarvenhelmet_0.nif` |
| 21 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/hide/m/cuirassheavy.dds` | 2048 × 2048 | `meshes/armor/hide/m/cuirassheavy_0.nif` |
| 22 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/hide/m/helmetlight.dds` | 512 × 512 | `meshes/armor/hide/f/helmetlight.nif` |
| 23 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/ebonyarmor/m/ebonyarmorbodym.dds` | 2048 × 2048 | `meshes/armor/ebony/m/cuirass_0.nif` |
| 24 | Armor | `Skyrim - Textures2.bsa` | `textures/armor/ebonyarmor/m/ebonyarmorhelmetm.dds` | 512 × 512 | `meshes/armor/ebony/m/helmet_0.nif` |
| 25 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/iron/ironshieldheavy.dds` | 1024 × 1024 | `meshes/armor/iron/shieldheavy.nif` |
| 26 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/iron/shield.dds` | 2048 × 1024 | `meshes/armor/iron/shield.nif` |
| 27 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/steel/steelshield.dds` | 2048 × 2048 | `meshes/armor/steel/shield.nif` |
| 28 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/dwarven/dwarvenshield.dds` | 2048 × 2048 | `meshes/armor/dwarven/dwarvenshield.nif` |
| 29 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/imperial/imperialshield.dds` | 1024 × 1024 | `meshes/armor/imperial/imperialshield.nif` |
| 30 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/imperial/imperialshieldtrooper.dds` | 1024 × 1024 | `meshes/armor/imperial/imperialshieldtrooper.nif` |
| 31 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/hide/hideshield.dds` | 1024 × 1024 | `meshes/armor/hide/hideshield.nif` |
| 32 | Shield | `Skyrim - Textures2.bsa` | `textures/armor/orcish/orcshield.dds` | 1024 × 1024 | `meshes/armor/orcish/orcishshield.nif` |
| 33 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironbattleaxe.dds` | 2048 × 1024 | `meshes/weapons/iron/ironbattleaxe.nif` |
| 34 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironbow.dds` | 2048 × 1024 | `meshes/weapons/iron/ironbow.nif` |
| 35 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironclaymore.dds` | 2048 × 1024 | `meshes/weapons/iron/ironclaymore.nif` |
| 36 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/irondagger.dds` | 2048 × 2048 | `meshes/weapons/iron/irondagger.nif` |
| 37 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironlongsword.dds` | 2048 × 1024 | `meshes/weapons/iron/longsword.nif` |
| 38 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironmace.dds` | 2048 × 2048 | `meshes/weapons/iron/ironmace.nif` |
| 39 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironwaraxe.dds` | 2048 × 1024 | `meshes/weapons/iron/waraxe.nif` |
| 40 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/iron/ironwarhammer.dds` | 2048 × 2048 | `meshes/weapons/iron/warhammer.nif` |
| 41 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/draugr/draugrbattleaxe.dds` | 2048 × 2048 | `meshes/weapons/draugr/draugrbattleaxe.nif` |
| 42 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/draugr/draugrbow.dds` | 2048 × 2048 | `meshes/weapons/draugr/draugrbowskinned.nif` |
| 43 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/draugr/draugrsword.dds` | 2048 × 2048 | `meshes/weapons/draugr/draugrsword.nif` |
| 44 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/draugr/draugrhandaxe.dds` | 2048 × 2048 | `meshes/weapons/draugr/draugrhandaxe.nif` |
| 45 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/dwarven/dwarvenbow.dds` | 2048 × 2048 | `meshes/weapons/dwarven/dwarvenbowskinned.nif` |
| 46 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/dwarven/dwarvenmace.dds` | 2048 × 2048 | `meshes/weapons/dwarven/dwarvenmace.nif` |
| 47 | Weapon | `Skyrim - Textures7.bsa` | `textures/weapons/ebony/ebonysword.dds` | 2048 × 2048 | `meshes/weapons/ebony/ebonysword.nif` |
| 48 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelbattleaxe.dds` | 2048 × 2048 | `meshes/weapons/steel/steelbattleaxe.nif` |
| 49 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelbow.dds` | 2048 × 2048 | `meshes/weapons/steel/steelbow.nif` |
| 50 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelclaymore.dds` | 2048 × 2048 | `meshes/weapons/steel/steelgreatsword.nif` |
| 51 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steeldagger.dds` | 2048 × 2048 | `meshes/weapons/steel/steeldagger.nif` |
| 52 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelmace.dds` | 2048 × 2048 | `meshes/weapons/steel/steelmace.nif` |
| 53 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelsword.dds` | 2048 × 2048 | `meshes/weapons/steel/steelsword.nif` |
| 54 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelwaraxe.dds` | 2048 × 2048 | `meshes/weapons/steel/steelwaraxe.nif` |
| 55 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/steel/steelwarhammer.dds` | 2048 × 2048 | `meshes/weapons/steel/steelwarhammer.nif` |
| 56 | Weapon | `Skyrim - Textures8.bsa` | `textures/weapons/staffofmagnus/staffofmagnus.dds` | 2048 × 2048 | `meshes/weapons/staffofmagnus/staffofmagnus.nif` |
