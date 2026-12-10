# Runbook: start a new project

**Source**: the start of `boonker` (2026-12-03 → 2026-12-10, PR #1).
**Scope**: a new product with a Spec Kit process. The reference stack is Flutter (`apps/mobile`) +
Laravel (`apps/api`) in one monorepo. For another stack, keep the phases and change the tools.
**Target**: from a PRD to a merged, checked project skeleton in 1–2 working days.
**Status**: v0.1. The project template (Phase 2) is not ready yet. Until then, copy the files
from `boonker` (see the file list in Phase 2).

## Overview

| Phase | Result | Main tool |
| :-- | :-- | :-- |
| 0. Inputs | PRD, design link, donor apps | — |
| 1. Product | `docs/intent.md`, donor snapshot, `docs/decisions.md` | `/intent`, `/mattpocock-skills:grilling` |
| 2. Repository | Repo with toolchain, Spec Kit, preset, plugins | template, `specify init`, `/speckit-preset`, `/project-setup` |
| 3. Constitution | `.specify/memory/constitution.md` v1.0.0 | `/speckit-constitution` |
| 4. Product-to-code bridge | `docs/process.md`, `docs/screen-map.md` | manual + agent |
| 5. Skeleton feature | `specs/001-project-skeleton/`, green CI | `/spec-prepare`, `/phase-runner` |
| 6. Close | Merged PR, lessons in the devkit | `/review`, PR |

Do the phases in this order. Each phase ends with a gate. Do not start the next phase before
the gate passes.

Order rule: **intent → platform decisions → constitution → feature 001**.
In `boonker` the platform decisions came after the constitution. This caused two amendments
(v2.0.0 and v2.1.0). The intent came after feature 001, so `001` has no Traceability section.

---

## Phase 0. Inputs

1. Put the PRD in `docs/` as Markdown. Keep the original file name.
2. Write down the design source (Figma file link). Note the page with colors, type and components.
3. List the donor apps: earlier projects whose code or patterns you can reuse.
4. List the release platforms and stores that you already know.

**Gate**: the PRD is in `docs/`. You know the donor apps (or "none").

---

## Phase 1. Product

### 1.1 Intent

1. Run `/intent <path to the PRD or brief>`.
2. Answer the questions of the skill. Keep the intent to 1–2 pages.
3. Check that each success criterion is measurable.

Result: `docs/intent.md` with `G-n`, `SC-n`, `OOS-n`, and the "Product context" block in `CLAUDE.md`.

### 1.2 Donor snapshot (only when a donor app exists)

1. Open the donor repository in a separate session.
2. Ask the agent for a technical snapshot of the donor app. Use the marks **[Reuse]**, **[Adapt]**
   and **[Drop]** for each part.
3. Save the snapshot as `docs/<donor>-app-snapshot.md` in the new repository.
4. Ask the agent to adapt the snapshot to the new product. Save it as `docs/<product>-snapshot.md`.
   Mark every product point as a proposal.

Reference: `boonker/docs/flutter-app-snapshot.md`, `boonker/docs/cybersec-app-snapshot.md`.

### 1.3 PRD grilling and the decision log

1. Create `docs/decisions.md` with three sections: «Решено», «Открыто», «Вне сессии».
2. Run `/mattpocock-skills:grilling` on the PRD. Go section by section.
3. Write each answer as a row: `Q-NN | Topic | Decision | Why | PRD link`.
4. Ask the platform and infrastructure questions below in the same session.
5. Do not edit the PRD. A decision that changes the PRD goes to `docs/decisions.md` only.
6. To cancel a decision, strike it out and add a link to the new decision. Do not delete rows.

#### Platform and infrastructure questions

Answer all of them before Phase 3. The constitution depends on them.

| # | Question | Example answer (boonker) |
| :-- | :-- | :-- |
| P1 | Release platforms and stores. Which store comes first? | Android + iOS 16+, Google Play first |
| P2 | Developer machine OS. Is a Mac available? | Windows, no Mac |
| P3 | Daily development target | Android emulator, `dev` flavor |
| P4 | Where do you check store-only flows (purchases, Apple sign-in, push)? | Real devices: Play internal testing, TestFlight |
| P5 | Backend stack and versions | Laravel, PHP 8.4, PostgreSQL 17, Sanctum |
| P6 | Local database: native or Docker? Same major version as the server? | Native PostgreSQL 17 |
| P7 | Local services that need Docker | None for now |
| P8 | CI host and checks | GitHub Actions, checks only |
| P9 | Server hosting and deploy | VPS, Docker Compose, GHCR, GitHub Actions |
| P10 | Mobile builds and signing | Codemagic for iOS; Android signing — open (Q51) |
| P11 | External services (payments, analytics, crash, auth, AI) | Adapty, Amplitude, AppsFlyer, Sentry, Claude |
| P12 | Environments | `test` and `prod` |
| P13 | User identifier for third parties | UUIDv7, no personal data |

**Gate**: `docs/intent.md` exists. P1–P13 have answers in «Решено» or are in «Открыто» with an
owner. No open question blocks the constitution.

---

## Phase 2. Repository

> **Caution**: check the git author email before the first commit.
> Run `git config user.email`. The work email must not appear in a personal project.

### 2.1 Create the repository

Template (when ready): create the repository from the project template. Then replace the
placeholders `{{project}}`, `{{Project}}` and the tool versions.

Without the template, copy these files from `boonker` and change the names and versions:

| File | What to change |
| :-- | :-- |
| `mise.toml` | Tool versions, database name in `api:*` tasks |
| `.github/workflows/ci.yml` | Database name and credentials, PHP extensions |
| `.gitleaks.toml`, `tool/` (secret check) | Paths to `config/*.json` |
| `.gitattributes`, `.gitignore` | Nothing |
| `scripts/doctor-php-extensions.php` | The list of PHP extensions |
| `apps/api/scripts/*.php` | Nothing |
| `.claude/settings.json` | The list of kits |
| `README.md` | Product name, database name |

Do not copy `apps/mobile` and `apps/api`. Feature 001 creates them with `flutter create` and
`laravel new` after `mise.toml` exists (constitution principle IX).

### 2.2 Spec Kit

1. Run `specify init --here --integration claude --script ps`.
2. Use `--script sh` if the project does not run on Windows.
3. Run `/speckit-preset install`. The preset adds the Traceability section to every new `spec.md`.
4. Check that `.specify/presets/shod-speckit/` exists.

### 2.3 Claude Code settings

1. Enable the kits in `.claude/settings.json`: `workflow-kit`, `shod-speckit` and the stack kits
   (`laravel-kit`, `flutter-kit`, `python-kit`).
2. Create `CLAUDE.md`. Use the structure of `boonker/CLAUDE.md`: short description, "Product
   context", "Sources of truth" table, source priority, "How to work".
3. Run `/project-setup`. It creates `.claude-project.json` (commands, checks, review rules,
   commit wrapper). Commands that need the apps can wait for Phase 5.

**Gate**: `mise install` passes. `specify version` works. `/speckit-preset status` shows the
preset. The first commit is on `main`.

---

## Phase 3. Constitution

1. Run `/speckit-constitution`.
2. Give the agent these inputs: `docs/intent.md`, `docs/decisions.md`, the donor snapshot,
   and `boonker/.specify/memory/constitution.md` as the base.
3. Keep the generic principles. Change only the project names and versions.
4. Write the product principles from the decisions.
5. Check that each MUST rule can be checked by a test, a linter, CI or a review.
6. Commit with the message `docs: ratify constitution v1.0.0 (<stack summary>)`.

Generic principles in the boonker constitution:

| Principle | Generic? |
| :-- | :-- |
| I. Thin client, server-owned rules | Adapt (for client-server apps) |
| II. Contract first (OpenAPI, one error format) | Yes |
| III. Privacy by default | Adapt (product data) |
| IV. Test discipline | Yes |
| V. External services behind interfaces | Yes |
| VI. Simplicity | Yes |
| VII. Final UI states and accessibility | Yes (for UI apps) |
| VIII. Offline-tolerant, idempotent data | Adapt |
| IX. Pinned toolchain via mise | Yes |
| Development workflow, quality gates, governance | Yes |

**Gate**: the constitution has no `TODO` placeholders, except ones with a decision ID.
No principle contradicts `docs/decisions.md`.

---

## Phase 4. Product-to-code bridge

Skip 4.2 for a project without UI.

### 4.1 Process document

1. Copy `boonker/docs/process.md` to `docs/process.md`.
2. Update section 1 (sources of truth) and section 2 (IDs).
3. Write section 4 (feature order). Rule: first data and shared UI, then the screens that need them.
   Add milestones.
4. Keep sections 5–9 (feature cycle, `/spec-prepare` input, UI check, gaps, Definition of Done).

### 4.2 Screen map

1. Create `docs/screen-map.md`. Use the structure of `boonker/docs/screen-map.md`.
2. Give each screen an ID `S-NN`. Link it to stories, `FR`, the Figma frame and the feature.
3. Write the required states of each screen: loading, ready, empty, failed.
4. Compare Figma with the PRD edge cases. Write each missing screen or state as `GAP-NN`.
5. Send the `GAP-NN` list to the designer. Do not wait for the answer.

**Gate**: each PRD story has at least one screen and one feature in the plan.

---

## Phase 5. Skeleton feature (001)

### 5.1 Prepare the spec

1. Run `/spec-prepare` with the input below. Change the names and the scope.

   ```text
   Feature: project skeleton.
   Scope: mise.toml, apps/mobile (flutter create), apps/api (laravel new), CI with checks only.
   Stories:
   - Start work on a clean machine: setup from README, local API with database, app on the emulator shows "server reachable".
   - One command checks everything: `mise run check` runs format check, analyzers, tests, secret scan.
   - Each change is checked automatically: CI runs the same mise tasks on each PR.
   Mobile core: HTTP client with one error mapper, secure storage, crash and analytics interfaces with fakes,
   text resources, shared state view, text-scale test helper.
   Server base: health endpoint, one error format, public config endpoint, session-token auth without sign-in endpoints.
   Out of scope: deploy, store builds, sign-in screens.
   Traceability: G-n from docs/intent.md, decisions P1–P13.
   ```

2. Answer the clarify questions. In `boonker` they were: CI scope, size of the mobile core, size of
   the server base.
3. Check that `spec.md` has the Traceability section.
4. Check that `contracts/openapi.yaml` describes `health` and the error format.

### 5.2 Implement

1. Run `/phase-runner` for each phase of `tasks.md`, or several phases in one call.
2. Read the review file of each phase in `specs/001-*/reviews/`.
3. Fix the critical findings before the next phase.

### 5.3 Check on a clean machine

1. Clone the repository into a new folder.
2. Follow `README.md` step by step. Write down the time and each problem.
3. Fix the README or the `setup` task for each problem.

**Gate (Definition of Done for 001)**:

- `mise run setup` passes on a clean clone.
- `mise run check` passes locally.
- CI is green on the PR (jobs `secrets`, `mobile`, `api`).
- The app on the emulator shows "server reachable" and the offline state with Retry.
- No open critical findings in the phase reviews.

---

## Phase 6. Close

1. Open a PR from `001-project-skeleton` to `main`.
2. Merge the PR after CI is green.
3. Write the problems of this start in `personal-devkit/docs/` as a fixes file
   (see `workflow-kit-fixes-from-*.md`).
4. Update this runbook and the project template with the fixes.

---

## Known pitfalls

These problems cost time in `boonker`. The template must contain the fixes.

| Problem | Fix |
| :-- | :-- |
| The vfox PHP plugin builds PHP from source on Linux CI (slow) | In CI install PHP with `shivammathur/setup-php`. Read the version from `mise.toml` and compare it. Set `MISE_DISABLE_TOOLS` for PHP in the API job. |
| `mise run` installs all tools in each CI job | Set `MISE_AUTO_INSTALL: "false"`. Give each job its own `install_args`. |
| `dart format` formats differently in CI | Run `flutter pub get` (`mobile:deps`) before `mobile:check`. The formatter needs `package:flutter_lints`. |
| `flutter analyze` and `flutter test` fail together on Windows (file in use) | Add `wait_for = ["mobile:lint"]` to `mobile:test`. Run Flutter steps of `setup` one by one. |
| Tests fail with an unclear error when the database is down | Run `scripts/check-db.php` before `api:test` and `api:migrate`. |
| Docker Desktop is slow or absent on the developer machine | Use a native PostgreSQL with the server's major version. CI uses the `postgres:<major>` image. |
| The Laravel installer adds its own agent guide files | Delete them. The root `CLAUDE.md` and the kits are the only agent guides. |
| Format tasks change files during checks | `format` tasks only check (`--set-exit-if-changed`, `pint --test`). Fixers run as separate commands in `.claude-project.json` → `checks`. |
| The emulator URL does not work on a real phone | `config/dev.json` uses `10.0.2.2`. For a phone, use `adb reverse` and `config/dev.local.json` (gitignored). |
| The preset and the intent were added after feature 001 | Follow the order of this runbook: Phase 1 and 2.2 before Phase 5. |
