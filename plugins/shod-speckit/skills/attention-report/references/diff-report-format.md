# attention-diff.md — format and diff-only checks

## Generic layers

Use these layer names in every project. Hint skills and `review.attention.layers` only map paths to them.

| Layer | Role |
|---|---|
| UI | screens, views, components, client state shown to the user |
| API | routes, controllers, handlers, request validation, response shaping, API clients |
| Domain | services, use cases, actions, business rules |
| Data | models, repositories, DTOs, mappers, queries |
| Schema | migrations, DB schema, local storage schema, cache key formats |
| Integrations | jobs, listeners, webhooks, external SDK clients, platform channels |
| Config | config files, env examples, build files, CI, Docker, dependency manifests |
| Tests | unit, feature, integration and E2E tests |

## Diff-only checks

Apply these in addition to the risk categories of the source file:

- **Weakened tests** (category Deletions, at least Medium) — changed expected values in existing
  tests, new skip markers, removed assertions, deleted test files, broader mocks that hide a call.
- **"Unchanged" claims** — find phrases in spec/plan such as "unchanged", "identical",
  "backward compatible", "no change". Each needs a regression test in the diff or in the existing
  suite. Missing → finding, category Public contracts & compatibility, at least Medium.
- **Swallowed errors** — a new `catch` without a log or rethrow, or a fallback that hides a
  misconfiguration. High when it is on a payment, auth or data path.
- **Observability** — a new failure branch with no log entry or metric that an operator can find.
  Medium on payment, auth or data paths, else Low.
- **Rollback** — for every High finding: can a revert of the commit undo it without data loss?
  Does it need an env/flag rollback or a down migration? Write it in the finding.

## Report format

```markdown
# Attention report (diff): [FEATURE NAME]

**Branch**: `[branch]` → `[base]` · **Commits**: N · **Files**: N (+X / −Y) · **Uncommitted**: [none | N files]
**Date**: [DATE] · **Focus**: [focus text | none] · **Hints**: [loaded skills | none]
**Overall risk**: [High | Medium | Low] — [one sentence: the main reason]

## Summary

[3–6 plain sentences: what the feature does and how the code does it.]

## Review first

[Up to 10 items, most severe first. Each:
`A<n>` **[High|Medium|Low] <Category>** — what changed and why it matters.
`path/to/file.ext:L10-L48` · **Check:** the concrete thing a human must verify.]

## Findings

| ID | Plan | Level | Category | Layer | What changes | Where | Tests | Check before approval |
|----|------|-------|----------|-------|--------------|-------|-------|-----------------------|

[Below the table, one short paragraph per High finding: what you confirmed in the code, and the rollback note.]

## Layers affected

[Mermaid `flowchart TB`: one subgraph per layer, nodes = changed modules (group small files,
max ~25 nodes), arrows = real call direction seen in the code. Node classes by level:
classDef high fill:#fde2e1,stroke:#d33,stroke-width:2px;
classDef med fill:#fff4d6,stroke:#c90;
classDef low fill:#e8f5e9,stroke:#4a4;]
[One line per touched layer.]

## Critical flows

[Only when payments, auth or a data migration is touched:
Mermaid `sequenceDiagram` of the main flow through the changed code, new or changed steps marked
with `Note over`. Mermaid `erDiagram` only when the schema changed, with new/removed fields in a note.
Otherwise write "None".]

## Spec coverage

- **Plan vs diff**: `not implemented` plan findings.
- **Unfinished tasks**: unchecked items in tasks.md.
- **Requirements without code or tests**: FR/SC IDs.
- **Changes outside the spec**: files no task or requirement explains.

## Decisions to confirm

[Accepted risks and open choices that need an explicit "yes". "None" if none.]

## Deploy & rollout

[Numbered: migration order, new env vars, backfills, feature flags, cache resets, manual
back-office steps, compatibility with old clients, rollback concerns. "None" if none.]

## Manual test plan

[5–10 numbered steps that cover the High and Medium findings. One action per step,
with the expected result.]

## Checked, nothing found

[Categories with no finding, comma-separated.]
```
