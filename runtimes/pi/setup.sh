#!/usr/bin/env bash
# agents-and-workflow — installer for the Pi runtime adapter.
#
# Installs the portable workflow documents into a project, prepares one Git
# worktree per Coder slot and generates the local Pi agent definitions and
# Orchestrator bootstrap for that project only.
#
# Nothing is copied from the user's global Pi configuration and no credential
# is ever written into the project.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(dirname "$(dirname "$SCRIPT_DIR")")
TEMPLATES="$REPO_ROOT/templates"

PROJECT=""
CODER_COUNT=5
WORKTREE_ROOT=""
BASE_BRANCH="main"
BRANCH_PREFIX="team/wt"
MODEL=""
THINKING=""
CODER_THINKING=""
REVIEWER_MODEL=""
REVIEWER_THINKING=""
REVIEWER2_MODEL=""
REVIEWER2_THINKING=""
PRINCIPAL_MODEL=""
PRINCIPAL_THINKING=""
TESTER_MODEL=""
TESTER_THINKING=""
REVIEWER_ENV=""
CODER_GIT_IDENTITY=""
PRODUCTION_HOST=""
FORCE=0
DRY_RUN=0
VERIFY=0
FROM_ORIGIN=1
SHADOW_GLOBAL=1

usage() {
  cat <<'EOF'
Usage: runtimes/pi/setup.sh [options]

  --project DIR              Target Git repository (default: current directory)
  --coders N                 Number of Coder slots (default: 5, 1-12)
  --worktree-root DIR        Where slot worktrees live
                             (default: <parent of project>/<project-name>-slots)
  --base-branch NAME         Merge base branch (default: main)
  --branch-prefix PREFIX     Resident branch prefix (default: team/wt)
  --model REF                Pin Coder, Tester and Reviewer model, e.g. provider/model
  --thinking LEVEL           Pin Coder, Tester and Reviewer thinking level
  --coder-thinking LEVEL     Override the Coder thinking level
  --reviewer-model REF       Override the Reviewer pin ("inherit" = no pin)
  --reviewer-thinking LEVEL  Override the Reviewer thinking level
  --reviewer2-model REF      Optional Reviewer 2 pin ("inherit" = enabled, no pin)
  --reviewer2-thinking LEVEL Optional Reviewer 2 thinking level
  --no-reviewer2             Disable and remove the optional Reviewer 2 route
  --principal-model REF      Principal Engineer pin ("inherit" = no pin)
  --principal-thinking LEVEL Principal Engineer thinking level
  --tester-model REF         Override the Tester pin ("inherit" = no pin)
  --tester-thinking LEVEL    Override the Tester thinking level
  --reviewer-env FILE        Env file the Reviewer sources before gh writes
  --coder-git-identity "N <e>"  Optional per-slot git user.name/user.email
  --production-host NAME     Hostname marked production-only in the adapter
  --from-origin              Start worktrees from origin/<base> (default)
  --from-local               Start worktrees from the local <base> branch
  --allow-global-agents      Do not shadow out-of-range global Coder definitions
                             (leaves this project able to launch another
                             project's Coder; isolation is not guaranteed)
  --force                    Overwrite workflow documents that already exist,
                             discarding local edits
  --dry-run                  Print what would happen; change nothing
  --verify                   Check an existing installation instead of installing
  -h, --help                 Show this help

Exit codes: 0 success, 1 failure or failed verification, 2 usage error.
EOF
}

die() { printf 'error: %s\n' "$1" >&2; exit 1; }
die_usage() { printf 'error: %s\n' "$1" >&2; exit 2; }
warn() { printf 'warning: %s\n' "$1" >&2; }
info() { printf '%s\n' "$1"; }

abs_dir() {
  local d="$1" parent base
  if [ -d "$d" ]; then (cd "$d" && pwd -P); return 0; fi
  parent=$(dirname "$d")
  base=$(basename "$d")
  if [ -d "$parent" ]; then
    printf '%s/%s\n' "$(cd "$parent" && pwd -P)" "$base"
  else
    printf '%s\n' "$d"
  fi
}

need_value() { [ $# -ge 2 ] && [ -n "${2-}" ] || die_usage "option $1 needs a value"; }

tester_worktree() { printf '%s/tester' "$WORKTREE_ROOT"; }

reviewer2_enabled() { [ -n "$REVIEWER2_MODEL" ] || [ -n "$REVIEWER2_THINKING" ]; }

record_file() { printf '%s/.pi/agents-and-workflow.conf' "$1"; }

# Install parameters are persisted so that re-running and --verify do not depend
# on retyping flags, and so a re-install cannot silently change paths or pins.
load_record() {
  local file="$1" key value
  [ -f "$file" ] || return 0
  while IFS='=' read -r key value; do
    case "$key" in
      ''|'#'*) continue ;;
      CODER_COUNT) CODER_COUNT="$value" ;;
      WORKTREE_ROOT) WORKTREE_ROOT="$value" ;;
      BASE_BRANCH) BASE_BRANCH="$value" ;;
      BRANCH_PREFIX) BRANCH_PREFIX="$value" ;;
      MODEL) MODEL="$value" ;;
      THINKING) THINKING="$value" ;;
      CODER_THINKING) CODER_THINKING="$value" ;;
      REVIEWER_MODEL) REVIEWER_MODEL="$value" ;;
      REVIEWER_THINKING) REVIEWER_THINKING="$value" ;;
      REVIEWER2_MODEL) REVIEWER2_MODEL="$value" ;;
      REVIEWER2_THINKING) REVIEWER2_THINKING="$value" ;;
      PRINCIPAL_MODEL) PRINCIPAL_MODEL="$value" ;;
      PRINCIPAL_THINKING) PRINCIPAL_THINKING="$value" ;;
      TESTER_MODEL) TESTER_MODEL="$value" ;;
      TESTER_THINKING) TESTER_THINKING="$value" ;;
      REVIEWER_ENV) REVIEWER_ENV="$value" ;;
      CODER_GIT_IDENTITY) CODER_GIT_IDENTITY="$value" ;;
      PRODUCTION_HOST) PRODUCTION_HOST="$value" ;;
      FROM_ORIGIN) FROM_ORIGIN="$value" ;;
      SHADOW_GLOBAL) SHADOW_GLOBAL="$value" ;;
    esac
  done < "$file"
}

write_record() {
  local file
  file=$(record_file "$PROJECT")
  if [ "$DRY_RUN" = 1 ]; then
    info "  would record install parameters in $file"
    return 0
  fi
  mkdir -p "$(dirname "$file")"
  {
    printf '# agents-and-workflow install parameters (generated, not versioned)\n'
    printf '# Edit by re-running the installer with different flags, not by hand.\n'
    printf 'INSTALLED_AT=%s\n' "$GENERATED_AT"
    printf 'CODER_COUNT=%s\n' "$CODER_COUNT"
    printf 'WORKTREE_ROOT=%s\n' "$WORKTREE_ROOT"
    printf 'BASE_BRANCH=%s\n' "$BASE_BRANCH"
    printf 'BRANCH_PREFIX=%s\n' "$BRANCH_PREFIX"
    printf 'MODEL=%s\n' "$MODEL"
    printf 'THINKING=%s\n' "$THINKING"
    printf 'CODER_THINKING=%s\n' "$CODER_THINKING"
    printf 'REVIEWER_MODEL=%s\n' "$REVIEWER_MODEL"
    printf 'REVIEWER_THINKING=%s\n' "$REVIEWER_THINKING"
    printf 'REVIEWER2_MODEL=%s\n' "$REVIEWER2_MODEL"
    printf 'REVIEWER2_THINKING=%s\n' "$REVIEWER2_THINKING"
    printf 'PRINCIPAL_MODEL=%s\n' "$PRINCIPAL_MODEL"
    printf 'PRINCIPAL_THINKING=%s\n' "$PRINCIPAL_THINKING"
    printf 'TESTER_MODEL=%s\n' "$TESTER_MODEL"
    printf 'TESTER_THINKING=%s\n' "$TESTER_THINKING"
    printf 'REVIEWER_ENV=%s\n' "$REVIEWER_ENV"
    printf 'CODER_GIT_IDENTITY=%s\n' "$CODER_GIT_IDENTITY"
    printf 'PRODUCTION_HOST=%s\n' "$PRODUCTION_HOST"
    printf 'FROM_ORIGIN=%s\n' "$FROM_ORIGIN"
    printf 'SHADOW_GLOBAL=%s\n' "$SHADOW_GLOBAL"
  } > "$file"
  info "  recorded install parameters in $file"
}

PROJECT_ARG=""
_prev=""
for _a in "$@"; do
  if [ "$_prev" = "--project" ]; then PROJECT_ARG="$_a"; _prev=""; continue; fi
  case "$_a" in
    --project) _prev="--project" ;;
    --project=*) PROJECT_ARG="${_a#--project=}" ;;
  esac
done
if [ -z "$PROJECT_ARG" ]; then PROJECT_ARG=$(pwd); fi
if [ -d "$PROJECT_ARG" ]; then
  load_record "$(record_file "$(cd "$PROJECT_ARG" && pwd -P)")"
fi

while [ $# -gt 0 ]; do
  case "$1" in
    --project) need_value "$@"; PROJECT="$2"; shift 2 ;;
    --coders) need_value "$@"; CODER_COUNT="$2"; shift 2 ;;
    --worktree-root) need_value "$@"; WORKTREE_ROOT="$2"; shift 2 ;;
    --base-branch) need_value "$@"; BASE_BRANCH="$2"; shift 2 ;;
    --branch-prefix) need_value "$@"; BRANCH_PREFIX="$2"; shift 2 ;;
    --model) need_value "$@"; MODEL="$2"; shift 2 ;;
    --thinking) need_value "$@"; THINKING="$2"; shift 2 ;;
    --coder-thinking) need_value "$@"; CODER_THINKING="$2"; shift 2 ;;
    --reviewer-model) need_value "$@"; REVIEWER_MODEL="$2"; shift 2 ;;
    --reviewer-thinking) need_value "$@"; REVIEWER_THINKING="$2"; shift 2 ;;
    --reviewer2-model) need_value "$@"; REVIEWER2_MODEL="$2"; shift 2 ;;
    --reviewer2-thinking) need_value "$@"; REVIEWER2_THINKING="$2"; shift 2 ;;
    --no-reviewer2) REVIEWER2_MODEL=""; REVIEWER2_THINKING=""; shift ;;
    --principal-model) need_value "$@"; PRINCIPAL_MODEL="$2"; shift 2 ;;
    --principal-thinking) need_value "$@"; PRINCIPAL_THINKING="$2"; shift 2 ;;
    --tester-model) need_value "$@"; TESTER_MODEL="$2"; shift 2 ;;
    --tester-thinking) need_value "$@"; TESTER_THINKING="$2"; shift 2 ;;
    --reviewer-env) need_value "$@"; REVIEWER_ENV="$2"; shift 2 ;;
    --coder-git-identity) need_value "$@"; CODER_GIT_IDENTITY="$2"; shift 2 ;;
    --production-host) need_value "$@"; PRODUCTION_HOST="$2"; shift 2 ;;
    --from-origin) FROM_ORIGIN=1; shift ;;
    --from-local) FROM_ORIGIN=0; shift ;;
    --allow-global-agents) SHADOW_GLOBAL=0; shift ;;
    --force) FORCE=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --verify) VERIFY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die_usage "unknown option: $1" ;;
  esac
done

case "$CODER_COUNT" in
  ''|*[!0-9]*) die_usage "--coders must be a number" ;;
esac
[ "$CODER_COUNT" -ge 1 ] && [ "$CODER_COUNT" -le 12 ] || die_usage "--coders must be between 1 and 12"

[ -n "$PROJECT" ] || PROJECT=$(pwd)
[ -d "$PROJECT" ] || die_usage "project directory does not exist: $PROJECT"

PROJECT=$(cd "$PROJECT" && pwd -P)
TOPLEVEL=$(git -C "$PROJECT" rev-parse --show-toplevel 2>/dev/null) \
  || die "not a Git repository: $PROJECT"
[ "$TOPLEVEL" = "$PROJECT" ] || die "run this at the repository root ($TOPLEVEL)"
git -C "$PROJECT" rev-parse --verify -q HEAD >/dev/null 2>&1 \
  || die "the repository has no commits yet"

PROJECT_NAME=$(basename "$PROJECT")
PROJECT_ROOT=$PROJECT
INSTANCE_PREFIX="pi_$(printf '%s' "$PROJECT_NAME" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9][^a-z0-9]*/_/g; s/^_*//; s/_*$//')"
WORKTREE_ROOT=${WORKTREE_ROOT:-"$(dirname "$PROJECT")/$PROJECT_NAME-slots"}
case "$WORKTREE_ROOT" in
  /*) ;;
  *) WORKTREE_ROOT="$PROJECT/$WORKTREE_ROOT" ;;
esac
WORKTREE_ROOT=${WORKTREE_ROOT%/}
WORKTREE_ROOT=$(abs_dir "$WORKTREE_ROOT")
TESTER_WORKTREE=$(tester_worktree)

PI_AGENT_DIR=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}

if [ -n "$REVIEWER_ENV" ]; then
  REVIEWER_ENV=$(abs_dir "$REVIEWER_ENV")
fi

HAS_ORIGIN=0
if git -C "$PROJECT" remote get-url origin >/dev/null 2>&1; then HAS_ORIGIN=1; fi

BASE_REF=""
if [ "$HAS_ORIGIN" = 1 ] && [ "$FROM_ORIGIN" = 1 ]; then
  git -C "$PROJECT" rev-parse --verify -q "refs/remotes/origin/$BASE_BRANCH" >/dev/null 2>&1 \
    && BASE_REF="origin/$BASE_BRANCH"
fi
if [ -z "$BASE_REF" ]; then
  git -C "$PROJECT" rev-parse --verify -q "refs/heads/$BASE_BRANCH" >/dev/null 2>&1 \
    || die "base branch '$BASE_BRANCH' not found locally or on origin; local branches: $(git -C "$PROJECT" for-each-ref --format='%(refname:short)' refs/heads | tr '\n' ' ')"
  BASE_REF="$BASE_BRANCH"
  if [ "$HAS_ORIGIN" = 1 ] && [ "$FROM_ORIGIN" = 1 ]; then
    warn "origin/$BASE_BRANCH not found; slots start from the local '$BASE_BRANCH' branch, which may be stale"
  fi
fi

PI_BINARY=$(command -v pi 2>/dev/null || true)
[ -n "$PI_BINARY" ] || PI_BINARY="pi (not found on PATH)"
PI_PACKAGES="none detected"
if command -v pi >/dev/null 2>&1; then
  detected=$(pi list 2>/dev/null | awk '/^ +[a-z]+:/{print $1; exit}')
  [ -n "${detected:-}" ] && PI_PACKAGES="$detected"
fi

# ---------------------------------------------------------------- generation

MODEL_BLOCK=""
IDENTITY_BLOCK=""
OTHER_CHECKOUTS=""
SLOT_TABLE=""
MODEL_TABLE=""
PRODUCTION_HOST_NOTE=""
GENERATED_AT=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

build_model_block() {
  # $1 model, $2 thinking
  local m="${1:-}" t="${2:-}" out=""
  case "$m" in inherit) m="" ;; esac
  case "$t" in inherit) t="" ;; esac
  if [ -n "$m" ]; then
    out="model: $m"
    [ -n "$t" ] && out="$out
thinking: $t"
    out="$out
allow-model-override: false"
  elif [ -n "$t" ]; then
    out="thinking: $t"
  else
    out="# model not pinned: this role inherits the parent session's model and thinking level"
  fi
  printf '%s' "$out"
}

model_label() {
  local m="${1:-}"; case "$m" in inherit) m="" ;; esac
  if [ -n "$m" ]; then printf '%s' "$m"; else printf 'inherit'; fi
}

slot_path() { printf '%s/slot-%s' "$WORKTREE_ROOT" "$1"; }
slot_branch() { printf '%s%s' "$BRANCH_PREFIX" "$1"; }

build_tables() {
  local i p b
  SLOT_TABLE="| Slot | Worktree | Resident branch | Agent definition |"
  SLOT_TABLE="$SLOT_TABLE
| --- | --- | --- | --- |"
  i=1
  while [ "$i" -le "$CODER_COUNT" ]; do
    p=$(slot_path "$i"); b=$(slot_branch "$i")
    SLOT_TABLE="$SLOT_TABLE
| Coder $i | \`$p\` | \`$b\` | \`coder-$i\` |"
    i=$((i + 1))
  done

  MODEL_TABLE="| Role | Model | Thinking | Launched by |"
  MODEL_TABLE="$MODEL_TABLE
| --- | --- | --- | --- |"
  MODEL_TABLE="$MODEL_TABLE
| Orchestrator | user's session model | user's choice | user |"
  MODEL_TABLE="$MODEL_TABLE
| Coder (\`coder-1\` … \`coder-$CODER_COUNT\`) | $(model_label "$MODEL") | ${CODER_THINKING:-${THINKING:-model default}} | Orchestrator |"
  MODEL_TABLE="$MODEL_TABLE
| Tester | $(model_label "${TESTER_MODEL:-$MODEL}") | ${TESTER_THINKING:-${THINKING:-model default}} | Orchestrator |"
  MODEL_TABLE="$MODEL_TABLE
| Reviewer | $(model_label "${REVIEWER_MODEL:-$MODEL}") | ${REVIEWER_THINKING:-${THINKING:-model default}} | Orchestrator |"
  if reviewer2_enabled; then
    MODEL_TABLE="$MODEL_TABLE
| Reviewer 2 (\`reviewer-2\`) | $(model_label "${REVIEWER2_MODEL:-$MODEL}") | ${REVIEWER2_THINKING:-${THINKING:-model default}} | Orchestrator |"
  fi
  MODEL_TABLE="$MODEL_TABLE
| Principal Engineer | $(model_label "${PRINCIPAL_MODEL:-$MODEL}") | ${PRINCIPAL_THINKING:-${THINKING:-model default}} | user only |"
}

build_reviewer2_blocks() {
  REVIEWER2_TEAM_BLOCK=""
  REVIEWER2_T3_INSTANCE_LIST=""
  REVIEWER2_T3_TABLE_ROW=""
  REVIEWER2_ROUTE_NOTE="No optional Reviewer 2 route is configured; Reviewer 1 (\`reviewer\`) handles all reviews."
  if reviewer2_enabled; then
    REVIEWER2_TEAM_BLOCK="
- \`reviewer-2\` — optional Reviewer 2 route for critical architecture, shared engines or contracts, security/privacy and cross-module changes; read-only code review in the canonical checkout. No slot."
    REVIEWER2_T3_INSTANCE_LIST=", \`${INSTANCE_PREFIX}_reviewer_2\`"
    REVIEWER2_T3_TABLE_ROW="| \`${INSTANCE_PREFIX}_reviewer_2\` | \`--tools read,bash --exclude-tools 'mcp__*' --append-system-prompt ${PROJECT_ROOT}/.pi/agents/reviewer-2.md\` |
"
    REVIEWER2_ROUTE_NOTE="Optional Reviewer 2 is \`reviewer-2\` / \`${INSTANCE_PREFIX}_reviewer_2\`; both routes use the same read-only Reviewer contract and a verdict from either is the single Reviewer verdict."
  fi
}

build_coder_lists() {
  # Sets OTHER_CHECKOUTS for coder $1 (global result).
  local n="$1" i p
  OTHER_CHECKOUTS="- \`$PROJECT\` (canonical Orchestrator/Reviewer checkout, \`$BASE_BRANCH\`)"
  i=1
  while [ "$i" -le "$CODER_COUNT" ]; do
    if [ "$i" -ne "$n" ]; then
      p=$(slot_path "$i")
      OTHER_CHECKOUTS="$OTHER_CHECKOUTS
- \`$p\` (Coder slot $i)"
    fi
    i=$((i + 1))
  done
}

build_tester_lists() {
  # The Tester must never verify by inspecting a Coder's working tree.
  local i p
  OTHER_CHECKOUTS="- \`$PROJECT\` (canonical Orchestrator/Reviewer checkout, \`$BASE_BRANCH\`)"
  i=1
  while [ "$i" -le "$CODER_COUNT" ]; do
    p=$(slot_path "$i")
    OTHER_CHECKOUTS="$OTHER_CHECKOUTS
- \`$p\` (Coder slot $i)"
    i=$((i + 1))
  done
}

build_identity_block() {
  if [ -n "$REVIEWER_ENV" ]; then
    IDENTITY_BLOCK="## GitHub identity (independent — use it for every GitHub action)

The Coder and the user authenticate as their own account; you must not. Before any \`gh\` command that writes to GitHub, load your own identity:

\`\`\`bash
source $REVIEWER_ENV
\`\`\`

Never run \`gh auth login\`, never use the shared credential for a review, and never push code with it."
  else
    IDENTITY_BLOCK="## GitHub identity

Use the ambient \`gh\` credentials. Before posting a review, confirm \`gh auth status\` and state the identity you will post as. Never run \`gh auth login\` and never change the stored credential."
  fi
}

build_production_note() {
  if [ -n "$PRODUCTION_HOST" ]; then
    PRODUCTION_HOST_NOTE="## Production host

\`$PRODUCTION_HOST\` is production only. Read-only inspection is allowed; never build, test, install dependencies, create a worktree or start a dev server there. Every check runs on the development machine."
  else
    PRODUCTION_HOST_NOTE="## Production host

No production-only host is declared for this project. If one exists, add \`--production-host <name>\` and re-run the installer."
  fi
}

# Replaces {{PLACEHOLDER}} tokens from the shell variables of the same name.
render() {
  local tpl="$1" out="$2" content name value
  [ -f "$tpl" ] || die "missing template: $tpl"
  content=$(cat "$tpl")
  for name in PROJECT_NAME PROJECT_ROOT BASE_BRANCH CODER_COUNT WORKTREE_ROOT \
              AGENT_NAME CODER_INDEX WORKTREE_PATH RESIDENT_BRANCH OTHER_CHECKOUTS \
              MODEL_BLOCK IDENTITY_BLOCK BRANCH_PREFIX SLOT_TABLE SLOT_EXAMPLE \
              CODER_AGENT_NAMES MODEL_TABLE PI_BINARY PI_PACKAGES GENERATED_AT \
              PRODUCTION_HOST_NOTE TESTER_WORKTREE INSTANCE_PREFIX \
              REVIEWER_AGENT_NAME REVIEWER2_TEAM_BLOCK REVIEWER2_T3_INSTANCE_LIST \
              REVIEWER2_T3_TABLE_ROW REVIEWER2_ROUTE_NOTE; do
    eval "value=\${$name-}"
    content=${content//"{{$name}}"/$value}
  done
  if [ "$DRY_RUN" = 1 ]; then
    info "  would write $out"
    return 0
  fi
  mkdir -p "$(dirname "$out")"
  printf '%s\n' "$content" > "$out"
}

# ---------------------------------------------------------------- install

conflicts=0
installed=0

install_doc() {
  local src="$1" dest="$2"
  if [ -f "$dest" ] && cmp -s "$src" "$dest"; then
    info "  unchanged $dest"
    return 0
  fi
  if [ -f "$dest" ] && [ "$FORCE" != 1 ]; then
    warn "exists and differs, left untouched: $dest (re-run with --force to replace it and discard local edits)"
    conflicts=$((conflicts + 1))
    return 0
  fi
  if [ "$DRY_RUN" = 1 ]; then
    info "  would install $dest"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest"
  installed=$((installed + 1))
  info "  installed $dest"
}

prepare_worktree() {
  local n="$1" dir branch
  dir=$(slot_path "$n")
  branch=$(slot_branch "$n")

  if git -C "$PROJECT" worktree list --porcelain | grep -Fqx "worktree $dir"; then
    info "  reuse existing worktree $dir"
    return 0
  fi
  if [ -e "$dir" ]; then
    warn "$dir exists but is not a registered worktree of this repository; leaving it alone"
    conflicts=$((conflicts + 1))
    return 0
  fi
  if [ "$DRY_RUN" = 1 ]; then
    info "  would create worktree $dir on $branch from $BASE_REF"
    return 0
  fi
  if git -C "$PROJECT" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$PROJECT" worktree add "$dir" "$branch" >/dev/null
  else
    git -C "$PROJECT" worktree add -b "$branch" "$dir" "$BASE_REF" >/dev/null
  fi
  info "  created worktree $dir on $branch"
}

prepare_tester_worktree() {
  # A dedicated detached checkout, so verification never runs in a Coder
  # worktree and never needs the canonical checkout to move off <base>.
  local dir
  dir=$(tester_worktree)
  if git -C "$PROJECT" worktree list --porcelain | grep -Fqx "worktree $dir"; then
    info "  reuse existing verification checkout $dir"
    return 0
  fi
  if [ -e "$dir" ]; then
    warn "$dir exists but is not a registered worktree of this repository; leaving it alone"
    conflicts=$((conflicts + 1))
    return 0
  fi
  if [ "$DRY_RUN" = 1 ]; then
    info "  would create verification checkout $dir at $BASE_REF (detached)"
    return 0
  fi
  git -C "$PROJECT" worktree add --detach "$dir" "$BASE_REF" >/dev/null
  info "  created verification checkout $dir (detached)"
}

apply_coder_identity() {
  local n="$1" dir name email
  [ -n "$CODER_GIT_IDENTITY" ] || return 0
  dir=$(slot_path "$n")
  name=${CODER_GIT_IDENTITY%% <*}
  email=${CODER_GIT_IDENTITY#*<}
  email=${email%>}
  [ -n "$name" ] && [ -n "$email" ] || die_usage "--coder-git-identity must look like 'Name <email>'"
  if [ "$DRY_RUN" = 1 ]; then
    info "  would set git identity '$name <$email>' in $dir"
    return 0
  fi
  git -C "$dir" config user.name "$name"
  git -C "$dir" config user.email "$email"
  info "  set git identity '$name <$email>' in $dir"
}

exclude_begin='# >>> agents-and-workflow (generated runtime state; not versioned) >>>'
exclude_end='# <<< agents-and-workflow <<<'
exclude_block=$(cat <<'EOF'
# >>> agents-and-workflow (generated runtime state; not versioned) >>>
.pi/agents/
.pi/orchestrator.md
.pi/agents-and-workflow.conf
.agents/runtimes/
# <<< agents-and-workflow <<<
EOF
)

exclude_file() {
  local f
  f=$(cd "$PROJECT" && git rev-parse --git-path info/exclude)
  case "$f" in /*) ;; *) f="$PROJECT/$f" ;; esac
  printf '%s' "$f"
}

apply_exclude() {
  local file tmp begin_count end_count begin_line end_line
  file=$(exclude_file)
  mkdir -p "$(dirname "$file")"
  touch "$file"

  begin_count=$(grep -Fxc "$exclude_begin" "$file" || true)
  end_count=$(grep -Fxc "$exclude_end" "$file" || true)
  begin_line=0
  end_line=0
  if [ "$begin_count" -eq 0 ] && [ "$end_count" -eq 0 ]; then
    : # no managed block yet; append one below
  elif [ "$begin_count" -eq 1 ] && [ "$end_count" -eq 1 ]; then
    begin_line=$(grep -Fnx "$exclude_begin" "$file" | cut -d: -f1)
    end_line=$(grep -Fnx "$exclude_end" "$file" | cut -d: -f1)
    if [ "$begin_line" -ge "$end_line" ]; then
      die "refusing to update $file: the agents-and-workflow closing marker precedes the opening marker; repair or remove the markers by hand; no entries were deleted"
    fi
  else
    die "refusing to update $file: expected exactly one agents-and-workflow marker pair, found $begin_count opening and $end_count closing marker line(s); repair or remove the markers by hand; no entries were deleted"
  fi

  tmp=$(mktemp)
  if [ "$begin_count" -eq 0 ]; then
    cat "$file" > "$tmp"
  else
    awk -v b="$begin_line" -v e="$end_line" 'NR < b || NR > e { print }' "$file" > "$tmp"
  fi
  if [ -s "$tmp" ] && [ -n "$(tail -c 1 "$tmp")" ]; then
    printf '\n' >> "$tmp"
  fi
  printf '%s\n' "$exclude_block" >> "$tmp"
  if cmp -s "$tmp" "$file"; then
    rm -f "$tmp"
    info "  git exclude block is current"
    return 0
  fi
  if [ "$DRY_RUN" = 1 ]; then
    rm -f "$tmp"
    info "  would update the generated-runtime exclude block in $file"
    return 0
  fi
  mv "$tmp" "$file"
  info "  updated git exclude $file"
}

# Writes a fail-closed stub under a name this project must not use. `enabled:
# false` cannot do this job: disabled definitions are dropped before the
# project/global merge, so the global one would survive. Hiding it from the
# roster and removing its tools does the job in two layers, and the body makes a
# manual launch stop instead of working in the wrong project.
write_shadow_stub() {
  local name="$1" reason="$2" out="$PROJECT/.pi/agents/$1.md"
  if [ "$DRY_RUN" = 1 ]; then
    info "  would override '$name' with a no-tool stub ($reason)"
    return 0
  fi
  mkdir -p "$(dirname "$out")"
  {
    printf -- '---\n'
    printf 'name: %s\n' "$name"
    printf 'description: Unavailable in this project — it configures %s Coder slot(s). Never launch %s here.\n' "$CODER_COUNT" "$name"
    printf 'cwd: %s\n' "$PROJECT"
    printf 'visible-to: none\n'
    printf 'tools: none\n'
    printf 'mode: background\n'
    printf 'auto-exit: true\n'
    printf -- '---\n\n'
    printf 'This file overrides a `%s` definition that is not part of this project (%s).\n\n' "$name" "$reason"
    printf 'This project configures %s Coder slot(s): %s.\n\n' "$CODER_COUNT" "$CODER_AGENT_NAMES"
    printf 'If you were launched anyway, do nothing at all — no reads, no commands, no\n'
    printf 'writes, no GitHub actions. Reply with exactly:\n\n'
    printf '"%s is not configured for this project; use %s."\n' "$name" "$CODER_AGENT_NAMES"
  } > "$out"
  info "  overrode '$name' with a no-tool stub ($reason)"
}

shadow_conflicting_global_agents() {
  # A project's own definitions win only for the names it defines. Out-of-range
  # global Coder definitions (coder-4 in a 3-slot project, etc.) would otherwise
  # stay launchable from this checkout and point at another project's worktree.
  local dir="$PI_AGENT_DIR/agents" src name idx
  [ "$SHADOW_GLOBAL" = 1 ] || return 0
  [ -d "$dir" ] || return 0
  for src in "$dir"/*.md; do
    [ -f "$src" ] || continue
    name=$(frontmatter_value "$src" name 2>/dev/null || true)
    case "${name:-}" in
      coder) idx=0 ;;
      coder-*) idx=${name#coder-} ;;
      *) continue ;;
    esac
    case "$idx" in ''|*[!0-9]*) continue ;; esac
    if [ "$idx" -ge 1 ] && [ "$idx" -le "$CODER_COUNT" ]; then continue; fi
    write_shadow_stub "$name" "a global definition for another project"
  done
}

prune_stale_coders() {
  # A smaller --coders must not leave last install's live definition behind,
  # still bound to a worktree this project no longer assigns.
  local f name idx
  for f in "$PROJECT"/.pi/agents/coder*.md; do
    [ -f "$f" ] || continue
    name=$(frontmatter_value "$f" name 2>/dev/null || true)
    case "${name:-}" in
      coder) idx=0 ;;
      coder-*) idx=${name#coder-} ;;
      *) continue ;;
    esac
    case "$idx" in ''|*[!0-9]*) continue ;; esac
    if [ "$idx" -ge 1 ] && [ "$idx" -le "$CODER_COUNT" ]; then continue; fi
    write_shadow_stub "$name" "a slot this project no longer configures"
  done
}

# Recognize authority clauses shipped in previous project guides, including Markdown emphasis.
legacy_authority_lines() {
  grep -inE 'only the user merges|user (alone merges|is the only merger)|no agent merges|agents never merge|top-level session.*is the.*orchestrator' "$PROJECT/AGENTS.md"
}

run_install() {
  build_tables
  build_identity_block
  build_production_note
  build_reviewer2_blocks

  info "agents-and-workflow → $PROJECT"
  info "  base: $BASE_REF   coders: $CODER_COUNT   worktrees: $WORKTREE_ROOT"

  info "Workflow documents (installation grants no project GO, task GO or merge authority)"
  install_doc "$REPO_ROOT/TECH_LEAD.md" "$PROJECT/TECH_LEAD.md"
  install_doc "$TEMPLATES/.agents/WORKFLOW.md" "$PROJECT/.agents/WORKFLOW.md"
  install_doc "$TEMPLATES/.agents/roles/orchestrator.md" "$PROJECT/.agents/roles/orchestrator.md"
  install_doc "$TEMPLATES/.agents/roles/coder.md" "$PROJECT/.agents/roles/coder.md"
  install_doc "$TEMPLATES/.agents/roles/tester.md" "$PROJECT/.agents/roles/tester.md"
  install_doc "$TEMPLATES/.agents/roles/reviewer.md" "$PROJECT/.agents/roles/reviewer.md"
  install_doc "$TEMPLATES/.agents/roles/principal-engineer.md" "$PROJECT/.agents/roles/principal-engineer.md"
  if [ -f "$PROJECT/AGENTS.md" ]; then
    info "  AGENTS.md exists, left untouched (reconcile its authority rules with TECH_LEAD.md and templates/AGENTS.md)"
    if legacy_authority_lines; then
      warn "legacy authority rules above in $PROJECT/AGENTS.md must be reconciled before using this workflow"
      conflicts=$((conflicts + 1))
    fi
  else
    render "$TEMPLATES/AGENTS.md" "$PROJECT/AGENTS.md"
  fi

  info "Coder worktrees"
  local n
  n=1
  while [ "$n" -le "$CODER_COUNT" ]; do
    prepare_worktree "$n"
    apply_coder_identity "$n"
    n=$((n + 1))
  done

  info "Tester verification checkout"
  prepare_tester_worktree

  info "Pi runtime state (git-excluded)"
  apply_exclude

  n=1
  while [ "$n" -le "$CODER_COUNT" ]; do
    AGENT_NAME="coder-$n"
    CODER_INDEX="$n"
    WORKTREE_PATH=$(slot_path "$n")
    RESIDENT_BRANCH=$(slot_branch "$n")
    MODEL_BLOCK=$(build_model_block "$MODEL" "${CODER_THINKING:-$THINKING}")
    build_coder_lists "$n"
    render "$SCRIPT_DIR/agents/coder.template.md" "$PROJECT/.pi/agents/$(lower "$AGENT_NAME").md"
    n=$((n + 1))
  done

  MODEL_BLOCK=$(build_model_block "${TESTER_MODEL:-$MODEL}" "${TESTER_THINKING:-$THINKING}")
  build_tester_lists
  render "$SCRIPT_DIR/agents/tester.template.md" "$PROJECT/.pi/agents/tester.md"

  REVIEWER_AGENT_NAME="reviewer"
  MODEL_BLOCK=$(build_model_block "${REVIEWER_MODEL:-$MODEL}" "${REVIEWER_THINKING:-$THINKING}")
  render "$SCRIPT_DIR/agents/reviewer.template.md" "$PROJECT/.pi/agents/reviewer.md"
  if reviewer2_enabled; then
    REVIEWER_AGENT_NAME="reviewer-2"
    MODEL_BLOCK=$(build_model_block "${REVIEWER2_MODEL:-$MODEL}" "${REVIEWER2_THINKING:-$THINKING}")
    render "$SCRIPT_DIR/agents/reviewer.template.md" "$PROJECT/.pi/agents/reviewer-2.md"
  elif [ -f "$PROJECT/.pi/agents/reviewer-2.md" ]; then
    if [ "$DRY_RUN" = 1 ]; then
      info "  would remove stale $PROJECT/.pi/agents/reviewer-2.md"
    else
      rm -f "$PROJECT/.pi/agents/reviewer-2.md"
      info "  removed stale $PROJECT/.pi/agents/reviewer-2.md (Reviewer 2 is not configured)"
    fi
  fi
  MODEL_BLOCK=$(build_model_block "${PRINCIPAL_MODEL:-$MODEL}" "${PRINCIPAL_THINKING:-$THINKING}")
  render "$SCRIPT_DIR/agents/principal-engineer.template.md" "$PROJECT/.pi/agents/principal-engineer.md"

  SLOT_EXAMPLE=$(slot_path 1)
  CODER_AGENT_NAMES="coder-1"
  n=2
  while [ "$n" -le "$CODER_COUNT" ]; do
    CODER_AGENT_NAMES="$CODER_AGENT_NAMES, coder-$n"
    n=$((n + 1))
  done
  render "$SCRIPT_DIR/config/orchestrator.template.md" "$PROJECT/.pi/orchestrator.md"
  render "$SCRIPT_DIR/config/adapter.template.md" "$PROJECT/.agents/runtimes/pi.md"

  shadow_conflicting_global_agents
  prune_stale_coders
  write_record

  info ""
  info "Done: $installed files installed, $conflicts conflict(s)."
  if [ "$DRY_RUN" = 1 ]; then
    info "Dry run: nothing was written."
  fi
  if [ "$conflicts" -gt 0 ]; then
    warn "some files were left untouched; resolve the conflicts above. Existing AGENTS.md files require manual reconciliation."
    return 1
  fi
  if [ "$DRY_RUN" = 1 ]; then
    return 0
  fi

  info ""
  info "Next steps"
  info "  1. Complete the TODOs in $PROJECT/AGENTS.md (stack, architecture, verification commands)."
  info "  2. Start Pi in $PROJECT so it discovers .pi/agents/ (never from \$HOME)."
  info "  3. Optional: add the T3 Code provider instances from runtimes/pi/config/t3-provider.example.json"
  info "     so the Orchestrator session loads $PROJECT/.pi/orchestrator.md."
  info "     For the optional t3 delegation mode, create the ${INSTANCE_PREFIX}_coder_<n>,"
  info "     ${INSTANCE_PREFIX}_tester and ${INSTANCE_PREFIX}_reviewer instances too."
  if reviewer2_enabled; then
    info "     Add the optional ${INSTANCE_PREFIX}_reviewer_2 instance for Reviewer 2."
  fi
  info "  4. Verify any time: $0 --project $PROJECT --verify"
}

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# ---------------------------------------------------------------- verify

checks_failed=0
checks_passed=0

check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    info "  PASS  $label"
    checks_passed=$((checks_passed + 1))
  else
    info "  FAIL  $label"
    checks_failed=$((checks_failed + 1))
  fi
}

frontmatter_value() {
  # $1 file, $2 key
  awk -v key="$2" 'NR==1 && $0!="---" {exit 1} NR>1 && $0=="---" {exit} NR>1 && index($0, key ":")==1 {sub(key ": *", ""); print; exit}' "$1"
}

file_has() { [ -f "$1" ] && grep -q -- "$2" "$1"; }
no_secrets() {
  local f
  for f in "$@"; do
    [ -f "$f" ] || return 1
    grep -Eq '(sk-[A-Za-z0-9_-]{16,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY)' "$f" && return 1
  done
  return 0
}
self_contained() {
  local f
  for f in "$@"; do
    [ -f "$f" ] || return 1
    grep -q -- "$REPO_ROOT" "$f" && return 1
  done
  return 0
}
worktree_clean() {
  [ -d "$1" ] || return 1
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  [ -z "$(git -C "$1" status --porcelain)" ]
}
tester_not_slot() {
  local i=1
  while [ "$i" -le "$CODER_COUNT" ]; do
    [ "$(slot_path "$i")" = "$TESTER_WORKTREE" ] && return 1
    i=$((i + 1))
  done
  return 0
}

worktree_is_registered() {
  git -C "$PROJECT" worktree list --porcelain | grep -Fqx "worktree $1"
}

run_verify() {
  build_tables
  info "Verifying $PROJECT"
  local n p a s name idx rel

  check "AGENTS.md present" test -f "$PROJECT/AGENTS.md"
  check "TECH_LEAD.md present" test -f "$PROJECT/TECH_LEAD.md"
  check "TECH_LEAD.md matches source contract" cmp -s "$REPO_ROOT/TECH_LEAD.md" "$PROJECT/TECH_LEAD.md"
  if [ -f "$PROJECT/AGENTS.md" ] && legacy_authority_lines; then
    warn "reconcile the legacy authority rules above in $PROJECT/AGENTS.md before using this workflow"
    checks_failed=$((checks_failed + 1))
  fi
  check "WORKFLOW.md present" test -f "$PROJECT/.agents/WORKFLOW.md"
  check "orchestrator role present" test -f "$PROJECT/.agents/roles/orchestrator.md"
  check "coder role present" test -f "$PROJECT/.agents/roles/coder.md"
  check "tester role present" test -f "$PROJECT/.agents/roles/tester.md"
  check "reviewer role present" test -f "$PROJECT/.agents/roles/reviewer.md"
  check "principal-engineer role present" test -f "$PROJECT/.agents/roles/principal-engineer.md"
  for rel in .agents/WORKFLOW.md \
             .agents/roles/orchestrator.md \
             .agents/roles/coder.md \
             .agents/roles/tester.md \
             .agents/roles/reviewer.md \
             .agents/roles/principal-engineer.md; do
    if [ -f "$PROJECT/$rel" ]; then
      check "$PROJECT/$rel matches vendored template" cmp -s "$TEMPLATES/$rel" "$PROJECT/$rel"
    fi
  done
  check "runtime adapter present" test -f "$PROJECT/.agents/runtimes/pi.md"
  check "orchestrator bootstrap present" test -f "$PROJECT/.pi/orchestrator.md"

  n=1
  while [ "$n" -le "$CODER_COUNT" ]; do
    p=$(slot_path "$n"); a="$PROJECT/.pi/agents/coder-$n.md"
    check "coder-$n definition present" test -f "$a"
    check "coder-$n definition is bound to $p" grep -qx "cwd: $p" "$a"
    check "coder-$n worktree registered" worktree_is_registered "$p"
    check "coder-$n worktree exists and is clean" worktree_clean "$p"
    n=$((n + 1))
  done

  check "reviewer definition bound to $PROJECT" grep -qx "cwd: $PROJECT" "$PROJECT/.pi/agents/reviewer.md"
  if reviewer2_enabled; then
    check "reviewer-2 definition present" test -f "$PROJECT/.pi/agents/reviewer-2.md"
    check "reviewer-2 definition bound to $PROJECT" grep -qx "cwd: $PROJECT" "$PROJECT/.pi/agents/reviewer-2.md"
    check "reviewer-2 tool set is read-only" grep -qx "tools: read,bash" "$PROJECT/.pi/agents/reviewer-2.md"
    check "reviewer-2 generated file contains no credentials" no_secrets "$PROJECT/.pi/agents/reviewer-2.md"
    check "reviewer-2 installation is independent of the template repository" self_contained "$PROJECT/.pi/agents/reviewer-2.md"
  else
    check "no stale reviewer-2 definition" test ! -f "$PROJECT/.pi/agents/reviewer-2.md"
  fi
  check "principal-engineer definition bound to $PROJECT" grep -qx "cwd: $PROJECT" "$PROJECT/.pi/agents/principal-engineer.md"
  check "tester definition bound to $TESTER_WORKTREE" grep -qx "cwd: $TESTER_WORKTREE" "$PROJECT/.pi/agents/tester.md"
  check "tester verification checkout registered" worktree_is_registered "$TESTER_WORKTREE"
  check "tester checkout is not a coder slot" tester_not_slot
  check "tester tool set is read-only" grep -qx "tools: read,bash" "$PROJECT/.pi/agents/tester.md"
  check "reviewer tool set is read-only" grep -qx "tools: read,bash" "$PROJECT/.pi/agents/reviewer.md"
  check "generated files contain no credentials" no_secrets "$PROJECT/.pi/orchestrator.md" "$PROJECT/.agents/runtimes/pi.md" "$PROJECT/.pi/agents/tester.md" "$PROJECT/.pi/agents/reviewer.md"
  check "installation is independent of the template repository" self_contained \
    "$PROJECT/.agents/runtimes/pi.md" "$PROJECT/.pi/orchestrator.md" \
    "$PROJECT/.pi/agents/tester.md" \
    "$PROJECT/.pi/agents/reviewer.md" "$PROJECT/.pi/agents/principal-engineer.md"
  check "install parameters recorded" test -f "$(record_file "$PROJECT")"
  check "git exclude covers generated runtime state" file_has "$(exclude_file)" ".pi/agents/"

  if [ "$SHADOW_GLOBAL" = 1 ] && [ -d "$PI_AGENT_DIR/agents" ]; then
    for s in "$PI_AGENT_DIR"/agents/*.md; do
      [ -f "$s" ] || continue
      name=$(frontmatter_value "$s" name 2>/dev/null || true)
      case "${name:-}" in
        coder-*) idx=${name#coder-} ;;
        *) continue ;;
      esac
      case "$idx" in ''|*[!0-9]*) continue ;; esac
      [ "$idx" -gt "$CODER_COUNT" ] || continue
      check "global '$name' is overridden here (isolation)" \
        grep -qx "tools: none" "$PROJECT/.pi/agents/$name.md"
    done
  fi

  for s in "$PROJECT"/.pi/agents/coder*.md; do
    [ -f "$s" ] || continue
    name=$(frontmatter_value "$s" name 2>/dev/null || true)
    case "${name:-}" in
      coder-*) idx=${name#coder-} ;;
      *) continue ;;
    esac
    case "$idx" in ''|*[!0-9]*) continue ;; esac
    [ "$idx" -gt "$CODER_COUNT" ] || continue
    check "stale slot '$name' is stubbed (isolation)" grep -qx "tools: none" "$s"
  done

  info ""
  info "Result: $checks_passed passed, $checks_failed failed."
  [ "$checks_failed" -eq 0 ] || return 1
  return 0
}

if [ "$VERIFY" = 1 ]; then
  run_verify
  exit $?
fi

run_install
