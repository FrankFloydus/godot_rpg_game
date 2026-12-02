# ADR 0003 — Share effect definitions with per-use items

## Status

Accepted. This record documents the existing authoring and runtime policy.

## Context

Abilities, projectile impact actions, and cards can apply the same gameplay effect with different strength, lifetime, or eligibility. Authors need a common source for the effect's behavior and presentation and a local source for the tuning of each application. Workbench must preserve that ownership when an author follows a reference, edits a row, or saves a record.

## Decision

- Use a reusable Magic Effect (`EffectDefinition`) for the stable ID, archetype, behavior, presentation, and applicable defaults. Link the authored resource from each consumer. Rime Seal and Rime Seal Bolt both point to the shared Chilled resource. [Magic Effect schema](../../game/data/combat/effect_definition.gd) · [Rime Seal](../../game/scenes/items/cards/definitions/rime_seal.tres) · [Rime Seal Bolt](../../game/shared/combat/abilities/rime_seal_bolt.tres) · [Chilled](../../game/shared/combat/effects/chilled.tres)
- Store each Effect Item (`EffectApplication`) inline as an ordered row on its owning ability, impact action, or card. The row links the definition and supplies any supported local magnitude, duration, area, scaling, chance, and conditions. Each parent enforces the archetypes and settings its runtime supports. [Effect Item](../../game/data/combat/effect_application.gd) · [Ability](../../game/data/combat/ability_definition.gd) · [Impact action](../../game/data/combat/ability_impact_action.gd) · [Card](../../game/data/equipment/card_definition.gd)
- Save a changed Effect Item on its owning record. Use **Edit shared effect** to open and save the linked definition, and **Used by** to inspect discovered consumers. Workbench checks saved dependents when a shared definition changes its archetype, damage type, or chance, and rejects edits that introduce an incompatibility. [Authoring workflow](../workbench/workbench-and-data.md#author-status-effects) · [Save validation](../../game/addons/rpg_workbench/workbench_validation.gd)

## Consequences

A row change applies to one use. A shared definition can update every referencing use where its behavior or defaults apply. Check those consumers before changing a shared field. Parent schemas let Workbench reject combinations that the consumer cannot execute. Runtime compatibility paths preserve older on-hit links and damage settings on existing records.

## Verification

- Check shared resource identity, **Used by** links, row editing and order, and isolated save and reload. The same fixture exercises a live card cast and staff hit in Training Ground and flat projectile damage across weapon damage values. Run at a fixed 60 Hz. [Effect Item authoring fixture](../../game/tests/effect_item_authoring.gd)
- Check local overrides, conditions, and legacy on-hit links. [Ability effect applications fixture](../../game/tests/ability_effect_applications.gd)
- Check typed and legacy impact damage and hazard timing. [Ability impact actions fixture](../../game/tests/ability_impact_actions.gd)
- Check incompatibilities in saved effect references, including impact items and target conditions. [Workbench validation fixture](../../game/tests/workbench_validation.gd)
