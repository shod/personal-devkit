---
name: phase-runner
description: >-
  Phase orchestrator from tasks.md: runs every task of a phase on ONE phase
  branch, with ONE checks run, ONE review and ONE merge. All tasks — including
  [P]-marked ones — run SEQUENTIALLY on the phase branch. For each task it
  starts the task-coder agent (Sonnet, writes the code) and then commits it
  with the scripts/task-commit.sh script (no agent). Parallel execution is
  not available now. Use /phase-runner 4 or /phase-runner "Phase 4" for full execution of all
  phase tasks. Accepts several phases (/phase-runner 4 5 6) — they run
  sequentially without a confirmation prompt. Indispensable when you need to
  run an entire phase with one command without manually parsing tasks.
argument-hint: "<phase-number-or-name> [more-phases...] [--tasks=<path>] [--squash-message=\"<msg>\"] [--auto|--yes|--no-confirm]"
allowed-tools: Agent Read Grep Glob Skill AskUserQuestion Edit Bash PowerShell TodoWrite TaskStop
model: opus
metadata:
  author: speckit
  version: "2.1"
  category: task-orchestration
---

# Phase Runner — Task Phase Orchestrator

Reads tasks.md, determines which tasks belong to the requested phase, and runs the whole
phase on **ONE phase branch** (`{phase_branch_prefix}{N}-{feature-slug}`, e.g.
`phase/3-007-bookings-export-fields`):
- Create the phase branch **once** (from the feature branch).
- Run all phase tasks ON it, **one at a time, in tasks.md order** — one commit per task while
  the phase runs (squashed to one phase commit at the end). A `[P]` marker in tasks.md is
  read as "this task *could* be parallelised", not as an instruction to do so.
- Run the **project checks ONCE** for the whole phase (CHECKS: `checks` from `.claude-project.json`),
  then the **review ONCE**, then **squash** the phase branch into one commit and
  **fast-forward** the feature branch to it (`--ff-only`). The feature branch gets
  **one commit per phase**.

## Roles and models

phase-runner is the **orchestrator**. It makes every decision: what to run, whether a task
is done, whether to stop, whether to merge. It does not write code.

| Who | Kind | Model | Job |
|-----|------|-------|-----|
| `phase-runner` | skill (main session) | **opus** | plan, verify raw output, decide, mark `[x]` |
| `task-coder` | agent | **sonnet** | implement ONE task via `task-work`; leaves changes uncommitted |
| `task-commit.sh` | script | — | commit the task + one time line (Step 7 item 6); `commands.task_commit` can replace it |
| `progress.sh` | script | — | show progress in the workspace tool (Orca), no-op without it (Rules → "Progress reports") |
| `task-git` | skill | haiku | phase branch CREATE / CHECKS / MERGE |
| `squash-commits` | skill | haiku | one commit per phase |
| review providers | `general-purpose` agents | provider default | phase review (Step 7.5 item 1.5) |
| review fix | `general-purpose` agent | sonnet | fix CRITICAL findings (Step 7.5 item 1.6) |

All agents are started **by phase-runner directly**. No agent starts another agent
(a subagent cannot start a subagent).

```
phase-runner                          [skill] opus
├─ task-git CREATE                    [skill] haiku
├─ for each task (tasks.md order):
│   ├─ START_TIME (Bash)
│   ├─ Agent task-coder               [agent] sonnet → task-work --defer-checks
│   ├─ guard + change check           (phase-runner itself)
│   ├─ task-commit.sh                 [script]       → git add + commit + TIME line
│   └─ verify-task script             (phase-runner itself)
├─ task-git CHECKS                    [skill] haiku
├─ REVIEW providers (+ FIX rounds)    [agents]
├─ mark [x] + commit tasks.md         (phase-runner itself)
├─ squash-commits --scope=phase       [skill] haiku
└─ task-git MERGE                     [skill] haiku
```

> **Parallel mode is not available now.** It broke often (merge-back races, false
> "success" on empty or wrong commits, shared-file conflicts, and nested agents). It will
> come back after the sequential flow is verified. The value of phase-runner is the
> *batching* — one branch, one CHECKS run, one merge — and that does not need parallelism.

This replaces the old branch-per-task model (one branch + one merge + one full check run
per task) — collapsing N×(branch+merge+checks) into 1×(branch+merge) + 1×(checks) per phase.
Checks are deferred to phase level via `--defer-checks` on each task and run via
`task-git --scope=phase --phase-action=CHECKS`.

## Required argument

`$ARGUMENTS` **MUST** contain at least one phase number or name.

Accepted formats:
- `4`
- `Phase 4`
- `phase 4`
- **Several phases:** `4 5 6`, `Phase 4, Phase 5`, `3-5` (inclusive range)

Optional flags:
- `--auto`, `--yes`, `-y`, `--no-confirm` — skip the confirmation prompt.
- `--tasks=<path>` — use this `tasks.md` and do not search `specs/*/tasks.md`.
  `tiny-fix` uses it for `specs/tiny/{YYMMDD}-{slug}/tasks.md`.
- `--squash-message="<msg>"` — the subject of the phase commit (Step 7.5 item 3), instead of
  `feat(phase-{N}): {PHASE_TITLE}`. `tiny-fix` uses it, for example `fix: correct invoice date format`.

If `$ARGUMENTS` contains no phase number — **STOP** and ask the user:
> Specify the phase number: `/phase-runner 4`

---

## Algorithm

### Step 1: Parse the argument

1. Strip the flags `--auto` / `--yes` / `-y` / `--no-confirm` from `$ARGUMENTS`; if any was present set **`AUTO_CONFIRM = true`**.
1a. If `$ARGUMENTS` contains `--parallel`, strip it and print once:
    > ℹ️ `--parallel` is not available now. All tasks run sequentially.

    Then continue. Do not stop.
1b. Strip `--tasks=<path>` and save the path as **`TASKS_OVERRIDE`**. Strip
    `--squash-message="<msg>"` (quoted or not) and save the text as **`SQUASH_MESSAGE`**.
    Do this **before** item 2: these values can contain digits, and the digits are not phases.
2. Extract **all** phase numbers from the remainder, in the order given: every `\d+`, plus ranges `N-M` expanded to `N, N+1, …, M`. Ignore a trailing spec identifier (Step 2a) when it is a known spec name/number rather than a phase.
3. Save the ordered, de-duplicated list as **`$PHASES`**.
4. If `$PHASES` is empty — stop and ask the user to specify.
5. **If `$PHASES` contains more than one phase → set `AUTO_CONFIRM = true`.** Running several phases is itself an explicit instruction to proceed without asking.

### Step 1.2: Check `.claude-project.json`

Do this once per run, before Step 1.5. The format is in the `project-setup` skill →
`references/schema.md`.

1. **The file does not exist** → **STOP**. Ask with AskUserQuestion (also when `AUTO_CONFIRM = true`):
   "`.claude-project.json` is missing. phase-runner needs it for branch prefixes and commands."
   - "Run project-setup now" → call **Skill tool**: `project-setup`. When it finishes and the
     file exists, continue from Step 1.5. If the user cancels the setup, STOP the run.
   - "Stop" → STOP the run.
   Do **not** create the file yourself.
2. **The file has invalid JSON** → **STOP** and show the parse error.
3. **A required key is missing** (`paths.phase_branch_prefix`) → **STOP**.
   Name the missing key and suggest `/project-setup`.
4. **Optional keys are missing** → do not stop. Print one line per key and continue:
   - no `checks` → `ℹ checks: legacy list (pint, phpstan, test — only the keys that exist). Configure: /project-setup`
   - the check list is empty (no `checks` and none of `pint`, `phpstan`, `test`) → `⚠ no checks configured — CHECKS will ask before the merge`
   - no `review` → `ℹ review: defaults (mode=report, workflow-kit:review). Configure: /project-setup --section=review`
   - no `review.rules` (or `[]`) while `review.mode` is not `off` → `ℹ review: no stack rules — only the general checklist. Configure: /project-setup --section=review`
   - `checks_fix.autofix` is not a bool, or `checks_fix.max_fix_rounds` is not an integer ≥ 0 → `⚠ checks_fix: invalid value — using defaults (autofix=false, max_fix_rounds=2)`

### Step 1.5: Multi-phase loop

If `$PHASES` has more than one entry, run Steps 2–8 **for each phase in order**, fully completing one phase (CHECKS + MERGE + marking `[x]`) before starting the next. Resolve `$TASKS_PATH` once (Step 2) and reuse it for all phases. Each phase gets its own `PHASE_BRANCH`.

Stop the whole run (do not start the remaining phases) if a phase ends with an INCOMPLETE task, a CHECKS stop (a failure that CHECKS FIX did not fix), a REVIEW stop (`mode = block`), or a merge conflict — report which phases completed and which were not attempted. A phase that is already fully `[x]` is skipped and does not stop the loop.

After the last phase, print one combined final report (Step 8) with a per-phase section.

### Step 2: Load tasks.md (resolve the ACTIVE spec — there are usually many)

0. **`TASKS_OVERRIDE` is set (Step 1b)** → use it as `$TASKS_PATH`. If the file does not
   exist → **STOP**: "tasks file not found: {TASKS_OVERRIDE}". Skip items 1–3 and go to item 4.
1. Find all `specs/*/tasks.md` via Glob. **There will normally be several** (each completed feature keeps its tasks.md). Do NOT assume the first/only one.
2. **Pick the ACTIVE spec** — the one this run targets — by this precedence:
   a. If `$ARGUMENTS` names a spec (e.g. `/phase-runner 4 007` or `/phase-runner 4 bookings-export`), use that spec.
   b. Otherwise, match the **current git branch** to a spec: run `git branch --show-current`, and prefer a `specs/NNN-*/tasks.md` whose number/slug the branch name references, OR whose recent commits (`git log --oneline -5`) reference task IDs (`T\d+`) that live in that file.
   c. Otherwise, among the spec files that still have **open tasks** (lines `- [ ]`), pick the one whose phase `{N}` contains unchecked tasks. Run `grep -c '\- \[ \]' specs/*/tasks.md` to see which specs are live.
   d. If still ambiguous (e.g. multiple live specs have an unchecked Phase {N}) → **STOP** and ask the user via AskUserQuestion which spec to run, listing the candidate paths.
3. **Save the chosen path** as `$TASKS_PATH` (e.g. `specs/007-bookings-export-fields/tasks.md`) — used in all agent prompts below. State the resolved spec to the user before proceeding.
4. Read the file in full
5. Find the phase section matching:
   - `## Phase {N}:` — e.g. `## Phase 4:`   
6. If not found → **STOP**: "Phase {N} not found in {$TASKS_PATH}"

### Step 3: Extract phase tasks

From the phase section extract all tasks in the format:
```
- [ ] T025 [P] [US2] Description...
- [x] T026 [US2] Description...  ← already done
- [ ] T027 [US2] Description...
```

For each task determine:
- **TASK_ID**: pattern `T\d+`
- **has_p_marker**: `[P]` marker present in the task line (informational only)
- **is_done**: task is marked `[x]` or `[X]`
- **SCOPE**: the related-files list — every path in the task text (patterns `app/`,
  `backend/`, `database/`, `resources/`, `routes/`, `tests/`, `lib/`, `src/`, and file names
  with an extension such as `.php`, `.dart`, `.ts`, `.astro`, `.vue`)

### Step 4: Analyse completed tasks

Exclude tasks marked `[x]`/`[X]` from the execution list.

If **all phase tasks are already done** → print:
```
✓ Phase {N} is already fully complete (all tasks [x])
  Tasks: {TASK_ID list}
```
and exit.

### Step 4.5: Flag manual / non-automatable tasks

Some tasks cannot be done by an agent — they require a human (browser UI, visual inspection, external dashboards). Detect these by keywords in the task text: **"manual"**, **"smoke test"**, **"log in to admin"**, **"open the file"**, **"click Export"**, **"verify against contracts"** by eye, **"browser"**, **"screenshot"**, anything describing UI interaction or visual confirmation (e.g. the typical `T022` quickstart smoke test).

For each such task:
- Mark it `⊘ MANUAL` in the plan; do NOT delegate it to an agent and do NOT mark it `[x]`.
- Leave its checkbox `[ ]` and surface it to the user in the final report with the exact manual steps and any context they need (e.g. the local dev URL).
- If the user's confirmation in Step 5 chooses to attempt it via a browser MCP (Playwright/Chrome DevTools), do so directly from phase-runner — not via an agent — and only mark `[x]` if it genuinely passes.

### Step 5: Show execution plan

Every pending task runs sequentially and commits directly onto `PHASE_BRANCH`, in tasks.md
order. Manual tasks (Step 4.5) are listed separately as `⊘ MANUAL`. Show:

> In the plan templates below, `{PHASE_BRANCH}` is `{phase_branch_prefix}{N}-{feature-slug}`
> (Step 5.5). The slug comes from `$TASKS_PATH`, already resolved at Step 2, so print the
> **real branch name** here — never a placeholder or the bare `{phase_branch_prefix}{N}`.

```
═══════════════════════════════════════════════════
  Phase Runner: Phase {N}   →   branch {PHASE_BRANCH}
═══════════════════════════════════════════════════
  Queue: {$PHASES joined}  (phase {i} of {total})     ← only when >1 phase
  Mode: SEQUENTIAL   (code: task-coder/sonnet, commit: task-commit script)
  Model: 1 phase branch → {pending} tasks → 1 CHECKS → 1 REVIEW → 1 merge
  Total tasks: {total}  |  Skipped (done): {done}
  To run: {pending}

  ▶ Sequential onto {PHASE_BRANCH}:
    {T009} — {description}
    {T010} — {description}   [P in tasks.md — running sequentially]
    {T011} — {description}   [P in tasks.md — running sequentially]
    {T012} — {description}

  ⊘ Manual (not run):
    {T013} — {description}                              ← only when there are manual tasks

  Execution order (tasks.md order, one task at a time):
    0. Create branch {PHASE_BRANCH}
    1. {T009} — task-coder → commit script
    2. {T010} — task-coder → commit script
    3. {T011} — task-coder → commit script
    4. {T012} — task-coder → commit script
    5. CHECKS: {check list, e.g. pint → phpstan → test} (ONCE)
       Checks fix: {auto, max {checks_fix.max_fix_rounds} rounds | ask}
    6. REVIEW: {review providers | off} (ONCE)
    7. Squash {PHASE_BRANCH} → 1 commit, merge → {current_branch} (--ff-only, ONCE)
═══════════════════════════════════════════════════
Start? (yes/no)          ← omit this line entirely when AUTO_CONFIRM = true
```

Tasks carrying a `[P]` marker **must** be annotated `[P in tasks.md — running sequentially]`.

**Confirmation:**
- If **`AUTO_CONFIRM = true`** (several phases were requested, or `--auto` / `--yes` / `-y` / `--no-confirm` was passed) → **do NOT call AskUserQuestion**. Print the plan followed by `Auto-confirmed ({reason: multiple phases | --auto flag}) — starting.` and proceed straight to Step 5.5.
- Otherwise (a single phase, no flag) → ask for confirmation via **AskUserQuestion** before starting.

`AUTO_CONFIRM` suppresses only this start-of-phase prompt. It never suppresses the **STOP** points (errors, INCOMPLETE tasks, failed CHECKS, REVIEW stops in `block` mode, merge conflicts, ambiguous spec at Step 2d) — those still halt and ask.
A failed CHECKS run still stops, unless `checks_fix.autofix` is `true`. Then CHECKS FIX
(Step 7.5 item 1.1) starts without a question, up to `checks_fix.max_fix_rounds` rounds.
`review.autofix` does the same for CRITICAL review findings (item 1.6).

### Step 5.5: Pre-flight git health + resolve the feature branch & phase-branch naming

Before starting any tasks:

1. **Git health:**
   ```
   git config --list > /dev/null
   ```
   If this fails with `fatal: bad config line`, `.git/config` is corrupted. **STOP** immediately and report — do not attempt any task.

1.5. **Clean working tree.** Run `git status --short`. Ignore untracked files (`??`) and the
   agent scratch folders `.claude/worktrees/` and `.claude/agent-memory/`.
   - If tracked files are modified or staged → **STOP** before any branch is created. Print
     the dirty files and tell the user to commit or stash them, then run `/phase-runner` again.
   - Why: uncommitted files (for example in `docs/`) stopped a run after the start, when the
     phase branch already existed.
   - In a multi-phase run, do this check before the first phase only. Later phases start
     after a merge, so the tree is clean.

1.6. **Active feature check.** If `.specify/feature.json` exists, read its `feature_directory`.
   Compare it with the folder of `$TASKS_PATH` (Step 2).
   - If they are different, print a warning with both values:
     > ⚠ `.specify/feature.json` names `{feature_directory}`, but this run uses
     > `{folder of $TASKS_PATH}`. Skills that read `feature.json` (spec-prepare, speckit-*)
     > will use the wrong folder. Update `feature.json` if this run is the active feature.
   - Do not change the file. Do not stop. phase-runner itself uses `$TASKS_PATH`.
   - Skip this check when `TASKS_OVERRIDE` is set. A tiny plan is not a Spec Kit feature,
     so `feature.json` names another folder by design.

2. **Resolve `{current_branch}` from git, NOT from config.** Run `git branch --show-current` and use that as `{current_branch}`. ⚠️ Do **not** trust the `feature_branch` key in `.claude-project.json` — it is frequently STALE (e.g. it may name an old feature branch while the real working branch differs). The branch you are checked out on is the source of truth. Pass this resolved branch to every agent.
3. **Resolve the phase-branch name.**
   - **Derive `FEATURE_SLUG` from `$TASKS_PATH`** — the basename of the spec directory holding
     that `tasks.md` (`specs/007-bookings-export-fields/tasks.md` → `007-bookings-export-fields`).
     Normalize it for a git ref: lowercase, every character outside `[a-z0-9._-]` → `-`,
     collapse repeats, trim leading/trailing `-`. Never take the slug from the git branch name
     or from `.claude-project.json` — `$TASKS_PATH` (resolved in Step 2) is the source of truth,
     so the branch name always names the spec whose tasks are actually being run.
   - Read `phase_branch_prefix` from `.claude-project.json` `paths` (e.g. `phase/`). Set
     **`PHASE_BRANCH = {phase_branch_prefix}{N}-{FEATURE_SLUG}`** (e.g.
     `phase/3-007-bookings-export-fields`). This is the ONE branch that holds the whole phase.
     Only the prefix segment is nested; the `{N}-{FEATURE_SLUG}` part stays flat, which avoids
     the nested-ref problem (git cannot create `{current_branch}/...` under an existing
     `{current_branch}` ref) while making the name **unique per feature** — a `phase/3` from
     another feature can no longer collide with this run.
   - **Guard: do not start on a phase branch.** If `{current_branch}` starts with
     `{phase_branch_prefix}`, **STOP** and print:
     > You are on the phase branch `{current_branch}`. Commit your changes on it, run
     > `git checkout <feature branch>`, then run `/phase-runner {N}` again. The run resumes
     > from the phase branch (Step 5.57).
     Never derive the feature branch from the phase branch name.
   - Pass `PHASE_BRANCH` explicitly to every agent and to **every `task-git --scope=phase` call
     (via `--phase-branch={PHASE_BRANCH}`)**, so the name is computed once here and never
     re-derived downstream.
4. **Resolve `{plugin_root}`** — the `workflow-kit` plugin directory, i.e. the parent of the
   directory holding this SKILL.md's `skills/` tree (`{plugin_root}/skills/phase-runner/SKILL.md`
   is this file). Its `{plugin_root}/scripts/` holds `verify-task.{sh,ps1}`, used at
   Steps 5.57 and 7. Check once that
   `{plugin_root}/scripts/verify-task.sh` exists; if it does not, note it and use the manual
   fallback described in Rules → "Verifying task completion" for the whole run.
5. **Resolve the task commit command** once for the run (Step 7 item 6 uses it). Read
   `.claude-project.json`:
   - `commands.task_commit` exists → **`COMMIT_CMD`** = that command (a project override).
   - Otherwise → `COMMIT_CMD` = `bash {plugin_root}/scripts/task-commit.sh`. Check that the file
     exists. If it does not → **STOP**: "workflow-kit is too old: scripts/task-commit.sh is missing."
   - Save **`COMMIT_OPTS`** from the `commit` section. Add each option only when its key exists:
     `--wrapper='{commit.wrapper}'`, `--trailer='{commit.trailer}'`,
     `--retry-on='{commit.retry.on}'`, and one `--retry-env='{KEY}={VALUE}'` for each pair in
     `commit.retry.env`. Without a `commit` section, `COMMIT_OPTS` is empty.
   - Save **`SCOPE_CASE`** = `commit.scope_case` (default `upper`, see `task-git` → "Commit
     message rules").
6. **Resolve the progress command** once for the run (see Rules → "Progress reports").
   - `{plugin_root}/scripts/progress.sh` exists → **`PROGRESS_CMD`** =
     `bash {plugin_root}/scripts/progress.sh`. If `.claude-project.json` has
     `progress.backend`, add `--backend={progress.backend}`.
   - Otherwise → `PROGRESS_CMD` is empty. Skip every progress call. Do not stop.

### Step 5.55: Existing-branch check (`{N}-{FEATURE_SLUG}` is unique per feature)

Because `PHASE_BRANCH` carries the spec slug, a branch under that exact name can only be
**this feature's phase {N}** — a previous, interrupted run of this very phase. There is no
cross-feature collision to resolve anymore. **Before** Step 5.6:

1. `git rev-parse --verify --quiet {PHASE_BRANCH}` — if it does not exist, nothing to do;
   go to Step 5.6.
2. If it exists, it is **ours**: do **not** rename and do **not** delete it. Report that the
   existing phase branch is being reused and let Step 5.6 check it out rather than create it.
   Before continuing, confirm it is not behind the feature branch:
   `git log {PHASE_BRANCH}..{current_branch} --oneline` — if non-empty, merge the feature
   branch into it (`git merge --no-ff {current_branch}`) so the phase builds on current work;
   on conflict → **STOP** and hand it to the user.
3. **Legacy flat branch (migration).** Older versions of this skill named the branch
   `{phase_branch_prefix}{N}` with no slug. Check `git rev-parse --verify --quiet
   {phase_branch_prefix}{N}`: if such a branch exists, it is **not** used by this run. Leave it
   untouched — never rename, never delete — and mention it once:
   > ℹ️ Legacy phase branch `{phase_branch_prefix}{N}` exists (old naming scheme). This run
   > uses `{PHASE_BRANCH}`. If the legacy branch holds unmerged work for this phase, merge it
   > yourself before continuing.
   Only when its commits reference task IDs from **this** `$TASKS_PATH` and are unmerged
   (`git log {current_branch}..{phase_branch_prefix}{N} --oneline` non-empty) → **STOP** and
   ask the user how to proceed, rather than silently starting a second branch for the same
   phase.

### Step 5.57: Resume — skip tasks that are already on the phase branch

Do this only when Step 5.55 found an existing `PHASE_BRANCH` (a run of this phase stopped
before the merge: failed CHECKS, a REVIEW stop, an INCOMPLETE task, or an interruption).
`tasks.md` marks are set only after CHECKS and REVIEW pass, so the marks alone do not show
which tasks are done.

1. For each task in the execution list (not `[x]`), run the verification script against the
   existing branch:
   ```
   bash {plugin_root}/scripts/verify-task.sh {current_branch} {PHASE_BRANCH} {TASK_ID} {SCOPE_GLOBS...}
   # Windows: {plugin_root}/scripts/verify-task.ps1 with the same arguments
   ```
2. **Exit 0** → the task is already on the phase branch. Remove it from the execution list
   and add it to **`RESUMED_TASKS`**. Print `↺ {TASK_ID} — already on {PHASE_BRANCH} (resume)`.
3. **Non-zero exit** → keep the task in the execution list. It runs as usual.
4. `RESUMED_TASKS` tasks get the `[x]` mark at Step 7.5 item 2, together with the tasks of this run.
5. If the execution list is now empty, skip Step 7 and go to Step 7.5.
   CHECKS and REVIEW run again on the whole phase branch, with any fixes you committed on it.

### Step 5.6: Create the phase branch (ONCE)

Before running any task, create the phase branch from the feature branch. Always pass the
resolved name — `task-git` must not re-derive it:

```
Skill: task-git "{N} --scope=phase --phase-action=CREATE --phase-branch={PHASE_BRANCH} --auto"
```

Then verify: `git branch --show-current` **MUST** equal `PHASE_BRANCH`. If not → **STOP**
and report (do not run any task off the wrong branch). From here on, `PHASE_BRANCH` — not
the feature branch — is the integration target for every task in this phase.

Progress: `{PROGRESS_CMD} --status=in-progress --text='Phase {N} ({i}/{RUN_PHASES}) · {done}/{total} tasks · started'`.

### Step 7: Run the tasks (sequential)

This step runs **every** pending task of the phase, `[P]`-marked or not, one at a time,
directly on `PHASE_BRANCH`, in **tasks.md order**. Manual tasks (Step 4.5) are skipped.

```
═══════════════════════════════════════════════════
  Tasks: {TASK_ID list}
═══════════════════════════════════════════════════
```

For each task:

1. Print: `  ▶ Running {TASK_ID}...`

2. **Record the start time** (Bash: `date '+%Y-%m-%d %H:%M:%S'`, PowerShell:
   `Get-Date -Format 'yyyy-MM-dd HH:mm:ss'`). Save it as **`START_TIME`**.

3. **Make sure the working tree is clean** before the task: `git status --short` must show
   no tracked changes (ignore `.claude/worktrees/` and `.claude/agent-memory/`). If it is
   dirty → **STOP** and report. Never start a task on top of another task's leftovers.
   If only `$TASKS_PATH` is dirty, **flag it** (a previous phase may have left its `[x]`
   marks uncommitted) and ask the user; never discard it.

4. **Implement — start the `task-coder` agent** (Sonnet). It writes the code and leaves the
   changes **uncommitted**:
   ```
   Agent(
     subagent_type: "task-coder",
     description: "Implement {TASK_ID}",
     prompt: """
     Implement task {TASK_ID} from {$TASKS_PATH}. Do NOT commit.

     Task (full text from tasks.md): {full task line}

     Context:
     - Working directory: {cwd}
     - Feature branch: {current_branch}
     - PHASE_BRANCH: {PHASE_BRANCH} (already created and checked out by phase-runner)
     - TASKS_PATH: {$TASKS_PATH}
     - All project commands (Docker, tests, linting, artisan make:*) are defined in {cwd}/.claude-project.json under "commands.*". Read that file first — do NOT write docker compose commands by hand.
     - Run: Skill task-work "{TASK_ID} --defer-checks --tasks={$TASKS_PATH}".
     - GIT: do NOT commit, branch, merge, stash or reset. Leave all changes uncommitted. phase-runner commits them after it checks them.
     - COMMIT SUBJECT: in the report, add `commit_subject: {type}: {description}`. {type} is feat, fix, refactor, test, docs, chore, style or perf. {description} is imperative, lower case, max 50 characters, without the task ID.
     - CHECKS DEFERRED (--defer-checks): do NOT run the phase checks (formatters, linters, static analysis, the test suite). They run once for the whole phase at the phase CHECKS step.
     - GUARD (not deferred): if commands.test:guard exists in .claude-project.json, run it after implementing. Red → fix inside SCOPE and re-run; never weaken or skip a guard test; still red → STOP and report. Paste the raw guard `Tests:` summary line into your report.
     - Related files (SCOPE): {SCOPE list}. Touch ONLY these files. If something outside scope looks broken, note it and move on — do not fix it.
     - Do NOT edit tasks.md and do NOT mark [x] (phase-runner does that after CHECKS and REVIEW).
     - MCP TOOLS: prefer the project's MCP tools over manual file reading when they exist (for example Laravel Boost: mcp__laravel-boost__database-schema instead of reading migrations, mcp__laravel-boost__last-error + mcp__laravel-boost__read-log-entries before any code fix when tests fail).
     - LANGUAGE: all doc blocks and inline code comments must be written in English.
     - NO BACKGROUND SHELLS: do NOT use run_in_background for tests or builds. Run them in the foreground with a timeout. Before you return, make sure no shell that you started is still running.
     - WAIT FOR COMPLETION: do NOT return early. End your answer with the TASK_CODER_REPORT block.
     """
   )
   ```

   > ⚠️ **The task-notification's one-line `<summary>` is a UI label only — never use it to
   > decide pass/fail.** Always open and read the agent's full result body. If that body
   > embeds raw command output, the raw output is the source of truth, not the agent's
   > prose around it. See "Never trust agent prose for pass/fail" in Rules.

5. **Check the coder's result (phase-runner itself — before any commit):**
   0. **Background shells.** If the agent result lists running background tasks (shells that
      the agent started and did not stop), stop each one with `TaskStop`. Then continue with
      item a. The `git status --short` in item d runs after the stop, so it shows the final
      tree. Write `⚠ stopped background shell: {id}` in the task row.
   a. Git health: `git config --list > /dev/null`. If this fails, **STOP** and report `.git/config` corruption.
   b. `git branch --show-current` must equal `PHASE_BRANCH`. If not → **STOP**.
   c. If the report says `status: stopped` → mark the task `✗ INCOMPLETE`, print the agent's
      notes, and **STOP**. Leave the uncommitted changes in place for the user to inspect.
   d. `git status --short` — there **must** be changes. No changes → `✗ INCOMPLETE (no changes)`
      → **STOP**.
   e. Compare the changed files with SCOPE. Files outside SCOPE are **not** restored
      automatically (they may be legitimate, for example a test helper). List them in the
      task row as `⚠ out of SCOPE: {files}` and continue. **Exception:** if `$TASKS_PATH`
      changed → **STOP** and flag it (the coder must never edit tasks.md).
   f. **Guard (only if `commands.test:guard` is defined):** run `commands.test:guard`
      **yourself** and parse its raw output — the agent's pasted guard line is not evidence
      (see "Never trust agent prose for pass/fail"). No failed tests in the `Tests:` line and
      exit 0 → continue. Red, or no `Tests:` line → mark the task `✗ INCOMPLETE (guard)`,
      print the failing test names and raw output, and **STOP**. Do not commit. If the
      agent's pasted line said green but your run is red, treat that agent's self-reporting
      as unreliable (Rules, point 3). Baseline-red still applies: if the same guard test is
      already red on `{current_branch}`, report it as pre-existing instead of blaming this task.

6. **Commit — run the commit script** (phase-runner itself, no agent). The script stages all
   changes, commits them, and prints the time line. It costs no tokens.
   1. Build **`SUBJECT`**:
      - **TASK_SCOPE** = `{TASK_ID}` in `SCOPE_CASE` (Step 5.5 item 5).
      - The coder report has `commit_subject: {type}: {description}` and `{type}` is one of
        `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `style`, `perf` →
        `SUBJECT` = `{type}({TASK_SCOPE}): {description}`.
      - Otherwise → `SUBJECT` = `feat({TASK_SCOPE}): {task description from tasks.md}`, without
        the task ID, the `[P]`/`[US*]` markers and the file paths.
      - Do not cut the subject yourself. The script cuts it to 72 characters.
   2. Run it in the foreground (Bash). Put every value in single quotes. In a value, replace
      each `'` with `'\''`. Then `"`, `$` and backticks in the subject stay plain text.
      ```
      {COMMIT_CMD} --phase-branch='{PHASE_BRANCH}' --task='{TASK_ID}' --start='{START_TIME}' --subject='{SUBJECT}' {COMMIT_OPTS}
      ```
      A `commands.task_commit` override gets the same options. It must keep the same contract:
      the exit codes and the `COMMIT` / `TIME` lines below.
   3. Read the exit code. Do not decide from the text alone.
      - **0** → save the `COMMIT <sha> <subject>` line and the `TIME …` line for the report.
      - **1** → the task did not land (no changes, or a hook failed). Mark the task
        `✗ INCOMPLETE (commit)`, print stderr as it is, and **STOP**. The changes stay staged.
        Do not retry and do not change the hook settings.
      - **2** (or any other code) → a bad call or the wrong branch. Print stderr and **STOP**.

7. **Verify the task landed (phase-runner itself):**
   a. `git status --short` — no tracked uncommitted changes may remain (ignore
      `.claude/worktrees/` and `.claude/agent-memory/`). If something is left → **STOP** and
      report; do not restore or commit it yourself without the user.
   b. Run the verification **script** and read its exit code — do NOT interpret git state yourself:
      ```
      bash {plugin_root}/scripts/verify-task.sh {current_branch} {PHASE_BRANCH} {TASK_ID} {SCOPE_GLOBS...}
      # Windows / PowerShell:
      {plugin_root}/scripts/verify-task.ps1 {current_branch} {PHASE_BRANCH} {TASK_ID} {SCOPE_GLOBS...}
      ```
      `{SCOPE_GLOBS...}` = the task's SCOPE list. **Exit 0 = verified; any non-zero exit = the
      task is INCOMPLETE** → print the script's stderr verbatim and **STOP**. An empty commit,
      a commit that changes nothing, or a commit touching only files outside SCOPE all land
      here — they are **not** success. (See "Verifying task completion" in Rules for the
      criterion and the manual fallback if the script cannot run.)
   c. **Do NOT merge into the feature branch and do NOT mark `[x]`** — both happen once at
      Step 7.5 after CHECKS and REVIEW.
   d. Progress: `{PROGRESS_CMD} --text='Phase {N} ({i}/{RUN_PHASES}) · {done}/{total} tasks · {TASK_ID} done'`.

8. **On any STOP in this step**, print the elapsed time since `START_TIME` with the failed
   task. Do not run the next task without user confirmation.

### Step 7.5: Phase CHECKS + MERGE (ONCE per phase)

After **all** the phase's tasks are committed on `PHASE_BRANCH`, run the quality gates and
the merge exactly once.

1. **CHECKS** — run the project checks once for the whole phase:
   ```
   Skill: task-git "{N} --scope=phase --phase-action=CHECKS --phase-branch={PHASE_BRANCH} --auto"
   ```
   This runs every key of `.claude-project.json` → `checks` in order (for example
   `["format", "lint", "typecheck", "test"]`). A check that changes files (a formatter) gets
   a `style(phase-{N}): {key}` commit. A key with a `{key}:bg` + `{key}:bg:wait` pair runs
   detached inside the container. Without `checks`, the legacy list is used: `pint`,
   `phpstan` (changed PHP files only), `test`. See `task-git` → "Phase action CHECKS".
   - **No checks configured** (the list is empty) → `task-git` STOPs. Ask the user with
     AskUserQuestion (also when AUTO_CONFIRM = true): "Continue without checks" or "Stop —
     I add `checks` (/project-setup)". On "Continue", write `Checks: none ⚠` in the final report.
   - **Never run the full suite yourself in the foreground from the host** when a `:bg` command exists — not even to "double-check" CHECKS. The host-side exec client can be killed for low memory, losing the output and leaving an orphaned run in the container.
   - **The PASS/FAIL verdict for every check MUST come from `task-git`'s own direct
     parsing of each command's raw stdout/stderr — never from a subagent's prose summary.**
     `task-git` runs each `commands.{key}` itself (Bash/PowerShell,
     not a delegated agent) and reads the raw output directly, so this step already satisfies
     the rule by construction. If `task-git`'s report to phase-runner ever comes from an agent
     hop instead (e.g. a future refactor delegates CHECKS to a subagent), phase-runner MUST NOT
     accept that agent's "tests passed" / "completed successfully" claim as sufficient — see
     "Never trust agent prose for pass/fail" in Rules.
   - On any failure (a check exits non-zero or reports errors or failed tests) the skill **STOPs** and leaves `PHASE_BRANCH` **unmerged**. Do **not** merge or mark any task `[x]`.
     Then decide the next action:
     1. Print the failed check names and the raw failure lines.
     2. **Hard STOP** (no question, no fix) when the failure is one of these:
        - a git error or a config error (invalid `.claude-project.json`, the wrong branch,
          a dirty working tree);
        - a missing command (`checks references a missing command: {key}`).
        Print the reason and **STOP** the run.
     3. **Separate the baseline-red failures** (see "Baseline-red is not a regression" in Rules).
        - A failure in a file that the phase changed
          (`git diff --name-only {current_branch}...{PHASE_BRANCH}`) is a phase failure.
        - For a failure in another file, check the baseline. Check out `{current_branch}`.
          Run the same check for that file or test only (`commands.test:filter` for a test).
          Check out `PHASE_BRANCH` again.
        - Red on `{current_branch}` → baseline-red. Otherwise → a phase failure.
          If you cannot run that check alone, treat the failure as a phase failure.
        - Write each baseline-red failure as `pre-existing` in the report. Never send it to
          the fix agent. Never weaken its assertion to force green.
        - Only baseline-red failures are left → **Hard STOP** (no question, no fix). Print
          them as pre-existing and **STOP** the run.
     4. If `checks_fix.autofix` is `true` and `CHECKS_FIX_ROUND < checks_fix.max_fix_rounds`
        → go to item 1.1 without a question.
     5. If `checks_fix.autofix` is not `true` and `CHECKS_FIX_ROUND < checks_fix.max_fix_rounds`
        → ask the user with AskUserQuestion (also when AUTO_CONFIRM = true):
        - "Fix automatically" → go to item 1.1.
        - "Stop — I fix it myself" → **STOP** the run. Do not mark, squash or merge.
          Print: "Fix on `{PHASE_BRANCH}`, commit, `git checkout {current_branch}`, then run
          `/phase-runner {N}` again. The run resumes from the phase branch."
     6. If `CHECKS_FIX_ROUND` is `checks_fix.max_fix_rounds` → do not start another round.
        **STOP** the run. Print the remaining failures and the "Stop — I fix it myself" text
        from item 5. Do not ask: no other choice exists.
     ⚠ Never offer "Merge anyway" for CHECKS. A phase with red checks never merges.
   - Settings: `checks_fix.autofix` (default `false`), `checks_fix.max_fix_rounds` (default `2`).
     `CHECKS_FIX_ROUND` starts at `0` for each phase. All CHECKS runs of the phase use the
     same counter, also the runs after a review fix (item 1.6).

1.1. **CHECKS FIX** — fix the failed checks automatically.

   ⚠ The fix agent can make a wrong fix, for example weaken a test or silence an analyzer
   error. The verdict always comes from a new CHECKS run, never from the agent's report.

   1. Increase `CHECKS_FIX_ROUND` by 1.
   2. Collect the phase failures from the raw output of the failed CHECKS run:
      - the check key and its command;
      - the raw failure lines: file, line, message;
      - for a failed test: the test name and the assertion message;
      - the summary line of the tool (for example `[ERROR] Found 10 errors`).
      Copy the lines as they are. Do not write them in your own words.
      Do not send baseline-red failures.
   3. Make sure that you are on `PHASE_BRANCH` and the working tree is clean.
   4. Start one fix agent:
      ```
      Agent(
        subagent_type: "general-purpose",
        model: "sonnet",
        description: "Phase {N} checks fix, round {CHECKS_FIX_ROUND}",
        prompt: "You are on branch {PHASE_BRANCH} in {cwd}. The phase CHECKS failed.
                 Fix ONLY these check failures:\n{failures}\n
                 Rules:
                 - Change only the files named in the failures and their tests. For a failed
                   test, you may also change the phase code that the test covers (a file in
                   git diff --name-only {current_branch}...HEAD).
                 - Fix the cause in the code. Do NOT weaken, skip or delete tests or
                   assertions. You may add tests.
                 - Do NOT silence a check. Do not add @phpstan-ignore comments, PHPStan
                   baseline entries, '// ignore:' or '// ignore_for_file:' comments, or the
                   same markers of other tools (@ts-ignore, eslint-disable, '# type: ignore',
                   '# noqa').
                 - Do NOT add inline @var overrides. Do NOT add casts only to silence an
                   error. Do NOT widen types (for example to mixed, dynamic or Object?).
                 - Do NOT change the check configuration (phpstan.neon, the PHPStan
                   baseline, analysis_options.yaml, lint or test config), tasks.md, the
                   review reports or .claude-project.json.
                 - Use the commands from .claude-project.json commands.*; never hand-write
                   docker compose commands.
                 - Run the failed checks again before the commit. If commands.{K}:bg exists,
                   do not run commands.{K} in the foreground; run only the failed tests with
                   commands.test:filter.
                 - If commands.test:guard exists, run it before the commit; it must be green.
                 - If a failure does not come from the phase code, or you cannot fix it
                   without breaking a rule above, do not change code for it; explain why in
                   your report.
                 - Commit once on {PHASE_BRANCH}:
                   git commit -m \"fix(phase-{N}): checks findings (round {CHECKS_FIX_ROUND})\"
                 - Do NOT merge, rebase, squash or push.
                 Return: the list of failures with 'fixed' or 'not fixed' and why."
      )
      ```
   5. Check the result yourself:
      - `git log -1 --format=%s` on `PHASE_BRANCH` must be the
        `fix(phase-{N}): checks findings (round {CHECKS_FIX_ROUND})` commit, and
        `git show --stat HEAD` must show changed files.
      - No commit, or no changed files → print the agent report. **STOP** the run. Print the
        "Stop — I fix it myself" text from item 1.
      - Read the added lines of `git show HEAD`. Look for the silencing markers of the agent
        rules (`@phpstan-ignore`, `// ignore:`, `ignore_for_file`, `@ts-ignore`,
        `eslint-disable`, `type: ignore`, `noqa`). Also look for changes to `phpstan.neon`,
        a PHPStan baseline file or `analysis_options.yaml`.
        A match → **STOP** the run. Show the lines. Do not run CHECKS again.
   6. Run item 1 (**CHECKS**) again in full, yourself. Do not run only the failed checks.
      The verdict comes only from the raw output of this new run. See "Never trust agent
      prose for pass/fail" in Rules.
      - Pass → continue at the step that ran item 1: item 1.5 (REVIEW), or item 1.6 step 7
        after a review fix.
      - Fail → apply the failure rules of item 1 again. They start the next round, ask the
        user, or STOP.

1.5. **REVIEW** — run the AI code review once for the whole phase. Do this only after CHECKS pass.

   **Configuration.** Read `review` from `.claude-project.json`:
   ```json
   "review": {
     "mode": "report",
     "rules": ["laravel-kit:laravel-review"],
     "providers": [
       { "skill": "workflow-kit:review", "args": "--base={base} --phase={N} --out={out} --auto", "can_block": true },
       { "skill": "mattpocock-skills:code-review", "args": "{base} — spec: {spec_path}" }
     ]
   }
   ```
   - `mode`: `off` (skip this item), `report` (write reports, never stop), or `block`
     (STOP on CRITICAL findings). Default: `report`.
   - `rules`: stack-rule skills for `workflow-kit:review`. Default: none.
   - `providers`: the review skills to run. If the key is absent, use only
     `workflow-kit:review` with the args above and `can_block: true`.
     If the key is an empty list (`[]`), run no provider: write `Review: no providers`
     in the final report and go to item 2.
   - Placeholders in `args`: `{base}` = `{current_branch}`, `{N}` = phase number,
     `{spec_path}` = `spec.md` next to `$TASKS_PATH`, `{tasks_path}` = `$TASKS_PATH`,
     `{out}` = the report path of this provider (see below),
     `{feature_dir}` = the folder of `$TASKS_PATH`.
   - For the `workflow-kit:review` provider, add `--feature-dir={feature_dir}` to its args if
     they do not have it. Then the review reads the spec of this run, not `.specify/feature.json`.
   - If `review` is absent, use the defaults. If `mode` is `off`, write `Review: off` in the
     final report and go to item 2.

   **Report paths.** Each provider writes one file:
   `{feature folder}/reviews/phase-{N}-{provider-slug}.md` (`{feature folder}` = the folder of
   `$TASKS_PATH`), where `{provider-slug}` is the
   skill name with `:` replaced by `-` (for example `workflow-kit-review`).

   **Run the providers.** For each provider, in the order of the list:
   1. Make sure that you are on `PHASE_BRANCH`.
   2. Start one subagent per provider. Start all providers in one message, so they run in parallel:
      ```
      Agent(
        subagent_type: "general-purpose",
        description: "Phase {N} review: {skill}",
        prompt: "Call the Skill tool with skill \"{skill}\" and args \"{args}\".
                 Do NOT change any project file, do NOT commit, do NOT run git commands that
                 change state. Do NOT pass --fix or similar flags. Do not ask the user
                 questions; if the skill needs an answer, use the values in the args.
                 If the skill does not write the report file itself, write its full output
                 to {out}. Return the full report text."
      )
      ```
   3. After all subagents return, check that each `{out}` file exists.
      If a file is missing or empty, mark that provider `✗ error` and continue.
      A provider error never blocks the merge.

   **Read the result.** For each provider with `can_block: true`, read the **last
   `REVIEW_RESULT:` line from its report file** with the Read tool. Do not use the
   subagent's prose. See "Never trust agent prose for pass/fail" in Rules.
   - The line is missing → mark the provider `✗ error` (no result line). Do not block.
   - Providers without `can_block` are information only. Do not parse them for a verdict.

   **Commit the reports** on `PHASE_BRANCH`, so they go into the phase commit:
   ```
   git add {feature folder}/reviews/
   git commit -m "docs(phase-{N}): add code review reports"
   ```

   **Decide.**
   - `mode = report` → print the counts and the CRITICAL titles. Continue to item 2.
   - `mode = block` and the sum of `critical` over blocking providers is 0 → continue to item 2.
   - `mode = block` and `critical > 0`:
     1. Print the CRITICAL findings and the report paths.
     2. If `review.autofix` is `true` and `FIX_ROUND < review.max_fix_rounds` → go to item 1.6
        without a question.
     3. Otherwise ask the user with AskUserQuestion (also when AUTO_CONFIRM = true):
        - "Fix automatically" (only while `FIX_ROUND < review.max_fix_rounds`) → go to item 1.6.
        - "Stop — I fix the findings myself" → **STOP** the run. Do not mark, squash or merge.
          Print: "Fix on `{PHASE_BRANCH}`, commit, `git checkout {current_branch}`, then run
          `/phase-runner {N}` again. The run resumes from the phase branch."
        - "Merge anyway" → continue to item 2. Write `Review: CRITICAL accepted by user` in the
          final report.
   - Settings: `review.autofix` (default `false`), `review.max_fix_rounds` (default `2`).
     `FIX_ROUND` starts at `0` for each phase.

1.6. **FIX** — fix the CRITICAL review findings automatically (`mode = block` only).

   ⚠ The fix agent can make a wrong fix, for example weaken a check or a test. The verdict
   always comes from a new CHECKS run and a new REVIEW, never from the agent's report.

   1. Increase `FIX_ROUND` by 1.
   2. Collect the CRITICAL findings of the blocking providers from their report files:
      title, file and line, problem, recommendation. Do not send WARNING or INFO findings.
   3. Make sure that you are on `PHASE_BRANCH` and the working tree is clean.
   4. Start one fix agent:
      ```
      Agent(
        subagent_type: "general-purpose",
        model: "sonnet",
        description: "Phase {N} review fix, round {FIX_ROUND}",
        prompt: "You are on branch {PHASE_BRANCH} in {cwd}. Fix ONLY these CRITICAL code review
                 findings:\n{findings}\n
                 Rules:
                 - Change only the files named in the findings and their tests.
                 - Do NOT weaken, skip or delete tests or assertions. You may add tests.
                 - Do NOT change tasks.md, the review reports or .claude-project.json.
                 - Use the commands from .claude-project.json commands.*; never hand-write
                   docker compose commands.
                 - If commands.test:guard exists, run it before the commit; it must be green.
                 - If a finding is wrong (not a real problem), do not change code for it;
                   explain why in your report.
                 - For each new invariant the fix adds (a new check, guard, constraint or
                   rule that code must follow), read the open tasks ('- [ ]') in
                   {$TASKS_PATH} outside Phase {N}. Find the tasks that touch the same
                   code. Report each task that conflicts with the invariant. Do NOT change
                   tasks.md for it.
                 - Commit once on {PHASE_BRANCH}:
                   git commit -m \"fix(phase-{N}): review findings (round {FIX_ROUND})\"
                 - Do NOT merge, rebase, squash or push.
                 Return: the list of findings with 'fixed' or 'not a real problem' and why.
                 Then the list of task conflicts: task ID, invariant, conflict — or 'none'."
      )
      ```
   5. Check the result yourself:
      - `git log -1 --format=%s` on `PHASE_BRANCH` must be the `fix(phase-{N}): …` commit,
        and `git show --stat HEAD` must show changed files.
      - No commit → print the agent report. If the agent said that all findings are not real
        problems, show its reasons and ask the user: "Merge anyway" or "Stop". Otherwise **STOP**.
      - The agent reported task conflicts → print each one:
        `⚠ {TASK_ID} conflicts with the fix: {invariant} — {conflict}`. Keep them for the phase
        report. Do not stop for them; the user decides before the later phase starts.
   6. Run item 1 (**CHECKS**) again on the whole phase. On failure → apply the failure rules
      of item 1. CHECKS FIX (item 1.1) can run. When CHECKS pass, continue with step 7.
   7. Run item 1.5 (**REVIEW**) again. The new reports replace the old files; the old versions
      stay in git history. Then apply **Decide** again.
   8. After `review.max_fix_rounds` rounds with CRITICAL findings left → do not start another
      round. Ask the user: "Stop — I fix the findings myself" or "Merge anyway".

2. **Mark tasks complete — and COMMIT the marks on `PHASE_BRANCH`.** Do this only after
   CHECKS pass. Replace `- [ ] {TASK_ID}` → `- [x] {TASK_ID}` in `$TASKS_PATH` for **every**
   task run in this phase **and** every task in `RESUMED_TASKS` (Step 5.57). Manual/`⊘ MANUAL` tasks (Step 4.5) stay `[ ]`.
   Then commit `tasks.md` **on the phase branch**, so the marks go into the phase commit:
   ```
   git add {$TASKS_PATH}
   git commit -m "chore(phase-{N}): mark tasks complete"
   ```
   The marks reach the feature branch only with the merge (item 4). If the merge stops, the
   feature branch has no false `[x]` marks.

   ⚠ **Leaving `tasks.md` uncommitted is a BUG, not a cosmetic omission.** The marks live only
   in the working tree, and the next phase starts with a clean-tree check (Step 7 item 3),
   so they can be lost or block the run. Observed in production (older version): Phase 1 marked T001–T004 `[x]` uncommitted, Phase 2's
   cleanup reverted `tasks.md`, and T001–T004 silently went back to `[ ]` while Phase 2's own
   (committed) marks survived — the phase looked unrun. Mark **and** commit in the same step.

3. **SQUASH** — make one commit from all commits of the phase branch:
   ```
   Skill: squash-commits "--scope=phase --base={current_branch} --message=\"feat(phase-{N}): {PHASE_TITLE}\""
   ```
   - **`PHASE_TITLE`** = the text of the phase heading in tasks.md after `Phase {N}:`, for
     example `## Phase 3: User Story 1 - Export fields` → `User Story 1 - Export fields`.
     Remove a `(Priority: …)` suffix. Cut it to 60 characters.
   - If `SQUASH_MESSAGE` is set (Step 1b), use it as the message instead of
     `feat(phase-{N}): {PHASE_TITLE}`.
   - The message has **only the subject line**. Do not add a list of tasks to the body.
   - On any STOP from the skill → **STOP**. Do not merge.

4. **MERGE** — fast-forward the feature branch to the phase commit:
   ```
   Skill: task-git "{N} --scope=phase --phase-action=MERGE --phase-branch={PHASE_BRANCH} --auto"
   ```
   This does `git checkout {current_branch}; git merge --ff-only {PHASE_BRANCH}`. The result
   is **one commit per phase** on the feature branch. **Never** into development. If the
   fast-forward is not possible, the skill **STOPs** — surface it.

5. **Migrations — run them against the dev database (do NOT skip silently).**
   The phase tests run on `RefreshDatabase`, which migrates a **throwaway** schema; the
   developer's dev database is left un-migrated, so a phase that added a migration leaves
   the local app broken until it is applied. Immediately after the merge:
   ```
   git diff --name-only {current_branch}@{1}..{current_branch} -- "*database/migrations/*.php"
   ```
   If that list is **non-empty**, tell the user explicitly (never do it quietly):
   > ⚠️ Phase {N} added {M} migration(s): {file list}
   > The test suite ran them on a throwaway schema only — your **dev database is not
   > migrated**. Running `commands.migrate` (`artisan migrate --force`) now.

   Then run the migrate command from `.claude-project.json` `commands.*` (`commands.migrate`
   if present, otherwise the project's `artisan migrate --force` equivalent) — **do not
   hand-write `docker compose`**. If no such command is defined, or the run fails, do **not**
   treat the phase as broken: report the exact command the user must run themselves and
   carry on.

### Step 8: Final report

Print the task summary table:

```
═══════════════════════════════════════════════════
  Phase {N} complete   →   branch {PHASE_BRANCH}
═══════════════════════════════════════════════════
  ✓ T025  — done        8m 12s   coder: 98 440 tok   a1b2c3d   +42 -7
  ✓ T026  — skipped     (already [x])
  ✓ T027  — done        5m 03s   coder: 71 300 tok   d4e5f6a   +18 -2   ⚠ out of SCOPE: tests/Helpers.php
  ⊘ T028  — MANUAL      (steps below)
  ✗ T029  — INCOMPLETE: no changes
  ───────────────────────────────────────────────
  Phase checks (ONCE):   {key}: ✓ (auto-fixed)   {key}: ✓   {key}: ✓ (bg)   {or: none ⚠}
  Checks fixes:          {n} round(s) → {first failure} → {result}   ← only when CHECKS_FIX_ROUND > 0
  Phase review (ONCE):   {off | mode=report|block}
                         {skill}: C{n} W{n} I{n} → {report path}   (one line per provider, or ✗ error)
  Phase squash:          {M} commits → 1   {short SHA} feat(phase-{N}): {PHASE_TITLE}
  Phase merge (ONCE):    {PHASE_BRANCH} → {current_branch} (--ff-only)
  tasks.md marks:        in the phase commit
                         {or ✗ NOT COMMITTED — marks will be lost on the next phase}
  Migrations:            {none | M new → dev DB migrated ✓ | M new → RUN MANUALLY: {cmd}}
═══════════════════════════════════════════════════
  Total: {N_ok}/{N_total} completed   Wall time: {total_wall_time}
═══════════════════════════════════════════════════
```

**How to populate each row:**
- **timing** — the duration from the `TIME` line of the commit script (Step 7 item 6); format as `Xm Ys`.
- **commit and lines** — the short SHA from the `COMMIT` line, `+ins -del` from the `TIME` line.
- **tokens** — parse `subagent_tokens` from the coder result's `<usage>` block. The commit script uses no tokens.
- **Phase checks line** — one entry per check key, reported **ONCE** for the whole phase (not per task), taken from the `task-git --phase-action=CHECKS` output at Step 7.5. Per-task rows no longer carry per-task check marks (checks were deferred). After CHECKS FIX rounds, show the result of the last CHECKS run. Add each baseline-red failure as `{key}: pre-existing — {failure}`.
- **Checks fixes line** — add it when `CHECKS_FIX_ROUND > 0` (Step 7.5 item 1.1):
  `Checks fixes: {CHECKS_FIX_ROUND} round(s) → {first failure} → {result}`.
  `{first failure}` is the failed checks of the first CHECKS run with their counts, for
  example `phpstan: 10 errors, flutter:analyze: 1 issue`. `{result}` is `✓ green`, or
  `✗ still red: {failed checks}` when the run stopped.
- **Phase review line** — from Step 7.5 item 1.5. Counts come from the `REVIEW_RESULT:` line of each report file. Providers without that line show only the report path. Show `off` when `review.mode = off`.
- **Review rules line** — read the `**Rules not loaded**:` line of each report file. If it is not `none`, add `⚠ Rules not loaded: {value}. Fix review.rules: /project-setup --section=review` under the phase review line. The review then ran without the stack rules.
- **Phase squash line** — the `squash-commits --scope=phase` output from Step 7.5 item 3.
- **Phase merge line** — the single `--ff-only` merge from Step 7.5 item 4.
- **tasks.md marks line** — the marks commit from Step 7.5 item 2 is part of the phase commit after the squash. If `git status --short -- {$TASKS_PATH}` is still dirty, report `✗ NOT COMMITTED` here — this is a data-loss condition, not a cosmetic gap, so surface it in the report instead of letting it be discovered a phase later.
- **skipped tasks** — show only task ID and "skipped (already [x])"; no timing or tokens.
- **resumed tasks** (`RESUMED_TASKS`, Step 5.57) — show `↺ {TASK_ID} — resumed (already on phase branch)`; no timing or tokens.
- **review fix rounds** — add `Review fixes: {FIX_ROUND} round(s) → CRITICAL {before} → {after}` under the phase review line when `FIX_ROUND > 0`.
- **fix task conflicts** — under the review fixes line, list each conflict from Step 7.5 item 1.6:
  `⚠ {TASK_ID} conflicts with the fix: {invariant} — {conflict}`. Omit the list when there are none.
- **Wall time** — sum of all task durations.

Then print the orchestrator-level tools report:

```
═══════════════════════════════════════════════════
  Orchestrator Tools
═══════════════════════════════════════════════════
  Tool calls by phase-runner itself:
    Glob:              {N} call(s)
    Read:              {N} call(s)
    Grep:              {N} call(s)
    Edit:              {N} call(s)
    Bash:              {N} call(s)
    Agent:             {N} call(s)   (task-coder: {n}, review: {n}, fix: {n}, checks fix: {n})
    Skill:             {N} call(s)
    AskUserQuestion:   {N} call(s)

  Subagent tokens (from <usage> blocks):
    {TASK_ID}:  coder {tokens}
    review:     {tokens}
    ...
    Total:      {sum}
═══════════════════════════════════════════════════
```

**How to collect this data:**
- Count every tool call made by phase-runner itself during Steps 1–7, grouped by tool name.
- Subagent tokens: read the `subagent_tokens:` value from each agent result's `<usage>` block. Sum them all.
- Do NOT attempt to report token counts for the phase-runner conversation itself — those are not accessible.

Progress, after the final report:
- Every phase of `$TASKS_PATH` is `[x]` (manual tasks aside) →
  `{PROGRESS_CMD} --status=in-review --attention --text='All phases done · ready for review'`.
- The run ended with a STOP → see Rules → "Progress reports" (`--attention`).
- Otherwise → `{PROGRESS_CMD} --text='Phase {N} merged · {done}/{total} tasks'`.
  Do not pass `--status`: a caller (for example `feature-flow`) sets the final status.

After printing the final report, optionally send a notification. **Note:** the `curl` to `ntfy.sh` is an external-service call and is routinely **blocked by the auto-mode permission classifier** — that denial is expected and is NOT a failure of the run. Attempt it once; if it is denied, silently skip it and do not retry or treat it as an error. The report above is the real deliverable.
```
Bash("curl -s -o /dev/null -d \"Phase {N} complete: {N_ok}/{N_total}\" https://ntfy.sh/claude-shodxpg-p1 2>/dev/null || true")
```

---

### Step 9: Auto-cleanup (last phase of the feature only)

Run this step only when **every** phase of the active spec is `[x]` and `{current_branch}` is merged
into `main` (or the project default branch). If not, skip it.

1. Run `Skill: git-cleanup` with no arguments. It deletes merged `phase/*` and `task/*` branches and
   proven-safe `backup/*` branches without a question, and prints the plan.
2. Do not ask the user. Add the cleanup report to the final report.
3. If `git-cleanup` finds unmerged branches, it keeps them. Write them in the report.


## Rules (NON-NEGOTIABLE)

### Progress reports

`PROGRESS_CMD` (Step 5.5 item 6) shows the run progress in the workspace tool, for example
the Orca board. Without a workspace tool the script does nothing. It always exits 0.

- Run it with Bash, in the foreground, one call. Put each value in single quotes.
  In a value, replace each `'` with `'\''`.
- Never decide anything from its output or exit code. Never retry it. Never stop because of it.
- `{i}/{RUN_PHASES}` = the place of this phase in the run and the number of phases in the run.
  `{done}/{total}` = the `[x]` tasks and all tasks of the phase, counted in `$TASKS_PATH`
  plus the tasks committed in this run.
- **On every STOP** of the run (INCOMPLETE task, failed CHECKS, REVIEW stop, merge conflict,
  a question to the user), call it before you stop or ask:
  `{PROGRESS_CMD} --attention --text='⛔ Phase {N} · {TASK_ID or stage} · {short reason}'`.
- If `PROGRESS_CMD` is empty, skip all progress calls.

### Never trust agent prose for pass/fail

> **Why this rule exists.** In production use, a task agent whose job was
> literally "run tests and verify no regressions" reported a task-notification summary of
> "completed successfully" while its own result body contained the raw test-runner output
> showing `5 failed, 1206 passed`. phase-runner initially trusted the prose summary and
> reported the phase green; the failure was only caught by a later, independent re-read of
> the raw output — by which point a real product bug (a service silently failing to persist
> a row) had shipped uncaught through an earlier phase. **Do not relax this rule "for
> efficiency" or because an agent's summary looks confident** — a confident wrong summary is
> exactly the failure mode this guards against, and an agent that can misreport once can
> misreport again no matter how its prompt asks it to phrase things.

Applies to **every** step in this skill that gates a commit, a merge, a `[x]` mark, or a
"phase complete" report on a test/lint/build/verification outcome — Step 7 (tasks),
Step 7.5 (phase CHECKS, CHECKS FIX and REVIEW), and the final report (Step 8). Concretely:

1. **The pass/fail verdict for any test/lint/build/CHECKS step MUST be established by
   directly parsing the raw stdout/stderr of the command** — grep/match the tool's own
   failure markers (`FAILED`, `✗`, non-zero exit code, "N failed" summary lines, PHPStan
   error counts, etc.) **in the actual captured output**. A subagent's prose claim of
   "passed", "completed successfully", "all green", "no regressions", etc. is **never**
   sufficient evidence on its own, whether it appears in a task-notification `<summary>`
   line or inside the result body's prose. If phase-runner did not itself see and
   pattern-match the raw output (or read a script's exit code — see "Verifying task
   completion"), the gate is **not yet verified**.
2. **The task-notification `<summary>` line is a UI label only.** Always open the full
   result body of every subagent. If the body embeds raw command output, that raw output —
   not the agent's prose wrapped around it — is the source of truth.
3. **A mismatch between an agent's prose and the raw output it embeds is a serious finding
   on its own**, not just a fixed-and-move-on incident: if a `task-coder`
   agent's self-reported status ever disagrees with the raw output in its own result, treat
   that agent's self-reporting as unreliable for the rest of the run — re-verify neighboring
   tasks it touched too (re-run "Verifying task completion" on them), don't just fix the one
   contradiction and continue trusting the rest.
4. **Independent re-verification is mandatory, not a nice-to-have.** The guard run (Step 7
   item 5f) and the CHECKS step (Step 7.5) run in phase-runner's own context (`task-git` is a
   skill, not a delegated agent) and read the raw output — this satisfies the rule by
   construction and must stay that way. If a future task ever appears in tasks.md that is
   itself titled "run tests"/"verify no regressions"/similar and gets delegated to
   `task-coder`, treat that task's own self-report as **never sufficient**: the mandatory
   Step 7.5 CHECKS gate (which phase-runner runs and parses independently) is what actually
   decides pass/fail, and it must still run in full even if such a task claims success.

### Branch-per-Phase model (the core invariant)
- **ONE `PHASE_BRANCH` (`{phase_branch_prefix}{N}-{FEATURE_SLUG}`, e.g. `phase/3-007-bookings-export-fields`) per phase**, created ONCE (Step 5.6) from the feature branch. The slug is the spec directory of `$TASKS_PATH` — resolved once at Step 5.5 and passed verbatim to every agent and `task-git` call (`--phase-branch=`); nothing downstream re-derives it.
- **Every** task in the phase is committed onto `PHASE_BRANCH` (one commit per task — `feat({TASK_ID}): ...`), directly, by the commit script (`task-commit.sh` or `commands.task_commit`). No worktrees, no task branches, no merge-back.
- **Checks run ONCE per phase** (Step 7.5): the `checks` list (legacy: Pint + PHPStan(changed files) + Tests), deferred from each task via `--defer-checks`.
- **The phase branch merges into the feature branch exactly ONCE** (Step 7.5), only after CHECKS pass: first `squash-commits --scope=phase` makes one phase commit, then `git merge --ff-only`. **NEVER** into development. **PROHIBITED: `--no-ff` and `git merge --squash`** for the phase merge.
- Because the name carries the feature slug, a pre-existing `PHASE_BRANCH` can only be **this** feature's interrupted phase — reuse it (Step 5.55), never rename or delete it. A legacy flat `{phase_branch_prefix}{N}` from the old naming scheme is left untouched and is never built on.
- Tasks are marked `[x]` in tasks.md **only after** CHECKS (and REVIEW) pass, on `PHASE_BRANCH`, before the squash — and the mark **MUST be committed in the same step**; an uncommitted tasks.md is lost or blocks the next phase. The marks reach the feature branch only with the phase merge.
- If the phase added migrations, the dev database must be migrated (or the exact command surfaced to the user) after the merge — **never silently** (Step 7.5 item 5).

### Sequential only (parallel mode is not available)
- Every pending task of the phase — including tasks carrying `[P]` — runs one at a time on `PHASE_BRANCH`, in strict tasks.md order.
- A `[P]` marker in tasks.md is **advisory metadata** ("this task has no ordering dependency"), NOT a trigger.
- `--parallel` is accepted but ignored with a notice (Step 1a). Do **not** call `task-runner-parallel` or `task-runner` from this skill.
- The plan (Step 5) annotates `[P]` tasks as `[P in tasks.md — running sequentially]`.

### Delegation
- phase-runner **does NOT implement tasks** — it only orchestrates, checks and decides.
- Code for one task → `task-coder` agent (Sonnet), via the **Agent tool**, one call per task.
- Commit + time line for one task → `COMMIT_CMD` (`scripts/task-commit.sh` or `commands.task_commit`) via **Bash**, one call per task, only after phase-runner checked the coder's result (Step 7 item 5). Read the exit code. Do not start an agent for the commit.
- Phase branch lifecycle (CREATE / CHECKS / MERGE) → `task-git --scope=phase` via the **Skill tool**.
- One commit per phase → `squash-commits --scope=phase` via the **Skill tool**.
- Review → `general-purpose` agents per provider; review fix → one `general-purpose` agent (Step 7.5 items 1.5, 1.6).
- Checks fix → one `general-purpose` agent (Sonnet) per round (Step 7.5 item 1.1). phase-runner runs CHECKS again itself.
- Task verification → `scripts/verify-task.{sh,ps1}` via **Bash/PowerShell**; read the exit code, do not re-derive the verdict from git output.
- **Do NOT use** the Skill tool for `task-coder` — use only the Agent tool.
- Agents never start other agents. phase-runner starts every agent itself.
- **Always use `$TASKS_PATH`** (found via Glob) in agent prompts — never hardcode `specs/001-aps-payment-link/tasks.md`.
- **Always pass `PHASE_BRANCH`** in agent prompts, and **always extract related files** from the task text as an explicit SCOPE list.

### Verifying task completion

**A task counts as done only when ALL THREE hold:**
1. A `feat({TASK_ID})` commit (task ID in any case, for example `feat(t001)`) is present on `PHASE_BRANCH` (range `{feature_branch}..{PHASE_BRANCH}`), **AND**
2. `git diff --stat {feature_branch}..{PHASE_BRANCH}` for that task is **non-empty** — the commit actually changed files, **AND**
3. At least one changed file matches the task's **SCOPE** (the related-files list extracted from the task text).

"A commit exists" alone is **NOT** sufficient: an empty commit, an `--allow-empty`-style
no-op, or a commit that only touched files nobody asked for all satisfy (1) and still mean
the task was not done. Any of the three failing ⇒ `✗ INCOMPLETE` ⇒ **STOP** and report to
the user.

**Do not evaluate this by hand — run the script and read the exit code:**
```
bash {plugin_root}/scripts/verify-task.sh {feature_branch} {PHASE_BRANCH} {TASK_ID} {SCOPE_GLOBS...}
# Windows / PowerShell:
{plugin_root}/scripts/verify-task.ps1 {feature_branch} {PHASE_BRANCH} {TASK_ID} {SCOPE_GLOBS...}
```
| exit | meaning | action |
|------|---------|--------|
| 0 | all three criteria hold | task verified; continue |
| 1 | verification failed (missing/empty commit, or out of scope) | `✗ INCOMPLETE` → **STOP**, print stderr verbatim, report |
| 2 | usage / repo error (bad branch, not a git repo) | **STOP** — an orchestration bug, not a task failure |

The script is read-only and idempotent; re-running it after a fix is always safe. If it
emits `WARNING: no SCOPE globs given`, the scope criterion was skipped — say so in the
report rather than presenting the task as fully verified.

Around that check, still:
- Stay on `{PHASE_BRANCH}` — the integration target for the whole phase. Never merge into the feature branch here.
- `git status --short` — no tracked uncommitted files (ignore untracked agent scratch: `.claude/worktrees/`, `.claude/agent-memory/`). **Never restore `$TASKS_PATH` (`specs/*/tasks.md`)** — that reverts completion marks. If it is dirty, **flag it** and ask the user; do not discard it.

**Fallback if the script cannot run** (missing interpreter, `plugin_root` unresolved,
permission denied): say so explicitly in the report, then evaluate the same three criteria
manually — `git log --oneline {feature_branch}..{PHASE_BRANCH} --grep="({TASK_ID})"`,
`git show --stat <sha>` for a non-empty file list, and check those paths against the task's
related-files list. The criteria are unchanged; only the mechanism is.

### Stopping on errors
- Error or incomplete result in a task → **STOP**, do not run the next task automatically
- Phase CHECKS failure (Step 7.5) → leave `PHASE_BRANCH` unmerged, do not mark any task `[x]`. Then follow the failure rules of Step 7.5 item 1: CHECKS FIX, a question, or **STOP**. Never merge red checks.
- Exception: task already `[x]` — not an error, skip silently

### Baseline-red is not a regression
- A failing test/assertion that is **already red on `{current_branch}` before the task runs** is NOT that task's regression. If a red test appears, confirm (e.g. check the baseline on `{current_branch}`) whether the failure pre-exists. If it does, note it as pre-existing and attribute it to the task that is supposed to fix it (per tasks.md dependencies) — do not block the current task or weaken the assertion to force green. (Example from a past run: a TDD query-count assertion was red by design until the unification task turned it green; it was a false "N+1" alarm, not a regression.)
- In phase CHECKS, a baseline-red failure never goes to the CHECKS FIX agent. If only baseline-red failures are left, phase-runner STOPs without a question (Step 7.5 item 1).

### Language
- All user-facing communication — **English**
