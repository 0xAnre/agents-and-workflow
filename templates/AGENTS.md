# {{PROJECT_NAME}} — Agent Guide

This file is the project's **technical context**. The development process is runtime-independent and lives in [.agents/WORKFLOW.md](.agents/WORKFLOW.md); the role contracts live in [.agents/roles/](.agents/roles/). Read those before acting in this repository.

## Session roles

- The designated **Tech Lead** session reads `TECH_LEAD.md`, plans with the user, authorizes tasks under project GO and acts as Maintainer. A top-level session has no implicit authority.
- The separate **Orchestrator** session follows its [contract](.agents/roles/orchestrator.md). It scopes, creates and assigns Issues, tracks status and blockers, and reports to the Tech Lead. It does not implement.
- **Coder** sessions each own one assigned Issue in their own Git worktree; see the runtime adapter at [.agents/runtimes/pi.md](.agents/runtimes/pi.md) for the slot inventory and launch mechanics.
- **Tester** sessions verify one PR against its Issue at the exact head in their own verification checkout, running the required automated, integration, regression and browser checks. They never edit code, commit, push or merge.
- **Reviewer** sessions assess one PR read-only and never change code. Review does not replace testing.
- **Principal Engineer** is consulted only when the user explicitly asks for it.
- **Only the Tech Lead merges** after the workflow gates pass. Nobody enables auto-merge.

## Stack

<!-- TODO: languages, frameworks, package managers, services, target platforms -->
<!-- Keep this short; link to deeper docs instead of duplicating them. -->

## Architecture

<!-- TODO: a map of the directories and modules a new contributor must know before the first change. -->

```text
<path>/        → <what it owns>
<path>/        → <what it owns>
```

## Conventions

1. **Minimize scope** — match existing patterns; no unrelated refactors.
2. **Imports at the top of the file** — no inline imports.
3. **One reason per commit** — a commit that changes behaviour should say why in its message body.
4. **New dependency** — requires a recorded decision on the Issue; prefer what the project already uses.
5. **Generated files** — never hand-edit build output; change the source.
6. **Do not start dev servers** unless the user asks. Verification commands are listed below.

## Verification

All checks run on the development machine, not on any production host.

Each Issue names its risk tier; the tier selects which of these commands are required. The
per-tier matrix and the docs-only delta-scoped rule live in
[.agents/WORKFLOW.md](.agents/WORKFLOW.md#risk-tiers-and-per-class-verification).

<!-- TODO: replace with the project's real commands. A check that does not exist yet stays listed as "not configured" instead of being invented. -->

| Purpose | Command |
| --- | --- |
| Build | `<build command>` |
| Lint | `<lint command>` |
| Unit tests | `<test command>` |
| End-to-end | `<e2e command>` |

Rules:

- Report every check as **pass**, **fail** or **not run**. A check you did not run is not "passed".
- Automated tests are not manual UI verification. If browser behaviour matters and you did not exercise it, say so.
- A browser-visible change needs preview evidence per [.agents/WORKFLOW.md](.agents/WORKFLOW.md) before it can be called merge-ready.
- The Coder runs the basic implementation checks; the Tester independently runs the full verification at the PR head. Both report exact commands and results, and a verdict belongs to one commit SHA.

## Git and GitHub

- One Issue, one branch, one PR targeting `{{BASE_BRANCH}}`.
- The PR description for an implementation task contains `Closes #<issue-number>`; use `Refs #<issue-number>` only for Issues that must stay open.
- Task branches start from current `origin/{{BASE_BRANCH}}`; never stack unrecorded branches on unmerged work.
- No force-push after review has begun unless explicitly coordinated and justified.
- Only the designated Tech Lead may merge a gated PR at its reviewed head. Nobody enables auto-merge or deletes unmerged remote branches.
- `MERGE-READY` requires the Tester and the Reviewer to approve the same current head and all required checks to pass at that head.

## Runtime state

Generated runtime files are local to this checkout and are not versioned: `.pi/agents/`, `.pi/orchestrator.md` and `.agents/runtimes/`. Regenerate them with the `agents-and-workflow` installer (`setup.sh`) instead of editing them by hand.

## Docs and skills

<!-- TODO: list the project docs and any agent skills a change may require, with links. -->
