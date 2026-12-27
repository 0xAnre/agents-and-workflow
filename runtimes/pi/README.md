# Pi runtime adapter

The workflow in `templates/.agents/` is runtime-independent. This adapter is the only place that knows about Pi: how a role becomes an agent definition, which model it runs, and how a slot is launched.

```text
setup.sh                     installer: writes documents, worktrees, runtime state
agents/coder.template.md     one per slot, bound to that slot's worktree
agents/tester.template.md    one, read-only, bound to its verification checkout
agents/reviewer.template.md  Reviewer 1 and optional Reviewer 2, read-only, canonical checkout
agents/principal-engineer.template.md
config/orchestrator.template.md  appended system prompt for the Orchestrator session
config/adapter.template.md       generated .agents/runtimes/pi.md (slot inventory)
config/*.example.json            user-level and project-level settings/models/T3 examples — never installed
```

## Role → definition

| Role | Definition | `cwd` | Tool set |
| --- | --- | --- | --- |
| Tech Lead | the user's designated session plus `TECH_LEAD.md` | project root (anywhere with repository access) | whatever the user grants |
| Orchestrator | the designated session plus `.pi/orchestrator.md` | project root | whatever the user grants |
| Coder | `coder-1` … `coder-N` | that slot's worktree | `read,bash,edit,write` |
| Tester | `tester` | its own detached verification checkout | `read,bash` (read-only) |
| Reviewer | `reviewer` (Reviewer 1); optional `reviewer-2` (Reviewer 2) | project root | `read,bash` (read-only) |
| Principal Engineer | `principal-engineer` | project root | `read,bash` |

The Tech Lead has no generated definition or role instance: the installer copies the versioned `TECH_LEAD.md` contract to the project root and `--verify` checks it matches. It and the Orchestrator are separate designated sessions; they exchange explicit, correlated replies as described in the generated adapter, not through the Orchestrator's internal `subagent`/`delegate_task` launches. Neither installation nor tool access grants project GO, task GO or merge authority.

Coder definitions also deny the subagent tools: a Coder does not delegate its own task. The Tester, Reviewer 1, optional Reviewer 2 and Principal Engineer deny `edit` and `write` at the tool level as well as in prose.

## Delegation modes

The adapter supports two launch modes; `subagent` is the default and `t3` is optional.

- **`subagent`** uses Pi's native `subagent` tool with a definition name. The definition's `cwd:` is applied, its `tools`/`deny-tools` frontmatter bounds the tool surface, and the call returns when the child finishes. This is the only mode `--verify` can check, because its guarantees are in generated files.
- **`t3`** uses an asynchronous T3 Code `delegate_task` against role-specific Pi provider instances: `<prefix>_coder_<n>`, `<prefix>_tester`, `<prefix>_reviewer` (Reviewer 1), optional `<prefix>_reviewer_2` (Reviewer 2) and `<prefix>_orchestrator`, where `<prefix>` is derived from the project name. Each Coder, Tester and Reviewer instance appends its role definition with `--append-system-prompt` and allows only that role's tools; the Orchestrator instance appends only the Orchestrator prompt. A role child therefore has no agent-launching tool in its configured surface.

Select `t3` only after creating all instances from `config/t3-provider.example.json` in `~/.t3/userdata/settings.json`. The installer writes none of them and `--verify` cannot attest to them; the probe is one throwaway child reporting its role and tool surface. In `t3` mode the definition's `cwd:` is not applied (the child starts in the parent's checkout), so the brief must require a first `cd` to the slot or Tester checkout.

The full mechanics are generated into the project's adapter from `config/adapter.template.md`.

## Pull request previews

The generated adapter does not assume a hosted preview. Its `Pull request previews` section points to the project's tracked preview policy and provider mechanics: URL pattern, publish/refresh command or event-driven workflow, verification, isolation checks, access model, retention owner and cleanup commands. A project that declares hosted previews records them in tracked `AGENTS.md` or documentation it links; otherwise local-run preview evidence applies. Provider credentials belong in the project's secret store and never in generated files or the repository.

The Tester does not run in a Coder slot and does not share the canonical checkout: the installer creates one detached verification checkout beside the slots (`<worktree root>/tester`). The Tester fetches the task branch there and detaches to the exact head under test, so it can reach any PR head without moving another agent's worktree. Build artifacts and a detached HEAD in that checkout are expected.

## Frontmatter fields, and why

| Field | Value | Reason |
| --- | --- | --- |
| `cwd` | slot worktree / verification checkout / project root | the child starts where its work belongs in `subagent` mode; `t3` mode starts it in the parent's checkout and requires a first `cd` |
| `model`, `thinking` | from `--model` / `--thinking` | a pin, not an inherited accident |
| `allow-model-override` | `false` when pinned | the parent cannot quietly re-point a role |
| `mode: background` | background | Coders, Tester and Reviewer run without stealing the terminal |
| `auto-exit: true` | automatic | the child exits and returns its report instead of waiting for a human |
| `tools` / `deny-tools` | see table above | read-only verification and review, non-delegating Coders |
| `session-mode: standalone` | fresh context | a child gets a self-contained brief, not a copy of the parent's chat |
| `report-context-usage` | `false` | keeps the report about the task |

Pins are optional. Without `--model` the definition carries a comment instead of a `model:` line and the role inherits the session's model; that is a visible choice in the file, not a silent default. Reviewer 2 is generated only when `--reviewer2-model` or `--reviewer2-thinking` is supplied; otherwise Reviewer 1 is the only Reviewer route.

## Placeholders

`setup.sh` substitutes these from its own variables — no templating engine, so the installer stays a single bash file:

| Placeholder | Meaning |
| --- | --- |
| `{{PROJECT_NAME}}`, `{{PROJECT_ROOT}}`, `{{BASE_BRANCH}}` | target project identity |
| `{{CODER_COUNT}}`, `{{WORKTREE_ROOT}}`, `{{BRANCH_PREFIX}}` | slot configuration |
| `{{AGENT_NAME}}`, `{{CODER_INDEX}}`, `{{WORKTREE_PATH}}`, `{{RESIDENT_BRANCH}}` | per-slot identity |
| `{{REVIEWER_AGENT_NAME}}` | generated Reviewer definition name (`reviewer` or `reviewer-2`) |
| `{{OTHER_CHECKOUTS}}` | the checkouts this role must not touch |
| `{{TESTER_WORKTREE}}` | the Tester's detached verification checkout |
| `{{MODEL_BLOCK}}` | the pin lines, or the "not pinned" comment |
| `{{IDENTITY_BLOCK}}` | the Reviewer's GitHub identity instructions |
| `{{SLOT_TABLE}}`, `{{MODEL_TABLE}}`, `{{SLOT_EXAMPLE}}`, `{{CODER_AGENT_NAMES}}` | generated tables and examples |
| `{{PI_BINARY}}`, `{{PI_PACKAGES}}`, `{{GENERATED_AT}}` | environment facts recorded in the adapter |
| `{{PRODUCTION_HOST_NOTE}}` | production-only host warning, or the explicit absence of one |
| `{{INSTANCE_PREFIX}}` | project-derived prefix for the optional T3 role instances (`pi_<project>`) |
| `{{REVIEWER2_TEAM_BLOCK}}`, `{{REVIEWER2_T3_INSTANCE_LIST}}`, `{{REVIEWER2_T3_TABLE_ROW}}`, `{{REVIEWER2_ROUTE_NOTE}}` | optional Reviewer 2 route documentation generated when configured |

Adding a placeholder means adding it to the `render` loop in `setup.sh`. Unknown placeholders stay literal on purpose: a typo should be visible in the generated file, not silently empty.

## Launching

The Orchestrator uses the selected delegation mode: Pi's `subagent` tool (default) or an asynchronous T3 `delegate_task` against the role instances (`t3`). The full procedure — slot preflight, task branch creation, launch, review, release after merge — is generated into the project as `.agents/runtimes/pi.md`, because the paths are machine-specific.

Short version:

```bash
git -C <slot> status --porcelain                     # must be empty
git -C <slot> log --oneline origin/<base>..HEAD      # must be empty
gh pr list --head <task-branch> --state all          # must be empty
git -C <slot> fetch origin
git -C <slot> switch -c <task-branch> origin/<base>
# then launch coder-N, verify with tester and review with reviewer in parallel,
# and release only after a verified Tech Lead merge and housekeeping
```

## Isolation stubs

If the machine's global config defines more Coders than this project, the extra names would stay launchable here and point at another project's worktree. The installer therefore writes a stub for each out-of-range name:

```yaml
name: coder-4
visible-to: none      # hidden from every roster
tools: none           # cannot read, run or write anything
cwd: <this project>   # and if it somehow runs, it refuses and reports
```

This is required because `enabled: false` does **not** shadow a global definition: disabled entries are filtered out before the project/global merge, so the global one survives. See the discrepancies section in `../../SETUP.md`.

## Compatibility

Verified against the `pi-subagents` package as installed from `git:github.com/edxeth/pi-subagents` with Pi `1.5.0`, including the frontmatter fields above and the roster/resolution behaviour of the shadowing stubs. Re-run `./setup.sh --verify` and one roster check after upgrading the package: agent-definition parsing and precedence are the package's behaviour, not this repository's.

The optional `t3` mode depends on T3 Code's provider-instance shape (`driver`, `displayName`, `enabled`, `config.binaryPath`, `config.launchArgs` as strings). Treat it as runtime-version-dependent and re-check the instance list and one probe child after upgrading T3 Code or Pi.
