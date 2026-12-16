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
  version: "1.1"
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
- `--feature-dir=<path>` — the folder with `spec.md` and `tasks.md`. Default: found from the diff
  (see Step 1, item 5). `.specify/feature.json` is only the fallback.
- `--skip-review` — do not run the review.
- `--skip-attention` — do not run the attention report.

## Step 1: Resolve the context

1. `git rev-parse --show-toplevel` → repo root. Not a git repo → **STOP**.
2. `CURRENT = git branch --show-current`. Empty (detached HEAD) → **STOP**: `premerge: detached HEAD`.
3. Resolve `BASE` (see Arguments). `git rev-parse --verify <BASE>` fails → **STOP**: `premerge: bad base <BASE>`.
4. `CURRENT` equals `BASE` → **STOP**: `premerge: you are on the base branch, nothing to merge`.
5. Resolve `FEATURE_DIR` and `SPEC_FILE`. `.specify/feature.json` can be old, so the diff decides first:
   1. `--feature-dir` is given → use it. Go to item 6.
   2. Run `git diff --name-only <BASE>...HEAD`. Take the paths that start with `specs/`.
      Ignore `specs/archive/` and `specs/_archive/`.
      - `specs/tiny/<slug>/...` → candidate folder `specs/tiny/<slug>`.
      - `specs/tiny/<name>.md` (one file, no folder) → `SPEC_FILE` = that file. It is not a folder.
      - `specs/<name>/...` → candidate folder `specs/<name>`.
   3. Exactly one candidate folder → `FEATURE_DIR` = it.
      `feature.json` names another folder → add the warning
      `feature.json points to <X>, but the diff changes <Y>. Used <Y>.`
   4. Several candidate folders → use the one that `feature.json` names, if it is in the list.
      Otherwise `FEATURE_DIR` = none, and add the warning `several features changed: <list>`.
   5. No candidate folder, but a `SPEC_FILE` → `FEATURE_DIR` = none. Do not use `feature.json`
      (it names another feature). Add the warning
      `feature.json points to <X>, but the diff changes the single spec <SPEC_FILE>. Ignored feature.json.`
   6. No candidate folder and no `SPEC_FILE` → use `feature_directory` of `.specify/feature.json`,
      and add the warning
      `feature.json is not confirmed by the diff (no specs/ file changed). Check that it is the right feature.`
   7. Still no folder → `FEATURE_DIR` = none. Continue, and print the page in chat instead of a file.
6. Tell the user: `Premerge: <CURRENT> -> <BASE>, feature <FEATURE_DIR or SPEC_FILE or none>`.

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
7. Open items in a single tiny spec: with a `SPEC_FILE`, count the lines `- [ ]` in it, and list the
   first 5. These are **warnings**, not blockers (they are often checks that run after the deploy).
   Write them in the page as `Spec items: <done>/<total> done, open: <N>`.

## Step 3: Checks

1. Follow `task-git` → "Phase action CHECKS", items C1, C2 and C3, with these changes:
   - `FEATURE_BRANCH` means `BASE`.
   - The condition "on PHASE_BRANCH" does not apply. Run on `CURRENT`.
   - The verdict of each check comes from the raw output of the command, as that section says.
2. No `checks` configured → write `Checks: none configured` as a **warning**. Do not stop.
3. A key of `checks` has no command → record it as a **blocker**: `checks references a missing command: <key>`.
4. Do not fix a failed check. Record the first 20 lines of its output.
5. Count the checks by result: PASS, FAIL, skipped (for example `skipped (no changed files)`).
   **No check has PASS or FAIL** (all skipped, or none configured) → `NO_CHECK_RAN` = true.
   Write it in the page as `Checks: none ran (<reason>)`. Never write PASS for a skipped check.
6. After all checks: `git status --porcelain` again → `DIRTY_AFTER`.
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
- checks changed files; no checks configured; attention not available;
- `NO_CHECK_RAN` is true (nothing was verified by a check);
- open items in the `SPEC_FILE`;
- a warning from Step 1, item 5 (`feature.json` old or not confirmed).

**Verdict:**
- Blockers → `NOT_READY`.
- No blockers, and **any** of these is true → `READY_WITH_ATTENTION` (a person must look first):
  attention overall risk is `High`; `NO_CHECK_RAN` is true; the `SPEC_FILE` has open items.
- No blockers and none of the above → `READY`.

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
| Checks | <for each check: name PASS / FAIL / skipped (reason)>; or `none ran (<reason>)` |
| Review | critical=<N> warning=<N> info=<N> — <report path> |
| Attention | <High/Medium/Low> — <path of attention-diff.md> |
| Conflicts with <BASE> | <none / yes: files / unknown> |
| Tasks | <done>/<total>, open: <N> (tasks.md) |
| Spec items | <done>/<total>, open: <N> (single tiny spec), or omit this row |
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
