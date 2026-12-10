# laravel-kit

Laravel expertise, reusable across Laravel backends.

## Skills (populated)
- **laravel-best-practices** — 20 rule files (eloquent, queries, caching, security,
  testing, migrations, jobs, scheduling, validation, …) + SKILL.md
- **configuring-horizon** — full Horizon lifecycle (install, supervisors, metrics,
  notifications, tags). Uses `vendor/bin/sail artisan …` (both projects run Sail)
- **larastan** — PHPStan/LaraStan static analysis (horoscope targets level ≥ 8)
- **pint** — Laravel Pint formatting gate
- **laravel-review** — Laravel rules for the `workflow-kit:review` skill. Enable it in
  `.claude-project.json` → `review.rules: ["laravel-kit:laravel-review"]`
- **laravel-attention** — Laravel hints (layers, generated files, tests, risk signals) for the
  `shod-speckit:attention-report` skill. Enable it in
  `.claude-project.json` → `review.attention.rules: ["laravel-kit:laravel-attention"]`

## Applies cleanly to horoscope
Laravel 12 / PHP 8.3 / Sail / Sanctum / Horizon / Pint / larastan ≥8 / Pest —
matches this kit 1:1 (per horoscope constitution + backend-plan).

## Not here
Project-SPECIFIC experts (that know a repo's domain modules / endpoints) stay in
that repo's `.claude/agents/`. For horoscope: a backend expert over
`app/Domain/{Auth,Onboarding,Chat,Astrology,Billing,Profile}` — add once code lands.
