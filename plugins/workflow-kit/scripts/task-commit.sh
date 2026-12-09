#!/usr/bin/env bash
# task-commit.sh — deterministic commit of ONE task onto the phase branch.
#
# phase-runner calls this script after task-coder. It replaces the task-finisher agent.
# The script has no project-specific logic: the caller reads `.claude-project.json` → `commit`
# and passes the values as options.
#
# Usage:
#   task-commit.sh --phase-branch=<name> --task=<TASK_ID> --start="<YYYY-MM-DD HH:MM:SS>" \
#                  --subject="<type>(<task-scope>): <description>" \
#                  [--wrapper="<prefix command>"] [--trailer="<Key: value>"] \
#                  [--retry-on=<ERE>] [--retry-env=<KEY=VALUE>]...
#
#   --wrapper    Prefix for `git commit`, for example "mise exec --". Hooks then find the
#                project tools. Default: none.
#   --trailer    One trailer line, added to every commit. Default: none (no trailer at all).
#   --retry-on   Extended regex. If `git commit` fails and its output matches, the script
#                stages again and retries ONCE with the --retry-env variables.
#   --retry-env  KEY=VALUE for the retry. Repeat the option for more variables.
#
# Output (stdout), on success:
#   COMMIT <short sha> <subject>
#   TIME <start> → <end> (<HHh MMm SSs>) files=<N> +<ins> -<del>
#
# Exit 0 — the commit exists on the phase branch.
# Exit 1 — the task did not land: no changes, or `git commit` failed (git output on stderr).
# Exit 2 — bad usage, not a git repository, or the current branch is not the phase branch.
#
# The working tree is never reset, stashed or restored. On failure the changes stay staged.

set -uo pipefail

die()  { echo "task-commit: $*" >&2; exit 2; }
fail() { echo "task-commit: FAIL: $*" >&2; exit 1; }

PHASE_BRANCH="" TASK_ID="" START_TIME="" SUBJECT="" WRAPPER="" TRAILER="" RETRY_ON=""
RETRY_ENV=()

for arg in "$@"; do
  case "$arg" in
    --phase-branch=*) PHASE_BRANCH="${arg#*=}" ;;
    --task=*)         TASK_ID="${arg#*=}" ;;
    --start=*)        START_TIME="${arg#*=}" ;;
    --subject=*)      SUBJECT="${arg#*=}" ;;
    --wrapper=*)      WRAPPER="${arg#*=}" ;;
    --trailer=*)      TRAILER="${arg#*=}" ;;
    --retry-on=*)     RETRY_ON="${arg#*=}" ;;
    --retry-env=*)    RETRY_ENV+=("${arg#*=}") ;;
    *) die "unknown argument: $arg" ;;
  esac
done

[ -n "$PHASE_BRANCH" ] || die "missing --phase-branch"
[ -n "$TASK_ID" ]      || die "missing --task"
[ -n "$START_TIME" ]   || die "missing --start"
[ -n "$SUBJECT" ]      || die "missing --subject"
[[ "$TASK_ID" =~ ^[Tt][0-9]+$ ]] || die "bad --task: $TASK_ID (format T***)"
[[ "$START_TIME" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] \
  || die "bad --start: $START_TIME (format YYYY-MM-DD HH:MM:SS, local time)"
for kv in ${RETRY_ENV[@]+"${RETRY_ENV[@]}"}; do
  [[ "$kv" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || die "bad --retry-env: $kv (format KEY=VALUE)"
done

# The subject must carry the task scope: verify-task.sh finds the commit by "(TASK_ID)".
shopt -s nocasematch
[[ "$SUBJECT" == *"(${TASK_ID})"* ]] || die "the subject has no scope (${TASK_ID}): $SUBJECT"
shopt -u nocasematch

# One line, at most 72 characters (task-git "Commit message rules").
SUBJECT="${SUBJECT//$'\r'/}"
SUBJECT="${SUBJECT%%$'\n'*}"
if [ "${#SUBJECT}" -gt 72 ]; then
  SUBJECT="${SUBJECT:0:72}"
  SUBJECT="${SUBJECT%"${SUBJECT##*[! ]}"}"
fi

git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
CURRENT=$(git branch --show-current)
[ "$CURRENT" = "$PHASE_BRANCH" ] || die "current branch is '$CURRENT', expected '$PHASE_BRANCH'"

git add -A || fail "git add -A failed"
git diff --cached --quiet && fail "${TASK_ID}: no changes to commit"

WRAP=()
[ -n "$WRAPPER" ] && read -r -a WRAP <<< "$WRAPPER"

MSG_ARGS=(-m "$SUBJECT")
[ -n "$TRAILER" ] && MSG_ARGS+=(-m "$TRAILER")

OUT=$(${WRAP[@]+"${WRAP[@]}"} git commit "${MSG_ARGS[@]}" 2>&1)
RC=$?

if [ $RC -ne 0 ] && [ -n "$RETRY_ON" ] && grep -qE -- "$RETRY_ON" <<< "$OUT"; then
  echo "task-commit: retry once (output matched '$RETRY_ON')" >&2
  # A hook can change files (a formatter) before it fails: stage them again.
  git add -A || fail "git add -A failed before the retry"
  OUT=$(env ${RETRY_ENV[@]+"${RETRY_ENV[@]}"} ${WRAP[@]+"${WRAP[@]}"} git commit "${MSG_ARGS[@]}" 2>&1)
  RC=$?
fi

if [ $RC -ne 0 ]; then
  echo "$OUT" >&2
  fail "${TASK_ID}: git commit exited with $RC"
fi

# --- report -----------------------------------------------------------------
END_TIME=$(date '+%Y-%m-%d %H:%M:%S')

to_epoch() {
  date -d "$1" +%s 2>/dev/null || date -j -f '%Y-%m-%d %H:%M:%S' "$1" +%s 2>/dev/null
}
S=$(to_epoch "$START_TIME") ; E=$(to_epoch "$END_TIME")
DURATION="unknown"
if [ -n "$S" ] && [ -n "$E" ]; then
  D=$((E - S))
  if [ $D -ge 0 ] && [ $D -le 86400 ]; then
    DURATION=$(printf '%02dh %02dm %02ds' $((D / 3600)) $((D % 3600 / 60)) $((D % 60)))
  fi
fi

STAT=$(git show --shortstat --format= HEAD)
FILES=$(grep -oE '[0-9]+ files? changed' <<< "$STAT" | grep -oE '^[0-9]+' || true)
INS=$(grep -oE '[0-9]+ insertions?' <<< "$STAT" | grep -oE '^[0-9]+' || true)
DEL=$(grep -oE '[0-9]+ deletions?' <<< "$STAT" | grep -oE '^[0-9]+' || true)

echo "COMMIT $(git log -1 --format='%h %s')"
echo "TIME ${START_TIME} → ${END_TIME} (${DURATION}) files=${FILES:-0} +${INS:-0} -${DEL:-0}"
[ "$DURATION" = "unknown" ] && echo "task-commit: ⚠ check START_TIME (local time?)" >&2
exit 0
