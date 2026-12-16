---
name: premerge
description: >-
  One-call gate before a merge. Runs the project checks, the code review and the attention
  report on the current branch, adds git facts (conflicts, unpushed commits, open tasks), and
  writes ONE page with a verdict: READY, READY_WITH_ATTENTION or NOT_READY. Use before
  `gh pr merge` or before an MR, or when the user says "premerge", "can I merge",
  "is this ready to merge", "проверка перед merge", "готов к merge". Never changes code,
  never commits, never merges.
argument-hint: "[--base=<branch>] [--feature-dir=<path>] [--skip-review] [--skip-attention]"
allowed-tools: Bash Read Write Glob Grep Skill
metadata:
  author: olegs
  version: "1.0"
  category: quality
model: sonnet
---

# Premerge — one page before the merge

This skill answers one question: **can this branch merge now?**
It runs three gates and collects git facts. Then it writes one page.

| Gate | Source |
|------|--------|
| Checks | `.claude-project.json` → `checks`, run by the rules of `task-git` → "Phase action CHECKS" (C1–C3) |
| Review | skill `review` |
| Attention | skill `attention-report` (mode `diff`) |

The skill **reports only**. It does not fix code, does not commit and does not merge.

## Arguments

Parse `$ARGUMENTS`:
- `--base=<branch>` — the branch that you merge into. Default: `.claude-project.json` →
  `review.attention.base`; else the first branch that exists of `development`, `develop`,
  `main`, `master`.
- `--feature-dir=<path>` — the folder with `spec.md` and `tasks.md`. Default: `feature_directory`
  of `.specify/feature.json`.
- `--skip-review` — do not run the review.
- `--skip-attention` — do not run the attention report.

## Step 1: Resolve the context

1. `git rev-parse --show-toplevel` → repo root. Not a git repo → **STOP**.
2. `CURRENT = git branch --show-current`. Empty (detached HEAD) → **STOP**: `premerge: detached HEAD`.
3. Resolve `BASE` (see Arguments). `git rev-parse --verify <BASE>` fails → **STOP**: `premerge: bad base <BASE>`.
4. `CURRENT` equals `BASE` → **STOP**: `premerge: you are on the base branch, nothing to merge`.
5. Resolve `FEATURE_DIR`. No folder → continue, and print the page in chat instead of a file.
6. Tell the user: `Premerge: <CURRENT> -> <BASE>, feature <FEATURE_DIR or none>`.

## Step 2: Collect git facts (read-only)

Run these commands. Read the raw output. Do not guess.

1. `git status --porcelain` → `DIRTY_BEFORE` (list of lines).
2. `git rev-list --left-right --count <BASE>...HEAD` → commits behind and ahead of `BASE`.
3. `git rev-parse --verify --quiet @{u}` → has an upstream or not.
   With an upstream: `git rev-list --count @{u}..HEAD` → unpushed commits.
4. Conflicts with `BASE`: `git merge-tree --write-tree <BASE> HEAD`.
   Exit code 0 → no conflicts. Exit code 1 → conflicts (list the file names from the output).
   Any other exit code (old git) → write `unknown`. This command does not change files.
5. `git diff --stat <BASE>...HEAD | tail -n 1` → the size of the change.
6. Open tasks: count the lines `- [ ]` in `FEATURE_DIR/tasks.md`, and list the first 5.
   No `tasks.md` → write `no tasks.md`.

## Step 3: Checks

1. Follow `task-git` → "Phase action CHECKS", items C1, C2 and C3, with these changes:
   - `FEATURE_BRANCH` means `BASE`.
   - The condition "on PHASE_BRANCH" does not apply. Run on `CURRENT`.
   - The verdict of each check comes from the raw output of the command, as that section says.
2. No `checks` configured → write `Checks: none configured` as a **warning**. Do not stop.
3. A key of `checks` has no command → record it as a **blocker**: `checks references a missing command: <key>`.
4. Do not fix a failed check. Record the first 20 lines of its output.
5. After all checks: `git status --porcelain` again → `DIRTY_AFTER`.
   `DIRTY_AFTER` has lines that `DIRTY_BEFORE` has not → warning
   `checks changed N files (a formatter fixed them). Commit them.` Do not revert them.

## Step 4: Review

Skip this step with `--skip-review`.

1. Call the Skill tool: `review` with
   `--base=<BASE> --feature-dir=<FEATURE_DIR> --auto --out=<FEATURE_DIR>/reviews/premerge-review.md`.
   No `FEATURE_DIR` → leave out `--feature-dir` and `--out`.
2. Read the last line `REVIEW_RESULT: critical=<N> warning=<N> info=<N> report=<path>`.
   The line is missing or the review stopped with `REVIEW_ERROR` → record
   `Review: failed to run (<error>)` as a **blocker**.

## Step 5: Attention report

Skip this step with `--skip-attention`.

1. Call the Skill tool: `attention-report` with `diff --base=<BASE>`.
2. Read `<FEATURE_DIR>/attention-diff.md`. Take the overall risk (High, Medium or Low) and the
   top 3 items of "Review first".
3. The report cannot be read → record `Attention: not available` as a **warning**.

## Step 6: Verdict

Use these rules. Do not use judgment.

**Blockers** (any one → `NOT_READY`):
- a check failed;
- `REVIEW_RESULT` has `critical` > 0;
- conflicts with `BASE`;
- open tasks in `tasks.md` (count > 0);
- a blocker from Steps 3 or 4.

**Warnings** (do not block):
- uncommitted changes (`DIRTY_AFTER` is not empty);
- unpushed commits, or no upstream;
- the branch is behind `BASE` (behind > 0);
- review `warning` > 0;
- checks changed files; no checks configured; attention not available.

**Verdict:**
- No blockers and attention overall risk is `High` → `READY_WITH_ATTENTION`.
- No blockers otherwise → `READY`.
- Blockers → `NOT_READY`.

## Step 7: Write the page

Write `<FEATURE_DIR>/premerge.md` (overwrite the old one) with this format. No `FEATURE_DIR` → print it in chat.

```markdown
# Premerge: <CURRENT> -> <BASE>

**Verdict: <READY | READY_WITH_ATTENTION | NOT_READY>**   (<date and time>)

## Blockers
- <one line each, or "none">

## Warnings
- <one line each, or "none">

## Gates
| Gate | Result |
|------|--------|
| Checks | <for each check: name PASS/FAIL> |
| Review | critical=<N> warning=<N> info=<N> — <report path> |
| Attention | <High/Medium/Low> — <path of attention-diff.md> |
| Conflicts with <BASE> | <none / yes: files / unknown> |
| Tasks | <done>/<total>, open: <N> |
| Git | ahead <N>, behind <N>, unpushed <N>, uncommitted <N> |

## Review first (from the attention report)
1. <item>
2. <item>
3. <item>

## Failed check output
<first 20 lines of each failed check, or omit this section>
```

## Step 8: Report in chat

Print:
1. The verdict and the number of blockers and warnings.
2. Each blocker, one line.
3. The path of the page.
4. This line as the **last line**, in this exact format:

```
PREMERGE_RESULT: verdict=<READY|READY_WITH_ATTENTION|NOT_READY> blockers=<N> warnings=<N> report=<path or ->
```

## Rules

- **No code changes.** Do not edit, fix or format project files. Checks may change files
  (a formatter); report it, do not hide it, do not revert it.
- **No git writes.** Do not commit, push, merge, stash, reset or delete branches.
- The files that this skill and its sub-skills may write: `premerge.md`,
  `reviews/premerge-review.md`, `attention-diff.md`.
- Write the page in **English**.
- Never write `READY` when a gate did not run because of an error. A gate that did not run is a blocker
  (Steps 3 and 4) or a warning (Step 5), as written there.
