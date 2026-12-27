# Setup

## Prerequisites

| Requirement | Why | Check |
| --- | --- | --- |
| Git ≥ 2.17 | worktrees | `git --version` |
| A Git repository with at least one commit | slots are worktrees of it | `git log --oneline -1` |
| `gh` authenticated | Issues and PRs are the task record | `gh auth status` |
| Pi with the `pi-subagents` package | the `subagent` tool and agent definitions | `pi list` |
| `bash` 3.2+ | the installer | `bash --version` |

The installer needs no network access and no npm/bun install. It only reads this repository and the target project.

## Install

### Into a new or existing project

```bash
cd /path/to/project
/path/to/agents-and-workflow/setup.sh \
  --coders 5 \
  --model 'provider/model' \
  --thinking high
```

The target must be the **root** of a Git repository. Everything the installer creates is inside that project or beside it:

```bash
# default slot location, a sibling of the project, not inside it
/Users/you/projects/myproject
/Users/you/projects/myproject-slots/slot-1 … slot-N
```

Then:

1. **Fill in `AGENTS.md`.** Every `<!-- TODO -->` is a real gap: stack, architecture map, and the verification commands the Coders and Reviewers must run. A workflow that names no verification commands cannot produce merge-ready evidence.
2. **Start Pi in the project root**, so `.pi/agents/` is discovered. Never launch these roles from `$HOME`: agent definitions are resolved relative to the session's working directory, and global definitions from another project would win for any name this project does not define.
3. Optional: wire the Orchestrator bootstrap into T3 Code (below), and keep a separate designated Tech Lead session that reads `TECH_LEAD.md`.
4. Verify: the installer prints the exact `--verify` command.

### Existing project with its own `AGENTS.md`

`AGENTS.md` is never overwritten. The installer installs the workflow documents and reports:

```text
AGENTS.md exists, left untouched (reconcile its authority rules with TECH_LEAD.md and templates/AGENTS.md)
```

Reconcile these rules in your existing `AGENTS.md` — they are what makes the process apply to every session in the repository:

```markdown
This file is the project's technical context. The development process lives in
[.agents/WORKFLOW.md](.agents/WORKFLOW.md); the role contracts live in
[.agents/roles/](.agents/roles/). Read those before acting in this repository.

- The designated Tech Lead reads TECH_LEAD.md, plans with the user, authorizes
  tasks under project GO and acts as Maintainer.
- A top-level session has no implicit authority. The separate Orchestrator
  session scopes, creates and assigns Issues and reports to the Tech Lead; it
  does not implement.
- Only the Tech Lead merges after the workflow gates pass. No agent enables
  auto-merge.
```

If the existing file still contains legacy authority lines such as "Only the user merges" or "the top-level session is the Orchestrator", the installer reports a conflict and `--verify` fails until you reconcile them. Installation itself grants no project GO, task GO or merge authority.

Then make sure your Verification section names real commands. The full skeleton, including the session-roles, conventions and preview rules, is `templates/AGENTS.md`.

## Options

```text
--project DIR              Target Git repository (default: current directory)
--coders N                 Number of Coder slots (default: 5, 1-12)
--worktree-root DIR        Slot location (default: <parent>/<project>-slots)
--base-branch NAME         Merge base branch (default: main)
--branch-prefix PREFIX     Resident branch prefix (default: team/wt)
--model REF                Pin Coder, Tester and Reviewer model (e.g. provider/model)
--thinking LEVEL           Pin Coder, Tester and Reviewer thinking level
--coder-thinking LEVEL     Override the Coder thinking level
--tester-model REF         Override the Tester pin ("inherit" = no pin)
--tester-thinking LEVEL    Override the Tester thinking level
--reviewer-model REF       Override the Reviewer pin ("inherit" = no pin)
--reviewer-thinking LEVEL  Override the Reviewer thinking level
--reviewer2-model REF      Optional Reviewer 2 pin ("inherit" = enabled, no pin)
--reviewer2-thinking LEVEL Optional Reviewer 2 thinking level
--no-reviewer2             Disable and remove the optional Reviewer 2 route
--principal-model REF      Principal Engineer pin ("inherit" = no pin)
--principal-thinking LEVEL Principal Engineer thinking level
--reviewer-env FILE        Env file the Reviewer sources before gh writes
--coder-git-identity "N <e>"  Optional per-slot git user.name/user.email
--production-host NAME     Hostname marked production-only in the adapter
--from-origin              Start worktrees from origin/<base> (default)
--from-local               Start worktrees from the local <base> branch
--allow-global-agents      Do not shadow out-of-range global Coder definitions
--force                    Overwrite workflow documents that already exist,
                           discarding local edits
--dry-run                  Print what would happen; change nothing
--verify                   Check an existing installation instead of installing
```

Exit codes: `0` success, `1` failure or failed verification, `2` usage error.

`--dry-run` is safe on any repository: it prints every path it would write and never touches the worktree.

Parameters are recorded in `.pi/agents-and-workflow.conf`, so a later `--verify` needs no flags:

```bash
./setup.sh --project /path/to/project --verify
```

Explicit flags still win over recorded values, so re-installing with one changed flag does not silently reset the others.

## Versioned vs generated

| Path | Versioned? | Regenerated by |
| --- | --- | --- |
| `AGENTS.md` | yes (only created when absent) | never automatically |
| `TECH_LEAD.md` | yes | installed from the repository root; re-install with `--force` (overwrites local edits) |
| `.agents/WORKFLOW.md`, `.agents/roles/*.md` | yes | re-install with `--force` (overwrites local edits) |
| `.agents/runtimes/pi.md` | no — machine-specific | every install |
| `.pi/agents/*.md`, `.pi/orchestrator.md` | no | every install |
| `.pi/agents/reviewer-2.md` | no | every install when Reviewer 2 is configured; removed when disabled |
| `<parent>/<project>-slots/tester` | no (outside the repo) | every install; created detached |
| `.pi/agents-and-workflow.conf` | no | every install |

The generated paths are listed in a marked block in `.git/info/exclude`, which the installer adds and keeps current:

```text
# >>> agents-and-workflow (generated runtime state; not versioned) >>>
.pi/agents/
.pi/orchestrator.md
.pi/agents-and-workflow.conf
.agents/runtimes/
# <<< agents-and-workflow <<<
```

When updating that block, the installer preserves every entry outside the
markers. If the marker pair is missing, duplicated or out of order, it refuses
to rewrite the file and names the inconsistency instead of truncating entries.

A teammate who clones the repository runs the installer once and gets working runtime state for their own machine. Slot paths never become a committed dependency.

## Verifying an installation

```bash
./setup.sh --project /path/to/project --verify
```

It checks, and fails loudly on each missing piece:

- `TECH_LEAD.md`, `.agents/WORKFLOW.md`, the five role contracts and `AGENTS.md` exist
- `TECH_LEAD.md` matches the repository contract, and every workflow/role document still matches its vendored template, so a local drift fails verification with the path named
- `AGENTS.md` contains no legacy authority lines (such as "Only the user merges" or "the top-level session is the Orchestrator") that conflict with `TECH_LEAD.md`
- every Coder definition exists and its `cwd:` is exactly that slot's worktree
- every slot is a registered worktree of this repository and is clean
- the Tester definition is bound to its own verification checkout, which is a registered worktree
- the Tester checkout is never a Coder slot, so verification cannot move another agent's tree
- the Reviewer and Principal Engineer definitions are bound to the canonical checkout
- when Reviewer 2 is configured, its definition is present, bound to the canonical checkout, and read-only; when it is not configured, no stale `reviewer-2` definition remains
- the Tester and Reviewer definitions are read-only (`tools: read,bash`)
- the generated files contain no credential-shaped strings
- the installation references nothing from this template repository
- the exclude block is present, and the install parameters are recorded
- out-of-range global Coder definitions are overridden

`--verify` never changes anything. It is the right gate after a re-install, a Coder-count change, or a machine move.

## Designating the Tech Lead

The installer copies `TECH_LEAD.md` to the project root but grants no authority. The user appoints one Tech Lead session per project and records its identity with the project GO. The Tech Lead works with the user on scope and task briefs, sends briefs to the Orchestrator, gives or holds task GO, verifies MERGE-READY evidence and performs the guarded merge at the reviewed head. It never implements or dispatches workers.

The Tech Lead and Orchestrator are separate designated sessions. They exchange explicit, correlated replies (repository, Issue, event, message ID, reply destination and applicable PR/head) using the protocol in the generated adapter at `.agents/runtimes/pi.md`, separate from the Orchestrator's internal `subagent`/`delegate_task` launches. Installation, tool access or a send receipt confers no authority.

## Wiring the Orchestrator

The Orchestrator is a normal Pi session with one extra prompt. Three ways, in order of preference:

**1. Pi CLI**

```bash
cd /path/to/project
pi --append-system-prompt /path/to/project/.pi/orchestrator.md
```

**2. T3 Code provider instance**

Add a provider instance to `~/.t3/userdata/settings.json` (template: `runtimes/pi/config/t3-provider.example.json`). The **key must be unique per project** — reusing another project's key makes two projects fight over one provider:

```json
{
  "providerInstances": {
    "pi_myproject_orchestrator": {
      "driver": "pi",
      "displayName": "MyProject Orchestrator",
      "enabled": true,
      "config": {
        "binaryPath": "/Users/you/.local/bin/pi",
        "launchArgs": "--append-system-prompt /absolute/path/to/project/.pi/orchestrator.md"
      }
    }
  }
}
```

T3 Code may rewrite this file while running; quit it before editing.

**3. No configuration at all**

`AGENTS.md` already declares the designated Tech Lead and separate Orchestrator sessions. The bootstrap prompt adds the slot table and the hard rules up front, but it is not required for correctness — a session that reads `AGENTS.md`, `TECH_LEAD.md` (for the Tech Lead) or `.agents/roles/orchestrator.md` (for the Orchestrator) behaves the same way, only with the rules less prominent.

### Initialisation model and tool load (T3 Code, RPC)

A provider that eagerly declares every tool to the model inflates the first request of every thread. In one internal measurement, a T3 Orchestrator thread started with far more tool-schema input than prompt input: the tool catalog dominated the first request and only a small fraction of those tools was ever called. Two project-scoped settings fixed it, neither a model change for any role. These are mechanisms, not a benchmark — measure your own sessions rather than assuming the same numbers:

1. **Start the thread on the model it will run on.** T3 launches the Pi process with Pi's *project* defaults and applies the thread model milliseconds later. If the default is a model whose API makes the bridge declare every tool eagerly (an `openai-completions` API in the measured case), the catalog is activated before the switch and stays declared. Put the model the team actually uses in `.pi/settings.json` (template: `runtimes/pi/config/project-settings.example.json`) so nothing else is loaded first. In that one setup the first request dropped by roughly two thirds and the declared T3 tool count fell from dozens to a handful, with every tool still reachable on demand.

2. **Trust the project folder for RPC sessions.** Project settings — including the file above — are ignored unless the folder is trusted, and a T3/RPC session cannot answer a trust prompt (`defaultProjectTrust` is `ask` by default). Record the folder once (`pi` → *Trust project folder?*, stored in `~/.pi/agent/trust.json`), or the project defaults are silently discarded and the thread starts on the global default instead.

Verify rather than assume: read the first assistant record's `usage.input` in the session JSONL. If it is close to the tool-schema total rather than to your system prompt, the thread started on the wrong model or the folder is untrusted.

## Context compaction

Pi's automatic compaction is configured per project in `<project>/.pi/settings.json`, separately from the user-level `~/.pi/agent/settings.json`. The template is `runtimes/pi/config/project-settings.example.json`; the installer never writes it, because it is machine-local runtime state.

The trigger is `contextTokens > contextWindow - reserveTokens`. Two rules follow:

- **`reserveTokens` must be strictly below the model's declared `contextWindow`.** Pi assumes `128000` for a model whose provider configuration declares no window, so a reserve at or above the window makes compaction fire on essentially every turn.
- **Compute the reserve from the declared window.** Use `contextWindow - 100000` for a window of at least `128000`: `28000` on the assumed `128000` default, `900000` only on a declared 1,000,000-token window. For a smaller window a negative reserve is invalid; use a positive reserve that leaves working room, for example half the window. Never copy a reserve onto a model whose window you have not checked.
- **Replace the `<provider>/<model-id>` key** in `modelOverrides` with the exact id your provider configuration uses. A key that does not match is ignored, and compaction silently falls back to the built-in default.

`keepRecentTokens: 20000` is the default and selects how much recent history survives summarization; do not lower it. Never disable auto-compaction.

Project settings are read from `<cwd>/.pi/settings.json`, so the block applies to sessions rooted at the canonical project root: the Orchestrator and Reviewer, and any child whose launcher starts it there. A Coder launched by the `subagent` tool starts in its slot worktree; it inherits the block only if that worktree contains a tracked `.pi/settings.json`. Keep the file untracked and out of Git — the installer's exclude block does not cover it — so slots and the Tester checkout do not inherit it. For T3/RPC sessions the folder must also be trusted, or the project settings are ignored (see above).

Before editing the file, back it up and record the backup path and its SHA-256 on the Issue/PR. The edit is project-scoped: do not change user-level Pi settings, another project's settings, provider credentials, role definitions or agent pins. Compaction preserves a summary, not the full transcript, so keep active task state — branch, head SHA, both verdicts, blockers — on the Issue/PR, and record a short handoff note before a long session.

## Models and providers

Model and provider settings live in the user's Pi directory; a project may carry *defaults* but never a credential. Nothing in the project pins a credential. The project-level file is `<project>/.pi/settings.json` (default model for RPC start-up and the compaction block above); the user-level file is `~/.pi/agent/settings.json`. Keep the two separate.

- `~/.pi/agent/settings.json` — default provider/model/thinking level and the `pi-subagents` package (see `runtimes/pi/config/settings.example.json`).
- `~/.pi/agent/models.json` — provider definitions. Reference the key by environment variable so the file stays shareable:

  ```json
  "apiKey": "$PROVIDER_API_KEY"
  ```

- Per-role pins are generated into the agent definitions from `--model` / `--thinking`. A pinned role runs `allow-model-override: false`, so a parent session cannot quietly re-point it.
- A role without a pin inherits the parent session's model and thinking level. That is the default for a fresh install with no `--model`, and it is written into the definition as a comment so it is visible, not implied.

### Reasoning levels

The installer pins levels per role, so a cheap/fast role and a careful role can share one model. A validated starting point:

```bash
./setup.sh --project /path/to/project \
  --coder-thinking low \
  --tester-thinking high \
  --reviewer-thinking high
```

- **Coders at `low`.** In one internal evaluation across several task families, Coder correctness did not depend on the level tried while a higher level increased cost. Treat that as a starting point, not a rule: raise a Coder to `high` if a task is genuinely hard and say so in the Issue.
- **Tester and Reviewer inherit the Orchestrator's level** unless pinned. Their job is to catch what the Coder missed, so do not lower them first when trimming cost.
- **`minimal` is not universally supported.** One gateway rejected it with HTTP 400 while the CLI accepted it. Confirm the level is in the provider's supported set (`pi --list-models`) before pinning it.
- **`max` may be aliased.** On at least one provider `max` silently equals `high`: no extra cost, no extra depth. Verify before assuming a difference.
- Levels are provider-defined strings. Nothing here assumes a specific scale, and no level changes a model or a provider.

**Pinned model unavailable?** Stop and report: role, pinned ref, failing check, error text. Do not switch provider or model to route around an outage, and do not edit another role's definition. The only route exception is the explicitly recorded Reviewer 2 → Reviewer 1 fallback on confirmed quota exhaustion after the original session ends without a verdict ([Optional second Reviewer](#optional-second-reviewer)). Changing a pin is a user decision recorded on the Issue or PR. A child already running keeps its old model until it is restarted.

`--coder-git-identity` is off by default so commits are authored as the user. Setting it makes commits from a slot attribute to a non-GitHub identity, which can break merge rules that require author/approver separation — set it only if you have decided that trade-off.

## Reviewer identity

Read-only review needs no write credentials. Posting a review does:

- **Default:** the Reviewer uses the ambient `gh` credentials, and its definition tells it to state the identity it will post as. Simple, and enough when one person owns the repository.
- **Separation:** `--reviewer-env ~/.config/myproject/reviewer.env` makes the definition source that file before any `gh` write. Keep the file outside the repository; the installer only records its absolute path in git-excluded state.
- Both Reviewer 1 and optional Reviewer 2 use this identity configuration.

## Optional second Reviewer

Reviewer 2 is optional and disabled by default. Configure it by passing `--reviewer2-model REF` (or `--reviewer2-thinking LEVEL` when inheriting the model); the installer generates `.pi/agents/reviewer-2.md` from the same Reviewer template and contract as Reviewer 1, so both routes receive the same tools, mandatory documents and approved review guidance. Pass `--reviewer2-model inherit` to enable it without a model pin.

The Orchestrator selects one Reviewer route per PR/head during task planning and records the route and a brief justification in the Issue's Task Queue Record. Reviewer 1 handles routine and localized changes; optional Reviewer 2 handles critical architecture, shared engines or contracts, security/privacy, and cross-module changes. Only one Reviewer verdict is required: never launch both routes or require two verdicts. Fallback from Reviewer 2 to Reviewer 1 is allowed only on confirmed quota exhaustion, after ensuring the original Reviewer 2 session has ended without a verdict, with the quota reason and route change recorded; other failures preserve existing error-handling rules and never fall back silently.

In `t3` mode, add the optional `<prefix>_reviewer_2` provider instance using `.pi/agents/reviewer-2.md`. Give Reviewer 1 and Reviewer 2 instances explicit `--provider`/`--model`/`--thinking` pins distinct from each other when route selection is used; otherwise both inherit the same default and route selection is ineffective.

## Changing the configuration

Re-run the installer with the new flags; everything else comes from the recorded parameters.

| Change | Effect |
| --- | --- |
| `--coders 7` (up from 5) | creates `slot-6`, `slot-7` from current base; leaves existing slots untouched |
| `--coders 3` (down from 5) | **does not delete** `slot-4`/`slot-5` or their branches; they are shadowed so this project cannot launch them. Remove them by hand once you have confirmed they hold no unmerged work |
| `--model …`, `--tester-model …`, `--reviewer-model …`, `--reviewer2-model …` | rewrites the pins in every generated definition; running children keep the old model |
| `--no-reviewer2` | disables Reviewer 2 and removes its generated definition |
| `--worktree-root …` | new slots go to the new root; existing slots at the old path are not moved |
| `--force` | replaces the portable documents with the current template versions, discarding local edits |

Shrinking never destroys work. That is deliberate: an installer that deletes worktrees is an installer that loses code.

## Several projects on one machine

Per project, isolated by construction:

- worktrees are `<project>-slots/slot-N`, never shared, plus one detached `<project>-slots/tester` checkout
- agent definitions live in `<project>/.pi/agents/`, and only a session started there (or in one of its worktrees) sees them
- same-named global definitions are overridden by the project's own
- out-of-range global Coders are overridden with a stub that has no tools and refuses to work
- T3 Code providers are keyed per project

What is **not** isolated automatically: the GitHub account, the Pi provider credentials, and any global skill or extension. Those are shared by design; give each project its own `--reviewer-env` if you need separate review identities.

## Uninstall

```bash
# 1. remove the slots (only when they hold no unmerged work)
git -C /path/to/project worktree list
git -C /path/to/project worktree remove /path/to/project-slots/slot-1
git -C /path/to/project branch -d team/wt1

# also remove the Tester verification checkout
git -C /path/to/project worktree remove /path/to/project-slots/tester

# 2. remove generated runtime state
rm -rf /path/to/project/.pi/agents /path/to/project/.pi/orchestrator.md \
       /path/to/project/.pi/agents-and-workflow.conf /path/to/project/.agents/runtimes

# 3. remove the exclude block from .git/info/exclude
# 4. remove the portable documents if you no longer want them
rm -rf /path/to/project/.agents
rm -f /path/to/project/TECH_LEAD.md
```

`AGENTS.md` and any commits stay. Nothing in the global Pi or T3 configuration is modified by the installer, so there is nothing to roll back there except a T3 provider instance you added yourself.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `not a Git repository` | target is not a repo root | run at the top level of a repository |
| `the repository has no commits yet` | empty repo | make the first commit |
| `base branch 'main' not found` | branch is named differently | `--base-branch trunk` (the error lists local branches) |
| `exists but is not a registered worktree` | a plain directory sits at the slot path | move it away; the installer never deletes it |
| `tester` checkout is dirty or detached | expected: tests leave artifacts and the Tester pins its own head | do not clean or reset another agent's checkout; re-running the installer reuses it |
| `failed to create worktree` with a branch in use | that branch is checked out elsewhere | `git worktree list`, then release it |
| The Orchestrator sees another project's Coders | session started outside the project, or the project has fewer slots than the global config | start Pi in the project root; install with the right `--coders`; never launch from `$HOME` |
| `coder-N is not configured for this project` | a shadow stub was launched | use a slot in range, or re-install with a larger `--coders` |
| Reviewer cannot post a review | no write credential, or the env file is misspelled | `gh auth status`; check the recorded `REVIEWER_ENV` path |
| `pi: command not found` in the adapter table | Pi installed in a non-standard location | fix the `binaryPath` in the T3 provider instance, not the generated adapter |
| Generated files show up in `git status` | the exclude block was removed | re-run the installer |
| `refusing to update ... expected exactly one agents-and-workflow marker pair` | the exclude markers were edited, duplicated or lost | restore exactly one opening and one closing marker line, or remove both; the installer never deletes entries outside the markers |

## Verified behaviour

Verified on macOS with:

- Pi `1.5.0`, package `git:github.com/edxeth/pi-subagents`, a provider configured through `~/.pi/agent/models.json` (an `openai-completions` gateway), pinned Coders and inherited models
- scratch repositories with 1, 2, 5 and 12 Coder installs (`main` and `trunk` bases, pinned and inherited models, separate worktree roots, `--production-host`)

Results:

- install, re-install and `--dry-run` behave as documented; documents are compared, worktrees reused, parameters recorded
- `--verify` passes on a clean install and fails when a check is broken (a missing exclude block was caught during development)
- `git status` stays clean apart from the installed portable documents
- no credential-shaped string and no reference to the template repository in generated files
- the Tester definition is project-scoped, bound to its own detached checkout, read-only, and reachable in the roster
- Pi launched in each project lists **only** that project's roster (`coder-1…N`, `tester`, `reviewer`, `principal-engineer`), with project-bound descriptions and paths
- the resolver (`getEffectiveAgentDefinitions`) confirms each name resolves to the project's own definition and that out-of-range Coders resolve to the no-tool stub
- no cross-project path appears in either installation

### Discrepancies found in the runtime

Both were found by testing, not by reading docs:

1. **`enabled: false` cannot shadow a global agent.** Definitions with `enabled: false` are dropped *before* the project/global merge, so the global definition survives and stays launchable. The installer therefore shadows with `visible-to: none` plus `tools: none` and a refusal body.
2. **`visible-to` controls the roster, not launch rights.** A hidden definition can still be launched by name. Roster filtering alone is not isolation, which is why the stub also has no tools and an explicit stop instruction.

Neither is a documented guarantee, so treat "the project overrides the global agent" as verified for this version and re-check after upgrading `pi-subagents`.

## What the installer does not enforce

- `cwd:` is a launch default, not an access control. A Coder can `cd` elsewhere; the task brief and the reported worktree are the guard rails.
- All sessions share the user's Git and `gh` credentials. "Only the Tech Lead merges", "never touch another slot" and "never push to the base branch" remain contractual; repository rulesets are the technical guard.
- GitHub rulesets (required checks, extra approvals, auto-merge) are repository settings. The workflow assumes they are either configured or accepted as absent.
- Nothing here prevents a human from doing the wrong thing either. It defines what a compliant agent reports, and gives the user the evidence to refuse.
