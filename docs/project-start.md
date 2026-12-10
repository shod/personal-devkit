# Runbook: start a new project

**Source**: the start of `boonker` (2026-12-03 → 2026-12-10, PR #1).
**Scope**: a new product with a Spec Kit process. The reference stack is Flutter (`apps/mobile`) +
Laravel (`apps/api`) in one monorepo. For another stack, keep the phases and change the tools.
**Target**: from a PRD to a merged, checked project skeleton in 1–2 working days.
**Status**: v0.2. Phase 1 uses the Copier template `flutter-laravel` from the private repository
`shod/personal-devkit-template`.

## Overview

| Phase | Result | Main tool |
| :-- | :-- | :-- |
| 0. Inputs | PRD, design link, donor apps | — |
| 1. Repository | Repo with toolchain, CI, Spec Kit, preset, kits, doc skeletons | Copier template, `specify init`, `/shod-speckit:speckit-preset` |
| 2. Product | `docs/intent.md`, donor snapshot, `docs/decisions.md` | `/intent`, `/mattpocock-skills:grilling` |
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

1. Convert the PRD to Markdown.
2. Write down the design source (Figma file link). Note the page with colors, type and components.
3. List the donor apps: earlier projects whose code or patterns you can reuse.
4. List the release platforms and stores that you already know.

**Gate**: the PRD is in Markdown. You know the donor apps (or "none").

---

## Phase 1. Repository

> **Caution**: check the git author email before the first commit.
> Run `git config user.email`. The work email must not appear in a personal project.

### 1.1 Create the repository from the template

The template is `flutter-laravel` in the private repository `shod/personal-devkit-template`.
The repository holds several Copier templates. Run `gh auth setup-git` one time, so that git can read it.
It creates the root toolchain, CI, the secret scan, the Claude Code settings and the document skeletons.
It does not create `apps/mobile` and `apps/api`. Feature 001 creates them (constitution principle IX).

1. Run Copier. Answer the questions (slug, name, app ID domain, tool versions, PostgreSQL major).

   ```
   uvx copier copy --trust --data template=flutter-laravel gh:shod/personal-devkit-template C:/Projects/<slug>
   ```

2. Open the new folder.
3. Run `git init -b main`.
4. Run `git config user.email`. Check the email.
5. Copy the PRD into `docs/`. Keep the original file name.

You can change the tool versions and the PostgreSQL major later. Run `uvx copier update --data <key>=<value>`.

### 1.2 Spec Kit

1. Run `specify init --here --integration claude --script ps`.
2. Use `--script sh` if the project does not run on Windows.
3. Run `/shod-speckit:speckit-preset install`. The preset adds the Traceability section to every new `spec.md`.
4. Check that `.specify/presets/shod-speckit/` exists.

### 1.3 Toolchain and Claude Code

1. Run `mise trust`.
2. Run `mise install`.
3. Run `mise run doctor`. The API steps can fail before feature 001. Check only the tool versions.
4. Run `/project-setup --check`. It reports problems in `.claude-project.json`.
5. Make the first commit.

**Gate**: `mise install` passes. `mise run secrets:check` passes. `/shod-speckit:speckit-preset status`
shows the preset. The first commit is on `main`.

---

## Phase 2. Product

### 2.1 Intent

1. Run `/intent <path to the PRD or brief>`.
2. Answer the questions of the skill. Keep the intent to 1–2 pages.
3. Check that each success criterion is measurable.

Result: `docs/intent.md` with `G-n`, `SC-n`, `OOS-n`, and the "Product context" block in `CLAUDE.md`.

### 2.2 Donor snapshot (only when a donor app exists)

1. Open the donor repository in a separate session.
2. Ask the agent for a technical snapshot of the donor app. Use the marks **[Reuse]**, **[Adapt]**
   and **[Drop]** for each part.
3. Save the snapshot as `docs/<donor>-app-snapshot.md` in the new repository.
4. Ask the agent to adapt the snapshot to the new product. Save it as `docs/<product>-snapshot.md`.
   Mark every product point as a proposal.

Reference: `boonker/docs/flutter-app-snapshot.md`, `boonker/docs/cybersec-app-snapshot.md`.

### 2.3 PRD grilling and the decision log

The template creates `docs/decisions.md` with the sections «Решено», «Открыто», «Вне сессии»
and the platform questions P1–P13.

1. Run `/mattpocock-skills:grilling` on the PRD. Go section by section.
2. Write each answer as a row: `QNN | Topic | Decision | Why | PRD link`.
3. Ask the platform and infrastructure questions P1–P13 in the same session.
4. Move each answered `Pn` to «Решено» with a new `QNN`.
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

If an answer changes a template value (for example P6 changes the PostgreSQL major), run
`uvx copier update --data <key>=<value>` before Phase 3.

**Gate**: `docs/intent.md` exists. P1–P13 have answers in «Решено» or are in «Открыто» with an
owner. No open question blocks the constitution.

---

## Phase 3. Constitution

1. Run `/speckit-constitution`.
2. Give the agent these inputs: `docs/constitution-base.md`, `docs/intent.md`, `docs/decisions.md`
   and the donor snapshot.
3. Keep the principles marked `[GENERIC]`. Change only the project names and versions.
4. Rewrite the principles marked `[ADAPT]` from the decisions. Replace every `TODO`.
5. Check that each MUST rule can be checked by a test, a linter, CI or a review.
6. Delete `docs/constitution-base.md`.
7. Commit with the message `docs: ratify constitution v1.0.0 (<stack summary>)`.

Principles in `docs/constitution-base.md` (from the boonker constitution v2.1.0):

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

The template creates `docs/process.md`. Sections 5–9 are ready.

1. Fill section 1: the PRD file name and the Figma link.
2. Check section 2 (IDs).
3. Write section 4 (feature order). Rule: first data and shared UI, then the screens that need them.
   Add milestones.

### 4.2 Screen map

The template creates `docs/screen-map.md` with empty tables. Example of a full map: `boonker/docs/screen-map.md`.

1. Fill the Figma sections table.
2. Give each screen an ID `S-NN`. Link it to stories, `FR`, the Figma frame and the feature.
3. Write the required states of each screen: loading, ready, empty, failed.
4. Compare Figma with the PRD edge cases. Write each missing screen or state as `GAP-NN`.
5. Send the `GAP-NN` list to the designer. Do not wait for the answer.

**Gate**: each PRD story has at least one screen and one feature in the plan.

---

## Phase 5. Skeleton feature (001)

### 5.1 Prepare the spec

1. Open `docs/001-skeleton-input.md`. The template filled in the project names, app IDs and database names.
2. Change the scope if the decisions need it.
3. Run `/spec-prepare` with the text block of this file.
4. Answer the clarify questions. In `boonker` they were: CI scope, size of the mobile core, size of
   the server base.
5. Check that `spec.md` has the Traceability section.
6. Check that `contracts/openapi.yaml` describes `health` and the error format.
7. Delete `docs/001-skeleton-input.md` after the merge of feature 001.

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
4. Update this runbook and the project template with the fixes. Tag a new template version.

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
| The preset and the intent were added after feature 001 | Follow the order of this runbook: Phases 1–3 before Phase 5. |
