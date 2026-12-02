# Architecture decision records

Record a decision here when future work must understand why the project chose a durable contract. Examples include persisted data formats, dependency boundaries, authored resource ownership, and source-to-runtime publishing. Keep the current procedures and exact implementation details with their owners.

| Decision | Status | Contract |
| --- | --- | --- |
| [0001 Publish GLB for the Godot runtime](0001-publish-glb-for-godot-runtime.md) | Accepted | Editable art stays in the source tree. Runtime Godot consumes published assets. |
| [0002 Publish versioned character checkpoints](0002-versioned-character-checkpoints.md) | Accepted | SaveStore owns versioned and checksummed character checkpoints. |
| [0003 Share effect definitions with per-use items](0003-share-effect-definitions-with-per-use-items.md) | Accepted | Shared effect definitions carry preset behavior. Each authored use owns its adjustments. |

1. Copy the [ADR template](TEMPLATE.md) to the next available `NNNN-short-title.md`, add it to this index, and link the relevant guide or [execution plan](../plans/README.md). Mark a new proposal **Proposed** while reviewing its trade-offs. Use **Accepted** for an approved choice or an established contract documented from current project evidence.
2. Record the context, rejected alternatives that mattered, consequences for other owners, and the check that demonstrates the decision still holds. Link the ADR from the owning guide and record its change in [the documentation changelog](../CHANGELOG.md).
3. If an accepted decision changes, add a new ADR and mark the earlier one **Superseded** with a link to its replacement. Retain the original rationale and update the index, dependent guides, and verification.

[UK Government Digital Service guide to architecture decisions](https://gds-way.digital.cabinet-office.gov.uk/standards/architecture-decisions.html)
