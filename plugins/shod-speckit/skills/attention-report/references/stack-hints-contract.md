# Stack hints contract

A **stack hint skill** gives the attention report the knowledge of one stack. It is listed in
`.claude-project.json` → `review.attention.rules` and loaded with the Skill tool. It never runs a
review by itself (`user-invocable: false`).

A hint skill has these sections, in this order. A section can be empty.

## Layers

A table: generic layer name (from `diff-report-format.md`) → path globs of this stack.
Globs are relative to the stack root. The project config `review.attention.layers` overrides them.

## Generated files

Globs of files that the report skips (generated code, build output).

## Test locations

How to find the test of a changed file (folder pattern, file name suffix).

## Risk signals

A table: risk category (exact name from the source file) → code patterns in a diff that are
evidence for that category in this stack. Patterns point the reader; a finding still needs the
diff to show the effect.

## Monorepos

When a repo has more than one stack, the project lists several hint skills. Each skill applies only
to files under its stack root. The stack root comes from `.claude-project.json` → `paths`
(for example `paths.backend`, `paths.mobile`); without it, the skill uses its own detection file
(for example `artisan`, `pubspec.yaml`).
