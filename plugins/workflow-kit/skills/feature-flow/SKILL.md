---
name: feature-flow
description: >-
  Take a feature from an idea to merged phases with one command: run
  spec-prepare (specify → clarify → plan → tasks → analyze), read the phases
  from the new tasks.md, then run phase-runner for all open phases. Stops when
  spec-prepare stops at a gate, when tasks.md has no phases, or when
  phase-runner stops. Use when the user says "feature flow", "prepare and
  implement", "spec-prepare then phase-runner", "сделай фичу целиком",
  "подготовь и реализуй фичу", or gives one prompt for a whole feature (for
  example to an Orca worker). Resume the implementation only with
  --from=implement. Does not push, does not merge into main or development.
argument-hint: "<feature description> [--clarify] [--phases=<list>] [--confirm] [--from=prepare|implement]"
allowed-tools: Skill Read Glob Grep Bash PowerShell AskUserQuestion TodoWrite
metadata:
  author: Oleg Shmyk
  version: "1.0"
  category: speckit-workflow
---

# Feature Flow — spec-prepare, then phase-runner

Runs two skills in a fixed order:

| # | Stage     | Skill           | Result it must give                        |
|---|-----------|-----------------|--------------------------------------------|
| 1 | prepare   | `spec-prepare`  | `{FEATURE_DIR}/tasks.md` with phases, no CRITICAL analyze findings |
| 2 | implement | `phase-runner`  | all selected phases merged into the feature branch |

This skill is an orchestrator only. It does not write specs or code.
`spec-prepare` and `phase-runner` keep all their own gates and stop points.

## Arguments

Parse `$ARGUMENTS`:
- `--clarify` — pass to `spec-prepare` (always run clarify).
- `--phases=<list>` — run only these phases, for example `--phases=3,4` or `--phases=3-5`.
  Default: all open phases.
- `--confirm` — ask once between prepare and implement. Default: no question.
- `--from=prepare|implement` — start stage. Default: `prepare`.
  `implement` skips `spec-prepare` and uses the active feature from `.specify/feature.json`.
- All other text — the **feature description**. Required when `FROM` is `prepare`.

## Algorithm

### Step 1: Parse the arguments

1. Remove the flags from `$ARGUMENTS`. Save `CLARIFY`, `PHASES_ARG`, `CONFIRM` and `FROM`.
2. Save the remaining text as `DESCRIPTION`.
3. If `FROM` is `prepare` and `DESCRIPTION` is empty — **STOP** and ask:
   `/feature-flow <feature description>`.
4. Create a TodoWrite list with the items `prepare` and `implement`.
   Leave out `prepare` if `FROM` is `implement`.

### Step 2: Preflight

1. Make sure that `.specify/` exists at the repo root.
   If it does not exist — **STOP**: "Spec Kit is not initialized. Run `specify init` first."
2. Make sure that `.claude-project.json` exists at the repo root.
   If it does not exist — **STOP**: "phase-runner needs `.claude-project.json`. Run `/project-setup` first."
   Do this check before `spec-prepare`, so the run does not stop after a long preparation.
3. Run `git status --short`. If there are tracked changes, show them as a warning.
   Do not stop.
4. Resolve **`PROGRESS_CMD`**. `{plugin_root}` is the `workflow-kit` plugin directory
   (`{plugin_root}/skills/feature-flow/SKILL.md` is this file).
   - `{plugin_root}/scripts/progress.sh` exists → `PROGRESS_CMD` =
     `bash {plugin_root}/scripts/progress.sh`. If `.claude-project.json` has
     `progress.backend`, add `--backend={progress.backend}`.
   - Otherwise → `PROGRESS_CMD` is empty. Skip every progress call.
   See Rules → "Progress reports".

### Step 3: Prepare

Skip this step if `FROM` is `implement`.

1. Mark `prepare` as `in_progress`.
   Progress: `{PROGRESS_CMD} --status=in-progress --text='prepare: spec-prepare started'`.
2. Invoke the Skill tool: `skill: "workflow-kit:spec-prepare"`,
   `args: "<DESCRIPTION> --yes"` (add `--clarify` if `CLARIFY` is true).
   `--yes` removes the pauses between the stages. The gates of `spec-prepare` still stop it.
3. Follow `spec-prepare` until its summary. If it asks the user a question, ask it and wait.
4. If `spec-prepare` stopped at a gate (⛔ in its summary) — **STOP** this run.
   Show its reason and the command to continue:
   `/spec-prepare --from=<stage>`, then `/feature-flow --from=implement`.

### Step 4: Gate between prepare and implement

Do the checks yourself. Do not trust a summary text only.

1. Read `.specify/feature.json`, field `feature_directory` → `FEATURE_DIR`.
   If the file or the folder does not exist — **STOP**.
2. Make sure that these files exist and are not empty:
   `{FEATURE_DIR}/spec.md`, `{FEATURE_DIR}/plan.md`, `{FEATURE_DIR}/tasks.md`.
   If one is missing — **STOP** and name it.
3. Search `spec.md` for `[NEEDS CLARIFICATION`. If found — **STOP** and list the markers.
4. If `FROM` is `prepare`: the analyze result of Step 3 must have 0 CRITICAL findings.
   If `FROM` is `implement`: you have no analyze result. Show a warning:
   "analyze was not checked in this run". Do not stop.
5. Find the phases in `tasks.md`: heading lines that start with `## Phase <N>`.
   For each phase, count the open tasks (`- [ ]`) and the done tasks (`- [x]`).
   If there are no phase headings — **STOP**: "tasks.md has no `## Phase <N>` headings."
6. Make the phase list `PHASES`:
   - If `PHASES_ARG` is set — use these numbers. Expand ranges (`3-5` → `3 4 5`).
     If a number is not in `tasks.md` — **STOP** and name it.
   - Otherwise — every phase with at least one open task, in file order.
7. If `PHASES` is empty — the run ends. Report "all phases are done".
8. Show the plan: `FEATURE_DIR`, the phases with title and open task count,
   and the HIGH findings of analyze as warnings.
9. If `CONFIRM` is true — ask with AskUserQuestion:
   "Preparation is done. Start phase-runner for phases <PHASES>?"
   Options: "Start (Recommended)", "Stop here".
   If the user selects "Stop here" — go to Step 6.
10. Mark `prepare` as `completed`.
    Progress: `{PROGRESS_CMD} --status=in-progress --text='prepared · {PHASE_COUNT} phases · {TASK_COUNT} tasks · implement next'`.

### Step 5: Implement

1. Mark `implement` as `in_progress`.
2. Invoke the Skill tool: `skill: "workflow-kit:phase-runner"`,
   `args: "<PHASES separated by spaces> --tasks={FEATURE_DIR}/tasks.md --yes"`.
   With `--yes` phase-runner does not ask before each phase.
   Its stop points (INCOMPLETE task, failed CHECKS, REVIEW stop, merge conflict) still stop it.
3. Follow `phase-runner` until its final report. If it asks the user a question, ask it and wait.
4. After phase-runner, read `tasks.md` again. For each phase in `PHASES`, count the open tasks.
   An open task that phase-runner reported as `⊘ MANUAL` is not a failure.
   Any other open task means that the phase is not done.
5. Mark `implement` as `completed` only if every phase in `PHASES` is done.
6. Progress:
   - every phase in `PHASES` is done →
     `{PROGRESS_CMD} --status=in-review --attention --text='done · {n}/{n} phases · ready for review'`;
   - otherwise → `{PROGRESS_CMD} --attention --text='⛔ implement · {done}/{n} phases · {short reason}'`.

### Step 6: Summary

Show a short summary:

```markdown
## Feature flow: <feature name>

**Feature folder:** `{FEATURE_DIR}`
**Stages:** prepare ✅ · implement ✅   (⏭ skipped, ⛔ stopped)
**Analyze:** <C> critical · <H> high · <M> medium · <L> low

| Phase | Title | Result |
|-------|-------|--------|
| 3     | User Story 1 | ✅ merged |
| 4     | User Story 2 | ⛔ CHECKS failed |

**Manual tasks:** <list of ⊘ MANUAL tasks, or "none">
**Next step:** <one command: for example `/review --base=<branch>`, `/premerge`,
or the resume command `/feature-flow --from=implement --phases=<rest>`>
```

If this run is an Orca worker (the prompt has Task and Dispatch IDs), report
`worker_done` once at the end, with `--outcome succeeded` only if both stages passed.

## Rules

### Progress reports

`PROGRESS_CMD` shows the progress in the workspace tool, for example the Orca board.
Without a workspace tool the script does nothing. It always exits 0.
`phase-runner` sends its own progress (phase, tasks) between the calls of this skill.

- Run it with Bash, in the foreground, one call. Put each value in single quotes.
  In a value, replace each `'` with `'\''`.
- Never decide anything from its output or exit code. Never retry it. Never stop because of it.
- **On every STOP** of this skill, and before every question to the user, call:
  `{PROGRESS_CMD} --attention --text='⛔ {stage} · {short reason}'`.
- If `PROGRESS_CMD` is empty, skip all progress calls.

### General

- Run `spec-prepare` before `phase-runner`. Never run `phase-runner` when a prepare gate failed.
- Never edit `spec.md`, `plan.md` or `tasks.md` yourself. Only the stage skills write them.
- Never push, never open a PR or MR, and never merge into `main` or `development`.
  phase-runner merges phase branches into the feature branch. That is its normal work.
- Report the real result of each stage. Do not mark a stage `completed` if its gate failed.

## Done When

- [ ] `spec-prepare` ran, or the run started with `--from=implement`.
- [ ] The gate in Step 4 passed, or the run stopped with a clear reason.
- [ ] `phase-runner` ran for every phase in `PHASES`, or stopped with a clear reason.
- [ ] The summary shows each phase result and one next command.
