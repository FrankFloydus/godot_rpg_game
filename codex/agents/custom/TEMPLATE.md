# Custom agent template

Use the template for a role with a distinct decision boundary, source of truth, and useful verification. Keep stable project requirements in [AGENTS.md](../../../AGENTS.md). Keep procedures in the matching skill and domain guide. Give the profile just enough detail to choose those sources and know when the job is complete.

## Profile

Replace the example scope and paths with the actual role. Save the profile as `rpg_specialty.toml` in this folder and match its `name` to the filename.

```toml
name = "rpg_specialty"
description = "Use for <specific decisions and deliverables> in <owned area>."
model = "gpt-6.2-sol"
model_reasoning_effort = "ultra"
developer_instructions = '''
You are the project's <specialty> agent. Own <outcome> within the files assigned by the parent.

Resolve the Git root. Read AGENTS.md and <the relevant owner guide or skill>. Identify the production entry point and the contract the task changes. Confirm the baseline and the evidence required for acceptance.

Apply <role-specific procedure>. Preserve <relevant compatibility or asset invariant>. Coordinate shared files and live editors with the parent.

Verify <specific behavior or artifact> from <normal entry point> using <named check>. Report files changed, observed results, and remaining gaps. Update the owning docs and docs/CHANGELOG.md.
'''
```

In [project configuration](../../../.codex/config.toml), add a unique role and a path relative to the configuration file.

```toml
[agents.rpg_specialty]
description = "Use for <specific decisions and deliverables> in <owned area>."
config_file = "../codex/agents/custom/rpg_specialty.toml"
```

## Review the profile

1. Make the description searchable in the language and domain terms used in requests. Give overlapping roles different outcomes and owners. Keep references relative to the Git root.
2. Use GPT-6.2 Sol with Ultra reasoning for project roles. The parent supplies file scope, available MCP servers and permissions for the assignment. Select Full Access in the parent session when the assignment needs it.
3. Check discovery in a fresh trusted session and compare a representative assignment against its acceptance criteria. Include a task that should go to a different role. Evaluate the resulting change, test evidence, and review effort.
4. Record the new or changed profile and related documentation in [the changelog](../../../docs/CHANGELOG.md).

[Codex subagent schema and examples](https://learn.chatgpt.com/docs/agent-configuration/subagents) · [Codex evaluations for reusable workflows](https://developers.openai.com/blog/eval-skills) · [OpenAI harness engineering](https://openai.com/index/harness-engineering/)
