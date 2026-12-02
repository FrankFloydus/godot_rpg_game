# Resource types agent guide

Read the [project agent guide](../AGENTS.md) and [Workbench and runtime data](../docs/agents/workbench-and-data.md) before changing a schema here. This directory owns reusable `Resource` types. Put configured resource instances beside their scene owner, or in [shared catalogues](../shared/catalogs/) for cross-owner records.

- Follow the authored resource from its exported property through the actual runtime consumer. Keep one source of truth for each tuning value and use the existing Workbench route when present.
- Preserve persistent IDs, typed serialized values, seeded selection order, and legacy restore paths. When adding or removing a record, check its references in scenes, loot and crafting, saves, and any explicit order list.
- An enemy catalogue entry needs family field notes in [Bestiary](../script/catalogs/bestiary.gd) and an intentional [naming pool](../shared/catalogs/encounters/enemy_naming_rules.tres). Key the portrait and scene registration to the same persistent ID. Leave retired IDs reserved. Follow [creature registration](../docs/agents/combat-and-player.md#register-and-verify-a-creature).
- Keep units and eligibility explicit. Verify both the Workbench write path and representative gameplay against the resulting resource. Use scoped seeded checks for balance changes and a prior save for migrations.
- Update [Workbench and runtime data](../docs/agents/workbench-and-data.md) and any other affected agent docs in the same change when adding, changing, or removing a resource, schema contract, data owner, compatibility rule, or tuning workflow.
