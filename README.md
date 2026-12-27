# agents-and-workflow

A lightweight, portable workflow for running a team of AI coding agents on a real repository: a user-appointed Tech Lead, one Orchestrator, N Coders working in isolated Git worktrees, one independent Tester, one independent Reviewer (with an optional alternate Reviewer route), and an on-demand Principal Engineer. GitHub Issues are the task record and only the Tech Lead merges, after the gates pass at the reviewed head.

The workflow documents in `templates/` are runtime-independent. A Pi adapter is included; T3 Code is supported as an optional asynchronous delegation mode. One installer command sets a project up and verifies it.

## Why

Most multi-agent setups break down on coordination, not capability: two agents edit the same tree, a change is "verified" by the agent that wrote it, a fix round silently expands scope, or a merge happens without evidence. This workflow is built around the constraints that prevent that:

- **One Issue, one branch, one PR per task**, with Coder slots that stay occupied until the Tech Lead merges.
- **Two independent verdicts** — functional verification (Tester) and code review (Reviewer) — on the same head before anything is reported merge-ready.
- **Only the Tech Lead merges.** It merges only after verifying the gates at the reviewed head; other roles never merge or enable auto-merge, and a slot is released only after a verified merge and housekeeping.
- **Missing evidence means not merge-ready.** Checks, verdicts and previews are never inferred.

## Architecture

```text
                    ┌────────────────┐
        user ──────▶│   Tech Lead    │  project GO, task GO, merge decision
                    └───────┬────────┘
                            │ briefs and decisions
                    ┌───────▼────────┐
                    │  Orchestrator  │  scope, Issues, dispatch, status
                    └───────┬────────┘
             ┌──────────────┼──────────────┐
             ▼              ▼              ▼
      ┌────────────┐ ┌────────────┐ ┌────────────┐
      │  coder-1   │ │  coder-2   │ │  coder-N   │  one Issue · one branch · one PR each
      │ worktree 1 │ │ worktree 2 │ │ worktree N │
      └─────┬──────┘ └─────┬──────┘ └─────┬──────┘
            └──────────────┼──────────────┘
                           ▼   same head, in parallel
             ┌─────────────┴─────────────┐
             ▼                           ▼
      ┌────────────┐             ┌────────────┐         ┌──────────────────────┐
      │   Tester   │             │  Reviewer  │         │ Principal Engineer   │
      │ own check- │             │ read-only  │         │ only if the user asks│
      │ out, no fix│             │ code review│         └──────────────────────┘
      └─────┬──────┘             └─────┬──────┘
            └─────────────┬────────────┘
                          ▼
        Tech Lead merges only at MERGE-READY with both verdicts at that head
```

The Tech Lead is a designated session outside the worker roles: it never implements or dispatches, grants task GO inside the user-approved project scope, and performs the guarded merge. Each Coder owns a dedicated worktree, a resident branch and its slot. The Tester has a separate detached verification checkout and never edits code. The Reviewer and Principal Engineer work read-only in the canonical checkout.

## Prerequisites

| Requirement | Why | Check |
| --- | --- | --- |
| Git ≥ 2.17 | worktrees | `git --version` |
| A Git repository with at least one commit | slots are worktrees of it | `git log --oneline -1` |
| `gh` authenticated | Issues and PRs are the task record | `gh auth status` |
| Pi with the `pi-subagents` package | the `subagent` tool and agent definitions | `pi list` |
| `bash` 3.2+ | the installer | `bash --version` |

The installer needs no network access and no npm or bun install. It reads this repository and the target project only.

## Quick start

```bash
git clone https://github.com/0xAnre/agents-and-workflow.git

# install into the repository you want to use it in
./agents-and-workflow/setup.sh --project /path/to/your-project --coders 5

# verify the installation (never modifies anything)
./agents-and-workflow/setup.sh --project /path/to/your-project --verify
```

Omit `--model` / `--thinking` to let every role inherit the session's model. To pin one, pass any provider/model your Pi setup knows:

```bash
./agents-and-workflow/setup.sh --project /path/to/your-project --coders 5 \
  --model 'provider/model' --thinking high
```

Then:

1. **Fill in `AGENTS.md`.** Every `<!-- TODO -->` is a real gap: stack, architecture map, and the verification commands your Coders and Reviewers must run.
2. **Start Pi in the project root**, never from `$HOME`, so `.pi/agents/` is discovered.
3. Appoint a Tech Lead session that reads `TECH_LEAD.md`, and run an Orchestrator session that creates and tracks the first Issue.

Full instructions, every option, model/provider configuration and troubleshooting: **[SETUP.md](SETUP.md)**.

## How it works

```text
AGENTS.md                     project technical context (stack, conventions, verification)
TECH_LEAD.md                  Tech Lead and Maintainer contract (project GO, task GO, guarded merge)
.agents/WORKFLOW.md           the process: lifecycle, handoffs, evidence, cleanup
.agents/roles/*.md            five execution role contracts, independent of any agent runtime
```

These documents are portable and versioned. Everything machine-specific — agent definitions, model pins, slot paths, the Orchestrator bootstrap — is generated into git-excluded runtime state:

```text
.agents/runtimes/pi.md        the Pi runtime adapter: slot inventory, launch, pins
.pi/agents/coder-1…N.md       one Coder definition per slot, bound to its worktree
.pi/agents/tester.md          Tester definition, bound to its own verification checkout
.pi/agents/reviewer.md        read-only Reviewer definition
.pi/agents/principal-engineer.md
.pi/orchestrator.md           the appended Orchestrator system prompt
.pi/agents-and-workflow.conf  the install parameters (re-runs and --verify read this)
```

### Lifecycle

| Step | Owner | What must be true |
| --- | --- | --- |
| 1. Scope | Tech Lead → Orchestrator | User approves the project scope; Tech Lead sends the brief; Issue with context, scope, out-of-scope, acceptance criteria, verification expectations, preview requirement; post-merge housekeeping done first |
| 2. Assign | Orchestrator | Task GO recorded by the Tech Lead; a slot that is clean, unmerged-work-free and has no open PR; task starts from current `origin/main` |
| 3. Implement | Coder | Own worktree, own task branch, one PR against `main`, `Closes #<issue>` in the body, evidence reported |
| 4. Test and review | Tester + selected Reviewer route, independently and in parallel | Both work on the **same head**: the Tester reproduces the checks the Issue's risk tier requires at the exact SHA; the selected Reviewer route judges the diff. Neither replaces the other |
| 5. Fix | Coder | Same branch, same PR, in the single consolidated fix round; no replacement PR. Every push invalidates both verdicts and both re-verify the new head |
| 6. Decide | Orchestrator → Tech Lead | Exactly one conclusion with evidence: **MERGE-READY** (both verdicts approve the same current head, all required checks pass) or **NOT MERGE-READY** |
| 7. Close | Tech Lead, then Orchestrator | Only a verified Tech Lead merge releases a slot and retires its preview deployments/artifacts |

### Non-negotiables

- **Only the Tech Lead merges.** It merges only after verifying the approvals, PR, base, current head, acceptance evidence, both independent verdicts, required checks and any required preview at the reviewed head, bound to that SHA with an expected-head guard. No other agent merges or enables auto-merge.
- **Installation grants no authority.** The user grants project GO once per scope revision; the Tech Lead grants task GO inside that scope; no agent infers permission from an Issue, comment, tool access or installation.
- **The Orchestrator never implements.** The Tester never fixes, the Reviewer never fixes, and neither substitutes for the other. The Principal Engineer is never invoked without an explicit user request.
- **One Issue, one branch, one PR.** Fix rounds stay on that PR.
- **A slot keeps its task until the Tech Lead merges it.** Review, hold, waiting or cancellation does not free a slot.
- **Stop conditions are reported, not cleaned.** Dirty worktrees, unmerged branches, unclear ownership, stale preview evidence, unavailable pinned models: report and stop.
- **Missing evidence means NOT MERGE-READY.** No check, test verdict, review or preview may be inferred, borrowed from another head or skipped to unblock a merge.
- **Hosted preview links are required when the project declares them.** Every browser-visible PR carries a current, isolated `Preview:` link in its description; a local run cannot replace a required hosted link, and a missing, stale or wrong-head link is NOT MERGE-READY.
- **Two independent verdicts.** Functional verification (Tester) and code review (Reviewer) must both approve the same current head; the Tester never edits code, commits, pushes or merges.
- **One Reviewer verdict.** Reviewer 1 (`reviewer`) and optional Reviewer 2 (`reviewer-2`) are alternate routes of the single Reviewer role. The Orchestrator selects one per PR/head during task planning and records a brief justification; never launch both or require two Reviewer verdicts. Fallback from Reviewer 2 to Reviewer 1 is allowed only on confirmed quota exhaustion, after the original Reviewer 2 session has ended without a verdict, with the quota reason and route change recorded; other failures preserve existing error handling.
- **No credentials in the repository.** The installer writes none and copies none.

## Runtime support

The workflow itself names no agent runtime. Two delegation modes are supported by the included adapter; `subagent` is the default.

| | `subagent` (default) | `t3` (optional) |
| --- | --- | --- |
| Runtime | Pi's native `subagent` tool | T3 Code `delegate_task` against Pi provider instances |
| Setup | Installer only | Installer plus one provider instance per role, added by hand to `~/.t3/userdata/settings.json` |
| Execution | Synchronous; launch both verification roles in one round | Asynchronous; the Orchestrator never waits or polls, a completion wakes it |
| Working directory | The definition's `cwd:` is applied | The child starts in the parent's checkout; the brief must require a first `cd` |
| `--verify` coverage | Full: `cwd:` bindings, tool sets, generated files | Not verifiable by the installer; instance ids and launch args are runtime state |

To use `t3`, create the role instances from `runtimes/pi/config/t3-provider.example.json` for the project-derived prefix, then record `t3` as the delegation mode on the task Issue. A missing or disabled instance fails the launch rather than falling back. Details: [`runtimes/pi/README.md`](runtimes/pi/README.md).

### Parallel execution

The Tester and the Reviewer are dispatched independently on the same PR head, never sequentially and never one standing in for the other. In `t3` mode both are asynchronous, so the Orchestrator dispatches the next task into a free slot immediately instead of blocking on either child. A push invalidates both verdicts and both are launched again for the new head — one launch per role per head, never a duplicate.

## Context management and token efficiency

Long-running agent teams fail on context as much as on coordination. The workflow uses four mechanisms, all documented in `SETUP.md`:

- **Project-scoped compaction.** `.pi/settings.json` sets `keepRecentTokens` and a `reserveTokens` derived from the model's declared context window, so compaction triggers predictably instead of on every turn. The reserve must stay strictly below the window; for a window of at least 128,000 the rule is `contextWindow - 100000`.
- **Start a thread on the model it will run on.** T3 applies the thread model after Pi has already started with project defaults; if the default model activates a large eager tool catalog, that catalog stays declared for the session. Setting the team's model as the project default avoids loading an unused catalog first.
- **Fresh, self-contained children.** Coder, Tester and Reviewer definitions use `session-mode: standalone` and receive a brief rather than a copy of the parent conversation.
- **Batching and scoped briefs.** Each role batches independent reads and calls, and receives only the context its assignment needs; long task state (branch, head SHA, verdicts, blockers) lives on the Issue, not in the transcript.

These are mechanisms, not measured speedups: the effect depends on your provider, model and runtime version. Verify your own numbers by reading `usage.input` in the session JSONL.

## Configuration surface

| Concern | Parameter | Default |
| --- | --- | --- |
| Project | `--project DIR` | current directory |
| Coder count | `--coders N` | `5` |
| Slot location | `--worktree-root DIR` | `<parent>/<project>-slots` |
| Base branch | `--base-branch NAME` | `main` |
| Resident branch prefix | `--branch-prefix PREFIX` | `team/wt` |
| Coder/Tester/Reviewer model | `--model provider/model` | inherit the session model |
| Reasoning level | `--thinking LEVEL` | model default |
| Tester override | `--tester-model`, `--tester-thinking` | same as Coders |
| Reviewer override | `--reviewer-model`, `--reviewer-thinking` | same as Coders |
| Reviewer 2 override (optional) | `--reviewer2-model`, `--reviewer2-thinking`, `--no-reviewer2` | disabled — Reviewer 1 only |
| Principal Engineer override | `--principal-model`, `--principal-thinking` | same as Coders |
| Reviewer GitHub identity | `--reviewer-env FILE` | ambient `gh` credentials |
| Commit identity per slot | `--coder-git-identity "Name <email>"` | inherit the user's Git config |
| Production-only host | `--production-host NAME` | none |
| Global agent isolation | `--allow-global-agents` | global Coder definitions are shadowed |

Re-run the installer to change anything; recorded parameters keep the rest stable. `--force` replaces the portable documents with the current templates. `--dry-run` changes nothing.

## Isolation guarantees

- Everything the installer writes is project-scoped: absolute paths of that project and its own worktrees, no reference to this repository, no shared state.
- Generated runtime files are covered by a block the installer maintains in `.git/info/exclude`, so they cannot be committed by accident.
- The Tester gets a dedicated detached verification checkout beside the slots, so it reaches any PR head without moving a Coder worktree or the canonical checkout.
- Coder definitions of *this* project override same-named global definitions. Out-of-range global Coders are overridden with a `visible-to: none` + `tools: none` stub, so a session here cannot dispatch into another project's worktree.
- Installs are idempotent: documents are compared, worktrees reused, parameters recorded so `--verify` re-checks the same configuration.

## Verification

`--verify` is a read-only check suite over an existing installation: portable documents present and unmodified, Coder `cwd:` bindings, registered and clean worktrees, the Tester's own checkout, read-only tool sets, no credential-shaped strings, no reference to this repository, the exclude block, recorded parameters, and global-agent shadowing.

Tested on macOS with Pi `1.5.0` and the `pi-subagents` package: clean installs with 1, 2, 5 and 12 Coders, `main` and `trunk` bases, pinned and inherited models; idempotent re-runs; `--verify` passes clean and fails on deliberate drift; a scratch task branch exercised the roster, a Tester launch pinned to the briefed SHA in its own checkout, and both Coder slots staying clean. Runtime behaviour belongs to Pi and `pi-subagents`; re-run `--verify` after upgrading either. Known runtime discrepancies are listed in [SETUP.md](SETUP.md#discrepancies-found-in-the-runtime).

## Limitations

- `cwd:` is a launch default, not an access control. A Coder can `cd` elsewhere; the brief and the reported worktree are the guard rails.
- All sessions share the user's Git and `gh` credentials. "Only the Tech Lead merges", "never touch another slot" and "never push to the base branch" remain contractual.
- GitHub rulesets (required checks, extra approvals, auto-merge) are repository settings; the workflow assumes they are configured or consciously absent.
- The `t3` mode depends on T3 Code's provider-instance schema and is runtime-version-dependent.
- Nothing prevents a human from doing the wrong thing either. The workflow defines what a compliant agent reports and gives the user the evidence to refuse.

## Repository layout

```text
README.md                  this file
SETUP.md                   install, parameters, verification, troubleshooting
TECH_LEAD.md               Tech Lead and Maintainer contract
LICENSE                    MIT
setup.sh                   entry point: ./setup.sh [--runtime pi] [options]
templates/                 the portable, versioned half
  AGENTS.md                project-context skeleton with TODOs
  .agents/WORKFLOW.md      the process
  .agents/roles/           orchestrator · coder · tester · reviewer · principal-engineer
runtimes/
  pi/                      the Pi adapter
    README.md              roles, definitions, delegation modes, model pins
    setup.sh               the installer
    agents/*.template.md   coder · tester · reviewer · principal-engineer definitions
    config/                orchestrator prompt, adapter, settings/models/T3 examples
```

## License

MIT — see [LICENSE](LICENSE).

The installer references [`pi-subagents`](https://github.com/edxeth/pi-subagents) (MIT), which the user installs separately; it is not bundled or redistributed here. Pi and T3 Code are separate projects with their own licenses.
