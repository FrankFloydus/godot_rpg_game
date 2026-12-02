# Task briefs and execution plans

## Write a task brief

Before implementing or delegating a change, identify the result and how to observe it. Put a short brief in the task prompt, issue, or handoff. For read-only work, use the same fields and specify the evidence to return.

| Field | What to write |
| --- | --- |
| Outcome | What the player, designer, or maintainer should see or be able to do. |
| Owner | Who makes the change and which scene, resource, source asset, or service owns the behavior. |
| Scope | The files or domain the assignee may edit, plus any dependencies or compatibility requirements that matter. |
| Acceptance | The entry point, scenario, and expected result. Include the relevant command or visual comparison when it helps reproduce the check. |

For example, “Have `rpg_workbench` adjust an existing ability's inline Effect Item. Edit the owning ability resource and verify that Workbench saves and reloads the new value and that the live ability applies it. Check that the shared effect and other consumers retain their original values.” Use the [Workbench guide](../workbench/workbench-and-data.md) and [Effect Item fixture](../../game/tests/effect_item_authoring.gd) to choose the exact records and checks.

## Keep a versioned plan when work spans milestones

Use the [execution plan template](TEMPLATE.md) for a migration, a risky change across owners, or work that will take more than one session. Save it as `YYYY-MM-DD-short-feature.md` under [active/](active/). Link the owner guides and write the first reproducible milestone before the work starts.

Update the plan as each milestone is verified. Record the observed baseline, decisions, unexpected findings, executed checks, and any open blocker. Leave enough context for another agent to resume from the checkout. Move the plan to [completed/](completed/) after the acceptance criteria are met and the owner guides are current. Record new, changed, or moved plans in [the documentation changelog](../CHANGELOG.md). Link any durable architectural choices to [the decision register](../decisions/README.md).

[OpenAI example of versioned execution plans](https://developers.openai.com/cookbook/articles/codex_exec_plans) · [DORA on independently verifiable work in small batches](https://dora.dev/capabilities/working-in-small-batches/)
