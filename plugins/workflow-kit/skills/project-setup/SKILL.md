---
name: project-setup
description: >-
  Create or update `.claude-project.json` — the project config that phase-runner,
  task-work, task-git and review read (paths, commands, checks, review, commit settings).
  A wizard: it goes through the sections paths → commands → checks → review → commit,
  detects the stack (Laravel, Flutter, Python, Node, monorepo, mise tasks), and shows one
  proposal per section. It adds missing keys and also finds problems in existing keys
  (a check-only formatter in `checks`, an empty `review.rules`, a review plugin that is not
  enabled, a path that does not exist). It also offers `checks_fix` (automatic fix of
  failed checks). It writes only after a yes; each change of an
  existing key needs its own yes. Use when the user says "setup project",
  "create .claude-project.json", "configure checks", "configure review", "set paths",
  or when phase-runner reports that the config is missing. Use --check to report only,
  --section=<name> to run one section.
argument-hint: "[--check] [--section=paths|commands|checks|review|commit] [--review-only]"
allowed-tools: Read Glob Grep Write Edit Bash(git *) AskUserQuestion
metadata:
  author: olegs
  version: "2.0"
  category: setup
model: sonnet
---

# Project Setup

This skill creates or updates `.claude-project.json` in the repository root.
It works as a wizard: one section at a time, one summary and one question per section.
The format of every key is in [schema.md](references/schema.md).
Ready configs are in [examples/](examples/).

## Arguments

| Argument | Meaning |
|---|---|
| (none) | Run all sections in this order: `paths` → `commands` → `checks` → `review` → `commit`. |
| `--section=<name>[,<name>]` | Run only these sections, in the order above. |
| `--check` | Report the findings of the selected sections. Do not write anything. |
| `--review-only` | Old alias of `--section=review`. |

`--check` works with `--section`. Example: `--check --section=checks`.

## Safety rules (read first)

- **Never** write a file without a "yes" from the user.
- A **new** key needs the "yes" of its section.
- A **change** of an existing key (a new value, or a removed key) needs its **own** "yes".
  Show it as `before → after` with a reason. A section "yes" does not approve a change.
- Keep the key order and every `_comment*` key. Add new keys at the end of their object.
- **Never** invent commands. Take each command from one of these sources:
  1. A task of the project task runner: `mise.toml` / `.mise.toml` `[tasks]`, `Makefile`
     targets, `composer.json` `scripts`, `package.json` `scripts`.
  2. A tool that exists in the repo, in the form that the matching example uses
     (`vendor/bin/pint` exists → `pint`; `pubspec.yaml` exists → `flutter analyze`).
  3. A **derived fixer**: the same tool as a check-only task, without its check flags
     (see the `checks` section). Mark it `(derived from <task>)` in the summary.
  4. The user.
  If no source has a command, leave it out and list it under "Not found".
- Write only two files: `.claude-project.json` and, in the `review` section,
  `.claude/settings.json` (`enabledPlugins` and `extraKnownMarketplaces` only).
  Read `.claude/settings.local.json` and `~/.claude/settings.json`, but never write them:
  they are personal files. Do not change other files.
- Do not commit. The user commits the files.

## Step 1: Read the current state

1. Run `git rev-parse --show-toplevel`. Work in that folder.
2. If `.claude-project.json` exists, read it.
3. If the file has invalid JSON, **STOP** and show the parse error. Do not overwrite it.
4. Read `.claude/settings.json` and `.claude/settings.local.json` if they exist.
   If one has invalid JSON, note it. The `review` section then does not write that file.
5. Parse the arguments. Make the list of sections to run.

## Step 2: Detect the stack and where the tools run

Check these files. A repo can have more than one stack (monorepo). Check the root and
`apps/*`, `backend/`, `frontend/`, `mobile/`, `packages/*`.

| File | Stack | Example | Review rules |
|---|---|---|---|
| `artisan` + `composer.json` with `laravel/framework` | Laravel | `laravel-sail.json` | `laravel-kit:laravel-review` |
| `pubspec.yaml` with `flutter:` | Flutter | `flutter.json` | `flutter-kit:flutter-best-practices` |
| `pyproject.toml` with `fastapi` | FastAPI | `python-uv.json` | `python-kit:fastapi-best-practices` |
| `pyproject.toml` without `fastapi` | Python | `python-uv.json` | `python-kit:python-best-practices` |
| `package.json` | Node / TypeScript | `minimal.json` | none |

More than one stack → start from `monorepo-laravel-flutter.json` (tools in Docker) or
`monorepo-mise.json` (tools on the host through mise).

Find where each app runs its tools. Do not assume Sail.

| What you find | Tools run | Command form |
|---|---|---|
| A compose service `laravel.test` (Sail) | In Docker | `docker compose -f <file> exec laravel.test …` |
| `mise.toml` tasks with `dir` = the app and a host command (`php vendor/bin/pest`) | On the host | `mise run <task>`; a derived command uses `cd <app> && mise exec -- …` |
| `Makefile` targets that wrap the tools | As the target says | `make <target>` |
| None of these | On the host | The tool command from the example |

An app can mix both. Example: tests on the host, migrations in the container.
Write the result as one line in each summary: `Runs: api on host (mise), migrate in Docker`.

## Step 3: Run the sections

For each section in the list, build its **findings**, then do Step 4 for that section.
A finding is one of:
- `add` — a key is missing. Show the value.
- `change` — an existing key has a problem. Show `before → after` and the reason.
- `info` — a note. No change.
- `not found` — a key is useful, but no source has a command for it.

### Section `paths`

1. `phase_branch_prefix`: missing → `add` `"phase/"`. phase-runner needs this key.
2. `task_branch_prefix`: missing → `add` `"task/"`.
3. `tasks_md`: missing → `add`:
   - `.specify/` exists → `"specs/*/tasks.md"`.
   - Otherwise find `**/tasks.md`. Use the glob of their folders. No file → `"specs/*/tasks.md"`
     and an `info`: "no tasks.md found yet".
4. One key per app from Step 2. The value starts with `./`; an app at the root is `"."`.
   - Laravel, FastAPI, Python or a Node server → `backend`.
   - The main Flutter app → `mobile`.
   - A web frontend (`package.json` with `react`, `vue`, `next`, `svelte` or `vite`) → `frontend`.
   - Any other app (a second Flutter app, a widget catalog) → its folder name.
   Missing key → `add`.
5. An existing path key whose folder does not exist → `change`: the found folder, or remove the
   key when no app matches.
6. An app from Step 2 that has no key, while another key points to it under another name → `info`.

### Section `commands`

1. Collect the candidate commands from the sources in the safety rules.
   When a task runner task does the same job as a raw tool command, use the task
   (`mise run api:test`, not `php vendor/bin/pest`). The task runner stays the one source.
2. Propose these keys when a source has them and the key is missing (`add`):
   - `test` — the full test suite. In a monorepo: the root task that runs all suites.
   - `test:filter` — the backend test runner with `{FILTER}` (`pest --filter={FILTER}`,
     `artisan test --filter={FILTER}`, `pytest -k {FILTER}`).
   - `<app>:test:filter` for other apps (`flutter test --plain-name "{FILTER}"`).
   - `phpstan` (Laravel with `phpstan.neon`), `migrate` (Laravel or a DB migration tool).
   - `make:*` generators of the framework (`artisan make:model {PATH}`, …), in the run form
     from Step 2.
   - App run and build tasks of the task runner (`mobile:run`, `mobile:build-release`).
   - Each command ends with `2>&1`.
3. Problems in existing commands (`change`):
   - The command uses a file or a folder that does not exist (a compose file, a script).
   - The command uses a Docker service that is not in the compose file.
4. Check the `docker` object. Missing while some commands use Docker → `add` `compose_file`,
   `service`, `exec`.
5. The compose file has no top-level `name:` and is in a folder with a common name
   (`api`, `backend`, `server`, `docker`) → `info`: "Compose uses the folder name as the project
   name. Other projects with the same folder name share containers and volumes. Add `name:`."
   Do not change the compose file.

### Section `checks`

`checks` is the list of `commands` keys that phase CHECKS runs. `checks_fix` is a separate
top-level object (item 6). A formatter in `checks` must
**fix** files: phase-runner commits its changes. A check-only formatter fails the phase on any
difference.

1. `checks` missing → `add` a list built from `commands`, in this order:
   fixer → linter / analyzer → type check → tests → the project gate (`check`) last.
   - Laravel: `["pint", "phpstan:changed", "test"]`. With 500+ legacy PHPStan errors, use a
     command with `{FILES:*.php}` or a script with `{BASE}`, not the full `phpstan`.
   - Flutter: `["flutter:format", "flutter:analyze", "test"]`.
   - Python (uv): `["format", "lint", "typecheck", "test"]`.
   - Monorepo: the checks of every app.
2. A key in `checks` that is not in `commands` → `change`: remove it, or `add` the command
   when a source has it.
3. Find **check-only formatters**. Look at the command of each key in `checks`. Also look
   inside an aggregate task that the command runs (`mise run check`, `make check`,
   `composer check`): read the task and its `depends`.
   Check-only flags: `--test` (pint), `--check` (ruff, black, prettier),
   `--set-exit-if-changed` or `--output=none` (dart format), `--dry-run`.
   For each one found:
   - Derive the fixer: the same tool, the same folder, without the check flags.
     `pint --test` → `pint`; `dart format --output=none --set-exit-if-changed lib test` →
     `dart format lib test`; `ruff format --check .` → `ruff format .`.
     On a mise host tool, use `cd <app> && mise exec -- <tool> …`.
   - `add` the fixer key (`pint`, `flutter:format`, `format:fix`, …) if it is missing.
   - `change` `checks`: put the fixer keys before the first key that checks the format.
     Keep the aggregate gate (`check`) as the last key: it is the project's own gate.
   Reason line: "`<key>` runs `<task>`, a check-only formatter. Any format difference stops
   the phase."
4. Wrong order (tests before the formatter) → `change` with the right order.
5. A test suite in Docker without `test:bg` → `info`: "add `test:bg` and `test:bg:wait` to run
   it in the background".
6. `checks_fix` (top-level object, see schema.md). It tells phase-runner what to do when CHECKS
   fail. Without it, phase-runner asks before each fix round.
   - `checks_fix` missing and `checks` is not `[]` → propose
     `"checks_fix": { "autofix": true, "max_fix_rounds": 2 }`. Show it as a `change`, not an
     `add`: it changes what phase-runner does on a failure, so it needs its own yes.
     Reason line: "phase-runner fixes failed checks with an agent, without a question, up to
     2 rounds. Red checks never merge."
   - `autofix` is not a bool, or `max_fix_rounds` is not an integer ≥ 0 → `change` to the
     default value of that key (`false`, `2`).
   - `checks_fix` exists with valid values → nothing. Do not change the user's choice.
   - With `--check`, the summary shows these findings. Nothing is written.

### Section `review`

1. `review` missing → `add` `{ "mode": "report", "rules": [...] }`. Leave `providers` out:
   phase-runner then uses `workflow-kit:review`.
2. `rules` from the stacks of Step 2 (the table).
   - `rules` missing → `add`.
   - `rules` is `[]` or misses the rule of a detected stack → `change`: add the missing rules.
     Keep the rules that are already there.
3. For each rule `<plugin>:<skill>`, check that the plugin is **enabled** for this project.
   The plugin name with its marketplace is in `~/.claude/plugins/installed_plugins.json`
   (for example `laravel-kit@personal-devkit`).
   - Enabled: `enabledPlugins["<plugin>@<marketplace>"]` is `true` in `.claude/settings.local.json`,
     or else in `.claude/settings.json`, or else in `~/.claude/settings.json`.
     The first file that has the key wins.
   - Installed for this project: an entry with `"scope": "user"`, or with `"scope": "project"`
     or `"local"` and a `projectPath` equal to this project (case-insensitive). An entry for
     another `projectPath` does not count.
   - The skill exists: `<installPath>/skills/<skill>/SKILL.md` exists. If it does not, the
     rule name is wrong → `change` the rule. Propose the installed plugin whose `skills/`
     folder has `<skill>`, and read its `description` first: a skill for another project
     does not fit.
   - Not installed for this project → `info`: "install `<plugin>`:
     `claude plugin install <plugin>@<marketplace> --scope project`. Review writes
     `Rules not loaded` until then".
   - `.claude/settings.local.json` has the key with `false` → `info`:
     "`settings.local.json` disables `<plugin>`. It wins over `settings.json`. Remove the key
     yourself." Do not change `settings.local.json`: it is a personal file. Do not propose an
     entry in `.claude/settings.json` for this plugin: it has no effect.
   - Installed but not enabled → finding for `.claude/settings.json`:
     `add` `enabledPlugins["<plugin>@<marketplace>"]: true`. Keep all other keys of the file.
     If the file does not exist, propose a new file with `enabledPlugins` (and item 4) only.
     A `false` value in `.claude/settings.json` is a `change`, not an `add`.
4. For each marketplace of a plugin that item 3 enables, or that `.claude/settings.json`
   already enables: check `extraKnownMarketplaces` in `.claude/settings.json`.
   Without it, another person, a worktree on another machine or CI cannot find the plugin.
   - The marketplace is missing → `add`
     `extraKnownMarketplaces["<marketplace>"]: { "source": <source>, "autoUpdate": true }`.
     Copy `<source>` from `~/.claude/plugins/known_marketplaces.json` →
     `["<marketplace>"].source`. Do not copy `installLocation` or `lastUpdated`: they are
     local to this machine.
   - The marketplace is not in `known_marketplaces.json`, or its source is a local folder
     (the source has a `path` key, or its type is not `github`, `git` or `url`) → `info`:
     "add `extraKnownMarketplaces` for `<marketplace>` yourself". A local path does not work
     on other machines.
   - Skip the official marketplace `claude-plugins-official`: Claude Code knows it.
5. `mode` missing → `add` `"report"`. Do not change an existing `mode`.

### Section `commit`

1. Find the commitlint config in the repo root: `commitlint.config.*`, `.commitlintrc*`,
   or the `commitlint` key in `package.json`.
   It has `scope-case` with `lower-case` → `add` `"scope_case": "lower"`.
   No config or no such rule → nothing. The default is `"upper"`.
2. `mise.toml` or `.mise.toml` in the repo root → `add` `"wrapper": "mise exec --"`.
   The git hooks then find the mise tools.
3. `hk.pkl` in the repo root → `add` `"retry": { "on": "typos", "env": { "HK_JOBS": "32" } }`.
   Add an `info`: the `on` pattern must match the text of the hook error that a retry fixes.
4. Merge the items into one `commit` object. Do not add `trailer`. The user adds it when the
   project wants a trailer on every task commit.

## Step 4: Show and confirm (per section)

1. Print the section summary:
   ```
   Section:    checks
   Runs:       api on host (mise), migrate in Docker
   Add:        commands.pint (derived from api:format), commands.flutter:format (derived from mobile:format)
   Change:     checks  ["check"] → ["pint", "flutter:format", "check"]
               reason: `check` runs `mise run format`, a check-only formatter. Any format difference stops the phase.
   Info:       —
   Not found:  —
   ```
2. Print the JSON that the section adds or changes.
3. With `--check`, do not ask. Go to the next section. After the last section, stop.
4. No findings except `info` → print `Section <name>: nothing to do` and go to the next section.
5. Ask with AskUserQuestion: "Apply section <name>?" Options:
   - "Apply adds and changes" — only when the section has 1 change. With 2 or more changes,
     use "Choose changes" instead.
   - "Choose changes" — ask one more question with `multiSelect: true`, one option per change
     (up to 4 per question). Then apply the adds and the chosen changes.
   - "Only adds" — apply the adds. Skip every change.
   - "Skip section".
   A section without changes has only "Apply" and "Skip section".
6. Keep the approved items in memory. Do not write yet.

## Step 5: Write

1. If no item was approved, write nothing. Say so.
2. Apply all approved items to `.claude-project.json`. Write it once, with 2-space indentation
   and a final newline. Keep the key order and the `_comment*` keys.
3. If a `.claude/settings.json` item was approved, write that file. Change only
   `enabledPlugins` and `extraKnownMarketplaces`. Keep every other key and the key order.
4. Read each written file back and check that it is valid JSON.
5. Tell the user:
   - What changed, per section, in a short list.
   - Review the commands, especially Docker, test and derived commands.
   - Restart Claude Code if `.claude/settings.json` changed, so the plugins load.
   - Add `commands.test:guard` if the project has fast architecture tests.
   - Commit the files.
