#!/usr/bin/env bash
# agents-and-workflow — entry point.
#
# Installs the portable workflow documents plus the agent-runtime adapter for a
# single project. Every runtime ships its own adapter under runtimes/<runtime>/
# and exposes the same CLI, so one project can be installed twice with different
# runtimes without the two interfering.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)

RUNTIME="pi"
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --runtime)
      [ $# -ge 2 ] || { printf 'error: --runtime needs a value\n' >&2; exit 2; }
      RUNTIME="$2"; shift 2 ;;
    --runtime=*)
      RUNTIME="${1#--runtime=}"; shift ;;
    *)
      ARGS+=("$1"); shift ;;
  esac
done

case "$RUNTIME" in
  pi) ;;
  *) printf 'error: unsupported runtime: %s (available: pi)\n' "$RUNTIME" >&2; exit 2 ;;
esac

exec "$SCRIPT_DIR/runtimes/$RUNTIME/setup.sh" ${ARGS[@]+"${ARGS[@]}"}
