#!/usr/bin/env bash
# progress.sh — show the progress of a feature in the workspace tool, if there is one.
#
# feature-flow and phase-runner call this script at key points. The script finds a backend:
#   orca — the current directory is inside an Orca workspace. The script sets the workspace
#          comment, the board status and the unread dot (`orca worktree set`).
#   none — no backend. The script does nothing.
# The skills never depend on the result. The script ALWAYS exits 0 and never writes files.
#
# Usage:
#   progress.sh --text="<short text>" [--status=<status>] [--attention] [--backend=<b>] [--dry-run]
#
#   --text       Short progress text, for example "Phase 3/5 · 12/30 tasks · T021 done".
#                The script cuts it to 160 characters and removes line breaks.
#   --status     Board status: todo, in-progress, in-review, completed. Other values are ignored.
#   --attention  Mark the workspace unread: the user must look at it (a gate, a stop, a question).
#   --backend    auto (default), orca, off. Default comes from env WORKFLOW_PROGRESS.
#                auto: use orca when it is available, else do nothing.
#                orca: same as auto, but print one line to stderr when Orca is not available.
#                off:  do nothing.
#   --dry-run    Print the backend command. Do not run it.
#
# Env:
#   WORKFLOW_PROGRESS=auto|orca|off   default backend.
#   WORKFLOW_PROGRESS_DEBUG=1         print the reason for every skip to stderr.

set -u

TEXT="" STATUS="" ATTENTION=0 DRY=0
BACKEND="${WORKFLOW_PROGRESS:-auto}"

for arg in "$@"; do
  case "$arg" in
    --text=*)    TEXT="${arg#--text=}" ;;
    --status=*)  STATUS="${arg#--status=}" ;;
    --attention) ATTENTION=1 ;;
    --backend=*) BACKEND="${arg#--backend=}" ;;
    --dry-run)   DRY=1 ;;
    *) ;;  # Unknown options are ignored: progress must never break the caller.
  esac
done

debug() { [ -n "${WORKFLOW_PROGRESS_DEBUG:-}" ] && echo "progress: $*" >&2; return 0; }
skip() {
  # Print the reason when the user asked for orca explicitly, or in debug mode.
  if [ "$BACKEND" = "orca" ] || [ -n "${WORKFLOW_PROGRESS_DEBUG:-}" ]; then
    echo "progress: skipped ($*)" >&2
  fi
  exit 0
}

case "$BACKEND" in
  off)       exit 0 ;;
  auto|orca) ;;
  *)         skip "unknown backend '$BACKEND'" ;;
esac

case "$STATUS" in
  ""|todo|in-progress|in-review|completed) ;;
  *) debug "ignored status '$STATUS'"; STATUS="" ;;
esac

TEXT="$(printf '%s' "$TEXT" | tr '\r\n' '  ')"
TEXT="${TEXT:0:160}"

if [ -z "$TEXT" ] && [ -z "$STATUS" ] && [ "$ATTENTION" -eq 0 ]; then
  skip "nothing to report"
fi

# ── Orca backend ────────────────────────────────────────────────────────────
command -v orca >/dev/null 2>&1 || skip "orca CLI not found"

run_orca() {
  if command -v timeout >/dev/null 2>&1; then
    timeout 15 orca "$@" 2>/dev/null
  else
    orca "$@" 2>/dev/null
  fi
}

# `orca worktree current` exits 0 also outside Orca. Only `"ok": true` in the JSON counts.
CURRENT="$(run_orca worktree current --json)" || skip "orca worktree current failed"
printf '%s' "$CURRENT" | grep -q '"ok": *true' || skip "not inside an Orca workspace"

# The first "key" in the result is the workspace identity key (worktree.identity.key).
KEY="$(printf '%s' "$CURRENT" | grep -o '"key": *"[^"]*"' | head -n 1 | sed 's/.*: *"\([^"]*\)"/\1/')"
if [ -n "$KEY" ]; then SELECTOR="identity:$KEY"; else SELECTOR="current"; fi

ARGS=(worktree set --worktree "$SELECTOR" --json)
[ -n "$TEXT" ]          && ARGS+=(--comment "$TEXT")
[ -n "$STATUS" ]        && ARGS+=(--workspace-status "$STATUS")
[ "$ATTENTION" -eq 1 ]  && ARGS+=(--unread)

if [ "$DRY" -eq 1 ]; then
  printf 'orca'; printf ' %q' "${ARGS[@]}"; printf '\n'
  exit 0
fi

RESULT="$(run_orca "${ARGS[@]}")" || skip "orca worktree set failed"
printf '%s' "$RESULT" | grep -q '"ok": *true' || skip "orca worktree set returned ok=false"
debug "orca: ${STATUS:-<status unchanged>} | $TEXT"
exit 0
