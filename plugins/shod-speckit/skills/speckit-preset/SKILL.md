---
name: speckit-preset
description: >-
  Install, update, check or remove the shod-speckit Spec Kit preset in the current
  project. The preset appends an intent/PRD Traceability section to every new spec.md,
  a traceability pass to /speckit-analyze and an attention report (attention.md) to
  /speckit-plan, without editing core Spec Kit files, so it survives `specify` upgrades. Use when setting up Spec Kit in a project, after
  updating the shod-speckit plugin, after `specify integration upgrade`, or when the
  user asks about the traceability preset.
argument-hint: "[install|status|remove] [--force]"
allowed-tools: Bash(specify *) Bash(git *) Bash(grep *) Bash(ls *) Bash(cat *) Bash(uv tool dir) Bash(find *) Bash(diff *) Bash(cp *) Read AskUserQuestion
metadata:
  author: shod
  version: "0.2.1"
  category: speckit-workflow
---

# shod-speckit preset manager

The preset ships inside this skill: `PRESET_DIR = <this skill's base directory>/preset`
(Claude Code shows the base directory when the skill loads). Its id is `shod-speckit`.

`specify preset add --dev` **copies** `PRESET_DIR` into `.specify/presets/shod-speckit/`,
so the project does not depend on the plugin cache path afterwards.

This skill **never commits**. The user commits the result.

## Arguments

Parse `$ARGUMENTS`:
- `install` (default) — install, or update when the bundled version differs.
- `status` — read-only report.
- `remove` — uninstall the preset.
- `--force` — reinstall even when versions match.

## Step 0: Preconditions

1. `specify version` must work. Missing → STOP: "Spec Kit CLI not found. Install it: `uv tool install specify-cli --from git+https://github.com/github/spec-kit.git`".
2. Spec Kit must be **≥ 0.8.0** (composition strategies). Older → STOP and suggest `specify self upgrade`.
3. `.specify/` must exist in the repo root. Missing → STOP: "Not a Spec Kit project. Run `specify init --here` first."
4. Read the bundled version from `PRESET_DIR/preset.yml` (`preset.version`).
5. Read the installed version from `.specify/presets/.registry` (JSON, `presets["shod-speckit"].version`).
   No registry or no entry → not installed.
6. **Stale core base.** Spec Kit composes the preset on top of the project copies in
   `.specify/templates/commands/`. `specify integration upgrade` does not refresh them, so after an
   upgrade they can be older than the CLI. A composed command then loses newer core sections
   (for example "Mandatory Post-Execution Hooks"). Check it before `install`:
   1. Find the CLI core: `find "$(uv tool dir)/specify-cli" -type d -path "*specify_cli/core_pack/commands"`.
      Not found → warn "cannot check the core base" and continue.
   2. Compare `plan.md` and `analyze.md` there with `.specify/templates/commands/` (`diff -q`).
   3. Same → continue. Different → STOP before any install step. Report the files and the date of
      their last commit (`git log -1 --format=%ad --date=short -- <file>`), and the local edits:
      `git log --format="%h %s" -- .specify/templates/commands/`.
   4. Ask with AskUserQuestion: "Refresh `.specify/templates/commands/` from the CLI core?"
      Yes → copy every `*.md` of the core folder into `.specify/templates/commands/`, then continue.
      A project command that the core no longer ships stays; list it in the report. No → stop.
   `status` runs the same comparison and only reports it.

## Step 1: Act

### status
Report: bundled version, installed version (or "not installed"), and the output of
`specify preset resolve spec-template`. Then run the checks from Step 2 and stop.

### install
| State | Action |
|---|---|
| Not installed | `specify preset add --dev "PRESET_DIR" --priority 5` |
| Installed, same version, no `--force` | Report "up to date", go to Step 2 |
| Installed, different version, or `--force` | `specify preset remove shod-speckit`, then `specify preset add --dev "PRESET_DIR" --priority 5` |

`preset add` refuses to overwrite an installed preset, so the remove step is required.
Priority 5 keeps this preset above default-priority (10) presets.

### remove
Confirm with AskUserQuestion, then `specify preset remove shod-speckit`.
Existing `spec.md` files keep their Traceability sections. Only new specs and the analyze command change.

## Step 2: Verify (install and status)

1. `specify preset resolve spec-template` must list `[append] shod-speckit` in the composition chain.
2. The analyze command in the agent directory must contain the traceability pass:
   `grep -rl "Detection Pass G: Traceability" .claude .agents .github .gemini .cursor 2>/dev/null`
   No match → warn: "analyze command was not re-composed; run `specify integration upgrade <agent> --force`".
3. The plan command in the agent directory must contain the attention report phase:
   `grep -rl "Additional Phase 2: Attention report" .claude .agents .github .gemini .cursor 2>/dev/null`
   No match → same warning for the plan command.
4. Product docs: check whether `CLAUDE.md` (or `AGENTS.md`) contains a "Product context" block.
   Missing → suggest running the `intent` skill of this plugin. Traceability works without it, but the
   agent will not know where the intent and PRD live.

## Step 3: Report

- What was done (installed / updated old → new / up to date / removed).
- Verification results.
- `git status --short` for `.specify/presets/` and the agent directory, with a reminder to commit them.

## Notes for upgrades

- `specify integration upgrade <agent>` **stops** with "files modified since installation" because the
  preset re-composed the analyze command. This is expected. Run it with `--force`: Spec Kit re-applies
  installed presets after the upgrade (verified on 1.1.x). Then run this skill with `status`:
  the upgrade does not refresh `.specify/templates/commands/`, and Step 0.6 finds a stale base
  (seen on 1.2.4 → 1.4.8).
- After updating the shod-speckit plugin (`/plugin update shod-speckit`), run this skill with
  `install` in each project to pick up the new preset version.
