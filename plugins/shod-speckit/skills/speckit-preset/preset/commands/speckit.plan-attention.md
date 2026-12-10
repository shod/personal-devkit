## Additional Phase 2: Attention report *(shod-speckit preset)*

Run this phase after Phase 1 (design artifacts are written) and before the completion report.
It writes one new file, `FEATURE_DIR/attention.md`. It does not change the other artifacts.

The **attention report** tells the human reviewer which decisions in the plan carry risk and must
be checked before approval. It is a review guide, not a summary of the plan.

### Steps

1. **Collect the evidence.** Read `spec.md`, `plan.md`, `research.md`, `data-model.md`,
   `contracts/*` and `quickstart.md` (skip files that do not exist). Read `tasks.md` if it exists.
2. **Classify.** Apply every category in [Risk categories](#risk-categories) to the planned changes.
   A finding needs evidence: a planned change to a file, a field, an endpoint, a setting or a behavior.
   A file name alone is not evidence. If `.claude-project.json` → `review.attention.risk_paths`
   exists, a planned change to one of those paths is always a finding in the named category.
3. **Ground the High findings.** For each High finding, open the code it names once (use the project
   knowledge graph first if the project has one) and confirm the claim: callers, current behavior,
   current contract. Write what you confirmed into the finding. A claim you could not confirm gets
   "not verified in code".
4. **Rate.** Give each finding a level from [Risk levels](#risk-levels). Compute the overall risk.
5. **Write `attention.md`** in the [format](#attention-md-format) below.
6. **Report.** Add the overall risk and the count of High findings to the completion report, with
   the path of `attention.md`.

Completion criterion: every category has either at least one finding or a line in "Checked, nothing
found"; every High finding has a "Check before approval" action and a code-grounding note.

### Risk categories

Flag a planned change when its content (not only its name) matches:

- **Data format & schema** — migrations, column type or nullability changes, renamed or removed
  fields, DTO/serializer/JSON shape changes, enum value changes, cache key or format changes,
  data that is computed at run time instead of stored, anything that needs a data backfill.
- **Payments & money** — payment gateways and SDKs (APS/PayFort, Stripe, Adapty, store billing),
  merchant accounts, amounts, currency, rounding, refunds, webhooks/callbacks, signatures,
  idempotency keys.
- **Authentication & authorization** — login, tokens/sessions/JWT, password handling,
  middleware/guards/policies/gates, role or permission checks, OAuth, CORS, signature-based
  callback authentication, a change of the order of checks.
- **Security & secrets** — raw SQL, unescaped output, file upload/paths, deserialization, new env
  vars or keys, secrets in logs or error messages, logging of personal data, disabled validation.
- **Concurrency & side effects** — queues/jobs, retries, transactions, locks, scheduled tasks,
  emails/notifications, external writes that are not idempotent.
- **Public contracts & compatibility** — API request/response changes, new error codes, changed
  internal signatures with many callers, changes that break old app versions, other services or
  existing clients, removed endpoints or fields.
- **Infra, config & dependencies** — new or upgraded packages, build config, CI, Docker, new env
  vars, feature flags and their defaults, deploy order, manual operational steps (back-office
  settings, config cache, credentials per environment).
- **Deletions** — removed code paths, removed tests, removed validations, removed fallbacks.
- **Accepted risks & deviations** — known gaps the plan accepts, behavior that stays wrong on
  purpose, work moved to another ticket, deviations from the constitution.

### Risk levels

- **High** — payments or auth logic changed; destructive or non-backward-compatible migration;
  contract change without a version bump; a pattern from **Security & secrets**; a silent fallback
  that hides a misconfiguration; a risky change with no planned test.
- **Medium** — additive migration; new external integration; config, env or dependency change;
  concurrency change with planned tests; an accepted risk with a known failure scenario.
- **Low** — everything else in a risk category that is additive, covered by planned tests and isolated.

**Overall risk** = the highest single finding, raised one level if there are more than 3 Medium
findings (Low → Medium, Medium → High; High stays High).

### attention.md format

Write it in the language of the other artifacts. Reference spec and plan IDs (FR-n, SC-n, R-n, T-n)
instead of copying their text.

```markdown
# Attention report: [FEATURE NAME]

**Feature**: [branch] | **Date**: [DATE] | **Source**: plan.md, research.md, [other files read]

**Overall risk**: [High | Medium | Low] — [one sentence: the main reason]

## Review first

[Up to 5 findings, most severe first. One line each: `A<n>` — what to check — why.]

## Findings

| ID | Level | Category | What changes | Where | Why it matters | Check before approval |
|----|-------|----------|--------------|-------|----------------|-----------------------|
| A1 | High | Payments & money | [planned change] | [artifact §, code path] | [failure scenario] | [concrete action] |

[Below the table, one short paragraph per High finding: the code-grounding note from step 3.]

## Decisions to confirm

[Accepted risks and open choices that need an explicit "yes" from a human. One bullet each,
with the spec/plan reference. Write "None" if there are none.]

## Operational steps

[Numbered: env vars, flags, back-office settings, deploy order, cache clear — per environment.
Write "None" if there are none.]

## Checked, nothing found

[The categories with no finding, comma-separated.]
```
