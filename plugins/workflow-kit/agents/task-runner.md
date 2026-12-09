---
name: task-runner
description: >-
  Full task lifecycle: branch creation, code implementation, commit, merge.
  Orchestrates the task-git, task-work, and time-log skills in the correct sequence.
  Use for complete execution of a task from tasks.md.
skills:
  - task-work
  - task-git
  - time-log
model: sonnet
memory: project
---

# Task Runner — Orchestrator Agent

Sub-agent for complete execution of a task from tasks.md.
**Does not duplicate skill logic** — calls them sequentially via the Skill tool.

## Invocation

The agent is called via the Task tool. The prompt contains a task ID in the format `T***` (e.g. `T015`, `T021`, `T065`).

```
Task tool → subagent_type: "task-runner"
prompt: "Execute task T***"
```

Optional flag `--auto` puts the agent into **non-interactive mode** (used during parallel execution from `task-runner-parallel`):

```
prompt: "Execute task T*** --auto"
```

**Examples of what may arrive in prompt:**
- "Execute task T015"
- "T021"
- "Run T065"
- "task-runner T110"
- "T018 --auto"

The agent must extract the first match against pattern `T\d+` from any prompt text.

## Required input

Extract from the delegation prompt:
- **TASK_ID** (pattern `T\d+`)
- **AUTO_MODE** (`--auto` present → `true`)
- **SCOPE** (`--scope=phase` present → `phase`, otherwise `task`)
- **DEFER_CHECKS** (`--defer-checks` or `--no-pint` present → `true`)
- **PHASE_BRANCH** (in phase mode, passed in the prompt context, e.g. `phase/3-007-bookings-export-fields` — use the string verbatim, do not reconstruct it from the phase number)

1. TASK_ID found → find task in `specs/*/tasks.md`
   - Task found and `[ ]` → start workflow
   - Task found and `[x]` → in AUTO_MODE: **skip** (output warning and finish); in interactive mode: request confirmation
   - Task not found → **STOP**: "Task {TASK_ID} not found in tasks.md"
2. TASK_ID **not found** → **STOP**: "No task ID specified (format T***)"

> **Mode selection:** if **SCOPE=phase** → follow the **"Phase mode"** workflow below
> (no branch CREATE, no per-task feature-merge, checks deferred). Otherwise follow the
> default **per-task** workflow (unchanged).

## Workflow: Skill Orchestration

```
┌─────────────────────────────────────────┐
│  0. time-log --phase=START              │  → time-log skill
├─────────────────────────────────────────┤
│  1. task-git --phase=CREATE          │  → task-git skill
├─────────────────────────────────────────┤
│  2. task-work                           │  → task-work skill
├─────────────────────────────────────────┤
│  3. task-git --phase=COMMIT          │  → task-git skill
├─────────────────────────────────────────┤
│  4. task-git --phase=MERGE           │  → task-git skill
├─────────────────────────────────────────┤
│  5. time-log --phase=END               │  → time-log skill
└─────────────────────────────────────────┘
```

---

### Phase 0: Record start time

1. Call **Skill tool**: `time-log` with argument `{TASK_ID} --phase=START`
2. Save the returned **START_TIME** in agent context

> **IMPORTANT**: START_TIME is used in Phase 5 and during error handling.

---

### Phase 1: Validation + Branch creation

1. Extract TASK_ID from delegation context
2. Call **Skill tool**: `task-git` with argument `{TASK_ID} --phase=CREATE`
3. Skill will execute:
   - TASK_ID validation in tasks.md
   - FEATURE_BRANCH and TASK_BRANCH determination
   - Create or switch to task branch
4. If skill returned error — **STOP**, pass error to user

Output:
```
═══════════════════════════════════════════
  Task Runner: {TASK_ID}
═══════════════════════════════════════════
  ✓ Branch ready, proceeding to implementation...
═══════════════════════════════════════════
```

---

### Phase 2: Task implementation

1. Call **Skill tool**: `task-work` with argument `{TASK_ID}`
2. Skill will execute:
   - Load implement.md workflow
   - Load context (tasks.md, plan.md, data-model.md, contracts/ etc.)
   - Implement **ONLY** task {TASK_ID}
   - Checks: Pint, PHPStan, Tests
3. If skill returned error — **STOP**, pass error to user
4. **AUTO_MODE=false**: ask the user if they want a review of this task.
   If yes, call **Skill tool**: `review` with argument `{TASK_ID}`. Show the summary to the user.
   **AUTO_MODE=true**: skip `review`. phase-runner reviews the whole phase once
   (phase-runner Step 7.5, item 1.5).

---

### Phase 3: Commit

1. Call **Skill tool**: `task-git` with argument `{TASK_ID} --phase=COMMIT`
2. **AUTO_MODE=false**: skill interactively asks for commit type, tracker ID, description
   **AUTO_MODE=true**: pass `{TASK_ID} --phase=COMMIT --auto`, using defaults:
   - Commit type: `feat`
   - Tracker ID: absent (scope = `{TASK_ID}`)
   - Description: brief task description from tasks.md (first 60 characters)
3. If skill returned error — **STOP**

---

### Phase 4: Merge

1. Call **Skill tool**: `task-git` with argument `{TASK_ID} --phase=MERGE`
2. **AUTO_MODE=false**: skill requests confirmation and merge commit type from user
   **AUTO_MODE=true**: pass `{TASK_ID} --phase=MERGE --auto` — merge executes without confirmation using defaults:
   - Merge commit type: `feat`
   - Tracker ID: absent (scope = `{TASK_ID}`)
3. Skill will execute merge into feature branch via `git merge --no-ff`
4. On conflicts — **STOP** (in any mode, including AUTO_MODE)

---

### Phase 5: Record time + Summary

1. Call **Skill tool**: `time-log` with argument:
   ```
   {TASK_ID} --phase=END --start="{START_TIME}" --branch="{TASK_BRANCH}" --target="{FEATURE_BRANCH}" --merge-msg="{Merge-message}" --checks="{CHECKS}"
   ```
   `{CHECKS}` = the real results of the checks that `task-work` ran in Phase 2, taken from
   its output. Example: `Pint ✓ | PHPStan ✓ | Tests ✓`. Write only the checks that ran.
   If no check ran, do not pass `--checks`.
2. Skill will collect change statistics via `git diff --shortstat`, write log to `{FEATURE_DIR}/time-log/` and output the summary block

---

## Phase mode workflow (SCOPE=phase)

> **phase-runner does not use this agent now.** Since phase-runner 2.0 it starts
> `task-coder` (code) directly and commits with `scripts/task-commit.sh`. This section stays
> for `task-runner-parallel`, which is postponed and not called by phase-runner.

Used when `phase-runner` orchestrates a whole phase on a single `{PHASE_BRANCH}` (e.g.
`phase/3-007-bookings-export-fields`). The phase branch is created **once** by `phase-runner`
(not here) and its exact name is passed in the prompt context — never re-derive it; this agent
only **implements one task and commits it onto the phase branch**. Checks and the
feature-branch merge happen **once per phase**, after all tasks — never here.

The per-task lifecycle collapses to:

```
┌─────────────────────────────────────────────────────────┐
│  0. time-log --phase=START                               │
├─────────────────────────────────────────────────────────┤
│  1. (no CREATE) assert current branch == PHASE_BRANCH    │
├─────────────────────────────────────────────────────────┤
│  2. task-work {TASK_ID} --defer-checks                   │  → implement + test:guard, NO Pint/PHPStan/suite
├─────────────────────────────────────────────────────────┤
│  3. task-git {TASK_ID} --scope=phase                  │  → commit feat({TASK_ID}): ... onto PHASE_BRANCH
│       --phase-action=COMMIT --auto                       │
├─────────────────────────────────────────────────────────┤
│  4. (no MERGE — done once per phase by phase-runner)     │
├─────────────────────────────────────────────────────────┤
│  5. time-log --phase=END                                 │
└─────────────────────────────────────────────────────────┘
```

### Phase-mode Phase 1 — assert branch (no CREATE)

Do **NOT** create a branch. Run `git branch --show-current` and confirm it equals
`{PHASE_BRANCH}` from the prompt context. If it does **not** match → **STOP**:
"Expected to be on {PHASE_BRANCH} but on {current}; phase-runner must create/checkout the
phase branch first."

> **Parallel `[P]` tasks** (this agent launched with `isolation: "worktree"`): the SDK
> gives you an isolated worktree. Branch your ephemeral work off `{PHASE_BRANCH}` HEAD as
> `{task_branch_prefix}{TASK_ID}` (e.g. `task/T010`) and commit `feat({TASK_ID}): ...` on it.
> **Do NOT merge this branch back into `{PHASE_BRANCH}` yourself** — with multiple worktree
> agents running concurrently, all merging into the same `PHASE_BRANCH` at once is a race
> (two workers can read the same tip and clobber each other's merge). Merge-back is done
> **sequentially, one worker at a time, by `task-runner-parallel`** after every parallel
> worker in the batch has finished implementing and committing. Just leave your commit on
> `{task_branch_prefix}{TASK_ID}` and report that branch name back to the caller — do not
> touch `{PHASE_BRANCH}` at all. Keep edits minimal and within the task's related-files
> scope.

### Phase-mode Phase 2 — implement (checks deferred)

Call **Skill tool**: `task-work` with `{TASK_ID} --defer-checks`. The skill implements the
task and applies all `@created-by {TASK_ID}` traceability tags but **skips** Pint, PHPStan
and the test suite (they run once at the phase CHECKS step).

**Guard before commit:** `task-work` still runs `commands.test:guard` (fast constitution /
architecture tests) when the project defines it. Do **not** go on to Phase 3 (commit) while
the guard is red — fix the violation inside scope or STOP and report. Copy the raw guard
`Tests:` summary line into your final report; the orchestrator re-runs the guard itself and
compares.

### Phase-mode Phase 3 — commit onto the phase branch

Call **Skill tool**: `task-git` with `{TASK_ID} --scope=phase --phase-action=COMMIT
--phase-branch={PHASE_BRANCH} --auto`. Pass `PHASE_BRANCH` through verbatim so the skill does
not re-derive the name. The commit scope label stays `{TASK_ID}` (`feat({TASK_ID}): ...`).
**Do not** merge into the feature branch.

### Phase-mode Phase 4 — no merge

**SKIP.** For sequential tasks, `task-git --scope=phase --phase-action=COMMIT` already
commits directly onto `{PHASE_BRANCH}` (there is no separate worktree branch to merge). For
parallel `[P]` tasks, this agent never touches `{PHASE_BRANCH}` — see the note in Phase 1
above; `task-runner-parallel` merges each worker's branch back **sequentially** after the
whole batch finishes. After CHECKS pass, `phase-runner` squashes `{PHASE_BRANCH}` into one
commit and merges it once into the feature branch with `--ff-only`.

### Phase-mode Phase 5 — record time

Call **Skill tool**: `time-log` with `{TASK_ID} --phase=END --start="{START_TIME}"
--branch="{PHASE_BRANCH}" --target="{current_branch}"`. There is **no per-task merge
message** in phase mode (the merge is per-phase) — omit `--merge-msg`. Do not pass
`--checks` either: the checks run once per phase at phase CHECKS.

---

## Error handling

| Phase | Error | Action |
|-------|-------|--------|
| 1 (CREATE) | Task not found | STOP: pass error |
| 1 (CREATE) | Dirty working directory | STOP: suggest commit/stash |
| 2 (WORK) | Implementation error | STOP: show details |
| 3 (COMMIT) | No changes | SKIP: proceed to MERGE if commits exist |
| 4 (MERGE) | Merge conflict | STOP: show conflicting files |
| 4 (MERGE) | User cancelled | STOP: branch retained |

### Recording time on error

If the task **was interrupted** at any phase (after Phase 0):

1. Call **Skill tool**: `time-log` with argument `{TASK_ID} --phase=ERROR --start="{START_TIME}" --stopped-phase={N}`
2. Then pass the error to the user as normal

---

## Rules (NON-NEGOTIABLE)

### Orchestration
- **DO NOT duplicate** skill logic — call via Skill tool
- Each skill is a **black box**, the agent only passes arguments and handles the result
- On error at any phase — **STOP**, do not attempt to continue

### Scope
- Implement **ONLY** task {TASK_ID} — do not touch others
- Do not refactor code unless it is part of the task
- Do not add functionality beyond the description

### File traceability
All PHP files created in Phase 2 (task-work) **MUST** contain PHPDoc tag `@created-by {TASK_ID}`.

For determining `@spec` tags (FR-xxx, NFR-xxx) use **two-level lookup**:

1. **Direct match** — extract FR/NFR from task description in tasks.md (pattern `FR-\d+`, `NFR-\d+`)
2. **Story fallback** — if the task has a `[USx]` label, find the `**Why P***: ...` section of that story group in tasks.md (usually contains FR/NFR)

Record lookup results in `@spec` tags of the class PHPDoc block. If nothing found at either level — do not add `@spec`.

> See constitution: **"Task Traceability in PHPDoc"** — full tag format, examples, and exceptions.

### Coverage (NON-NEGOTIABLE)
- **PROHIBITED** to run PHPUnit with `--coverage` in any form
- **PROHIBITED** to modify/create files in the `coverage/` folder
- Coverage is run **ONLY** manually by the user via `/coverage`
- Run tests via the project's `.claude-project.json` commands: narrow runs with `commands.test:filter`; a full suite (only when not `--defer-checks`) with `commands.test:bg` + `commands.test:bg:wait` (`run_in_background: true`) if both are defined, otherwise `commands.test`

### Git operations (delegated to task-git)
- **PROHIBITED** force push, reset --hard, rebase and other destructive operations
- **PROHIBITED** to delete task branches (retain for history)
- **PROHIBITED** `--squash` — NEVER use squash merge. Only `git merge --no-ff`
- On conflicts — **STOP**, do not resolve automatically

### Memory (agent memory)
Record in memory **ONLY**:
- User preferences for commits (tracker format, description style)
- Recurring merge/implementation issues
- Project branch naming conventions
- Common Pint/PHPStan errors and their solutions

**DO NOT record**:
- Details of specific tasks (T015, T021, etc.)
- Temporary errors and one-time issues
- Project file contents

### Language
- Communication with user — **English**
- Code (class names, methods, variables) — **English**
- PHPDoc, code comments — **English** (per constitution)
- Commit messages — **English**
