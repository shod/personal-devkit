# Changelog — workflow-kit

All notable changes to this plugin are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
this plugin adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.20.0]

### Added

- **Progress in the workspace tool (Orca).** New script `scripts/progress.sh`. `feature-flow`
  and `phase-runner` call it at key points: start, each task, each phase, each stop, the end.
  Inside an Orca workspace it sets the workspace comment (`Phase 3 (1/2) · 12/30 tasks · T021
  done`), the board status (`in-progress`, then `in-review`) and the unread dot on a stop or a
  question. Outside Orca, or without the `orca` CLI, it does nothing. It always exits 0 and
  never writes files, so a run without Orca works as before.
- Optional key `progress.backend` in `.claude-project.json`: `auto` (default), `orca`, `off`.
  The env variable `WORKFLOW_PROGRESS` sets the same value; `WORKFLOW_PROGRESS_DEBUG=1` prints
  the reason for each skip.

## [0.19.0]

### Added

- **`feature-flow` skill** — runs `spec-prepare`, then `phase-runner` for all open phases of
  the new `tasks.md`, in one command. Between the stages it checks the files itself:
  `spec.md`, `plan.md` and `tasks.md` exist, no `[NEEDS CLARIFICATION` markers, no CRITICAL
  analyze findings, `## Phase <N>` headings exist. It checks `.claude-project.json` before the
  preparation starts. Options: `--from=implement`, `--phases=<list>`, `--confirm`, `--clarify`.
  Useful as one prompt for an Orca worker.

## [0.18.1]

### Fixed

- **`premerge` finds the feature folder from the branch diff.** It looks at `specs/` files
  and `specs/tiny/<slug>/` folders in the diff first. `.specify/feature.json` is only a
  fallback, with a warning, because it can point to an old feature.
- **`premerge` counts open items of a tiny spec.** Open `- [ ]` items in a single
  `specs/tiny/<name>.md` file are warnings in the report.
- **`premerge` no longer says READY when no check ran.** If every project check was skipped
  (no matching changed files), the verdict is READY_WITH_ATTENTION.

## [0.18.0]

### Added

- **`premerge` skill** — one page verdict before a merge. It runs the project checks, the
  review and the attention report on the current branch, adds git facts (conflicts with base,
  unpushed commits, open tasks) and writes `premerge.md` with a fixed-rule verdict: READY,
  READY_WITH_ATTENTION or NOT_READY. It reports only and never commits or merges.
- **`phase-runner`: automatic fix of failed CHECKS** (Step 7.5 item 1.1 CHECKS FIX). On a
  failed phase CHECKS run, one Sonnet agent fixes the failures on the phase branch and commits
  `fix(phase-N): checks findings (round R)`. phase-runner then checks the commit, looks for
  ignore markers in it, and runs CHECKS again itself. The verdict comes only from the raw
  output of the new run. The agent must fix the cause: no weaker tests, no ignore comments or
  baseline entries, no casts or `@var` overrides only to silence an error, no wider types, no
  changes to the check configuration.
- **`.claude-project.json`: `checks_fix`** — a new top-level object next to `checks`:
  `{ "autofix": true|false, "max_fix_rounds": 2 }`. `autofix: true` starts CHECKS FIX without
  a question, also with `--auto`. `autofix: false` (default) asks: "Fix automatically" or
  "Stop — I fix it myself". `checks` stays a plain list, so old configs stay valid.

### Changed

- **`phase-runner` CHECKS failure flow.** Git or config errors, a missing command, an empty
  check list and baseline-red failures still STOP without a fix. Baseline-red failures never
  go to the fix agent. After `max_fix_rounds` rounds with red checks, the run STOPs. A phase
  with red checks never merges: CHECKS has no "merge anyway" choice.
- **`phase-runner` review fix.** A CHECKS failure after a review fix (item 1.6) follows the
  same CHECKS failure flow. All CHECKS runs of a phase share one fix-round counter.
- **`phase-runner` plan and final report** show the checks fix setting and a
  `Checks fixes: N round(s) → {first failure} → {result}` line.
- **`project-setup`** documents `checks_fix` in `references/schema.md` and offers it in the
  `checks` section (as a change with its own yes).

## [0.17.0]

### Changed

- **`review`: stricter CRITICAL.** Wrong behavior that a user reaches in normal use (lost
  input, a silent failure, a wrong time or amount, a stuck screen) is now CRITICAL, so
  `review.autofix` fixes it before the merge.
- **`review`: only the configured rules.** The review applies only the skills named in
  `review.rules`. It does not load a skill with a similar name, which can describe another
  project.
- **Review checklist.** Test quality: each new test must go red when the code it guards is
  broken. Correctness: async methods with two possible callers are single-flight.
- **`phase-runner` final report** shows `⚠ Rules not loaded` when a review ran without its
  stack rules.
- **`project-setup`** counts a project-scope plugin install only for its own `projectPath`,
  checks that the skill of each `review.rules` entry exists, and gives the install command.

## [0.16.2]

### Changed

- **`tiny-fix` triggers on findings fixes.** The description now covers fixes of the findings
  of a manual test, a quickstart run or a code review ("fix the findings", "fix F-1 and F-3",
  "исправь найденное"). It also triggers when the `guard-direct-code-edit` hook denies a direct
  code edit, so the agent does not edit code directly on the feature branch.

## [0.16.1]

### Added

- **`.claude-project.json` schema: `review.attention`** — stack hints for the shod-speckit
  attention report: `rules` (hint skills such as `laravel-kit:laravel-attention`,
  `flutter-kit:flutter-attention`), `layers` (project globs per generic layer), `risk_paths`
  (category → globs), `base` (default diff base). The Laravel, Flutter and monorepo examples
  list the hint skills.

## [0.16.0]

### Changed

- **`project-setup` is a wizard by sections.** It runs `paths` → `commands` → `checks` →
  `review` → `commit`, one summary and one question per section. `--section=<name>[,<name>]`
  runs only some sections; `--check` works with it. `--review-only` stays as an alias of
  `--section=review`.
- **`project-setup` finds problems in existing keys**, not only missing keys. A change of an
  existing key shows `before → after` with a reason and needs its own yes. It finds:
  - a check-only formatter in `checks`, also inside an aggregate task such as
    `mise run check`; it derives the fixer (`pint --test` → `pint`) and puts it first;
  - a `checks` key that is not in `commands`;
  - an empty `review.rules` or a missing rule of a detected stack;
  - a review plugin that is installed but not enabled for the project; it proposes the
    `enabledPlugins` entry in `.claude/settings.json`;
  - a plugin marketplace that is missing from `extraKnownMarketplaces` in
    `.claude/settings.json`; it copies the source from `known_marketplaces.json`, so other
    machines and CI find the plugin;
  - a plugin that `.claude/settings.local.json` disables; it reports this and never writes the
    personal settings files;
  - a path in `paths` that does not exist, a command that uses a missing file or service.
- **`project-setup` reads task runners** as command sources: `mise.toml` `[tasks]`,
  `Makefile`, `composer.json` and `package.json` scripts. It finds where each app runs its
  tools (host through mise, Docker, Sail) instead of assuming Sail.
- **phase-runner hints** point to `/project-setup --section=review`; an empty `review.rules`
  also gets the hint.

### Added

- **`project-setup` section `paths`.** Proposes `phase_branch_prefix`, `task_branch_prefix`,
  `tasks_md` (from `.specify/` or the found `tasks.md` files) and one key per detected app
  (`backend`, `mobile`, `frontend`, or the folder name).
- **`project-setup` info for Compose project names.** A compose file without `name:` in a
  folder with a common name (`api`, `backend`) gets a note: projects share containers and volumes.
- **Example `monorepo-mise.json`.** Laravel + Flutter with tools on the host through mise,
  derived fixers in `checks`, and `migrate` in Docker.

## [0.15.0]

### Added

- **`scripts/task-commit.sh`.** A deterministic commit of one task: it checks the phase branch,
  stages all changes, commits (optional `--wrapper`, `--trailer`), retries once on a matching
  hook error (`--retry-on`, `--retry-env`), and prints `COMMIT <sha> <subject>` and
  `TIME <start> → <end> (<duration>) files=N +ins -del`. Exit `0` ok, `1` the task did not
  land, `2` bad call or wrong branch. The subject must carry `(<TASK_ID>)`; the script cuts it
  to 72 characters.
- **`.claude-project.json` keys:** `commit.wrapper`, `commit.retry` (`on`, `env`),
  `commit.trailer`, and `commands.task_commit` (a project command with the same contract).
  `project-setup` proposes `wrapper` for `mise.toml` and `retry` for `hk.pkl`.

### Changed

- **`phase-runner` commits without an agent.** After `task-coder`, phase-runner runs the commit
  script with one Bash call instead of the `task-finisher` agent (about 70–85k tokens per task
  before). The subject comes from the new `commit_subject:` line of the coder report, or from
  the task text. Exit `1` or `2` → STOP.
- **`phase-runner` fix round checks open tasks.** For each new invariant that a review fix adds, the fix agent checks the open tasks in `tasks.md` (outside the current phase) that touch the same code and reports conflicts. phase-runner prints them and lists them in the phase report, so a conflict shows at fix time, not phases later.

### Deprecated

- **`task-finisher` agent.** phase-runner does not start it. A later version removes it.

## [0.14.0]

### Changed

- **`git-cleanup` deletes without a question by default.** It shows the plan and then deletes the
  merged branches. The new `ask` argument brings back the Step 4 question. `yes` is an old alias
  and is ignored.
- **`git-cleanup` auto-safe backup branches.** A `backup/phase-<N>-<feature>` branch is deleted with
  `git branch -D` when its phase branch is merged and the code is the same (`git diff --quiet`,
  without the review report and `tasks.md`). Other backup branches still need `--backups=<feature>`
  and a separate confirmation.

### Added

- **`phase-runner` Step 9: auto-cleanup.** After the last phase of a feature, when the feature branch
  is merged into the default branch, it runs `git-cleanup` with no question and adds the report.

## [0.13.0]

### Added

- **`tiny-fix` skill.** A light Spec Kit flow for small changes and bug fixes (1–5 files,
  up to 8 tasks). It checks the scope (large work → `/spec-prepare`), finds the files and the
  root cause of a bug, and writes `specs/tiny/{YYMMDD}-{slug}/spec.md`, a short `plan.md` and
  a one-phase `tasks.md`. The folder has the files that the Spec Kit scripts need, but it does
  not become the active feature (`.specify/feature.json` does not change). A bug fix starts with a regression test task. After a gate and a confirmation it
  commits the plan (`docs(tiny): plan {slug}`) and runs `phase-runner 1 --tasks=…`.
  Flags: `--plan-only`, `--yes`, `--run=<folder>` (run or resume an existing plan).

### Changed

- **`phase-runner --tasks=<path>`.** Uses this `tasks.md` and does not search
  `specs/*/tasks.md`. It skips the `feature.json` warning. The path goes to `task-coder`,
  `task-finisher` and the `workflow-kit:review` provider (`--feature-dir`).
- **`phase-runner --squash-message="<msg>"`.** Sets the subject of the phase commit.
- **`task-work --tasks=<path>`**, **`task-git --tasks=<path>`**, **`review --feature-dir=<path>`.**
  They use the given folder instead of `.specify/feature.json` or a `specs/*` search.
  `task-work` runs the Spec Kit prerequisite script with `SPECIFY_FEATURE_DIRECTORY`,
  `SPECIFY_FEATURE` (passes the bash branch-name check on `phase/1-…`) and
  `SPECIFY_FEATURE_NO_PERSIST=1` (no write to `feature.json`).

## [0.12.1]

### Changed

- **`git-cleanup` small-plan fast path.** If the approved plan has 5 or fewer branches and 0 worktrees, the main session runs the `git branch -d` commands directly instead of starting `chore-runner` for Step 5.

## [0.12.0]

### Added

- **`chore-runner` agent (Haiku).** Runs routine commands with no design decisions: git
  housekeeping, quality checks, `graphify update .`, status and time logs. It runs only the
  commands that the prompt names and reports `[<exit code>] <command>` with the raw output
  lines, then `CHORE_RESULT: ok` or `CHORE_RESULT: failed <command>`.
  - Never edits source code, never asks the user, never decides on approval.
  - `git branch -D`, `git reset --hard`, `git push`, `git clean -f`,
    `git worktree remove --force` and `--no-verify` run only when the prompt names the exact
    command and target.
- **`git-cleanup` argument `yes`.** Pre-approval of merged deletions: the plan is shown, the
  question is skipped. It never covers unmerged branches, dirty worktrees or backup branches.
- **`git-cleanup` argument `--backups=<feature>`.** Also offers the
  `backup/<feature>*-pre-squash*` branches from `squash-commits`. They need `git branch -D`,
  so each one needs a separate, explicit confirmation.

### Changed

- **`git-cleanup` runs its git commands in `chore-runner`.** Steps 1–3 (resolve, list,
  classify with `git merge-base --is-ancestor`) and Step 5 (remove worktrees, `git branch -d`)
  run in the agent. The plan and the approval stay in the main session. Step 5 gets the exact
  approved names, one command per item, never a pattern.

### Next

Candidates for `chore-runner` in later releases (not implemented):

- `phase-runner` / `task-git` CHECKS — run the `checks` commands; the verdict stays in the
  main session, based on the raw lines.
- `phase-runner` Step 8 — `graphify update .`, only when `graphify-out/` exists.
- `time-log` — the whole skill; candidate for whole-skill delegation (`context: fork`).
  Verify the frontmatter field names in the current Claude Code docs first.
- `project-status` — `mise run status` (user-level skill, not in the plugin).

## [0.11.0]

Fixes from the shod-brain phase runs (see `docs/workflow-kit-fixes-from-shod-brain.md`).

### Added

- **`commit.scope_case` in `.claude-project.json`** (`"upper"` default, `"lower"`).
  `task-git` writes the task ID in the commit scope in this case: `feat(t001): ...`.
  It fixes commits that commitlint `scope-case: lower-case` rejected.
  `project-setup` finds this commitlint rule and proposes `"scope_case": "lower"`.
- **`time-log` END `--checks="<text>"`.** The `Checks:` line shows only real results.

### Changed

- **`verify-task.{sh,ps1}` find task commits in any case.** `feat(t001)` matches `T001`.
- **`time-log` does not need `php`.** It uses `date` (Git Bash, Linux, macOS) or PowerShell,
  always in local time. `allowed-tools`: `Bash(php *)` → `Bash(date *)` and `PowerShell`.
- **`time-log` END has no fixed `Checks: Pint ✓ | PHPStan ✓ | Tests ✓` line.** Without
  `--checks` there is no `Checks:` line. `task-finisher` and phase-mode `task-runner` do not
  pass it. Task-scope `task-runner` passes the real results.
- **Short commit messages in `task-git`.** The subject is 72 characters or less in all modes.
  There is no body by default. A body line is 100 characters or less.
- **`task-coder` does not leave background shells.** It runs tests and builds in the
  foreground. phase-runner stops a left shell with `TaskStop` before it checks the tree.
- **phase-runner pre-flight (Step 5.5).** It stops before any branch when tracked files are
  dirty. It warns when `.specify/feature.json` names another feature than `$TASKS_PATH`.

## [0.10.0]

### Changed

- **`phase-runner` 2.0: separate agents for code and for helper work.**
  - New agent `task-coder` (Sonnet) implements one task with `task-work` and does not commit.
  - New agent `task-finisher` (Haiku) commits the task with `task-git` and writes the time log.
  - phase-runner (Opus) starts both agents itself, so no agent starts another agent.
  - phase-runner runs the guard on the uncommitted changes before the commit. Files outside
    SCOPE are reported, not restored.
  - `task-git` and `squash-commits` run on Haiku.
  - CHECKS, REVIEW, review fix rounds and resume work as before.
- `task-runner` is no longer used by phase-runner. It stays for single-task use.

### Removed

- **Parallel mode in `phase-runner`.** `--parallel` is ignored with a notice. All tasks run
  sequentially. `task-runner-parallel` stays in the plugin, but phase-runner does not call it.

## [0.9.1]

### Changed

- **`spec-prepare` shows the phases of the feature.** After the tasks stage it counts the
  `## Phase <N>` headings in `tasks.md`. The summary shows the number of phases, a table
  (phase, title, number of tasks) and the command for all phases: `/phase-runner 1-<N>`.

## [0.9.0]

### Added

- **`project-setup` skill.** Creates or updates `.claude-project.json`. Detects the stack
  (Laravel, Flutter, Python, Node, monorepo), proposes a config from `examples/`, and writes
  it only after a yes. In an existing config it adds only missing keys. `--check` reports
  only; `--review-only` adds only the `review` section. `references/schema.md` documents
  every key.
- **`checks` in `.claude-project.json`: framework-agnostic phase CHECKS.** A list of
  `commands` keys that phase CHECKS runs in order, for example
  `["format", "lint", "typecheck", "test"]` or `["flutter:format", "flutter:analyze", "test"]`.
  Any key with a `{key}:bg` + `{key}:bg:wait` pair runs detached in the container (before:
  only `test`). A check that changes files gets a `style(phase-N): {key}` commit.
  New placeholders `{FILES}`, `{FILES:<glob>}` and `{BASE}`. Without `checks`, the old list
  `pint` → `phpstan` (changed PHP files) → `test` is used, so existing Laravel projects work
  as before. An empty check list now STOPs and asks, instead of passing in silence
  (Flutter and Python projects had no real CHECKS before).
- **phase-runner: resume** (Step 5.57). When the phase branch already exists (a run stopped
  on CHECKS, REVIEW or an error), every unmarked task is checked with `verify-task`. Tasks that
  are already on the phase branch are skipped and marked `[x]` with the others. Before, a
  re-run executed all tasks of the phase again. A run that starts on a phase branch now STOPs
  with instructions.
- **phase-runner: review fix loop** (Step 7.5, item 1.6). In `block` mode, CRITICAL findings can
  be fixed by an agent (`fix(phase-N): review findings (round R)`), then CHECKS and REVIEW run
  again. `review.autofix` skips the question; `review.max_fix_rounds` (default 2) limits the loop.
- **phase-runner: config check at start** (Step 1.2). Missing file → offers `project-setup`.
  Missing `paths.phase_branch_prefix` → STOP. Missing `review` or `commands.test` → a
  one-line notice, the run continues.

- **phase-runner: phase REVIEW step** (Step 7.5, item 1.5). After CHECKS pass, phase-runner
  runs the review providers from `.claude-project.json` → `review.providers`, each in its own
  subagent, for `git diff {feature branch}...{phase branch}`. Reports go to
  `specs/<feature>/reviews/phase-<N>-<skill>.md` and into the phase commit.
  `review.mode`: `off`, `report` (default, never stops) or `block` (STOP on CRITICAL findings
  from providers with `can_block: true`). External review skills (for example
  `mattpocock-skills:code-review`) can be added as providers.

### Changed

- **`review` skill is now framework-agnostic** (version 3.0). It checks spec compliance,
  correctness, security, performance, test quality and maintainability. Stack rules come
  from the skills in `review.rules` (for example `laravel-kit:laravel-review`). New arguments:
  `--base`, `--phase`, `--out`, `--auto`. The report ends with a machine-readable
  `REVIEW_RESULT:` line. Removed `disable-model-invocation`, so agents can call it.
  The Laravel checklist moved to `laravel-kit:laravel-review`.

- **Explicit `model` for every skill.** Each `SKILL.md` now sets `model` in its frontmatter:
  - `opus`: `phase-runner` (was `sonnet`), `review`, `skill-generator`.
  - `sonnet`: `task-git`, `squash-commits`, `git-cleanup`, `graphify`, `graphify-spec-context`,
    `hand-off` (plus `task-work` and `task-runner-parallel`, unchanged).
  - `haiku`: `sh-speckit-archive`, `sdd-archive`, `todo-plans` (plus `time-log`, unchanged).
  - `inherit`: `analytic-bft` (uses the model of the current session).
- **`task-runner` agent: corrected the `review` step.** With `AUTO_MODE=false` the agent
  offers `review {TASK_ID}` and calls it on yes. With `AUTO_MODE=true` it skips review,
  because phase-runner reviews the whole phase.

## [0.8.1]

### Changed

- **`task-runner-parallel` agent** now runs on `model: sonnet` instead of `model: inherit`,
  the same as the `task-runner` agent.

## [0.8.0]

### Added

- **`git-cleanup` skill** (moved from user-level skills into the plugin). Removes merged
  `task/*`, `phase/*`, `worktree-*` branches and `.claude/worktrees/` directories. Shows a
  plan first, deletes only branches already merged into the feature branch, never uses `-D`
  without a separate explicit yes.
- **`squash-commits --scope=phase`**: non-interactive mode for `phase-runner`. Squashes all
  commits of the phase branch into one commit against the feature branch. `--base` and
  `--message` are required; no questions, no backup branch, never pushes.

### Changed

- **`phase-runner`: one commit per phase on the feature branch.** Step 7.5 now runs:
  CHECKS → mark tasks `[x]` and commit on the phase branch → (`--parallel` only) remove the
  phase's task branches and worktrees → `squash-commits --scope=phase` with the message
  `feat(phase-{N}): {phase title}` (subject only, no task list) → `task-git` MERGE.
- **`task-git` phase-scope MERGE uses `git merge --ff-only`** instead of `--no-ff`. It stops
  if the phase branch is not squashed to one commit or a fast-forward is not possible.
  Task-scope merges still use `--no-ff`.
- **`task-runner` agent runs on `model: sonnet`** instead of `inherit`.

## [0.7.0]

### Added

- **`hand-off` skill: save a session snapshot into the feature folder.** Writes a
  self-contained Markdown file to `specs/<feature>/handoffs/YYYY-MM-DD-HHMM-<slug>.md`
  (goal, state, decisions with reasons, problems, open questions, next steps, git state,
  tasks.md progress), so the work can continue in a new chat.
  - Feature: argument (`/hand-off 007` — exact name or prefix) → `.specify/feature.json`
    → current git branch → ask. Never creates a new feature folder.
  - A new file every time; spec.md / plan.md / tasks.md are never touched.
  - No secrets in the snapshot. No commit unless `--commit` (never on the base branch, never pushes).

## [0.6.0]

### Added

- **Per-task guard: fast constitution/architecture tests run before every task commit, even
  with `--defer-checks`.** Root cause: in a multi-phase `phase-runner` run a task added
  `Request::create(...)` to an admin adapter; the project's fast scan test
  (`FilamentWritesThroughDomainTest`) would have flagged it in seconds, but with checks
  deferred it surfaced only in the full suite at phase CHECKS, costing an extra fix-and-rerun
  of the whole suite.
  - New optional project command **`commands.test:guard`** in `.claude-project.json`: the
    project's own short list of fast tests (seconds). The plugin never names test classes —
    each project decides what belongs in its guard. Not defined → nothing changes.
  - `task-work`: under `DEFER_CHECKS=true` Pint / PHPStan / the suite are still skipped, but
    `commands.test:guard` runs after implementing and before the commit. Red → fix inside the
    task scope and re-run; never weaken a guard test; still red → STOP without committing.
    The summary gets a **Guard** line with the raw `Tests:` summary.
  - `task-runner` agent: must not commit while the guard is red; pastes the raw guard line.
  - `phase-runner` (1.5 → 1.6): the task prompt includes the GUARD rule; after each sequential
    task the orchestrator re-runs `commands.test:guard` itself (step 7.4.c2) and STOPs on red —
    the agent's pasted line is not evidence. With `--parallel`, the guard runs once more on
    `PHASE_BRANCH` after the batch's merge-back, because merged changes can combine into a
    violation no single worker saw.
  - Example (Laravel Sail) — keep only fast scan tests; slow `arch()` dependency checks stay in
    the full suite:
    ```json
    "test:guard": "docker compose -f \"./docker-compose.yml\" exec -u sail laravel.test php artisan test --compact --colors=never tests/Arch/FilamentWritesThroughDomainTest.php tests/Arch/NoDirectStatusWritesTest.php tests/Arch/NoCyrillicLiteralsTest.php 2>&1"
    ```

## [0.5.0]

### Changed

- **Full test suite runs detached inside the container when the project supports it.**
  Root cause: during a multi-phase `phase-runner` run the full suite was started as a
  host-side `docker compose exec ... php artisan test` and the host client was killed
  "because the system is running low on memory" — the output was lost and the PHP process
  kept running orphaned in the container. A detached run writing a plain-text log finished
  reliably on every following phase.
  - `task-git` (1.3 → 1.4): phase-scope **CHECKS** now uses `commands.test:bg` (start the
    suite with `exec -d`, log ends with `EXIT=<code>`) + `commands.test:bg:wait`
    (`run_in_background: true`) when both are defined, and falls back to `commands.test`
    otherwise — existing `.claude-project.json` files keep working. A missing `Tests:` line
    counts as a failure. Documents how to stop an orphaned run: `ps` + `kill <PID>`, never
    `pkill -f` with a pattern that also matches its own `sh -c` command line.
  - `phase-runner` (1.4 → 1.5): Step 7.5 describes the new test command selection and forbids
    re-running the full suite in the foreground from the host when `commands.test:bg` exists.
  - `task-runner` agent: tests run through `commands.test:filter` / `commands.test:bg` instead
    of a hard-coded `php artisan test --compact`.
  - Example `.claude-project.json` commands (Laravel Sail):
    ```json
    "test:bg":      "docker compose -f \"./docker-compose.yml\" exec -d -u sail laravel.test sh -c 'rm -f storage/logs/test-run.log; php artisan test --compact --colors=never > storage/logs/test-run.log 2>&1; echo EXIT=$? >> storage/logs/test-run.log'",
    "test:bg:wait": "until grep -q '^EXIT=' storage/logs/test-run.log 2>/dev/null; do sleep 15; done; grep -E 'Tests:|Duration|FAILED|EXIT=' storage/logs/test-run.log"
    ```

### Fixed

- **`task-git` could not run its own quality gates under a strict permission mode.** Its
  `allowed-tools` was `Bash(git *)`, but the phase-scope **CHECKS** action runs the
  project-defined `commands.pint` / `commands.phpstan` / `commands.test` (e.g.
  `docker compose ... exec ...`, `bash bin/phpstan-changed.sh`), which that pattern does not
  cover. It only worked in auto mode. `allowed-tools` is now `Bash PowerShell Read Grep Glob
  AskUserQuestion`: the commands come from each project's `.claude-project.json`, so no fixed
  prefix list can cover them, and PowerShell is needed on Windows. The "No code modification"
  rules of the skill are unchanged.

- **Hardened `phase-runner` / `task-git` against false-positive test status from agent
  prose.** Root-caused by a production incident: a `task-runner` agent whose task was "run
  tests and verify no regressions" reported a task-notification summary of "completed
  successfully" while its own result body embedded raw test output showing real failures
  (`5 failed, 1206 passed`). The orchestrator initially trusted the prose and reported the
  phase green; a real product bug (a service silently failing to persist a row) shipped
  uncaught until an unrelated later re-read of the raw output caught the mismatch.
  - `phase-runner` (1.3 → 1.4): new Rules subsection **"Never trust agent prose for
    pass/fail"** — the pass/fail verdict for any test/lint/build/CHECKS step must come from
    directly parsing raw command output, never from a subagent's prose ("passed",
    "completed successfully", etc.), whether that prose is the task-notification
    `<summary>` line or inside the result body. Added explicit "read the full result body,
    not just the summary line" call-outs at Step 6 (parallel batch) and Step 7 (sequential
    tasks). A mismatch between an agent's prose and its own embedded raw output is now
    treated as a signal to re-verify neighboring tasks that agent touched, not just the one
    contradiction.
  - `task-git` (1.2 → 1.3): phase-scope **CHECKS** action now states explicitly that Pint /
    PHPStan / Tests verdicts must be read from each command's raw captured stdout/stderr
    (failure markers, "N failed" summary lines, non-zero exit codes) — not inferred from
    "the command didn't crash" or paraphrased — since CHECKS is the one place in the chain
    where the gate is authoritative.

## [0.4.0]

### Changed

- **Phase branches are now named `{phase_branch_prefix}{N}-{feature-slug}`** (e.g.
  `phase/3-007-bookings-export-fields`) instead of the flat `{phase_branch_prefix}{N}`
  (`phase/3`). The slug is the basename of the spec directory holding the `tasks.md` being
  run (`$TASKS_PATH`), normalized for a git ref. Because the name now carries the feature, a
  phase branch from a *different* spec can no longer collide with the current run — which was
  the whole reason the 0.3.0 stale-branch guard existed.
  - `phase-runner` (1.2 → 1.3): Step 5.5 derives `FEATURE_SLUG` from `$TASKS_PATH` and builds
    `PHASE_BRANCH`; Step 5.55 shrinks from "detect and rename a foreign `phase/N`" to
    "an existing `PHASE_BRANCH` is *ours* — reuse it (merging the feature branch in if it is
    behind)", plus a non-destructive note when a legacy flat `phase/N` still exists.
  - `task-git` (1.1 → 1.2): new **`--phase-branch=<name>`** flag — `phase-runner` resolves the
    name once and passes it to every phase-scope call (CREATE / COMMIT / CHECKS / MERGE), which
    use it verbatim. Without the flag the skill derives the same `{N}-{slug}` name from the spec
    dir; the bare legacy form is never produced. Phase-scope CREATE still STOPs on a
    pre-existing branch, but now reports it as this feature's interrupted run.
  - `task-runner` / `task-runner-parallel`: `PHASE_BRANCH` from the prompt context must be used
    verbatim, never rebuilt from the phase number; the COMMIT call passes `--phase-branch=`.

  **Migration:** branches created under the old scheme are left alone (never renamed, never
  deleted). A phase interrupted mid-run under the old naming will not be picked up by the new
  name — merge or finish it manually, or re-run the phase on the new branch.

## [0.3.0]

### Fixed

- **`phase-runner` (1.1 → 1.2): data loss — the skill wiped its own tasks.md completion
  marks.** Step 7.5 rewrote `- [ ] {TASK_ID}` → `- [x] {TASK_ID}` after the phase merge but
  never committed `tasks.md`, so the marks stayed in the working tree. The skill's own
  out-of-scope cleanup (Step 6.1, Step 7.4d, Rules → "Verifying task completion") restores
  every tracked file outside the *current task's* scope — and `tasks.md` is never in any
  task's scope — so the next phase's `git checkout HEAD -- specs/*/tasks.md` reverted them.

  *Observed in production:* Phase 1 marked T001–T004 `[x]` uncommitted; Phase 2's cleanup
  reverted `tasks.md`; T001–T004 silently went back to `[ ]` while Phase 2's own (committed)
  marks survived — Phase 1 looked unrun.

  Three changes: marking now ends with an explicit
  `git commit -m "chore(phase-{N}): mark … complete"` on the feature branch; all three
  restore sites exclude `$TASKS_PATH` (`specs/*/tasks.md`) alongside `.claude/worktrees/`
  and `.claude/agent-memory/`, and **flag** a dirty `tasks.md` (agent scope violation, or a
  prior phase's uncommitted marks) instead of discarding it; the final report gains a
  `tasks.md marks:` row showing the commit sha or `✗ NOT COMMITTED`.

  No other skill was affected — the restore-without-exclusion pattern exists only in
  `phase-runner`.

### Added

- **`phase-runner`: multiple phases in one invocation.** `$ARGUMENTS` now accepts a list
  (`/phase-runner 4 5 6`, `Phase 4, Phase 5`) and inclusive ranges (`3-5`). Phases run in
  order, each fully completing (CHECKS → merge → marks) before the next starts, each on its
  own phase branch, with `$TASKS_PATH` resolved once. The run stops before the remaining
  phases on an INCOMPLETE task, a CHECKS failure or a merge conflict, and reports which
  phases completed and which were not attempted.
- **`phase-runner`: `--auto` / `--yes` / `-y` / `--no-confirm`** to skip the start-of-phase
  confirmation. Passing more than one phase implies it — asking per phase defeats the point
  of queueing them. Auto-confirm suppresses **only** that prompt: STOP points (errors,
  INCOMPLETE tasks, failed CHECKS, merge conflicts, ambiguous spec) still halt and ask.

## [0.2.0]

### Changed

- **`phase-runner` (1.0 → 1.1): parallel execution is now OPT-IN.** By default every
  pending task of a phase — including `[P]`-marked ones — runs **sequentially** on the
  phase branch via `task-runner`: no worktrees, no task branches, no merge-back. The old
  behaviour is available behind the explicit **`--parallel`** flag
  (`/phase-runner 4 --parallel`). A `[P]` marker in tasks.md is now advisory metadata
  ("no ordering dependency"), not a trigger.

  *Why:* in real monorepo runs, worktree parallelism produced a durable class of failures
  — merge-back races, false "success" on empty or wrong commits, and shared-file conflicts
  surfacing only at merge — for very little wall-time gain (small tasks; worktree setup on
  Windows and `RefreshDatabase` test runs dominate). The value of `phase-runner` is the
  batching (one branch, one CHECKS run, one merge), which is orthogonal to parallelism.

- **Task-completion verification hardened.** A task now counts as done only when the
  `feat({TASK_ID})` commit is present on the phase branch **AND** its diff versus the
  feature branch is non-empty **AND** at least one changed file falls inside the task's
  declared SCOPE. An empty commit, or one touching only out-of-scope files, is
  `✗ INCOMPLETE` and stops the run. Applies to both sequential and parallel tasks.

- **`task-runner-parallel` (agent + skill 1.0 → 1.1)** documented as opt-in, now calls the
  helper scripts for merge-back and verification, and its Phase 2 file-conflict check no
  longer skips silently when a task's SCOPE cannot be extracted — it warns that a parallel
  conflict is not guaranteed to be excluded and requires explicit confirmation.

- **`task-git` (1.0 → 1.1)** — contract unchanged (`--scope=phase`,
  `--phase-action=CREATE|CHECKS|MERGE`). Phase-scope CREATE now stops on a pre-existing
  phase branch instead of failing opaquely, and MERGE reports new migrations in its output.

### Added

- **`scripts/verify-task.{sh,ps1}`** — `{FEATURE_BRANCH} {PHASE_BRANCH} {TASK_ID}
  [SCOPE_GLOB…]`; exit 0 when the commit exists, the diff is non-empty and it touches the
  scope; exit 1 on verification failure; exit 2 on usage/repo errors. Read-only and
  idempotent.
- **`scripts/merge-back.{sh,ps1}`** — `{PHASE_BRANCH} {BRANCH} {TASK_ID}`; checkout +
  `git merge --no-ff`, refuses `development`/`master`/`main`, aborts on conflict and lists
  the conflicting files (exit 1) so the phase branch is never left mid-merge; re-runs are
  no-ops.

  Both ship in bash and PowerShell (the primary environment is Windows/PowerShell, and the
  Bash tool is also used). `phase-runner` and `task-runner-parallel` now call them and read
  the **exit code** rather than interpreting git state in prose; a manual fallback is
  documented for when the scripts cannot run.

- **Stale phase-branch guard** (`phase-runner` Step 5.55) — `{phase_branch_prefix}{N}` is a
  flat, reusable name, so a `phase/4` left over from an earlier feature is common. It is now
  detected (via merge-base distance and whether its log references this spec's task IDs) and
  renamed to `…-stale` before the new phase branch is created, so commits never land on an
  obsolete base. The old branch is renamed, never deleted.

- **Post-merge migration step** (`phase-runner` Step 7.5.3) — when a phase adds
  `database/migrations/*.php`, the dev database is migrated via `commands.migrate` with an
  explicit warning to the user. Phase tests run on `RefreshDatabase`, which migrates only a
  throwaway schema and leaves the dev database behind.

### Unchanged (invariants)

Branch-per-phase is intact: ONE phase branch per phase, CHECKS run once, exactly ONE
`--no-ff` merge into the feature branch, `--squash` prohibited, and tasks marked `[x]` only
after that merge succeeds.

## [0.1.2] and earlier

Not tracked in this file; see git history.
