# `.claude-project.json` schema

The file is in the repository root. workflow-kit skills read it.
Keys that start with `_comment` are notes for people and agents. Skills ignore them.

Branch names always come from git (`git branch --show-current`), not from this file.
An old `feature_branch` key is ignored.

## Top level

| Key | Type | Required | Meaning |
|---|---|---|---|
| `project` | string | no | Project name. Used only in reports. |
| `docker` | object | no | Notes about Docker: `compose_file`, `service`, `exec`. Skills do not run these; they run `commands.*`. |
| `paths` | object | **yes** for phase-runner | Folders and branch prefixes. |
| `commands` | object | **yes** for phase-runner | Shell commands that agents run. Agents never write Docker or test commands by hand. |
| `checks` | string[] | recommended | The `commands` keys that phase CHECKS runs, in order. |
| `checks_fix` | object | no | What phase-runner does when CHECKS fail: fix automatically or ask. |
| `review` | object | no | Phase review settings. |
| `commit` | object | no | Commit settings for `task-git` and the task commit script (`scripts/task-commit.sh`). |

## `paths`

| Key | Example | Used by |
|---|---|---|
| `phase_branch_prefix` | `"phase/"` | phase-runner: branch `phase/{N}-{feature}` |
| `task_branch_prefix` | `"task/"` | phase-runner `--parallel`, task-git |
| `tasks_md` | `"specs/*/tasks.md"` | phase-runner, task-work |
| `backend`, `mobile`, `frontend`, … | `"./apps/api"` | Notes for agents in a monorepo |

## `commands`

Placeholders: `{FILTER}`, `{BASE}`, `{PATH}`, `{NAME}`, `{ARGS}`. The skill replaces them before it runs the command.
End commands with `2>&1`, so the output includes errors.

| Key | Used by | Meaning |
|---|---|---|
| `test` | task-work, phase CHECKS (legacy) | Full test suite. |
| `test:filter` | task-work | Tests that match `{FILTER}`. |
| `test:guard` | every task before commit | Fast tests that must stay green (architecture rules). A few seconds. |
| `{K}:bg` | phase CHECKS | Runs check `K` in the background inside the container. Writes a log that ends with `EXIT=<code>`. |
| `{K}:bg:wait` | phase CHECKS | Waits for the `{K}:bg` log and prints the result. Needs `{K}:bg`. |
| `pint` | phase CHECKS (legacy) | Formatter (Laravel). |
| `phpstan` | phase CHECKS (legacy), task-work | Static analysis (PHP). |
| `migrate` | phase-runner after merge | Migrates the dev database. |
| `task_commit` | phase-runner, every task | Optional. Replaces `scripts/task-commit.sh` with a project command. See "Task commit contract" below. |
| any other key | agents | Project commands: `make:*`, `up`, `down`, `flutter:*`, … |

## `checks`

A list of `commands` keys. phase-runner runs them once per phase, in this order, before the review and the merge.

```json
"checks": ["format", "lint", "typecheck", "test"]
```

Rules for each key `K`:
- A non-zero exit code, or a failure marker in the output (`N failed`, `N errors`), stops the phase.
- If the check changes files (a formatter), phase-runner commits them as `style(phase-N): K`. This is not a failure.
- If `commands.K:bg` and `commands.K:bg:wait` exist, the check runs in the background (for a long test suite in Docker).
- `{FILES}` in the command → the files changed in the phase. `{FILES:*.php}` → only the changed
  files that match the glob. `{BASE}` → the feature branch.
  Use them to analyse only changed files (for example PHPStan with legacy errors).
  If the file list is empty, the check is skipped.
  ⚠ The paths start at the repo root. If the tool runs in another folder (a monorepo app
  in Docker), the paths do not match. Use a project script that takes `{BASE}` instead.

| Value | Meaning |
|---|---|
| key absent | Legacy list: `pint`, `phpstan` (changed PHP files only), `test` — only the keys that exist in `commands`. |
| `[]` | No checks. |
| list | Run exactly these keys. |

Put fast checks first (formatter, linter), the test suite last.

Note: a formatter in `checks` must **fix** files, not only check them
(`dart format lib test`, `ruff format .`, `pint`), so its changes get committed.
A check-only formatter (`ruff format --check`) fails the phase on any difference.

## `checks_fix`

What phase-runner does when a CHECKS run fails. The object is separate from `checks`, so
`checks` stays a plain list and old configs stay valid.

| Key | Type | Default | Meaning |
|---|---|---|---|
| `autofix` | bool | `false` | `true`: on failed checks, an agent fixes them without a question, then CHECKS run again. `false`: phase-runner asks first: fix automatically, or stop and fix by hand. |
| `max_fix_rounds` | int | `2` | The maximum number of checks fix rounds per phase. After that, phase-runner STOPs. |

```json
"checks": ["pint", "phpstan:changed", "test"],
"checks_fix": { "autofix": true, "max_fix_rounds": 2 }
```

### What happens when CHECKS fail

| Failure | Result |
|---|---|
| A git or config error, a missing command | STOP. No question, no fix. |
| Only baseline-red failures (already red on the feature branch) | STOP. No question, no fix. phase-runner reports them as pre-existing. |
| A failure from the phase code, `autofix: true` | An agent fixes it, up to `max_fix_rounds`. Then CHECKS run again. |
| A failure from the phase code, `autofix: false` | Choice: fix automatically (up to `max_fix_rounds`), or stop and fix by hand. |
| Still red after `max_fix_rounds` | STOP. Fix by hand. |

A phase with red checks never merges. There is no "merge anyway" choice for CHECKS.

The fix agent must fix the cause. It must not weaken or skip tests, add ignore comments or
baseline entries, add casts or `@var` overrides only to silence an error, widen types, or
change the check configuration. phase-runner checks the fix commit for ignore markers. The
verdict always comes from a new CHECKS run, never from the agent's report.

After "stop and fix by hand": commit the fix on the phase branch, check out the feature branch,
and run `/phase-runner N` again. The run finds the phase branch and runs CHECKS again.

## `commit`

| Key | Type | Default | Meaning |
|---|---|---|---|
| `scope_case` | `"upper"` \| `"lower"` | `"upper"` | The case of the task ID in the commit scope. `upper`: `feat(T001): ...`. `lower`: `feat(t001): ...`. |
| `wrapper` | string | none | A prefix for `git commit`, so that the git hooks find the project tools. Example: `"mise exec --"`. |
| `retry` | object | none | One retry when `git commit` fails. `on`: an extended regex for the commit output. `env`: the variables for the retry. Before the retry, the script stages the files again (a hook can change them). |
| `trailer` | string | none | One trailer line for every task commit, for example `"Co-Authored-By: …"`. Without this key, task commits have no trailer. |

```json
"commit": {
  "scope_case": "lower",
  "wrapper": "mise exec --",
  "retry": { "on": "typos", "env": { "HK_JOBS": "32" } },
  "trailer": "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
}
```

`wrapper`, `retry` and `trailer` apply only to the task commits that phase-runner makes with
`scripts/task-commit.sh`. phase-runner reads them and passes them to the script as options.

Use `"lower"` when commitlint has the rule `scope-case: lower-case`. Otherwise commitlint
rejects every task commit. `verify-task` finds task commits in any case, so both values work
with phase-runner.

### Task commit contract

phase-runner commits each task with one Bash call (no agent):

```
{COMMIT_CMD} --phase-branch="<name>" --task="<TASK_ID>" --start="<YYYY-MM-DD HH:MM:SS>" \
             --subject="<type>(<task-scope>): <description>" \
             [--wrapper="…"] [--trailer="…"] [--retry-on="…"] [--retry-env=KEY=VALUE]...
```

`COMMIT_CMD` is `commands.task_commit`, or `bash {plugin_root}/scripts/task-commit.sh`.
A `commands.task_commit` command must keep this contract:

| Exit code | Meaning | phase-runner |
|---|---|---|
| `0` | The commit is on the phase branch. | Continues. |
| `1` | The task did not land: no changes, or `git commit` failed. | Marks the task INCOMPLETE and STOPs. |
| `2` | Bad options, or the wrong branch. | STOPs. |

On exit `0`, stdout has two lines:

```
COMMIT <short sha> <subject>
TIME <start> → <end> (<HHh MMm SSs>) files=<N> +<ins> -<del>
```

The subject must contain `(<TASK_ID>)` in any case, because `verify-task.sh` finds the
commit by it. The subject is one line, 72 characters or less.

## `review`

| Key | Type | Default | Meaning |
|---|---|---|---|
| `mode` | `"off"` \| `"report"` \| `"block"` | `"report"` | `off`: no review. `report`: write reports, never stop. `block`: STOP on CRITICAL findings. |
| `rules` | string[] | `[]` | Stack-rule skills for `workflow-kit:review`. |
| `providers` | object[] | `workflow-kit:review` only | Review skills that phase-runner runs. `[]` = no review. |
| `autofix` | bool | `false` | `block` mode only. `true`: on CRITICAL findings, an agent fixes them without a question, then CHECKS and REVIEW run again. `false`: phase-runner asks first. |
| `max_fix_rounds` | int | `2` | The maximum number of fix rounds per phase. After that, phase-runner asks: stop or merge anyway. |
| `attention` | object | absent | Stack hints for the `shod-speckit:attention-report` skill and the shod-speckit plan report. See `review.attention` below. |

`review.autofix` covers only CRITICAL review findings. For failed CHECKS, use `checks_fix` (above).

### What happens on a CRITICAL finding

| `mode` | Result |
|---|---|
| `report` | The phase merges. The finding is only in the report. |
| `block` | STOP. Choice: fix automatically (up to `max_fix_rounds`), stop and fix by hand, or merge anyway. |

After "stop and fix by hand": commit the fix on the phase branch, check out the feature branch,
and run `/phase-runner N` again. The run finds the phase branch, skips the tasks that are already
on it, and runs CHECKS and REVIEW again.

### `review.rules` values

| Stack | Skill | Plugin |
|---|---|---|
| Laravel | `laravel-kit:laravel-review` | laravel-kit ≥ 0.2.0 |
| Flutter | `flutter-kit:flutter-best-practices` | flutter-kit |
| FastAPI | `python-kit:fastapi-best-practices` | python-kit |
| Python | `python-kit:python-best-practices` | python-kit |

The plugin must be installed and **enabled** for the project: `enabledPlugins` has
`"<plugin>@<marketplace>": true` in `.claude/settings.local.json`, `.claude/settings.json` or
`~/.claude/settings.json` (the first file that has the key wins). If it is not, review writes
`Rules not loaded: <name>` and continues. `project-setup --section=review` finds this and
proposes the `enabledPlugins` entry. It also proposes `extraKnownMarketplaces` for the plugin's
marketplace, so other machines and CI can install the plugin. It never writes
`.claude/settings.local.json`.

### `review.attention`

The attention report (shod-speckit) is stack-agnostic. This object gives it the stack knowledge.
All keys are optional; without the object, the report classifies files by their role.

| Key | Type | Meaning |
|---|---|---|
| `rules` | string[] | Stack hint skills: layer globs, generated files, test locations, risk signals. |
| `layers` | object | Project globs per generic layer (`UI`, `API`, `Domain`, `Data`, `Schema`, `Integrations`, `Config`, `Tests`). Wins over the hint skills. |
| `risk_paths` | object | Risk category name → globs. Files on these paths always get a full read; a planned change to them is always a finding. |
| `base` | string | Default diff base branch, for example `"development"`. |

Known hint skills:

| Stack | Skill | Plugin |
|---|---|---|
| Laravel | `laravel-kit:laravel-attention` | laravel-kit ≥ 0.3.0 |
| Flutter | `flutter-kit:flutter-attention` | flutter-kit ≥ 0.3.0 |

Example:

```json
"attention": {
  "base": "development",
  "rules": ["laravel-kit:laravel-attention"],
  "risk_paths": {
    "Payments & money": ["backend/app/Services/Payment/**", "backend/app/Http/Controllers/Payment/**"]
  }
}
```

### `review.providers[]`

| Key | Type | Meaning |
|---|---|---|
| `skill` | string | Skill name, for example `workflow-kit:review`. |
| `args` | string | Arguments. Placeholders: `{base}`, `{N}`, `{spec_path}`, `{tasks_path}`, `{out}`. |
| `can_block` | bool | `true`: in `block` mode its CRITICAL findings stop the merge. The skill must print a `REVIEW_RESULT:` line. Default `false`. |

A provider skill must:
1. Allow model invocation (no `disable-model-invocation: true`).
2. Take the diff base in its arguments.
3. Not ask questions.
4. Not change code.

Known providers:

| Skill | `args` | Note |
|---|---|---|
| `workflow-kit:review` | `--base={base} --phase={N} --out={out} --auto` | Can block. |
| `mattpocock-skills:code-review` | `{base} — spec: {spec_path}` | Standards + spec. Needs `/setup-matt-pocock-skills` once. |
| `code-review` | `high {base}` | Built into Claude Code. Do not use `max`, `ultra` or `--fix`. |
| `security-review` | `""` | Built into Claude Code. Reviews the current branch. |
