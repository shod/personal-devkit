# Changelog — shod-speckit

All notable changes to this plugin are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
this plugin adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.1]

### Fixed

- **`speckit-preset`: stale core base check** (Step 0.6). `specify integration upgrade` does not
  refresh `.specify/templates/commands/`, and Spec Kit composes the preset on top of these copies.
  With old copies, the composed `speckit-plan` lost "Mandatory Post-Execution Hooks" (seen on
  1.2.4 → 1.4.8). The skill now compares `plan.md` and `analyze.md` with the CLI core, stops on a
  difference and offers to refresh the copies. `status` reports the comparison.

## [0.2.0]

### Added

- **Preset `shod-speckit` 0.2.0** — `speckit.plan` (append): new phase "Attention report". After
  Phase 1 the plan command writes `FEATURE_DIR/attention.md`: findings by risk category (data &
  schema, payments, auth, security & secrets, concurrency & side effects, public contracts,
  infra/config/dependencies, deletions, accepted risks), High/Medium/Low levels, overall risk,
  "Review first", decisions to confirm, operational steps. High findings are grounded in code.
  This command file is the single source of truth for the categories, levels and format.
- **`attention-report` skill** (stack-agnostic) — `diff` mode rates the branch diff from the
  merge-base with the same categories → `attention-diff.md`: summary, "Review first", findings
  with layer and tests, Mermaid layer map, critical-flow and ER diagrams (only when payments,
  auth or schema change), spec coverage (plan vs diff, unchecked tasks, requirements without
  code or tests, changes outside the spec), decisions to confirm, deploy & rollout, manual test
  plan. Diff-only checks: weakened tests, "unchanged" claims without a regression test,
  swallowed errors, observability, rollback note per High finding. Optional focus text.
  `plan` mode re-runs the plan report without `/speckit-plan`.
- **Stack hints through the project config** — the skill reads `.claude-project.json` →
  `review.attention` (`rules`, `layers`, `risk_paths`, `base`; schema in workflow-kit
  `project-setup`). Hint skills follow `references/stack-hints-contract.md`; the first ones are
  `laravel-kit:laravel-attention` and `flutter-kit:flutter-attention`. Without hints, files are
  classified by role. The plan report also uses `risk_paths`.
- **`speckit-preset` skill** — verification also checks the re-composed plan command.

## [0.1.1]

### Fixed

- **Preset `shod-speckit` 0.1.1** — analyze pass G now states how to treat `N/A — no <file>`
  in `## Traceability`: valid when that file does not exist (ID and coverage checks are skipped
  for that line); **MEDIUM** finding when the file exists.

## [0.1.0]

### Added

- **Spec Kit preset `shod-speckit` 0.1.0** (requires Spec Kit ≥ 0.8.0), shipped inside the
  `speckit-preset` skill. Composes on top of core files, so `specify` upgrades do not wipe it.
  - `spec-template` (append): every new spec gets `## Traceability` — Intent IDs, PRD items, Deferred.
  - `speckit.analyze` (append): detection pass G — missing or unfilled Traceability (MEDIUM),
    dangling IDs (HIGH), PRD items claimed but without requirements or tasks (HIGH),
    deferrals without a target feature (LOW).
- **`speckit-preset` skill**: install / update (remove + add on version change) / status / remove,
  with verification via `specify preset resolve` and the composed analyze command. Never commits.
- **`intent` skill**: creates or updates `docs/intent.md` from a template with stable IDs
  (`G-n`, `SC-n`, `OOS-n`; never renumbered, retired items struck through) and an idempotent
  "Product context" block in `CLAUDE.md`. Never commits.
