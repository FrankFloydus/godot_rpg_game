# ADR 0002 — Publish versioned character checkpoints

## Status

Accepted. This record documents the existing checkpoint policy.

## Context

A character must be able to resume from an earlier usable save after a damaged write. The title must preserve a slot whose data needs a newer reader or whose inventory cannot be restored. Older gameplay payloads also need to survive changes to item balance, inventory layouts, and the enemy roster. These recovery cases involve both the checkpoint format and the systems that own the saved data. [Campaign and saves](../campaign/campaign-and-saves.md)

## Decision

Use `SaveStore` as the owner of checkpoint file framing, validation, publication, and recovery. Main assembles the campaign state. `CharacterSlots` maps each slot to its own directory under `user://checkpoints`. Window preferences use their separate settings file. [SaveStore](../../game/script/save/save_store.gd) · [CharacterSlots](../../game/script/save/character_slots.gd) · [Main](../../game/scenes/game/main.gd) · [WindowPreferences](../../game/script/services/window_preferences.gd)

Write each checkpoint as a new `RPGSAVE 1` generation with a sequence and nonce in its filename. Store a bounded JSON object and a SHA-256 digest of the version line, generation filename line, and payload. Serialize in-process writers, flush a temporary file in the slot directory, verify its bytes, rename to the final name, and verify the published bytes. After publication, prune older supported healthy generations beyond the newest three. [Checkpoint format](../campaign/campaign-and-saves.md#checkpoint-format-and-failure-handling)

Scan generations newest first. A damaged generation is skipped so a prior supported checkpoint can be read. A generation with a matching filename and checksum and an unsupported header stops the scan when encountered before a supported generation. The read yields no checkpoint and an attempted write to that slot returns `ERR_FILE_UNRECOGNIZED`. Keep gameplay payload migration in the systems that own the data. Use documented defaults for added fields and retain stable IDs for records that persist across releases. [SaveStore](../../game/script/save/save_store.gd) · [Save compatibility](../campaign/campaign-and-saves.md#compatibility-with-retired-areas)

## Consequences

The previous usable generations support recovery, and inventory validation can reject a decoded payload before a character session begins. File format changes and gameplay payload changes each need compatibility checks at their own boundary. Format validation can succeed on a checkpoint whose inventory layout the game rejects.

## Verification

Run the following from the Git root with the supported Godot console executable.

~~~powershell
godot --headless --path game --script res://tests/integration.gd
godot --headless --path game --script res://tests/character_progression.gd
~~~

The campaign fixture uses isolated slot and preferences paths. It covers slot isolation, legacy gameplay payloads, and checksummed checkpoints with invalid inventory while verifying that rejection preserves the original checkpoint. The progression fixture checks a write and load through SaveStore. Dedicated fixtures are still needed for checksum failure and fallback, refusal to overwrite a newer format, and generation pruning. [Campaign integration](../../game/tests/integration.gd) · [Character progression](../../game/tests/character_progression.gd) · [Current coverage gaps](../project/project-audit.md)
