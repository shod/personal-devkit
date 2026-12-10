---
name: attention-report
description: >-
  Attention report: what a human reviewer must check, by risk category (schema, payments,
  auth, security, side effects, contracts, config, deletions, accepted risks) with
  High/Medium/Low levels, layer map, spec coverage and a manual test plan. Use before an
  MR to rate a branch diff against its spec and plan, to re-run the plan report without
  /speckit-plan, or when the user asks "what should I pay attention to", "risky places",
  "review brief".
argument-hint: "[diff|plan] [--base=<branch>] [focus text]"
allowed-tools: Bash(git *) Bash(graphify *) Bash(.specify/scripts/*) Read Grep Glob Write Skill
metadata:
  author: shod
  version: "0.2.0"
  category: speckit-workflow
---

# Attention report

The **attention report** lists the changes that a human must review before approval, rated by risk.
It is stack-agnostic. Stack knowledge comes only from the project config (see [Stack hints](#stack-hints)).

**Source of truth** for the risk categories, the risk levels and the base report format:
`<this skill's base directory>/../speckit-preset/preset/commands/speckit.plan-attention.md`.
Read that file first, in every mode.

The skill writes one report file. It never changes code or other artifacts, and it never commits.

## Arguments

Parse `$ARGUMENTS`:
- `diff` (default) — rate the changes of the current branch.
- `plan` — rate the plan artifacts. Follow "Steps" of the source file exactly; output is `attention.md`.
- `--base=<branch>` — base for `diff`. Default: `.claude-project.json` → `review.attention.base`;
  else the first branch that exists of `development`, `develop`, `main`, `master`.
- Any other text is the **focus**: give it extra depth and mention it in the report header.

## Feature directory

1. Run `.specify/scripts/bash/check-prerequisites.sh --json --paths-only` (PowerShell:
   `.specify/scripts/powershell/check-prerequisites.ps1 -Json -PathsOnly`) and take `FEATURE_DIR`.
2. Script missing → read `.specify/feature.json` (`feature_directory`), else `specs/<current branch>`
   (strip a leading `feature/`).
3. No feature directory → print the report in chat instead of a file, and skip spec coverage.

## Stack hints

Read `.claude-project.json` → `review.attention`, if it exists. Schema: workflow-kit
`project-setup/references/schema.md`, section `review.attention`.

1. For each skill in `review.attention.rules`, call the **Skill tool** to load it. A hint skill gives
   layer globs, generated-file globs, test locations and risk signals for its stack, in the format of
   [references/stack-hints-contract.md](references/stack-hints-contract.md).
   A skill that is not installed → write `Hints not loaded: <name>` in the report and continue.
2. `review.attention.layers` (project globs) win over the layers from hint skills.
3. `review.attention.risk_paths` names paths that always get a full read in `diff` mode.
4. No config and no hint skills → classify each file by its **role**, read from the file content
   (what it imports, exposes and is called by), with the generic layers in
   [references/diff-report-format.md](references/diff-report-format.md).

## Mode `diff`

1. **Collect the branch.**
   - `MERGE_BASE=$(git merge-base <base> HEAD)`.
   - `git log --oneline $MERGE_BASE..HEAD`, `git diff --stat $MERGE_BASE...HEAD`,
     `git diff --name-status $MERGE_BASE...HEAD` (shows deleted `D` and renamed `R` files).
   - `git status --porcelain`: uncommitted changes go into the report header and into the analysis.
   - Skip lock files (count them under **Infra, config & dependencies**), binary files, `graphify-out/`
     and the generated-file globs from the hints.
2. **Load intent.** Read `spec.md`, `plan.md`, `tasks.md`, `data-model.md`, `contracts/*` and
   `attention.md` from `FEATURE_DIR`, if they exist.
3. **Read the diff file by file.** Large diff: read `risk_paths` and files with risk signals in full
   first; read the rest at least at the hunk-header level. Read the surrounding code when a hunk alone
   does not show the effect (a changed signature → its callers; a changed check → the call order).
4. **Classify** each file: one layer, and every risk category from the source file that its diff
   (not its name) matches. Add the diff-only checks from
   [references/diff-report-format.md](references/diff-report-format.md#diff-only-checks).
5. **Rate** with the levels of the source file. An `unplanned` finding (step 6) is at least Medium.
6. **Compare with intent.**
   - Each finding → `A<n>` of `attention.md` when it matches a plan finding, else `unplanned`.
   - Plan findings with no change in the diff → `not implemented`.
   - Unchecked tasks in `tasks.md`; FR/SC in `spec.md` with no visible code or test; changed files that
     no task or requirement explains (scope creep); risky files with no test changed alongside them.
7. **Draw the diagrams** from the code you read, per the format reference.
8. **Write `FEATURE_DIR/attention-diff.md`** in the format of
   [references/diff-report-format.md](references/diff-report-format.md). Overwrite an old one.
9. **Report in chat**: overall risk, the top 3 items of "Review first", the file path. Nothing more.

Rules for every claim:
- Point to a real file and line range. If you are not sure, write "unclear — check manually".
- Reference files and lines; do not paste diff hunks longer than 5 lines.

Completion criterion: every changed file (outside the skipped ones) is in a finding or counted under
"Checked, nothing found"; every High finding names its test or "no test" and a rollback note.

## Mode `plan`

Follow "Steps" in the source file. Use this mode when the preset is not installed, or to refresh
`attention.md` after the plan changed. Overwrite the old `attention.md`.
